import 'package:flutter_test/flutter_test.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/services/api_service.dart';
import 'package:rebalancing_app/services/drift_alert.dart';
import 'package:rebalancing_app/services/market_close.dart';
import 'package:rebalancing_app/services/notification_service.dart';

/// 허용 편차 알림 — **새로 벗어난 날 한 번.**
///
/// 매일 오면 끄고, 경계에서 들락날락할 때마다 오면 못 믿는다. 반대로 정말
/// 새로 벗어났는데 안 오면 이 알림이 있을 이유가 없다.
void main() {
  /// 목표 50:50, 허용 ±5%p. [a]가 A의 비중(%)이 되게 수량을 잡는다.
  Portfolio pf(double a, {double threshold = 5, int? rebalancedAt}) =>
      Portfolio(
        id: 'p',
        name: '노후',
        rebalancingThreshold: threshold,
        lastRebalancedAt: rebalancedAt,
        items: [
          PortfolioItem(id: 'A', name: '나스닥100', ticker: 'QQQ', market: 'US',
              targetWeight: 50, shares: a, currentPrice: 1),
          PortfolioItem(id: 'B', name: '채권', ticker: 'TLT', market: 'US',
              targetWeight: 50, shares: 100 - a, currentPrice: 1),
        ],
      );

  final d1 = DateTime(2026, 12, 9, 16);
  final d2 = DateTime(2026, 12, 10, 16);
  final d3 = DateTime(2026, 12, 11, 16);
  final d4 = DateTime(2026, 12, 12, 16);

  test('처음 벗어나면 알린다', () {
    final r = DriftAlert.evaluate(pf(57), DriftMemo.empty, d1);
    expect(r.fresh.map((d) => d.item.id), unorderedEquals(['A', 'B']));
    expect(r.memo.items, {'A', 'B'});
    expect(r.memo.at, d1.millisecondsSinceEpoch);
  });

  test('벗어난 채로 있으면 다시 안 알린다', () {
    final first = DriftAlert.evaluate(pf(57), DriftMemo.empty, d1);
    final next = DriftAlert.evaluate(pf(58), first.memo, d2);
    expect(next.fresh, isEmpty);
    expect(next.memo.items, {'A', 'B'});
  });

  test('경계에서 들락날락해도 조용하다 — 절반(2.5%p) 안으로 와야 잊는다', () {
    var m = DriftAlert.evaluate(pf(57), DriftMemo.empty, d1).memo;
    m = DriftAlert.evaluate(pf(54.9), m, d2).memo; // 안으로(4.9) — 아직 기억
    expect(m.items, {'A', 'B'});
    final back = DriftAlert.evaluate(pf(55.1), m, d3); // 다시 밖으로
    expect(back.fresh, isEmpty);
  });

  test('절반 안으로 돌아왔다가 다시 벗어나면 새로 알린다', () {
    var m = DriftAlert.evaluate(pf(57), DriftMemo.empty, d1).memo;
    m = DriftAlert.evaluate(pf(52), m, d2).memo; // 2%p — 잊는다
    expect(m.items, isEmpty);
    final again = DriftAlert.evaluate(pf(56), m, d3);
    expect(again.fresh.map((d) => d.item.id), unorderedEquals(['A', 'B']));
  });

  test('리밸런싱을 기록하면 기억을 비운다', () {
    final m = DriftAlert.evaluate(pf(57), DriftMemo.empty, d1).memo;
    // d1 뒤에 리밸런싱했는데 다음 날 또 벗어났다
    final after = DriftAlert.evaluate(
        pf(56, rebalancedAt: d1.millisecondsSinceEpoch + 1000), m, d2);
    expect(after.fresh, isNotEmpty);
  });

  test('포트마다 하루 한 번 — 같은 날 새로 벗어난 것은 다음 작업으로 미룬다', () {
    // 네 종목 각 25%. 비중 합이 100이라 한 종목만 움직이게 하려면 넷은 있어야 한다
    Portfolio four(double a, double b, double c, double d) {
      PortfolioItem it(String id, double s) => PortfolioItem(id: id, name: id,
          ticker: id, market: 'US', targetWeight: 25, shares: s, currentPrice: 1);
      return Portfolio(id: 'p', name: 'p', rebalancingThreshold: 5,
          items: [it('A', a), it('B', b), it('C', c), it('D', d)]);
    }

    // 9시: C만 벗어남(+6)
    final morning = DriftAlert.evaluate(
        four(23, 23, 31, 23), DriftMemo.empty, DateTime(2026, 12, 9, 9));
    expect(morning.fresh.map((d) => d.item.id), ['C']);

    // 같은 날 16시: A도 벗어났다(−5.5) — 오늘은 이미 알렸으니 미룬다
    final afternoon = DriftAlert.evaluate(four(19.5, 23.25, 34, 23.25),
        morning.memo, DateTime(2026, 12, 9, 16));
    expect(afternoon.fresh, isEmpty);
    expect(afternoon.memo.items, {'C'}, reason: '미룬 것을 기억에 넣으면 영영 안 온다');

    // 다음 날: A를 알린다
    final tomorrow = DriftAlert.evaluate(four(19.5, 23.25, 34, 23.25),
        afternoon.memo, DateTime(2026, 12, 10, 9));
    expect(tomorrow.fresh.map((d) => d.item.id), ['A']);
  });

  test('허용 편차 0인 포트는 보지 않는다', () {
    final r = DriftAlert.evaluate(pf(57, threshold: 0), DriftMemo.empty, d1);
    expect(r.fresh, isEmpty);
  });

  test('시세가 없어 편차를 못 내면 아무것도 바꾸지 않는다', () {
    final p = pf(57);
    p.items[1].currentPrice = 0;
    const memo = DriftMemo({'A'}, 123);
    final r = DriftAlert.evaluate(p, memo, d4);
    expect(r.fresh, isEmpty);
    expect(r.memo.items, {'A'});
    expect(r.memo.at, 123);
  });

  test('종목이 하나뿐이면 조정이라는 말이 안 되니 알리지 않는다', () {
    final p = Portfolio(id: 'p', name: 'p', rebalancingThreshold: 5, items: [
      PortfolioItem(id: 'A', name: 'A', ticker: 'A', market: 'US',
          targetWeight: 50, shares: 10, currentPrice: 1),
    ]);
    expect(DriftAlert.evaluate(p, DriftMemo.empty, d1).fresh, isEmpty);
  });

  test('기억 저장 — 되읽으면 같고, 망가졌으면 비운다', () {
    final all = {'p': const DriftMemo({'A', 'B'}, 42)};
    final back = DriftMemo.decodeAll(DriftMemo.encodeAll(all));
    expect(back['p']!.items, {'A', 'B'});
    expect(back['p']!.at, 42);
    expect(DriftMemo.decodeAll('{not json'), isEmpty);
    expect(DriftMemo.decodeAll(null), isEmpty);
  });

  test('받은 시세를 사본에 넣는다 — 저장된 포트는 그대로, 못 받은 종목은 마지막 값', () {
    final p = pf(50); // A·B 50주씩, 둘 다 1달러
    final c = DriftAlert.withQuotes(
        p, {'US:QQQ': StockPriceData(currentPrice: 1.3, previousClose: 1)}, 1500);
    expect(c.items[0].currentPrice, 1.3);
    expect(c.items[1].currentPrice, 1, reason: 'TLT는 못 받았다 — 마지막 값');
    expect(p.items[0].currentPrice, 1, reason: '저장된 포트를 바꾸면 안 된다');
    expect(c.exchangeRate, 1500, reason: '환율 자동인 포트');
    // 65 : 50 → A 56.5% — 벗어남
    expect(DriftAlert.evaluate(c, DriftMemo.empty, d1).fresh, isNotEmpty);
  });

  test('그 시장 종목이 있고 허용 편차가 있는 포트만 본다', () {
    final us = pf(50);
    final zero = pf(50, threshold: 0).copyWith(id: 'zero');
    final kr = Portfolio(id: 'kr', name: 'kr', rebalancingThreshold: 5, items: [
      PortfolioItem(id: 'x', name: 'x', ticker: '005930', market: 'KR',
          shares: 1, targetWeight: 100),
    ]);
    expect(DriftAlert.watched([us, zero, kr], Market.us).map((p) => p.id), ['p']);
    expect(DriftAlert.watched([us, zero, kr], Market.kr).map((p) => p.id), ['kr']);
  });

  test('비중 글자 — 소수 한 자리, 끝의 0은 뗀다', () {
    expect(DriftAlert.weightText(40), '40%');
    expect(DriftAlert.weightText(46.27), '46.3%');
    expect(DriftAlert.weightText(45.96), '46%');
  });

  // 2026-12-10 검토: 자리가 1,000개뿐이라 포트 열 개면 4%쯤의 확률로 두 포트가
  // 같은 자리에 걸렸다. 같은 날 둘 다 벗어나면 한 알림이 다른 알림을 소리 없이
  // 덮고, 덮인 포트는 「알렸다」로 기억돼 다시 오지 않는다.
  test('알림 자리 — 포트 100개를 만들어도 서로 안 겹치고 다른 알림과도 안 겹친다', () {
    // 앱이 포트 id를 만드는 방식(만든 시각의 36진수)대로, 몇 초 간격으로
    final base = DateTime(2026, 12, 10, 9).millisecondsSinceEpoch;
    final ids = [
      for (var i = 0; i < 100; i++)
        (base + i * 7919).toRadixString(36) + (i * 37 % 1000).toRadixString(36),
    ];
    final slots = ids.map(NotificationService.driftNotifId).toSet();
    expect(slots.length, ids.length);
    // 리밸런싱 1001~1021 · 결산 2001~2007 · 장 마감 3001~3002
    expect(slots.every((s) => s >= 100000), isTrue);
  });
}
