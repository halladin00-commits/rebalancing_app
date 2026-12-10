import 'package:timezone/timezone.dart' as tz;

import '../models/portfolio.dart';
import 'api_service.dart';

/// 장 마감 알림이 다루는 시장 (2026-12-09 사용자와 정함).
///
/// 국내 상장 미국 ETF(TIGER 미국나스닥100 등)는 **국내장** 종목이다 —
/// 종목의 `market` 값으로 가른다.
enum Market {
  kr('KR', 'Asia/Seoul', 9, 0, 15, 30),
  us('US', 'America/New_York', 9, 30, 16, 0);

  const Market(this.code, this.zone, this.openHour, this.openMinute,
      this.closeHour, this.closeMinute);

  /// `PortfolioItem.market` 값.
  final String code;

  /// 거래소 시간대. 서머타임은 `timezone` 자료가 맞춘다.
  final String zone;

  /// 정규장 여는 시각 (거래소 시간).
  final int openHour;
  final int openMinute;

  /// 정규장 마감 시각 (거래소 시간).
  final int closeHour;
  final int closeMinute;
}

/// 장 하나와 그 장의 알림 시각.
class MarketSlot {
  /// 거래소 날짜 (시각 없음).
  final DateTime session;

  /// 알림을 보낼 시각 — 폰 시간대.
  final tz.TZDateTime at;

  const MarketSlot(this.session, this.at);
}

/// 그 시장 종목이 한 장 동안 얼마나 움직였나.
class MarketDay {
  final DateTime session;

  /// 수익률 (%). 앱의 전일대비와 같은 식이다 — [MarketClose.summarize].
  final double pct;

  /// 그날 거래된 종목 수.
  final int traded;

  const MarketDay(this.session, this.pct, this.traded);
}

/// 장 마감 알림의 **계산만** 모은 곳. 시세를 받거나 알림을 띄우지 않는다 —
/// 그건 `BackgroundCheck`가 한다. 여기 것은 전부 시험으로 확인한다.
class MarketClose {
  MarketClose._();

  /// 마감 뒤 이만큼 기다린다 — 시세가 마감 값으로 굳을 시간.
  static const afterClose = Duration(minutes: 30);

  /// 밤(22시~9시)에는 보내지 않고 아침 9시로 미룬다 (9시는 사용자가 정함).
  ///
  /// 한국에서 미국장은 새벽 5~6시에 끝난다. 7시 반은 자는 사람을 깨울 수
  /// 있고(토요일 아침의 금요일 장), 알림은 알림창에 남으니 늦게 와도 손해가
  /// 작다.
  static const nightFrom = 22;
  static const morning = 9;

  static bool isNight(DateTime t) => t.hour >= nightFrom || t.hour < morning;

  /// [session] 장의 알림 시각 — 마감 30분 뒤를 폰 시간대로, 밤이면 아침 9시.
  ///
  /// 한국에서는 국내장 16:00, 미국장 다음 날 09:00이 된다.
  static tz.TZDateTime notifyAt(
      Market m, DateTime session, tz.Location local) {
    final ex = tz.getLocation(m.zone);
    final close = tz.TZDateTime(ex, session.year, session.month, session.day,
        m.closeHour, m.closeMinute);
    final at = tz.TZDateTime.from(close.add(afterClose), local);
    // 날짜는 달력으로 넘긴다 — 24시간을 더하면 서머타임이 바뀌는 날
    // 하루를 건너뛸 수 있다.
    if (at.hour >= nightFrom) {
      return tz.TZDateTime(local, at.year, at.month, at.day + 1, morning);
    }
    if (at.hour < morning) {
      return tz.TZDateTime(local, at.year, at.month, at.day, morning);
    }
    return at;
  }

  /// 장이 열리는 요일인가. 공휴일은 여기서 가리지 않는다 — 받아 온 시세의
  /// 날짜로 가린다([summarize]).
  static bool _weekday(DateTime d) => d.weekday <= DateTime.friday;

  static DateTime _exchangeToday(Market m, DateTime now) {
    final t = tz.TZDateTime.from(now, tz.getLocation(m.zone));
    return DateTime(t.year, t.month, t.day);
  }

  /// [now] 뒤에 처음 오는 알림. [after]를 주면 그 장 **다음** 장부터 본다.
  ///
  /// [after]가 있는 이유: 작업은 끝날 때 다음 장을 스스로 예약하는데, 이름이
  /// 자기와 같은 장을 다시 잡으면 아무 일도 안 일어난다(이미 있는 작업은
  /// 두는 규칙). 그러면 사슬이 끊겨 다음 날부터 알림이 영영 안 온다.
  static MarketSlot next(Market m, tz.TZDateTime now, {DateTime? after}) {
    final today = _exchangeToday(m, now);
    for (var i = -2; i <= 14; i++) {
      final d = DateTime(today.year, today.month, today.day + i);
      if (!_weekday(d)) continue;
      if (after != null && !d.isAfter(after)) continue;
      final at = notifyAt(m, d, now.location);
      if (at.isAfter(now)) return MarketSlot(d, at);
    }
    throw StateError('no session within two weeks');
  }

  /// [session] 장을 알릴 수 있는 끝 — **다음 장이 열리는 시각.**
  ///
  /// 작업이 다음 장이 열린 뒤에야 돌면(꺼 둔 폰을 이튿날 켰다 · 오래 안 연
  /// 앱은 안드로이드가 작업을 하루까지 미룬다) 받아 온 시세가 종목마다 이 장 ·
  /// 다음 장으로 섞인다. 그걸로 낸 수익률은 **틀린 숫자**다 — 그 장은
  /// 건너뛴다. 다음 평일이 공휴일이어도 끝으로 친다 — 알림 하나를 놓치는
  /// 쪽이 틀린 숫자를 보내는 쪽보다 낫다.
  static tz.TZDateTime expiresAt(Market m, DateTime session) {
    var d = DateTime(session.year, session.month, session.day + 1);
    while (!_weekday(d)) {
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return tz.TZDateTime(tz.getLocation(m.zone), d.year, d.month, d.day,
        m.openHour, m.openMinute);
  }

  /// 지금 [due] 장을 알려도 되는가 — 밤이 아니고, 다음 장이 아직 안 열렸을 때.
  static bool canSendNow(Market m, MarketSlot due, tz.TZDateTime now) =>
      !isNight(now) && now.isBefore(expiresAt(m, due.session));

  /// [now]까지 알림 시각이 지난 장 가운데 **가장 최근** 것 — 지금 알릴 차례.
  ///
  /// 작업이 늦게 깨도(절전) 무엇을 알릴지 시각에서 다시 정한다. 하루 넘게
  /// 늦으면 놓친 날은 건너뛰고 최근 장을 알린다. 그 장도 다음 장이 이미
  /// 열렸으면 안 보낸다([canSendNow]).
  static MarketSlot latestDue(Market m, tz.TZDateTime now) {
    final today = _exchangeToday(m, now);
    for (var i = 2; i >= -14; i--) {
      final d = DateTime(today.year, today.month, today.day + i);
      if (!_weekday(d)) continue;
      final at = notifyAt(m, d, now.location);
      if (!at.isAfter(now)) return MarketSlot(d, at);
    }
    throw StateError('no session within two weeks');
  }

  /// 날짜 열쇠 `2026-12-09` — 저장과 비교에 쓴다.
  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 시세를 받을 열쇠 — 같은 종목이 여러 포트에 있어도 한 번만 받는다.
  static String quoteKey(PortfolioItem i) => '${i.market}:${i.ticker}';

  /// 그 시장에서 **시세를 받을 수 있는** 보유 종목, 모든 포트에서.
  ///
  /// 예수금은 뺀다(2026-12-09 사용자 결정 — 「종목만」). 수량이 없는 종목과
  /// 종목코드 없이 값을 직접 적은 종목도 뺀다 — 앱도 그 종목의 전일대비는 못 낸다.
  static Iterable<PortfolioItem> holdings(
      List<Portfolio> portfolios, Market m) sync* {
    for (final pf in portfolios) {
      for (final i in pf.items) {
        if (i.isCash || i.market != m.code) continue;
        if (i.shares <= 0 || i.ticker.isEmpty) continue;
        yield i;
      }
    }
  }

  static bool holds(List<Portfolio> portfolios, Market m) =>
      holdings(portfolios, m).isNotEmpty;

  /// 다시 해 볼 만한 실패가 있는가 — **연결 문제만.**
  ///
  /// 「그런 종목 없음」은 다시 해도 같다. 그런 종목 하나 때문에 알림이 매일
  /// 막히면 안 되므로 그 종목만 빼고 계산한다.
  static bool needsRetry(Iterable<ApiResult<StockPriceData>> results) =>
      results.any((r) => !r.ok && r.kind == ApiErrorKind.network);

  /// [session] 장에서 그 시장 종목이 얼마나 움직였나. 장이 쉰 날이면 null.
  ///
  /// **앱의 전일대비와 같은 식이다** — `Portfolio.dayPnL`과 화면의
  /// `day / (평가액 − day)`. 다만 모든 포트를 합치고(계좌 합산), 예수금은
  /// 빼고, 종목 통화 그대로 더한다(국내는 원, 미국은 달러). 앱의 전일대비도
  /// 지금 환율 하나로 양쪽을 바꾸므로 환율 변동이 들어가지 않는다 — 같은 값이다.
  ///
  /// - 받아 온 시세의 날짜가 [session]인 종목이 하나도 없으면 **장이 쉰 날**
  ///   이다. 야후는 쉬는 날에도 마지막 장의 시세를 준다.
  /// - 장은 열렸는데 그날 거래가 없던 종목(거래정지 등)은 0%로 센다 — 값은
  ///   그대로 있고 오늘 움직이지 않았다.
  /// - 시세를 못 받은 종목은 뺀다.
  static MarketDay? summarize(List<Portfolio> portfolios, Market m,
      DateTime session, Map<String, StockPriceData> quotes) {
    final want = dayKey(session);
    double day = 0, value = 0;
    var traded = 0;
    for (final i in holdings(portfolios, m)) {
      final q = quotes[quoteKey(i)];
      if (q == null || q.currentPrice <= 0) continue;
      final s = q.sessionDate;
      value += i.shares * q.currentPrice;
      if (s == null || dayKey(s) != want) continue;
      traded++;
      if (q.previousClose > 0) {
        day += i.shares * (q.currentPrice - q.previousClose);
      }
    }
    if (traded == 0 || value - day <= 0) return null;
    return MarketDay(session, day / (value - day) * 100, traded);
  }

  /// `+1.23%` / `−0.42%` — 자산 화면의 전일대비와 같은 꼴.
  static String pctText(double pct) =>
      '${pct >= 0 ? '+' : '−'}${pct.abs().toStringAsFixed(2)}%';
}
