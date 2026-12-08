import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';

/// 평단가는 **이동평균법** (2026-12-08 사용자 확인).
///
/// 개편 시안 v14b에서 사용자가 고른 방식이고 증권사 표기와 같다. 앱은
/// 「지금까지 산 것 전부의 평균」으로 내고 있어서, **판 뒤에 다시 사면**
/// 판 몫의 옛 단가가 평균에 계속 남았다.
void main() {
  StockTransaction tx(String id, int day, double qty, double price) =>
      StockTransaction(
          id: id, date: DateTime(2026, 1, day), quantity: qty, price: price);

  PortfolioItem item(List<StockTransaction> txs) =>
      PortfolioItem(id: 'a', name: 'A', market: 'KR', transactions: txs)
        ..syncFromTransactions();

  test('사기만 하면 산 것 전부의 평균과 같다', () {
    final i = item([tx('1', 1, 100, 10000), tx('2', 2, 50, 13000)]);
    expect(i.shares, 150);
    expect(i.avgPrice, 11000);
  });

  test('일부 팔고 다시 사면 — 남은 것의 평단에 더한다', () {
    // 100주@10,000 → 50주 매도 → 50주@14,000
    final i = item([
      tx('1', 1, 100, 10000),
      tx('2', 2, -50, 12000),
      tx('3', 3, 50, 14000),
    ]);
    expect(i.shares, 100);
    expect(i.avgPrice, 12000, reason: '전 방식은 11,333원');
  });

  test('다 팔고 다시 사면 새로 시작한다', () {
    // 전 방식은 10,909원 → 지금가 20,000원이면 +83%로 보였다 (실제 본전)
    final i = item([
      tx('1', 1, 100, 10000),
      tx('2', 2, -100, 15000),
      tx('3', 3, 10, 20000),
    ]);
    expect(i.shares, 10);
    expect(i.avgPrice, 20000);
  });

  test('다 팔았으면 평단이 없다', () {
    final i = item([tx('1', 1, 100, 10000), tx('2', 2, -100, 15000)]);
    expect(i.shares, 0);
    expect(i.avgPrice, 0);
  });

  test('매도는 평단을 바꾸지 않는다', () {
    final i = item([tx('1', 1, 100, 10000), tx('2', 2, -30, 50000)]);
    expect(i.shares, 70);
    expect(i.avgPrice, 10000);
  });

  test('거래가 날짜순이 아니어도 날짜순으로 낸다', () {
    final i = item([
      tx('3', 3, 50, 14000),
      tx('1', 1, 100, 10000),
      tx('2', 2, -50, 12000),
    ]);
    expect(i.avgPrice, 12000);
  });

  test('자료가 어긋나 판 게 먼저 와도 산 값에서 새로 시작한다', () {
    final i = item([tx('1', 1, -5, 9000), tx('2', 2, 10, 100)]);
    expect(i.shares, 5);
    expect(i.avgPrice, 100);
  });

  group('같은 날 사고판 것은 넣은 순서대로', () {
    // 1일 10주@100, 2일 「10주 팖 → 10주@200 삼」: 다 판 뒤 새로 산 것 = 200
    // 순서가 뒤집히면 (산 뒤 팖) 150이 된다.
    List<StockTransaction> sameDay() => [
          tx('b1', 1, 10, 100),
          tx('s', 2, -10, 120),
          tx('b2', 2, 10, 200),
        ];

    test('넣은 순서 그대로', () {
      expect(item(sameDay()).avgPrice, 200);
    });

    test('거래가 많아도 (Dart sort가 순서를 섞는 32건 초과)', () {
      // 1일에 1주씩 40건(40주@100), 2일 「40주 다 팖 → 10주@200」
      // 순서가 뒤집히면 (산 뒤 팖) 120이 된다.
      final many = [
        for (var d = 1; d <= 40; d++) tx('x$d', 1, 1, 100),
        tx('s', 2, -40, 120),
        tx('b2', 2, 10, 200),
      ];
      expect(item(many).avgPrice, 200);
      final ids = PortfolioItem.byDate(many).map((t) => t.id).toList();
      expect(ids.sublist(0, 40), [for (var d = 1; d <= 40; d++) 'x$d']);
      expect(ids.sublist(40), ['s', 'b2']);
    });

    test('거래를 하나 더 넣어도 같은 날 순서가 그대로다', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = PortfolioProvider();
      await Future<void>.delayed(Duration.zero);
      await provider.addPortfolio(Portfolio(id: 'p', name: 'p', items: [
        PortfolioItem(
            id: 'a',
            name: 'A',
            market: 'KR',
            shares: 10,
            avgPrice: 100,
            transactions: [
              for (var d = 1; d <= 40; d++) tx('x$d', 1, 1, 100),
            ]),
      ]));
      await provider.upsertTransaction('p', 'a', tx('s', 2, -40, 120));
      await provider.upsertTransaction('p', 'a', tx('b2', 2, 10, 200));
      final a = provider.portfolios.first.items.first;
      expect(a.shares, 10);
      expect(a.avgPrice, 200, reason: '다 판 뒤에 산 것만 남는다');
    });
  });
}
