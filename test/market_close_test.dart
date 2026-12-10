import 'package:flutter_test/flutter_test.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/services/api_service.dart';
import 'package:rebalancing_app/services/market_close.dart';
import 'package:rebalancing_app/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// 장 마감 알림 — **언제** 오고 **무슨 숫자**가 오는가.
///
/// 시각이 틀리면 알림이 장 중에 오거나(마감 전 숫자) 새벽에 사람을 깨운다.
/// 숫자가 앱과 다르면 「알림이 틀렸다」로 읽힌다. 둘 다 눈으로는 며칠을
/// 지켜봐야 잡히는 종류라 여기서 먼저 잡는다.
void main() {
  setUpAll(tz_data.initializeTimeZones);

  tz.Location zone(String name) => tz.getLocation(name);
  tz.TZDateTime at(String z, int y, int m, int d, [int h = 0, int min = 0]) =>
      tz.TZDateTime(zone(z), y, m, d, h, min);

  group('알림 시각 — 마감 30분 뒤, 밤(22~9시)이면 9시', () {
    test('한국: 국내장은 그날 16:00', () {
      final a = MarketClose.notifyAt(
          Market.kr, DateTime(2026, 12, 9), zone('Asia/Seoul'));
      expect(a, at('Asia/Seoul', 2026, 12, 9, 16, 0));
    });

    test('한국: 미국장은 다음 날 아침 9시 (새벽 6:30은 밤)', () {
      // 12/8(화) 미국 16:00 EST = 12/9 06:00 KST → 06:30 → 9시
      final a = MarketClose.notifyAt(
          Market.us, DateTime(2026, 12, 8), zone('Asia/Seoul'));
      expect(a, at('Asia/Seoul', 2026, 12, 9, 9, 0));
    });

    test('한국: 미국 서머타임에도 9시 (새벽 5:30은 밤)', () {
      final a = MarketClose.notifyAt(
          Market.us, DateTime(2026, 7, 14), zone('Asia/Seoul'));
      expect(a, at('Asia/Seoul', 2026, 7, 15, 9, 0));
    });

    test('뉴욕: 미국장은 그날 16:30, 국내장은 그날 아침 9시', () {
      expect(
          MarketClose.notifyAt(
              Market.us, DateTime(2026, 12, 9), zone('America/New_York')),
          at('America/New_York', 2026, 12, 9, 16, 30));
      // 12/9 15:30 KST = 12/9 01:30 EST → 02:00 → 9시
      expect(
          MarketClose.notifyAt(
              Market.kr, DateTime(2026, 12, 9), zone('America/New_York')),
          at('America/New_York', 2026, 12, 9, 9, 0));
    });

    test('런던: 미국장은 21:30 — 22시 전이라 그대로', () {
      expect(
          MarketClose.notifyAt(
              Market.us, DateTime(2026, 12, 9), zone('Europe/London')),
          at('Europe/London', 2026, 12, 9, 21, 30));
    });

    test('서머타임이 어긋나는 주 — 미국만 바뀐 3월 둘째 주', () {
      // 미국은 3/8부터 EDT, 영국은 3/29까지 GMT. 16:00 EDT = 20:00 GMT
      expect(
          MarketClose.notifyAt(
              Market.us, DateTime(2026, 3, 10), zone('Europe/London')),
          at('Europe/London', 2026, 3, 10, 20, 30));
    });

    test('22시를 넘으면 다음 날 9시 — 해가 바뀌어도', () {
      // 헬싱키(UTC+2): 12/31 16:00 EST = 23:00 EET → 23:30 → 1/1 9시
      expect(
          MarketClose.notifyAt(
              Market.us, DateTime(2026, 12, 31), zone('Europe/Helsinki')),
          at('Europe/Helsinki', 2027, 1, 1, 9, 0));
    });

    test('밤의 경계: 21:59는 낮, 22:00부터 밤, 8:59까지 밤, 9:00은 낮', () {
      expect(MarketClose.isNight(DateTime(2026, 1, 1, 21, 59)), isFalse);
      expect(MarketClose.isNight(DateTime(2026, 1, 1, 22, 0)), isTrue);
      expect(MarketClose.isNight(DateTime(2026, 1, 1, 8, 59)), isTrue);
      expect(MarketClose.isNight(DateTime(2026, 1, 1, 9, 0)), isFalse);
    });
  });

  group('다음 알림 · 지금 알릴 장 (한국)', () {
    setUp(() => tz.setLocalLocation(zone('Asia/Seoul')));
    tz.TZDateTime kst(int m, int d, [int h = 0, int min = 0, int s = 0]) =>
        tz.TZDateTime(tz.local, 2026, m, d, h, min, s);

    test('수요일 10시 → 국내장은 오늘 16시', () {
      final n = MarketClose.next(Market.kr, kst(12, 9, 10));
      expect(n.session, DateTime(2026, 12, 9));
      expect(n.at, kst(12, 9, 16));
    });

    test('16:00 정각에는 오늘 것이 지금 알릴 차례, 다음은 내일', () {
      expect(MarketClose.latestDue(Market.kr, kst(12, 9, 16)).session,
          DateTime(2026, 12, 9));
      expect(MarketClose.next(Market.kr, kst(12, 9, 16)).session,
          DateTime(2026, 12, 10));
    });

    test('금요일 저녁 → 월요일 16시 (주말은 장이 없다)', () {
      final n = MarketClose.next(Market.kr, kst(12, 11, 17));
      expect(n.session, DateTime(2026, 12, 14));
      expect(n.at, kst(12, 14, 16));
    });

    test('미국장: 수요일 10시에 알릴 것은 화요일 장, 다음은 목요일 9시', () {
      final now = kst(12, 9, 10);
      expect(MarketClose.latestDue(Market.us, now).session,
          DateTime(2026, 12, 8));
      final n = MarketClose.next(Market.us, now);
      expect(n.session, DateTime(2026, 12, 9));
      expect(n.at, kst(12, 10, 9));
    });

    test('미국장은 화~토에 온다 — 일·월 아침에는 없다', () {
      // 일요일 10시: 알릴 차례는 금요일 장(토 9시에 갔다), 다음은 화요일 9시
      final sun = kst(12, 13, 10);
      expect(MarketClose.latestDue(Market.us, sun).session,
          DateTime(2026, 12, 11));
      final n = MarketClose.next(Market.us, sun);
      expect(n.session, DateTime(2026, 12, 14));
      expect(n.at, kst(12, 15, 9));
    });

    test('after: 자기 장은 건너뛴다 — 같은 이름으로 다시 잡으면 사슬이 끊긴다', () {
      // 일찍 깬 작업(15:59:59)이 다음을 잡아도 자기 장(12/9)이 아니라 12/10
      final n = MarketClose.next(Market.kr, kst(12, 9, 15, 59, 59),
          after: DateTime(2026, 12, 9));
      expect(n.session, DateTime(2026, 12, 10));
    });

    // 2026-12-10 검토: 수요일 장 작업이 폰이 꺼져 있다가 목요일 9:30에야 돌면
    // 「지금 알릴 장」은 여전히 수요일인데, 받는 시세는 목요일 장에 벌써 거래된
    // 종목과 아직인 종목이 섞인다 — 그 숫자는 틀린 수익률이다.
    test('다음 장이 열린 뒤에는 그 장을 보내지 않는다 — 시세에 두 장이 섞인다', () {
      final late = kst(12, 10, 9, 30);
      final due = MarketClose.latestDue(Market.kr, late);
      expect(due.session, DateTime(2026, 12, 9));
      expect(MarketClose.canSendNow(Market.kr, due, late), isFalse);
      // 그날 저녁까지는 보낸다. 밤은 원래대로 안 보낸다.
      expect(MarketClose.canSendNow(Market.kr, due, kst(12, 9, 21, 59)), isTrue);
      expect(MarketClose.canSendNow(Market.kr, due, kst(12, 9, 22)), isFalse);
    });

    test('금요일 장은 주말 내내 최신이다 — 월요일 9시에 끝난다', () {
      final sat = kst(12, 12, 10);
      final due = MarketClose.latestDue(Market.kr, sat);
      expect(due.session, DateTime(2026, 12, 11));
      expect(MarketClose.canSendNow(Market.kr, due, sat), isTrue);
      expect(
          MarketClose.expiresAt(Market.kr, due.session).millisecondsSinceEpoch,
          kst(12, 14, 9).millisecondsSinceEpoch);
    });

    test('미국장은 다음 장이 한국 밤 11:30에 열린다 — 낮에 늦게 와도 보낸다', () {
      // 화요일 장 → 수요일 9:30 뉴욕 = 한국 수요일 23:30 (서머타임이 아닐 때)
      expect(
          MarketClose.expiresAt(Market.us, DateTime(2026, 12, 8))
              .millisecondsSinceEpoch,
          kst(12, 9, 23, 30).millisecondsSinceEpoch);
      final afternoon = kst(12, 9, 15);
      final due = MarketClose.latestDue(Market.us, afternoon);
      expect(due.session, DateTime(2026, 12, 8));
      expect(MarketClose.canSendNow(Market.us, due, afternoon), isTrue);
    });
  });

  group('수익률 — 앱의 전일대비와 같은 식', () {
    final today = DateTime(2026, 12, 9);
    final yesterday = DateTime(2026, 12, 8);

    // 12/9 15:30 KST의 체결 = 그날 장
    StockPriceData quote(double price, double prev, DateTime session,
        {String zoneName = 'Asia/Seoul'}) {
      final ex = tz.TZDateTime(
          zone(zoneName), session.year, session.month, session.day, 15, 30);
      return StockPriceData(
        currentPrice: price,
        previousClose: prev,
        marketTime: ex.toUtc(),
        gmtOffsetSeconds: ex.timeZoneOffset.inSeconds,
      );
    }

    PortfolioItem stock(String id, String ticker, double shares,
            {String market = 'KR', double price = 0, double prev = 0}) =>
        PortfolioItem(
          id: id,
          name: id,
          ticker: ticker,
          market: market,
          shares: shares,
          currentPrice: price,
          previousClose: prev,
        );

    test('예수금 없는 한 시장 포트에서 앱 화면의 전일대비와 같다', () {
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('a', '005930', 10, price: 110, prev: 100),
        stock('b', '000660', 5, price: 190, prev: 200),
      ]);
      // 자산 화면: day / (tv − day)
      final appPct =
          pf.dayPnL / (pf.totalValue - pf.dayPnL) * 100;

      final d = MarketClose.summarize([pf], Market.kr, today, {
        'KR:005930': quote(110, 100, today),
        'KR:000660': quote(190, 200, today),
      });
      expect(d, isNotNull);
      expect(d!.pct, closeTo(appPct, 1e-9));
      expect(d.pct, closeTo(2.5, 1e-9)); // 50 / 2000
      expect(d.traded, 2);
    });

    test('원화 포트의 미국 종목도 앱과 같다 — 환율은 양쪽에 같이 곱해져 빠진다', () {
      final pf = Portfolio(id: 'p', name: 'p', exchangeRate: 1400, items: [
        stock('s', 'SPY', 3, market: 'US', price: 724.36, prev: 721.14),
        stock('q', 'QQQ', 2, market: 'US', price: 600, prev: 610),
      ]);
      final appPct = pf.dayPnL / (pf.totalValue - pf.dayPnL) * 100;
      final d = MarketClose.summarize([pf], Market.us, yesterday, {
        'US:SPY': quote(724.36, 721.14, yesterday, zoneName: 'America/New_York'),
        'US:QQQ': quote(600, 610, yesterday, zoneName: 'America/New_York'),
      });
      expect(d!.pct, closeTo(appPct, 1e-9));
    });

    test('예수금은 넣지 않는다 (2026-12-09 사용자 결정 「종목만」)', () {
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('a', '005930', 10, price: 110, prev: 100),
        PortfolioItem(id: 'cash', name: '예수금', market: 'CASH',
            isCash: true, shares: 100000),
      ]);
      final d = MarketClose.summarize(
          [pf], Market.kr, today, {'KR:005930': quote(110, 100, today)});
      expect(d!.pct, closeTo(10, 1e-9)); // 100 / 1000, 예수금 10만 원과 무관
    });

    test('계좌 합산 — 포트 여럿의 같은 종목은 수량을 더한다', () {
      final a = Portfolio(id: 'a', name: 'a', items: [
        stock('x', '005930', 10),
      ]);
      final b = Portfolio(id: 'b', name: 'b', items: [
        stock('y', '005930', 30),
        stock('z', '035420', 10),
      ]);
      final d = MarketClose.summarize([a, b], Market.kr, today, {
        'KR:005930': quote(105, 100, today), // 40주 × 5 = 200
        'KR:035420': quote(200, 200, today), // 0
      });
      // 200 / (40×105 + 10×200 − 200) = 200 / 6000
      expect(d!.pct, closeTo(200 / 6000 * 100, 1e-9));
    });

    test('다른 시장 · 수량 0 · 종목코드 없는 종목은 세지 않는다', () {
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('a', '005930', 10),
        stock('us', 'SPY', 10, market: 'US'),
        stock('zero', '000660', 0),
        stock('manual', '', 10),
      ]);
      expect(MarketClose.holdings([pf], Market.kr).map((i) => i.id), ['a']);
      expect(MarketClose.holds([pf], Market.us), isTrue);
    });

    test('장이 쉰 날 — 받아 온 시세가 전부 지난 장이면 null', () {
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('a', '005930', 10),
        stock('b', '000660', 5),
      ]);
      final d = MarketClose.summarize([pf], Market.kr, today, {
        'KR:005930': quote(110, 100, yesterday),
        'KR:000660': quote(190, 200, yesterday),
      });
      expect(d, isNull);
    });

    test('장은 열렸는데 그날 거래가 없던 종목(거래정지)은 0%로 센다', () {
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('a', '005930', 10),
        stock('halt', '123456', 10),
      ]);
      final d = MarketClose.summarize([pf], Market.kr, today, {
        'KR:005930': quote(110, 100, today), // +100
        // 지난 장의 움직임(+50)이 그대로 남아 있다 — 오늘 것이 아니다
        'KR:123456': quote(100, 95, yesterday),
      });
      // 100 / (1100 + 1000 − 100)
      expect(d!.pct, closeTo(100 / 2000 * 100, 1e-9));
      expect(d.traded, 1);
    });

    test('시세를 못 받은 종목은 뺀다', () {
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('a', '005930', 10),
        stock('gone', '999999', 10),
      ]);
      final d = MarketClose.summarize(
          [pf], Market.kr, today, {'KR:005930': quote(110, 100, today)});
      expect(d!.pct, closeTo(10, 1e-9));
    });
  });

  group('야후 응답 읽기', () {
    test('삼성전자 — 장 날짜는 거래소 날짜, 전일 종가는 chartPreviousClose', () {
      // 2026-12-09 실제 응답에서 옮겼다 (regularMarketPreviousClose는 비어 온다)
      final q = StockPriceData.fromChartMeta({
        'regularMarketPrice': 182400.0,
        'regularMarketPreviousClose': null,
        'chartPreviousClose': 187000.0,
        'regularMarketTime': 1796797827,
        'gmtoffset': 32400,
        'exchangeTimezoneName': 'Asia/Seoul',
      })!;
      expect(q.currentPrice, 182400);
      expect(q.previousClose, 187000);
      expect(q.sessionDate, DateTime(2026, 12, 9));
    });

    test('SPY — 한국 12/9 밤에 받아도 미국 날짜 12/8 장', () {
      final q = StockPriceData.fromChartMeta({
        'regularMarketPrice': 724.36,
        'chartPreviousClose': 721.14,
        'regularMarketTime': 1796763600,
        'gmtoffset': -18000,
      })!;
      expect(q.sessionDate, DateTime(2026, 12, 8));
    });

    test('현재가가 없으면 null, 시각이 없으면 장 날짜도 null', () {
      expect(StockPriceData.fromChartMeta({'chartPreviousClose': 1.0}), isNull);
      expect(StockPriceData.fromChartMeta(null), isNull);
      final q = StockPriceData.fromChartMeta({'regularMarketPrice': 10})!;
      expect(q.sessionDate, isNull);
    });
  });

  group('다시 해 볼지', () {
    test('연결 문제만 다시 — 「그런 종목 없음」은 다시 해도 같다', () {
      final ok = ApiResult<StockPriceData>.success(
          StockPriceData(currentPrice: 1, previousClose: 1));
      expect(
          MarketClose.needsRetry([
            ok,
            ApiResult<StockPriceData>.error('HTTP 404', ApiErrorKind.noData),
          ]),
          isFalse);
      expect(
          MarketClose.needsRetry([
            ok,
            ApiResult<StockPriceData>.error('timeout', ApiErrorKind.network),
          ]),
          isTrue);
    });
  });

  group('알림 글자', () {
    test('수익률은 자산 화면의 전일대비와 같은 꼴', () {
      expect(MarketClose.pctText(1.234), '+1.23%');
      expect(MarketClose.pctText(-0.42), '−0.42%');
      expect(MarketClose.pctText(0), '+0.00%');
    });

    test('장 날짜는 앱의 날짜 표기에 요일을 붙인다', () {
      expect(NotificationService.marketDateText(DateTime(2026, 12, 9), isKo: true),
          '12.09(수)');
      expect(NotificationService.marketDateText(DateTime(2026, 12, 8), isKo: false),
          'Dec 8 (Tue)');
    });

    test('언어: 고른 언어가 있으면 그것, 없으면 폰 언어 (예전엔 늘 한국어)', () async {
      SharedPreferences.setMockInitialValues({});
      var prefs = await SharedPreferences.getInstance();
      expect(NotificationService.isKo(prefs, systemLocale: 'en_US'), isFalse);
      expect(NotificationService.isKo(prefs, systemLocale: 'ko_KR'), isTrue);

      SharedPreferences.setMockInitialValues({'locale': 'en'});
      prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(NotificationService.isKo(prefs, systemLocale: 'ko_KR'), isFalse);
    });
  });
}
