import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/services/settlement_service.dart';

/// **이번 기간의 시작 = 지난 기간의 마감** (2026-12-26 사용자 결정).
///
/// 시작 평가금액을 기간 **안의 첫 종가**로 잡고 있었다. 금요일 종가에서 월요일
/// 종가까지의 등락이 어느 주에도 들어가지 않았고, 월간은 그 달 첫 거래일이
/// 그랬다. 앱은 안 죽고 숫자만 조용히 틀리는 종류라, 실제 종가로 못 박는다.
///
/// 종가는 2026-12-26에 야후에서 받은 실제 값이고, 수량은 지어낸 것이다.
void main() {
  DateTime d(int y, int m, int day) => DateTime(y, m, day);

  StockTransaction tx(DateTime at, double q, double price) => StockTransaction(
      id: '${at.microsecondsSinceEpoch}/$q', date: at, quantity: q, price: price);

  PortfolioItem stock(String ticker, String market, List<StockTransaction> txs,
          {double now = 0, String? name}) =>
      PortfolioItem(
        id: ticker,
        name: name ?? ticker,
        ticker: ticker,
        market: market,
        shares: txs.fold(0.0, (s, t) => s + t.quantity),
        currentPrice: now,
        createdAt: '2020-01-01',
        transactions: txs,
      );

  Future<SettlementResult?> calc(
    Portfolio pf,
    SettlementPeriod period,
    PeriodKey key,
    DateTime now,
    Map<String, Map<DateTime, double>> prices,
  ) =>
      http.runWithClient(
          () => SettlementService.calculate(pf, period, key, now: now),
          () => fakeYahoo(prices));

  const week = SettlementPeriod.weekly;

  // ── A ──

  group('A. 52주(12.21~12.27), 실제 종가', () {
    final prices = {
      '426030.KS': {
        d(2026, 12, 16): 34675.0,
        d(2026, 12, 17): 35670.0,
        d(2026, 12, 18): 36370.0,
        d(2026, 12, 21): 38010.0,
        d(2026, 12, 22): 37515.0,
        d(2026, 12, 23): 37045.0,
        d(2026, 12, 24): 37700.0,
        d(2026, 12, 28): 39000.0,
      },
      '458730.KS': {
        d(2026, 12, 16): 14210.0,
        d(2026, 12, 17): 14205.0,
        d(2026, 12, 18): 14405.0,
        d(2026, 12, 21): 14465.0,
        d(2026, 12, 22): 14625.0,
        d(2026, 12, 23): 14630.0,
        d(2026, 12, 24): 14710.0,
        d(2026, 12, 28): 14000.0,
      },
    };

    Portfolio pf({required double nasdaq, required double dividend}) =>
        Portfolio(id: 'p', name: 'p', items: [
          stock('426030', 'KR', [tx(d(2026, 3, 2), 100, 30000)],
              now: nasdaq, name: 'TIME 미국나스닥100액티브'),
          stock('458730', 'KR', [tx(d(2026, 3, 2), 200, 12000)],
              now: dividend, name: 'TIGER 미국배당다우존스'),
        ]);

    void check(SettlementResult r) {
      expect(r.startValue, 6518000);
      expect(r.endValue, 6712000);
      expect(r.netCashFlow, 0);
      expect(r.absoluteReturn, 194000);
      expect(r.returnRate.toStringAsFixed(2), '2.98');

      final n = r.contributions.firstWhere((c) => c.itemId == '426030');
      expect(n.itemAbsoluteReturn, 133000);
      expect(n.itemReturnPct.toStringAsFixed(2), '3.66');
      expect((n.contribution / r.returnRate * 100).toStringAsFixed(0), '69');

      final v = r.contributions.firstWhere((c) => c.itemId == '458730');
      expect(v.itemAbsoluteReturn, 61000);
      expect(v.itemReturnPct.toStringAsFixed(2), '2.12');
      expect((v.contribution / r.returnRate * 100).toStringAsFixed(0), '31');

      // 기여 %p를 더하면 기간 수익률이 된다
      expect(n.contribution + v.contribution, closeTo(r.returnRate, 1e-9));
    }

    test('그 주가 진행 중일 때 — 끝은 지금 시세', () async {
      final r = await calc(pf(nasdaq: 37700, dividend: 14710), week,
          const PeriodKey(2026, 52), DateTime(2026, 12, 26, 23), prices);
      expect(r!.isCurrentPeriod, isTrue);
      check(r);
    });

    test('그 주가 끝난 뒤 — 지금 시세가 달라져도 그대로다', () async {
      final r = await calc(pf(nasdaq: 39000, dividend: 14000), week,
          const PeriodKey(2026, 52), DateTime(2026, 12, 28, 16), prices);
      expect(r!.isCurrentPeriod, isFalse);
      check(r);
    });
  });

  // ── B ──

  group('B. 첫날에 사면 시작이 아니라 넣은 돈이다', () {
    final prices = {
      'X.KS': {
        d(2026, 12, 17): 90.0,
        d(2026, 12, 18): 100.0, // 금
        d(2026, 12, 21): 120.0, // 월
      }
    };
    Portfolio pf() => Portfolio(id: 'p', name: 'p', items: [
          stock('X', 'KR', [
            tx(d(2026, 3, 2), 10, 80),
            tx(DateTime(2026, 12, 21, 10), 5, 110),
          ], now: 120),
        ]);

    void check(SettlementResult r) {
      expect(r.startValue, 1000);
      expect(r.netCashFlow, 550);
      expect(r.endValue, 1800);
      expect(r.absoluteReturn, 250);
      expect(r.contributions.single.itemAbsoluteReturn, 250);
    }

    test('산 그날', () async {
      check((await calc(pf(), week, const PeriodKey(2026, 52),
          DateTime(2026, 12, 21, 16), prices))!);
    });

    test('그 주가 끝난 뒤', () async {
      check((await calc(pf(), week, const PeriodKey(2026, 52),
          DateTime(2026, 12, 30, 16), prices))!);
    });

    test('첫날에 판 것도 시작 수량에는 들어 있다', () async {
      final p = Portfolio(id: 'p', name: 'p', items: [
        stock('X', 'KR', [
          tx(d(2026, 3, 2), 10, 80),
          tx(DateTime(2026, 12, 21, 10), -4, 110),
        ], now: 120),
      ]);
      final r = (await calc(p, week, const PeriodKey(2026, 52),
          DateTime(2026, 12, 21, 16), prices))!;
      expect(r.startValue, 1000);
      expect(r.netCashFlow, -440);
      expect(r.endValue, 720);
      expect(r.absoluteReturn, 160); // 6주 × 20 + 4주 × 10
    });
  });

  // ── C ──

  group('C. 휴장 · 연휴 (KODEX 200과 SPY의 실제 종가)', () {
    final prices = {
      '069500.KS': {
        // 2017년 추석 — 9/29 다음 장이 10/10이었다
        d(2017, 9, 28): 31455.0,
        d(2017, 9, 29): 31700.0,
        d(2017, 10, 10): 32275.0,
        d(2017, 10, 11): 32615.0,
        d(2017, 10, 12): 32825.0,
        d(2017, 10, 13): 32785.0,
        // 설 — 2/16(월)~18(수) 휴장
        d(2026, 2, 12): 81975.0,
        d(2026, 2, 13): 81860.0,
        d(2026, 2, 19): 84390.0,
        d(2026, 2, 20): 86300.0,
        // 삼일절 대체휴일 — 3/2(월) 휴장
        d(2026, 2, 26): 95025.0,
        d(2026, 2, 27): 94120.0,
        d(2026, 3, 3): 86705.0,
        d(2026, 3, 4): 75900.0,
        d(2026, 3, 5): 83570.0,
        d(2026, 3, 6): 83560.0,
        // 추석 — 9/24(목) · 25(금) 휴장. 뉴욕장은 둘 다 열렸다
        d(2026, 9, 22): 111880.0,
        d(2026, 9, 23): 113145.0,
        d(2026, 9, 28): 109500.0,
        d(2026, 9, 29): 109990.0,
        d(2026, 9, 30): 109545.0,
        d(2026, 10, 1): 111520.0,
        d(2026, 10, 2): 112060.0,
      },
      'SPY': {
        d(2026, 2, 12): 681.27,
        d(2026, 2, 13): 681.75,
        d(2026, 2, 17): 682.85, // 2/16(월)은 대통령의 날 휴장
        d(2026, 2, 18): 686.29,
        d(2026, 2, 19): 684.48,
        d(2026, 2, 20): 689.43,
        d(2026, 9, 23): 767.81,
        d(2026, 9, 24): 767.18,
        d(2026, 9, 25): 771.35,
        d(2026, 9, 28): 765.61,
        d(2026, 9, 29): 764.2,
        d(2026, 9, 30): 762.63,
        d(2026, 10, 1): 763.99,
        d(2026, 10, 2): 769.64,
      },
    };

    Portfolio kodex({double now = 0}) => Portfolio(id: 'p', name: 'p', items: [
          stock('069500', 'KR', [tx(d(2017, 1, 2), 10, 27000)], now: now),
        ]);
    final later = DateTime(2026, 11, 2, 12);

    test('월요일이 쉬는 주 — 지난 금요일 종가에서 시작한다', () async {
      // 옛 기준은 화요일 종가(86,705)로 시작해 하루 −7.9%가 통째로 빠졌다
      final r = (await calc(
          kodex(), week, const PeriodKey(2026, 10), later, prices))!;
      expect(r.periodStart, d(2026, 3, 2));
      expect(r.startValue, 941200);
      expect(r.endValue, 835600);
      expect(r.absoluteReturn, -105600);
    });

    test('사흘 쉬고 목요일에 여는 주, 그리고 그다음 주', () async {
      final seol = (await calc(
          kodex(), week, const PeriodKey(2026, 8), later, prices))!;
      expect(seol.startValue, 818600); // 2/13(금)
      expect(seol.endValue, 863000);
      final next = (await calc(
          kodex(), week, const PeriodKey(2026, 9), later, prices))!;
      expect(next.startValue, seol.endValue);
    });

    test('쉬는 날 낮에 보면 0이다 — 지난 금요일 이후로 움직인 게 없다', () async {
      final r = (await calc(kodex(now: 81860), week, const PeriodKey(2026, 8),
          DateTime(2026, 2, 16, 14), prices))!;
      expect(r.isCurrentPeriod, isTrue);
      expect(r.startValue, 818600);
      expect(r.absoluteReturn, 0);
    });

    test('나라마다 자기 시장의 직전 거래일로 시작한다', () async {
      // 9/28(월)이 든 주. 서울의 직전 거래일은 9/23(수), 뉴욕은 9/25(금)이다
      final pf = Portfolio(id: 'p', name: 'p', exchangeRate: 1000, items: [
        stock('069500', 'KR', [tx(d(2026, 1, 5), 10, 70000)]),
        stock('SPY', 'US', [tx(d(2026, 1, 5), 2, 680)]),
      ]);
      final r = (await calc(pf, week, const PeriodKey(2026, 40), later, prices))!;
      expect(r.periodStart, d(2026, 9, 28));
      double startOf(String id) =>
          r.contributions.firstWhere((c) => c.itemId == id).startValue;
      expect(startOf('069500'), 1131450);
      expect(startOf('SPY'), closeTo(771.35 * 2 * 1000, 1e-6));
    });

    test('일주일 내내 쉰 주는 변화 없음 — 「못 받은 종목」이 아니다', () async {
      final r = (await calc(
          kodex(), week, const PeriodKey(2017, 40), later, prices))!;
      expect(r.periodStart, d(2017, 10, 2));
      expect(r.startValue, 317000);
      expect(r.endValue, 317000);
      expect(r.absoluteReturn, 0);
      expect(r.isPartial, isFalse);
    });

    test('열흘 연휴 다음 주 — 직전 거래일이 열흘 앞이다', () async {
      final r = (await calc(
          kodex(), week, const PeriodKey(2017, 41), later, prices))!;
      expect(r.periodStart, d(2017, 10, 9)); // 한글날도 휴장
      expect(r.startValue, 317000); // 9/29(금)
      expect(r.endValue, 327850);
    });
  });

  // ── 진행 중인 기간 ──

  group('월요일에 바로 보인다', () {
    final prices = {
      'X.KS': {
        d(2026, 12, 17): 90.0,
        d(2026, 12, 18): 100.0,
        d(2026, 12, 21): 103.0,
      }
    };
    Portfolio pf(double now) => Portfolio(id: 'p', name: 'p', items: [
          stock('X', 'KR', [tx(d(2026, 3, 2), 10, 80)], now: now),
        ]);

    test('장중 — 금요일 종가에서 지금까지', () async {
      final r = (await calc(pf(103), week, const PeriodKey(2026, 52),
          DateTime(2026, 12, 21, 11), prices))!;
      expect(r.absoluteReturn, 30);
      expect(r.returnRate, closeTo(3, 1e-9));
    });

    test('장이 열리기 전 — 아직 0이다', () async {
      final before = {
        'X.KS': {d(2026, 12, 17): 90.0, d(2026, 12, 18): 100.0}
      };
      final r = (await calc(pf(100), week, const PeriodKey(2026, 52),
          DateTime(2026, 12, 21, 8), before))!;
      expect(r.startValue, 1000);
      expect(r.absoluteReturn, 0);
    });

    test('그 달 첫 거래일도 — 전달 마지막 종가에서 시작한다', () async {
      final p = {
        'X.KS': {
          d(2026, 11, 27): 98.0,
          d(2026, 11, 30): 100.0,
          d(2026, 12, 1): 97.0,
        }
      };
      final r = (await calc(pf(97), SettlementPeriod.monthly,
          const PeriodKey(2026, 12), DateTime(2026, 12, 1, 14), p))!;
      expect(r.startValue, 1000);
      expect(r.absoluteReturn, -30);
    });
  });

  // ── 직전 종가가 없는 종목은 예전 그대로 ──

  group('직전 종가가 없으면 예전 그대로', () {
    final listed = {
      'NEW.KS': {
        d(2026, 12, 16): 150.0, // 수요일에 상장
        d(2026, 12, 17): 130.0,
        d(2026, 12, 18): 140.0,
      }
    };

    test('그 주에 상장 — 기간 안의 첫 종가로 시작한다', () async {
      // 청약으로 받은 주식을 상장 전에 적어 두었다
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('NEW', 'KR', [tx(d(2026, 12, 10), 10, 100)]),
      ]);
      final r = (await calc(pf, week, const PeriodKey(2026, 51),
          DateTime(2026, 12, 23, 12), listed))!;
      expect(r.startValue, 1500);
      expect(r.endValue, 1400);
    });

    test('그 주에 처음 산 종목 — 시작은 0, 손익은 산 값부터', () async {
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('NEW', 'KR', [tx(DateTime(2026, 12, 17, 10), 10, 135)]),
      ]);
      final r = (await calc(pf, week, const PeriodKey(2026, 51),
          DateTime(2026, 12, 23, 12), listed))!;
      expect(r.startValue, 0);
      expect(r.netCashFlow, 1350);
      expect(r.absoluteReturn, 50);
      expect(r.returnRate, closeTo(50 / 1350 * 100, 1e-9));
    });

    test('시세를 못 받으면 — 진행 중은 변화 없음, 지난 기간은 못 낸다', () async {
      final pf = Portfolio(id: 'p', name: 'p', items: [
        stock('GONE', 'KR', [tx(d(2026, 3, 2), 10, 80)], now: 120),
      ]);
      final now = DateTime(2026, 12, 23, 12);
      final live =
          (await calc(pf, week, const PeriodKey(2026, 52), now, const {}))!;
      expect(live.absoluteReturn, 0);
      expect(await calc(pf, week, const PeriodKey(2026, 51), now, const {}),
          isNull);
    });
  });

  // ── D ──

  group('D. 모든 기간에서 이번 시작 = 지난 마감', () {
    final m = _Market.twoYears();
    final afterAll = DateTime(2027, 2, 1, 12);

    Future<List<SettlementResult?>> run(
        Portfolio pf, SettlementPeriod p, PeriodKey last, int count,
        {DateTime? now}) async {
      final keys = [
        for (var i = count - 1; i >= 0; i--)
          SettlementService.shiftKey(p, last, -i)
      ];
      return http.runWithClient(
          () => Future.wait(keys.map((k) =>
              SettlementService.calculate(pf, p, k, now: now ?? afterAll))),
          () => fakeYahoo(m.closes));
    }

    double itemValue(SettlementResult r, String id, {required bool start}) {
      for (final c in r.contributions) {
        if (c.itemId == id) return start ? c.startValue : c.endValue;
      }
      return 0; // 그 기간에 갖고 있지 않았다
    }

    const spans = [
      (SettlementPeriod.weekly, PeriodKey(2026, 53), 104),
      (SettlementPeriod.monthly, PeriodKey(2026, 12), 24),
      (SettlementPeriod.quarterly, PeriodKey(2026, 4), 8),
      (SettlementPeriod.yearly, PeriodKey(2026, 0), 2),
    ];

    for (final (period, last, count) in spans) {
      test('${period.name} $count칸 — 합계도 종목 하나하나도', () async {
        final pf = m.portfolio();
        final all = await run(pf, period, last, count);
        for (var i = 1; i < all.length; i++) {
          final prev = all[i - 1], cur = all[i];
          if (prev == null || cur == null) continue; // 아직 아무것도 안 샀다
          final where = '${cur.periodStart.toString().substring(0, 10)}에 시작';
          expect(cur.startValue, closeTo(prev.endValue, 1e-3), reason: where);
          for (final item in pf.items) {
            expect(itemValue(cur, item.id, start: true),
                closeTo(itemValue(prev, item.id, start: false), 1e-3),
                reason: '${item.id} · $where');
          }
        }
        // 비어 있는 칸은 처음 사기 전뿐이다 — 아니면 위에서 건너뛴 것이다
        expect(all.whereType<SettlementResult>().length,
            greaterThan(count ~/ 2));
        expect(all.whereType<SettlementResult>().every((r) => !r.isPartial),
            isTrue);
      });
    }

    test('열두 달을 더하면 그해, 석 달을 더하면 그 분기다', () async {
      final pf = m.portfolio();
      double sum(Iterable<SettlementResult?> rs) =>
          rs.fold(0.0, (s, r) => s + (r?.absoluteReturn ?? 0));
      final months =
          await run(pf, SettlementPeriod.monthly, const PeriodKey(2026, 12), 12);
      final quarters = await run(
          pf, SettlementPeriod.quarterly, const PeriodKey(2026, 4), 4);
      final year =
          await run(pf, SettlementPeriod.yearly, const PeriodKey(2026, 0), 1);
      expect(sum(months), closeTo(year.single!.absoluteReturn, 1));
      expect(sum(quarters), closeTo(year.single!.absoluteReturn, 1));
      for (var q = 0; q < 4; q++) {
        expect(sum(months.skip(q * 3).take(3)),
            closeTo(quarters[q]!.absoluteReturn, 1),
            reason: '${q + 1}분기');
      }
    });

    test('진행 중인 기간도 지난 마감에서 시작한다', () async {
      // 12/24 장이 끝난 저녁 — 주 · 달 · 분기 · 해가 모두 진행 중이다
      final now = DateTime(2026, 12, 24, 20);
      final pf = m.portfolio(until: now);
      for (final (period, last, _) in spans) {
        final key = period == SettlementPeriod.weekly
            ? const PeriodKey(2026, 52)
            : last;
        final r = await run(pf, period, key, 2, now: now);
        expect(r[0]!.isCurrentPeriod, isFalse);
        expect(r[1]!.isCurrentPeriod, isTrue);
        expect(r[1]!.startValue, closeTo(r[0]!.endValue, 1e-3),
            reason: period.name);
      }
    });
  });
}

/// 야후 차트 서버를 흉내 낸다. 2026-12-26에 실제 응답을 보고 맞췄다.
///
/// - 봉의 시각은 그 거래소의 장 시작이고(서울 9시, 뉴욕 9시 반) 거래소 시차가
///   `gmtoffset`으로 같이 온다.
/// - `period1`이 든 **거래소 날짜**의 봉부터 `period2` 전까지 준다.
/// - 그 사이에 장이 하루도 없으면 그 앞의 마지막 봉 하나를 준다.
http.Client fakeYahoo(Map<String, Map<DateTime, double>> prices) =>
    MockClient((req) async {
      final symbol = req.url.pathSegments.last;
      final closes = prices[symbol];
      if (closes == null) {
        return http.Response('{"chart":{"result":null}}', 404);
      }
      final us = !symbol.contains('.');
      final offset = us ? -5 * 3600 : 9 * 3600;
      final open = us
          ? const Duration(hours: 9, minutes: 30)
          : const Duration(hours: 9);
      final p1 = int.parse(req.url.queryParameters['period1']!);
      final p2 = int.parse(req.url.queryParameters['period2']!);
      final from = (p1 + offset) ~/ 86400 * 86400 - offset;
      int at(DateTime x) =>
          DateTime.utc(x.year, x.month, x.day).add(open).millisecondsSinceEpoch ~/
              1000 -
          offset;

      final days = closes.keys.toList()..sort();
      var bars = [
        for (final x in days)
          if (at(x) >= from && at(x) < p2) x
      ];
      if (bars.isEmpty) {
        final earlier = days.where((x) => at(x) < p1);
        if (earlier.isNotEmpty) bars = [earlier.last];
      }
      if (bars.isEmpty) {
        return http.Response('{"chart":{"result":null}}', 400);
      }
      return http.Response(
          jsonEncode({
            'chart': {
              'result': [
                {
                  'meta': {'gmtoffset': offset},
                  'timestamp': [for (final x in bars) at(x)],
                  'indicators': {
                    'quote': [
                      {'close': [for (final x in bars) closes[x]]}
                    ]
                  },
                }
              ]
            }
          }),
          200);
    });

/// 2년치 가짜 시장 — 휴장일은 실제 서울 · 뉴욕 달력, 가격은 정해진 난수.
class _Market {
  final Map<String, Map<DateTime, double>> closes;
  _Market(this.closes);

  static final Set<DateTime> _krOff = {
    for (final (m, d) in const [
      (1, 1), (1, 27), (1, 28), (1, 29), (1, 30), (3, 3), (5, 1), (5, 5), //
      (5, 6), (6, 3), (6, 6), (8, 15), (10, 3), (10, 6), (10, 7), (10, 8),
      (10, 9), (12, 25), (12, 31),
    ])
      DateTime(2025, m, d),
    for (final (m, d) in const [
      (1, 1), (2, 16), (2, 17), (2, 18), (3, 2), (5, 1), (5, 5), (5, 25), //
      (6, 3), (7, 17), (8, 17), (9, 24), (9, 25), (10, 5), (10, 9), (12, 25),
      (12, 31),
    ])
      DateTime(2026, m, d),
  };

  static final Set<DateTime> _usOff = {
    for (final (m, d) in const [
      (1, 1), (1, 9), (1, 20), (2, 17), (4, 18), (5, 26), (6, 19), (7, 4), //
      (9, 1), (11, 27), (12, 25),
    ])
      DateTime(2025, m, d),
    for (final (m, d) in const [
      (1, 1), (1, 19), (2, 16), (4, 3), (5, 25), (6, 19), (7, 3), (9, 7), //
      (11, 26), (12, 25),
    ])
      DateTime(2026, m, d),
  };

  factory _Market.twoYears() {
    final rnd = Random(20261226);
    Map<DateTime, double> walk(double price, Set<DateTime> off) {
      final out = <DateTime, double>{};
      for (var x = DateTime(2024, 12, 2);
          x.isBefore(DateTime(2027, 2, 1));
          x = DateTime(x.year, x.month, x.day + 1)) {
        if (x.weekday > 5 || off.contains(x)) continue;
        price *= 1 + (rnd.nextDouble() - 0.49) * 0.05;
        out[x] = double.parse(price.toStringAsFixed(2));
      }
      return out;
    }

    return _Market({
      'KA.KS': walk(30000, _krOff),
      'KB.KQ': walk(8000, _krOff), // 코스닥 — .KS에는 없다
      'UA': walk(400, _usOff),
      'UB': walk(60, _usOff),
    });
  }

  double _last(String symbol, DateTime until) {
    var v = 0.0;
    final day = DateTime(until.year, until.month, until.day);
    closes[symbol]!.forEach((d, c) {
      if (!d.isAfter(day)) v = c;
    });
    return v;
  }

  /// 원화 계좌에 국내 · 미국 종목이 섞여 있다. 거래는 월요일 · 1일 · 말일 ·
  /// 주말 · 자정에 걸치게 두고, 다 팔았다가 다시 사는 종목도 둔다.
  Portfolio portfolio({DateTime? until}) {
    final end = until ?? DateTime(2027, 1, 31);
    PortfolioItem it(String symbol, String market, List<(DateTime, double)> t) {
      final txs = [
        for (final (at, q) in t)
          if (!at.isAfter(end))
            StockTransaction(
                id: '$symbol$at', date: at, quantity: q, price: _last(symbol, at))
      ];
      return PortfolioItem(
        id: symbol,
        name: symbol,
        ticker: symbol.split('.').first,
        market: market,
        shares: txs.fold(0.0, (s, t) => s + t.quantity),
        currentPrice: _last(symbol, end),
        createdAt: '2025-01-01',
        transactions: txs,
      );
    }

    return Portfolio(id: 'p', name: 'p', exchangeRate: 1333, items: [
      it('KA.KS', 'KR', [
        (DateTime(2025, 1, 6, 9, 30), 100), // 월요일
        (DateTime(2025, 4, 1), 20), // 1일 자정
        (DateTime(2025, 9, 30, 15, 10), -30), // 분기 말일 장중
        (DateTime(2026, 1, 2, 9, 1), 50), // 새해 첫 거래일
        (DateTime(2026, 8, 29, 11), 15), // 토요일에 적은 거래
      ]),
      it('KB.KQ', 'KR', [
        (DateTime(2025, 2, 3, 10), 300),
        (DateTime(2025, 6, 30, 14), -300), // 다 팔았다가
        (DateTime(2026, 3, 2, 10), 200), // 휴장일 날짜로 다시 샀다
      ]),
      it('UA', 'US', [
        (DateTime(2025, 1, 31, 23, 40), 10), // 월말 밤 = 뉴욕 장중
        (DateTime(2025, 11, 1, 2, 10), 3), // 새벽 = 전날 뉴욕장
        (DateTime(2026, 6, 1, 23, 35), -5),
      ]),
      it('UB', 'US', [
        (DateTime(2026, 5, 4, 23, 59), 40),
      ]),
      PortfolioItem(
          id: 'cash', name: '예수금', market: 'CASH', isCash: true, shares: 500000),
    ]);
  }
}
