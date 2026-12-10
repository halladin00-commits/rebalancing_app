import 'dart:ui' show DartPluginRegistrant;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

import '../models/portfolio.dart';
import '../utils/local_time.dart';
import 'api_service.dart';
import 'drift_alert.dart';
import 'market_close.dart';
import 'notification_service.dart';
import 'storage_service.dart';

/// 앱이 꺼져 있을 때 안드로이드가 깨워 부르는 입구.
///
/// **`@pragma('vm:entry-point')`를 지우지 말 것.** 릴리즈 빌드는 앱 코드에서
/// 아무도 부르지 않는 함수를 지운다. 이 함수는 안드로이드가 이름으로 찾아
/// 부르므로 코드상으로는 아무도 안 부르는 것처럼 보인다 — 지워지면 빌드도
/// 실행도 멀쩡한데 **알림만 하나도 안 온다.** (알림 아이콘이 같은 식으로
/// 지워져 알림이 통째로 죽은 적이 있다.) `test/background_entry_test.dart`가 잡는다.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, input) async {
    DartPluginRegistrant.ensureInitialized();
    final name = input?['market'];
    Market? market;
    for (final m in Market.values) {
      if (m.name == name) market = m;
    }
    if (market == null) return true;
    final session = DateTime.tryParse('${input?['session']}');
    return BackgroundCheck.run(market, session: session);
  });
}

/// 장 마감 뒤에 시세를 받아 알림을 띄우는 일 (2026-12-09 사용자와 정함).
///
/// 지금까지 시세는 앱을 열 때만 받았다. 여기서는 안드로이드에 「이 시각
/// 이후, 인터넷이 될 때 깨워 달라」고 맡겨 둔다(`workmanager`). 절전 중이면
/// 늦게 깰 수 있다 — 대개 폰을 집어 들 때 온다.
///
/// 시장마다 **장 하나에 작업 하나**를 잡는다(이름 `mc_kr_2026-12-10`).
/// 작업은 끝날 때 다음 장을 스스로 잡는다. 앱은 켤 때와 포트를 저장할 때
/// [sync]로 맞춘다 — 끊긴 사슬도 그때 다시 잇는다.
class BackgroundCheck {
  BackgroundCheck._();

  static const _taskName = 'market_close';

  static String _tag(Market m) => 'mc_${m.name}';

  /// 연결 문제로 몇 번까지 다시 해 보나 (15분 간격). 그래도 안 되면 그날은
  /// 건너뛴다 — **틀린 숫자를 보내지 않는다.**
  static const maxTries = 4;

  static String _lastKey(Market m) => 'mc_last_${m.name}';
  static String _triesKey(Market m) => 'mc_tries_${m.name}';

  static Future<void>? _initializing;

  /// 앱을 켤 때 한 번. 깨울 입구를 안드로이드에 알려 둔다.
  static Future<void> initialize() => _initializing ??= _initialize();

  static Future<void> _initialize() async {
    try {
      await Workmanager().initialize(backgroundDispatcher);
    } catch (_) {
      _initializing = null; // 다음에 다시 해 본다
      rethrow;
    }
  }

  /// 이 시장 작업이 필요한가 — 장 마감이나 허용 편차 알림이 켜져 있고
  /// 그 시장 종목이 있을 때만.
  ///
  /// 종목이 없는데 작업을 돌리면 아무것도 안 보낼 일로 날마다 폰을 깨운다.
  /// 허용 편차 알림은 장 마감 알림을 꺼도 따로 돈다(사용자와 정함).
  static bool wants(SharedPreferences prefs, List<Portfolio> portfolios,
          Market m) =>
      (NotificationService.marketCloseOn(prefs, m) ||
          NotificationService.driftOn(prefs)) &&
      MarketClose.holds(portfolios, m);

  /// 이 앱 실행 안에서 마지막으로 맞춘 상태. 같으면 다시 부르지 않는다 —
  /// 포트를 저장할 때마다 불리기 때문이다.
  static final _synced = <Market, bool>{};

  /// 예약을 설정과 보유 종목에 맞춘다. 앱을 켤 때 · 포트를 저장한 뒤 ·
  /// 알림 스위치를 바꾼 뒤에 부른다.
  ///
  /// 실패해도 조용히 넘어간다 — 예약을 못 해도 앱은 멀쩡하고, 다음에
  /// 켤 때 다시 맞춘다.
  static Future<void> sync([List<Portfolio>? portfolios]) async {
    try {
      await initialize();
      await LocalTime.ensure();
      final prefs = await SharedPreferences.getInstance();
      final pfs = portfolios ?? await StorageService.loadPortfolios();
      final now = tz.TZDateTime.now(tz.local);
      // 휴대폰에서 알림을 꺼 뒀으면 깨워 봐야 띄울 수 없다
      final granted = await NotificationService.isGranted();
      for (final m in Market.values) {
        final want = granted && wants(prefs, pfs, m);
        if (_synced[m] == want) continue;
        if (want) {
          await _register(m, MarketClose.next(m, now), now);
        } else {
          await Workmanager().cancelByTag(_tag(m));
        }
        _synced[m] = want;
      }
    } catch (_) {
      _synced.clear();
    }
  }

  /// 장 하나의 작업을 잡는다. 같은 장이 이미 잡혀 있으면 그대로 둔다.
  static Future<void> _register(
      Market m, MarketSlot slot, tz.TZDateTime now) async {
    final key = MarketClose.dayKey(slot.session);
    final delay = slot.at.difference(now);
    await Workmanager().registerOneOffTask(
      '${_tag(m)}_$key',
      _taskName,
      tag: _tag(m),
      inputData: {'market': m.name, 'session': key},
      initialDelay: delay.isNegative ? Duration.zero : delay,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.linear,
      backoffPolicyDelay: const Duration(minutes: 15),
    );
  }

  /// 작업 하나. 거짓을 돌려주면 안드로이드가 15분 뒤 다시 부른다.
  ///
  /// [session]은 이 작업이 잡힌 장. 끝날 때 그 **다음** 장을 잡는다.
  static Future<bool> run(Market m, {DateTime? session}) async {
    await LocalTime.ensure();
    final prefs = await SharedPreferences.getInstance();
    // 앱과 다른 곳에서 돈 작업이 남긴 값까지 읽는다(이미 보낸 장 등)
    await prefs.reload();
    final portfolios = await StorageService.loadPortfolios();
    // 끈 사람 · 그 시장 종목이 없는 사람 — 다음도 잡지 않는다(앱이 다시 맞춘다)
    if (!wants(prefs, portfolios, m)) return true;

    final now = tz.TZDateTime.now(tz.local);
    // 일찍 깼다(시계가 맞춰졌거나 시간대가 바뀌었다) — 조금 뒤 다시.
    // 여기서 넘어가면 그 장을 놓치고, 자기와 같은 이름이라 다시 잡지도 못한다.
    if (session != null &&
        MarketClose.notifyAt(m, session, tz.local).isAfter(now)) {
      return false;
    }
    var handled = session;
    try {
      final due = MarketClose.latestDue(m, now);
      if (handled == null || due.session.isAfter(handled)) {
        handled = due.session;
      }
      if (await _check(m, due, prefs, portfolios, now)) return false;
    } catch (_) {
      // 한 번 실패로 사슬이 끊기면 다음 날부터 알림이 영영 안 온다 —
      // 아래에서 다음 장을 잡는 것은 꼭 한다.
    }
    try {
      await _register(m, MarketClose.next(m, now, after: handled), now);
    } catch (_) {
      // 못 잡으면 앱을 켤 때 [sync]가 다시 잇는다
    }
    return true;
  }

  /// [due] 장을 알린다. **참이면 다시 해 본다**(연결 문제).
  ///
  /// 장 마감 알림과 허용 편차 알림을 같이 본다 — 시세는 한 번만 받는다.
  static Future<bool> _check(Market m, MarketSlot due, SharedPreferences prefs,
      List<Portfolio> portfolios, tz.TZDateTime now) async {
    // 절전으로 밤까지 밀린 작업 — 밤에는 보내지 않는다. 다음 장이 이미 열린
    // 뒤라면 시세에 두 장이 섞여 틀린 숫자가 나온다. 둘 다 그 장은 건너뛴다.
    if (!MarketClose.canSendNow(m, due, now)) return false;

    final key = MarketClose.dayKey(due.session);
    // 이미 보냈거나 쉬는 날로 확인한 장은 다시 보지 않는다 — 작업이 두 번
    // 돌아도 알림은 한 번만 온다.
    final closeDue = NotificationService.marketCloseOn(prefs, m) &&
        prefs.getString(_lastKey(m)) != key;
    final driftDue = NotificationService.driftOn(prefs) &&
        prefs.getString(_driftLastKey(m)) != key;
    if (!closeDue && !driftDue) return false;

    await NotificationService.ensureReady();
    if (!await NotificationService.isGranted()) return false;

    // 허용 편차는 그 시장 종목이 든 포트의 **모든** 종목 시세가 있어야 잰다
    final watched =
        driftDue ? DriftAlert.watched(portfolios, m) : const <Portfolio>[];
    final results = await _fetch([
      ...MarketClose.holdings(portfolios, m),
      for (final pf in watched)
        ...pf.items.where((i) => !i.isCash && i.ticker.isNotEmpty),
    ]);
    ApiResult<double>? rate;
    if (watched.any((p) => p.exchangeAuto && p.usesExchangeRate)) {
      rate = await ApiService.fetchExchangeRate();
    }
    if (MarketClose.needsRetry(results.values) ||
        (rate != null && !rate.ok && rate.kind == ApiErrorKind.network)) {
      if (await _bumpTries(prefs, m, key) < maxTries) return true;
      await prefs.setString(_lastKey(m), key);
      await prefs.setString(_driftLastKey(m), key);
      return false;
    }

    final quotes = <String, StockPriceData>{
      for (final e in results.entries)
        if (e.value.ok && e.value.data != null) e.key: e.value.data!,
    };
    // null이면 장이 쉰 날 — 그 시장 시세가 그대로라 볼 것이 없다
    final day = MarketClose.summarize(portfolios, m, due.session, quotes);
    final isKo = NotificationService.isKo(prefs);
    if (closeDue) {
      await prefs.setString(_lastKey(m), key);
      if (day != null) {
        await NotificationService.showMarketClose(m, day, isKo: isKo);
      }
    }
    if (driftDue) {
      await prefs.setString(_driftLastKey(m), key);
      if (day != null) {
        await _checkDrift(watched, portfolios, quotes,
            rate != null && rate.ok ? rate.data : null, prefs, now, isKo);
      }
    }
    return false;
  }

  static String _driftLastKey(Market m) => 'drift_last_${m.name}';
  static const _driftMemoKey = 'drift_alerted_v1';

  /// 포트마다 새로 벗어난 종목이 있는지 보고 알린다 — 판정은 [DriftAlert].
  static Future<void> _checkDrift(
      List<Portfolio> watched,
      List<Portfolio> all,
      Map<String, StockPriceData> quotes,
      double? rate,
      SharedPreferences prefs,
      tz.TZDateTime now,
      bool isKo) async {
    final memos = DriftMemo.decodeAll(prefs.getString(_driftMemoKey))
      // 지운 포트의 기억은 버린다
      ..removeWhere((id, _) => !all.any((p) => p.id == id));
    final today = DateTime.fromMillisecondsSinceEpoch(now.millisecondsSinceEpoch);
    for (final pf in watched) {
      final r = DriftAlert.evaluate(DriftAlert.withQuotes(pf, quotes, rate),
          memos[pf.id] ?? DriftMemo.empty, today);
      memos[pf.id] = r.memo;
      if (r.fresh.isNotEmpty) {
        await NotificationService.showDrift(pf, r.fresh, isKo: isKo);
      }
    }
    await prefs.setString(_driftMemoKey, DriftMemo.encodeAll(memos));
  }

  /// 이 장에서 몇 번째 시도인가. 장이 바뀌면 처음부터 센다.
  static Future<int> _bumpTries(
      SharedPreferences prefs, Market m, String key) async {
    final parts = (prefs.getString(_triesKey(m)) ?? '').split('|');
    final before = parts.length == 2 && parts[0] == key
        ? int.tryParse(parts[1]) ?? 0
        : 0;
    final now = before + 1;
    await prefs.setString(_triesKey(m), '$key|$now');
    return now;
  }

  /// 시세를 받는다 — 같은 종목은 한 번만, 4개씩 나눠서.
  ///
  /// 앱의 새로고침(`PortfolioProvider.refreshAll`)과 같은 몫이다. 한꺼번에
  /// 던지면 한도에 걸려 몇 종목이 실패한다.
  static Future<Map<String, ApiResult<StockPriceData>>> _fetch(
      Iterable<PortfolioItem> items) async {
    final unique = <String, PortfolioItem>{};
    for (final i in items) {
      unique.putIfAbsent(MarketClose.quoteKey(i), () => i);
    }
    final keys = unique.keys.toList();
    final out = <String, ApiResult<StockPriceData>>{};
    const lanes = 4;
    for (var i = 0; i < keys.length; i += lanes) {
      final chunk = keys.skip(i).take(lanes).toList();
      final rs = await Future.wait(chunk.map((k) =>
          ApiService.fetchStockPrice(unique[k]!.ticker, unique[k]!.market)));
      for (var j = 0; j < chunk.length; j++) {
        out[chunk[j]] = rs[j];
      }
    }
    return out;
  }
}
