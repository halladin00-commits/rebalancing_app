import 'dart:io' show Platform;
import 'dart:ui' show DartPluginRegistrant;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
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
    if (task == BackgroundCheck.fetchTask) return BackgroundCheck.fetch(market);
    final session = DateTime.tryParse('${input?['session']}');
    return BackgroundCheck.wake(market,
        session: session, byAlarm: input?['alarm'] == true);
  });
}

/// 안드로이드에 맡기는 작업 하나 — 이름 · 할 일 · 조건. 시험이 이것을 본다.
class BgJob {
  /// 같은 이름이 이미 잡혀 있으면(기다리거나 도는 중) 새로 잡지 않는다.
  final String name;
  final String task;
  final Market market;

  /// 장 날짜 열쇠 `2026-12-10`.
  final String session;
  final Duration delay;

  /// 인터넷이 될 때만 돌린다.
  final bool needsNetwork;

  /// 급한 작업 — 절전이나 「드물게 쓰는 앱」으로 막힌 인터넷도 쓴다.
  final bool expedited;

  const BgJob({
    required this.name,
    required this.task,
    required this.market,
    required this.session,
    required this.delay,
    required this.needsNetwork,
    required this.expedited,
  });
}

/// 깨어났을 때 할 일.
class WakePlan {
  /// 시세를 받아 알릴 장. 없으면 볼 것이 없다(밤 · 다음 장이 열림 · 이미 봄 ·
  /// 알림이 꺼짐).
  final MarketSlot? fetch;

  /// 다음에 깨울 장.
  final MarketSlot next;

  const WakePlan({required this.fetch, required this.next});
}

/// 장 마감 뒤에 시세를 받아 알림을 띄우는 일 (2026-12-09 사용자와 정함).
///
/// 지금까지 시세는 앱을 열 때만 받았다. 여기서는 안드로이드에 「이 시각
/// 이후에 깨워 달라」고 맡겨 둔다(`workmanager`).
///
/// **두 단계로 나눈다 (2026-12-11).** 처음에는 작업 하나에 「인터넷이 될 때」
/// 조건을 걸었다. 그런데 안드로이드는 폰이 절전 대기에 들었거나 이 앱을
/// 「드물게 쓰는 앱」으로 분류하면 앱이 뒤에서 인터넷을 못 쓰게 막고, 보통
/// 작업은 그 막음을 넘지 못한다. 작업이 인터넷을 기다리며 멈춰 있다가 앱을
/// 열자 그제야 돌았다(사용자 폰, 미국장 9시 알림). 알림만 보고 앱은 잘 안
/// 여는 사람일수록 이렇게 된다 — 이 기능을 가장 반길 사람이다.
///
/// 1. **깨우기**([wakeJob]) — 알림 시각에 깬다. 인터넷 조건이 없어 막혀 있어도
///    돈다. 시세는 받지 않고, 시세 받기를 넘기고, 다음 장을 잡는다.
/// 2. **시세 받기**([fetchJob]) — 안드로이드 12+에서는 **급한 작업**이다. 급한
///    작업은 절전 · 「드물게 쓰는 앱」으로 막힌 인터넷도 쓴다(안드로이드 원본
///    `ConnectivityController`). 급한 작업을 쓰려면 매니페스트에 포그라운드
///    서비스 권한 둘이 있어야 한다 — 플러그인이 없으면 예외를 던진다.
///
/// **절전 모드에서는 안드로이드 알람이 대신 깨운다 (2026-12-27).** 절전 모드에서는
/// 닫힌 앱의 보통 작업이 모두 멈춘다 — 깨우기도 막혀 앱을 열거나 절전 모드를 꺼야
/// 알림이 왔다. 그래서 깨우기를 잡을 때마다 같은 때에 울릴 알람 시각을 저장소에
/// 적는다([alarmKey]). 안드로이드 쪽(`MarketCloseAlarm.kt`)이 그대로 알람을 걸고,
/// 울리면 깨우기를 급한 작업으로 돌린다. 오래 가만히 둔 폰(깊은 잠)에서도 온다.
/// 보통 때는 깨우기가 먼저 돌아 알람을 다음 장으로 옮긴다 — 알람은 울리지 않는다.
///
/// 시장마다 **장 하나에 깨우기 하나**를 잡는다(이름 `mc_kr_2026-12-10`).
/// 깨우기는 다음 장을 스스로 잡는다. 앱은 켤 때와 포트를 저장할 때 [sync]로
/// 맞춘다 — 끊긴 사슬도 그때 다시 잇는다.
class BackgroundCheck {
  BackgroundCheck._();

  /// 1단계 깨우기. 이름은 예전 그대로 — 예전 판이 잡아 둔 작업도 이 길로 온다.
  static const wakeTask = 'market_close';

  /// 2단계 시세 받기.
  static const fetchTask = 'market_close_fetch';

  static String _tag(Market m) => 'mc_${m.name}';

  /// 연결 문제로 몇 번까지 해 보나 (15분 간격). 그래도 안 되면 그날은
  /// 건너뛴다 — **틀린 숫자를 보내지 않는다.**
  static const maxTries = 4;

  /// 다시 해 볼 때까지 기다리는 시간 — 일찍 깼을 때도, 연결 문제일 때도.
  static const retryAfter = Duration(minutes: 15);

  /// 알람은 깨우기보다 이만큼 늦게 건다. 보통 때 깨우기가 먼저 일을 마치고 알람을
  /// 다음 장으로 옮길 틈이다 — 폰을 두 번 깨우지 않는다.
  static const alarmLag = Duration(minutes: 2);

  /// 알람 시각을 적어 두는 자리 — 「시각(ms)|장 날짜」. **안드로이드 쪽이 이 값을 보고
  /// 알람을 걸고, 지우면 알람도 지운다**(`MarketCloseAlarm.kt`, 이름을 바꾸면 같이).
  @visibleForTesting
  static String alarmKey(Market m) => 'mc_alarm_${m.name}';

  /// 지금 시각 — 시험이 바꿔 끼운다.
  @visibleForTesting
  static tz.TZDateTime Function() clock = _now;
  static tz.TZDateTime _now() => tz.TZDateTime.now(tz.local);

  static String _lastKey(Market m) => 'mc_last_${m.name}';
  static String _triesKey(Market m) => 'mc_tries_${m.name}';
  static String _driftLastKey(Market m) => 'drift_last_${m.name}';
  static const _driftMemoKey = 'drift_alerted_v1';

  /// 작업을 잡는 방식이 바뀐 판. 예전 판이 잡아 둔 깨우기에는 인터넷 조건이
  /// 걸려 있어 절전에 막힌다 — 처음 맞출 때 한 번 새 것으로 갈아 끼운다.
  static const _jobsVersionKey = 'mc_jobs_version';
  static const _jobsVersion = 2;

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

  /// 깨우기 — **인터넷 조건을 걸지 않는다.** 걸면 인터넷이 막힌 동안 깨지도
  /// 못하고, 앱을 열어야 풀린다(2026-12-11 사용자 폰).
  ///
  /// [retry]는 연결 문제로 다시 깨우는 몇 번째인가 — 이름이 겹치면 새로 잡히지
  /// 않으므로 번호를 붙인다.
  static BgJob wakeJob(Market m, String session, Duration delay,
          {int retry = 0}) =>
      BgJob(
        name: retry == 0
            ? '${_tag(m)}_$session'
            : '${_tag(m)}_${session}_r$retry',
        task: wakeTask,
        market: m,
        session: session,
        delay: delay.isNegative ? Duration.zero : delay,
        needsNetwork: false,
        expedited: false,
      );

  /// 시세 받기 — 인터넷이 될 때. [expedite]면 급한 작업(안드로이드 12+).
  static BgJob fetchJob(Market m, String session, {required bool expedite}) =>
      BgJob(
        name: '${_tag(m)}_${session}_fetch',
        task: fetchTask,
        market: m,
        session: session,
        delay: Duration.zero,
        needsNetwork: true,
        expedited: expedite,
      );

  /// [job]을 안드로이드에 맡긴다. [replace]면 같은 이름의 작업을 갈아 끼운다.
  @visibleForTesting
  static Future<void> enqueue(BgJob job, {bool replace = false}) =>
      Workmanager().registerOneOffTask(
        job.name,
        job.task,
        tag: _tag(job.market),
        inputData: {'market': job.market.name, 'session': job.session},
        initialDelay: job.delay,
        constraints: Constraints(
          networkType:
              job.needsNetwork ? NetworkType.connected : NetworkType.notRequired,
        ),
        existingWorkPolicy:
            replace ? ExistingWorkPolicy.replace : ExistingWorkPolicy.keep,
        // 깨우기가 「일찍 깼다」로 거짓을 돌려주면 15분 뒤 다시 깬다. 시세
        // 받기는 늘 참을 돌려준다(다시 할 때는 깨우기부터 — [fetch]).
        backoffPolicy: job.expedited ? null : BackoffPolicy.linear,
        backoffPolicyDelay: job.expedited ? null : retryAfter,
        expedited: job.expedited,
        // 급한 작업 몫을 다 쓴 날은 보통 작업으로라도 돈다
        outOfQuotaPolicy: job.expedited
            ? OutOfQuotaPolicy.runAsNonExpeditedWorkRequest
            : null,
      );

  static bool? _expedite;

  /// 급한 작업은 안드로이드 12(API 31)부터. 그 아래에서는 알림을 띄우는
  /// 포그라운드 서비스로 돌려야 하는데 이 플러그인은 그 알림을 만들지 않아
  /// 작업이 실패한다 — 보통 작업으로 둔다(예전처럼 인터넷을 기다린다).
  static Future<bool> _canExpedite() async {
    final known = _expedite;
    if (known != null) return known;
    try {
      if (!Platform.isAndroid) return _expedite = false;
      final info = await DeviceInfoPlugin().androidInfo;
      return _expedite = info.version.sdkInt >= 31;
    } catch (_) {
      return false; // 다음에 다시 물어본다
    }
  }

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
      final now = clock();
      // 휴대폰에서 알림을 꺼 뒀으면 깨워 봐야 띄울 수 없다
      final granted = await NotificationService.isGranted();
      final upgrade = (prefs.getInt(_jobsVersionKey) ?? 1) < _jobsVersion;
      for (final m in Market.values) {
        final want = granted && wants(prefs, pfs, m);
        if (_synced[m] == want) continue;
        if (want) {
          await _register(m, MarketClose.next(m, now), now, prefs,
              replace: upgrade);
        } else {
          await prefs.remove(alarmKey(m));
          await Workmanager().cancelByTag(_tag(m));
        }
        _synced[m] = want;
      }
      if (upgrade) await prefs.setInt(_jobsVersionKey, _jobsVersion);
    } catch (_) {
      _synced.clear();
    }
  }

  /// 장 하나의 깨우기를 잡는다. 같은 장이 이미 잡혀 있으면 그대로 둔다.
  static Future<void> _register(Market m, MarketSlot slot, tz.TZDateTime now,
          SharedPreferences prefs, {bool replace = false}) =>
      _book(
        wakeJob(m, MarketClose.dayKey(slot.session), slot.at.difference(now)),
        now,
        prefs,
        replace: replace,
      );

  /// 깨우기를 맡기고, 같은 때에 울릴 알람도 맞춘다 — **깨우기를 잡는 곳은 모두 이리로.**
  /// 알람 없이 깨우기만 잡으면 절전 모드에서 그 장의 알림이 안 온다.
  static Future<void> _book(
      BgJob wake, tz.TZDateTime now, SharedPreferences prefs,
      {bool replace = false}) async {
    // 알람부터 — 작업을 못 맡겨도 알람은 남는다
    await _setAlarm(prefs, wake.market, wake.session, now.add(wake.delay));
    await enqueue(wake, replace: replace);
  }

  static Future<void> _setAlarm(SharedPreferences prefs, Market m,
          String session, tz.TZDateTime wakeAt) =>
      prefs.setString(alarmKey(m),
          '${wakeAt.add(alarmLag).millisecondsSinceEpoch}|$session');

  /// 깨어났을 때 할 일. null이면 **일찍 깼다** — 다시 깨워야 한다.
  ///
  /// [session]은 이 깨우기가 잡힌 장. 일찍 깼으면(시계가 맞춰졌거나 시간대가
  /// 바뀌었다) 여기서 넘어가면 그 장을 놓치고, 자기와 같은 이름이라 다시
  /// 잡지도 못한다. 늦게 깼으면 무엇을 알릴지 시각에서 다시 정한다 —
  /// [MarketClose.latestDue].
  static WakePlan? planWake(Market m, DateTime? session,
      SharedPreferences prefs, tz.TZDateTime now) {
    if (session != null &&
        MarketClose.notifyAt(m, session, now.location).isAfter(now)) {
      return null;
    }
    final due = MarketClose.latestDue(m, now);
    var handled = session;
    if (handled == null || due.session.isAfter(handled)) handled = due.session;
    return WakePlan(
      fetch: pending(m, due, prefs, now) ? due : null,
      // 그 **다음** 장 — 자기와 같은 장을 다시 잡으면 아무 일도 안 일어나
      // 사슬이 끊긴다([MarketClose.next])
      next: MarketClose.next(m, now, after: handled),
    );
  }

  /// [due] 장에 아직 할 일이 있나.
  ///
  /// 절전으로 밤까지 밀린 작업 — 밤에는 보내지 않는다. 다음 장이 이미 열린
  /// 뒤라면 시세에 두 장이 섞여 틀린 숫자가 나온다. 둘 다 그 장은 건너뛴다.
  /// 이미 보냈거나 쉬는 날로 확인한 장도 다시 보지 않는다 — 작업이 두 번
  /// 돌아도 알림은 한 번만 온다.
  static bool pending(Market m, MarketSlot due, SharedPreferences prefs,
      tz.TZDateTime now) {
    if (!MarketClose.canSendNow(m, due, now)) return false;
    final key = MarketClose.dayKey(due.session);
    return _closeDue(m, prefs, key) || _driftDue(m, prefs, key);
  }

  static bool _closeDue(Market m, SharedPreferences prefs, String key) =>
      NotificationService.marketCloseOn(prefs, m) &&
      prefs.getString(_lastKey(m)) != key;

  static bool _driftDue(Market m, SharedPreferences prefs, String key) =>
      NotificationService.driftOn(prefs) &&
      prefs.getString(_driftLastKey(m)) != key;

  /// 1단계 깨우기. **시세는 여기서 받지 않는다** — 이 작업은 인터넷이 막혀
  /// 있을 수 있다. 시세 받기를 넘기고 다음 장을 잡는다.
  ///
  /// 거짓을 돌려주면 안드로이드가 15분 뒤 다시 깨운다(일찍 깼을 때). [byAlarm]은 알람이
  /// 띄운 깨우기 — 일찍 깼으면 알람을 그 장의 시각에 다시 맞추고 끝낸다.
  static Future<bool> wake(Market m,
      {DateTime? session, bool byAlarm = false}) async {
    await LocalTime.ensure();
    final prefs = await SharedPreferences.getInstance();
    // 앱과 다른 곳에서 돈 작업이 남긴 값까지 읽는다(이미 보낸 장 등)
    await prefs.reload();
    final portfolios = await StorageService.loadPortfolios();
    // 끈 사람 · 그 시장 종목이 없는 사람 — 다음도 잡지 않는다(앱이 다시 맞춘다)
    if (!wants(prefs, portfolios, m)) {
      await prefs.remove(alarmKey(m));
      return true;
    }

    final now = clock();
    final WakePlan? plan;
    try {
      plan = planWake(m, session, prefs, now);
    } catch (_) {
      return true; // 2주 안에 장이 없다 — 있을 수 없는 일. 앱이 다시 잇는다
    }
    if (plan == null) {
      // 시계나 시간대가 바뀌어 일찍 깼다 — [planWake]가 null이면 [session]이 있다
      await _setAlarm(prefs, m, MarketClose.dayKey(session!),
          MarketClose.notifyAt(m, session, now.location));
      return byAlarm;
    }
    final fetchAt = plan.fetch;
    if (fetchAt != null) {
      try {
        await enqueue(fetchJob(m, MarketClose.dayKey(fetchAt.session),
            expedite: await _canExpedite()));
      } catch (_) {
        // 못 넘기면 그 장은 놓친다. 사슬은 아래에서 꼭 잇는다
      }
    }
    try {
      await _register(m, plan.next, now, prefs);
    } catch (_) {
      // 못 잡으면 앱을 켤 때 [sync]가 다시 잇는다
    }
    return true;
  }

  /// 2단계 시세 받기 — 받아서 알린다.
  ///
  /// **늘 참을 돌려준다.** 연결 문제로 다시 해야 하면 **깨우기부터** 15분 뒤로
  /// 다시 잡는다. 급한 작업을 안드로이드에 다시 맡기면 보통 작업으로 돌아가
  /// 막힌 인터넷을 또 기다리기 때문이다.
  ///
  /// 무엇을 알릴지는 지금 시각에서 다시 정한다 — 깨우기와 사이가 벌어졌을 수
  /// 있다(급한 작업 몫을 다 써서 보통 작업으로 밀린 날).
  static Future<bool> fetch(Market m) async {
    await LocalTime.ensure();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final portfolios = await StorageService.loadPortfolios();
    if (!wants(prefs, portfolios, m)) return true;

    final now = clock();
    try {
      final due = MarketClose.latestDue(m, now);
      final tries = await _check(m, due, prefs, portfolios, now);
      if (tries != null) {
        // 알람도 15분 뒤로 당긴다 — 절전 모드에서는 다시 깨우기도 막혀 있다
        await _book(
            wakeJob(m, MarketClose.dayKey(due.session), retryAfter,
                retry: tries),
            now,
            prefs);
      }
    } catch (_) {
      // 이번 장은 놓친다 — 다음 장은 깨우기가 이미 잡아 뒀다
    }
    return true;
  }

  /// [due] 장을 알린다. 연결 문제로 **다시 해 봐야 하면 지금까지 몇 번 했는지**를
  /// 돌려준다. null이면 끝이다 — 보냈거나, 볼 것이 없거나, 몇 번 해도 안 돼
  /// 그날을 건너뛰었다.
  ///
  /// 장 마감 알림과 허용 편차 알림을 같이 본다 — 시세는 한 번만 받는다.
  static Future<int?> _check(Market m, MarketSlot due, SharedPreferences prefs,
      List<Portfolio> portfolios, tz.TZDateTime now) async {
    if (!pending(m, due, prefs, now)) return null;
    final key = MarketClose.dayKey(due.session);
    final closeDue = _closeDue(m, prefs, key);
    final driftDue = _driftDue(m, prefs, key);

    await NotificationService.ensureReady();
    if (!await NotificationService.isGranted()) return null;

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
      final tries = await _bumpTries(prefs, m, key);
      if (tries < maxTries) return tries;
      await prefs.setString(_lastKey(m), key);
      await prefs.setString(_driftLastKey(m), key);
      return null;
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
    return null;
  }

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
