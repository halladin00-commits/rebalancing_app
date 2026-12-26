import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/services/settlement_service.dart';

import 'settlement_start_price_test.dart' show fakeYahoo;

/// 저장해 둔 결산이 「이번 시작 = 지난 마감」을 깨지 않는지.
///
/// 마감된 기간은 한 번 계산하면 다시 안 한다. 그래서 **무엇을 언제 굳히는지**가
/// 틀리면 고친 계산이 있어도 화면에는 옛 숫자가 남는다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DateTime d(int y, int m, int day) => DateTime(y, m, day);

  final prices = {
    'X.KS': {
      d(2026, 11, 26): 95.0,
      d(2026, 11, 27): 98.0,
      d(2026, 11, 30): 100.0,
      d(2026, 12, 1): 104.0,
      d(2026, 12, 11): 110.0,
      d(2026, 12, 14): 115.0,
      d(2026, 12, 18): 120.0,
      d(2026, 12, 21): 126.0,
    },
    'U': {
      d(2026, 11, 27): 48.0,
      d(2026, 11, 30): 50.0,
      d(2026, 12, 1): 52.0,
      d(2026, 12, 11): 55.0,
      d(2026, 12, 18): 60.0,
      d(2026, 12, 21): 66.0,
    },
  };

  PortfolioItem item(String t, String market, double now) => PortfolioItem(
        id: t,
        name: t,
        ticker: t,
        market: market,
        shares: 10,
        currentPrice: now,
        createdAt: '2020-01-01',
        transactions: [
          StockTransaction(id: 't', date: d(2026, 3, 2), quantity: 10, price: 40)
        ],
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SettlementService.resetForTest();
  });

  test('옛 기준으로 저장해 둔 값은 버리고 새로 계산한다', () async {
    final old = SettlementResult(
      period: SettlementPeriod.weekly,
      key: const PeriodKey(2026, 51),
      periodStart: d(2026, 12, 14),
      periodEnd: d(2026, 12, 20),
      startValue: 1150, // 월요일 종가로 시작한 옛 값
      endValue: 1200,
      absoluteReturn: 50,
      returnRate: 4.35,
      netCashFlow: 0,
      isCurrentPeriod: false,
      contributions: const [],
    );
    SharedPreferences.setMockInitialValues({
      'settlement_cache_v4': jsonEncode({'p|0|2026|51': old.toJson()}),
    });
    final pf = Portfolio(id: 'p', name: 'p', items: [item('X', 'KR', 126)]);
    Future<SettlementResult?> get(http.Client c) => http.runWithClient(
        () => SettlementService.calculateCached(
            pf, SettlementPeriod.weekly, const PeriodKey(2026, 51),
            now: DateTime(2026, 12, 22, 12)),
        () => c);

    final r = (await get(fakeYahoo(prices)))!;
    expect(r.startValue, 1100); // 12/11(금) 종가
    expect(r.absoluteReturn, 100);

    // 옛 자리는 지우고 새 자리에 남긴다 — 앱을 다시 켜도 새 값이 나온다
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('settlement_cache_v4'), isFalse);
    SettlementService.resetForTest();
    final again = (await get(MockClient((_) async => http.Response('', 503))))!;
    expect(again.startValue, 1100);
  });

  group('마지막 장이 끝나기 전에는 굳히지 않는다', () {
    test('뉴욕장은 다음 날 한국 아침에야 끝난 것으로 본다', () {
      bool closed(DateTime utcNow) =>
          SettlementService.sessionsClosed(d(2026, 11, 30), utcNow);
      expect(closed(DateTime.utc(2026, 11, 30, 17)), isFalse); // 뉴욕 정오
      expect(closed(DateTime.utc(2026, 11, 30, 21)), isFalse); // 막 끝난 때
      expect(closed(DateTime.utc(2026, 12, 1)), isTrue); // 한국 12/1 09:00
    });

    test('12월 1일 새벽에 본 11월은 장이 끝나면 다시 계산한다', () async {
      final pf = Portfolio(
          id: 'p', name: 'p', currency: 'USD', items: [item('U', 'US', 52)]);
      Future<SettlementResult?> november(DateTime now, double lastPrice) =>
          http.runWithClient(
              () => SettlementService.calculateCached(
                  pf, SettlementPeriod.monthly, const PeriodKey(2026, 11),
                  now: now),
              () => fakeYahoo({
                    'U': {...prices['U']!, d(2026, 11, 30): lastPrice}
                  }));
      // 한국 12/1 08:59 — 아직 장중 값(47)이 온다
      final early = await november(
          DateTime.utc(2026, 11, 30, 23, 59).toLocal(), 47);
      expect(early!.endValue, 470);
      // 장이 끝난 뒤 — 진짜 종가(50)로 다시 낸다
      final late =
          await november(DateTime.utc(2026, 12, 1, 0, 1).toLocal(), 50);
      expect(late!.endValue, 500);
      // 이제는 굳었다
      final kept =
          await november(DateTime.utc(2026, 12, 1, 3).toLocal(), 1);
      expect(identical(kept, late), isTrue);
    });
  });

  group('환율이 바뀌어도 이번 시작 = 지난 마감', () {
    // 달러 계좌를 원화로 보는 전체 결산. 두 기간에 같은 환율을 곱해야 맞는다
    for (final (name, cur, market, ticker) in [
      ('달러 계좌', 'USD', 'US', 'U'),
      ('미국 종목이 든 원화 계좌', 'KRW', 'US', 'U'),
    ]) {
      test(name, () async {
        final provider = PortfolioProvider();
        await Future<void>.delayed(Duration.zero);
        await provider.addPortfolio(Portfolio(
            id: 'p',
            name: 'p',
            currency: cur,
            exchangeRate: 1300,
            items: [item(ticker, market, 66)]));

        Future<CombinedSettlement?> weekOf(int w) => http.runWithClient(
            () => SettlementService.calculateCombined(provider.portfolios,
                SettlementPeriod.weekly, PeriodKey(2026, w),
                now: DateTime(2026, 12, 22, 12)),
            () => fakeYahoo(prices));

        expect((await weekOf(51))!.endValue, 600 * 1300);
        await provider.updateSettings('p', exchangeRate: 1400); // 새로고침
        final last = (await weekOf(51))!, now = (await weekOf(52))!;
        expect(now.isCurrentPeriod, isTrue);
        expect(now.startValue, 600 * 1400);
        expect(last.endValue, now.startValue);
      });
    }
  });
}
