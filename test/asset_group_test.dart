import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/services/drift_alert.dart';
import 'package:rebalancing_app/services/settlement_service.dart';
import 'package:rebalancing_app/utils/contribution_lines.dart';
import 'package:rebalancing_app/utils/rebalancer.dart';

import 'fixtures/pension.dart';

/// 자산군 묶기 (2026-12-17 사용자 결정 — 시안대로).
///
/// - 종목 목표 = 묶음 목표 × 묶음 안 비중 ÷ 100. **종목 목표는 계속 저장한다** —
///   옛 판이 새 백업을 읽어도 평범한 포트로 돈다.
/// - 묶기 · 옮기기 · 풀기는 종목의 실제 목표를 바꾸지 않는다.
/// - 「조정 필요」는 묶음(포트 허용 편차) + 묶음 안 종목(묶음 허용 편차).
void main() {
  const pension = pensionFixture;

  PortfolioItem item(Portfolio pf, String id) =>
      pf.items.firstWhere((i) => i.id == id);

  Map<String, double> targets(Portfolio pf) =>
      {for (final i in pf.items) i.id: i.targetWeight};

  group('모델', () {
    test('묶으면 종목 목표는 그대로, 묶음 목표는 합, 묶음 안 비중은 몫', () {
      final before = targets(pension(grouped: false));
      final pf = pension();
      expect(targets(pf), before);
      final bonds = pf.groups.firstWhere((g) => g.name == '채권');
      expect(bonds.targetWeight, closeTo(40, 1e-9));
      expect(bonds.threshold, ItemGroup.defaultThreshold);
      expect(item(pf, 'ust').groupWeight, closeTo(40, 1e-9));
      expect(item(pf, 'corp').groupWeight, closeTo(20, 1e-9));
    });

    test('묶음이 없으면 저장 내용이 예전과 같다 (새 키 없음)', () {
      final json = pension(grouped: false).toJson();
      expect(json.containsKey('groups'), isFalse);
      for (final i in json['items'] as List) {
        expect((i as Map).containsKey('groupId'), isFalse);
        expect(i.containsKey('groupWeight'), isFalse);
      }
    });

    test('JSON 왕복 — 묶음 · 묶음 안 비중 · 허용 편차가 남는다', () {
      final pf = pension();
      pf.groups.first.threshold = 7;
      final back = Portfolio.fromJson(
          jsonDecode(jsonEncode(pf.toJson())) as Map<String, dynamic>);
      expect(back.groups.map((g) => g.name), ['주식', '채권']);
      expect(back.groups.first.threshold, 7);
      expect(item(back, 'ust').groupId, item(pf, 'ust').groupId);
      expect(targets(back), targets(pf));
    });

    test('옛 판이 새 백업을 읽어도 종목 목표 합이 100이다', () {
      // 옛 판은 모르는 키를 버린다 — 묶음 키를 지운 것과 같다
      final json = jsonDecode(jsonEncode(pension().toJson()))
          as Map<String, dynamic>;
      json.remove('groups');
      for (final i in json['items'] as List) {
        (i as Map).remove('groupId');
        i.remove('groupWeight');
      }
      final old = Portfolio.fromJson(json);
      expect(old.hasGroups, isFalse);
      expect(old.weightSum, closeTo(100, 1e-9));
      expect(item(old, 'ust').targetWeight, closeTo(16, 1e-9));
    });

    test('묶음 목표를 고치면 종목 목표가 따라간다', () {
      final pf = pension();
      pf.groups.firstWhere((g) => g.name == '채권').targetWeight = 30;
      pf.groups.firstWhere((g) => g.name == '주식').targetWeight = 60;
      pf.syncGroupTargets();
      expect(item(pf, 'ust').targetWeight, closeTo(12, 1e-9));
      expect(item(pf, 'spx').targetWeight, closeTo(36, 1e-9));
      expect(pf.weightSum, closeTo(100, 1e-9));
    });

    test('옮기기 · 빼기 · 풀기도 종목 목표를 안 바꾼다', () {
      final pf = pension();
      final before = targets(pf);
      final stocks = pf.groups.firstWhere((g) => g.name == '주식');
      pf.moveToGroup(['ust'], stocks.id);
      expect(targets(pf), before);
      expect(stocks.targetWeight, closeTo(66, 1e-9));
      expect(pf.groups.firstWhere((g) => g.name == '채권').targetWeight,
          closeTo(24, 1e-9));

      pf.ungroupItems(['spx']);
      expect(item(pf, 'spx').groupId, isNull);
      expect(targets(pf), before);

      pf.dissolveGroup(stocks.id);
      expect(targets(pf), before);
      expect(pf.groups.map((g) => g.name), ['채권']);
    });

    test('종목을 모두 뺀 묶음은 지운다', () {
      final pf = pension();
      final bonds = pf.groups.firstWhere((g) => g.name == '채권');
      pf.ungroupItems(['ust', 'ktb', 'corp']);
      expect(pf.groupById(bonds.id), isNull);
    });

    test('묶음 종목을 지우면 남은 종목 목표는 그대로, 지운 몫은 합에서 빠진다', () {
      final pf = pension();
      pf.items.removeWhere((i) => i.id == 'corp');
      pf.syncGroupTargets();
      final bonds = pf.groups.firstWhere((g) => g.name == '채권');
      expect(bonds.targetWeight, closeTo(32, 1e-9));
      expect(item(pf, 'ust').targetWeight, closeTo(16, 1e-9));
      expect(item(pf, 'ust').groupWeight, closeTo(50, 1e-9));
      expect(pf.weightSum, closeTo(92, 1e-9));
    });

    test('예수금은 묶지 않는다', () {
      final pf = pension(grouped: false);
      pf.items.add(PortfolioItem(
          id: 'cash', name: '예수금', ticker: '', market: 'CASH',
          isCash: true, targetWeight: 0, shares: 1000, currentPrice: 1));
      final g = pf.createGroup('채권', ['ust', 'cash']);
      expect(item(pf, 'cash').groupId, isNull);
      expect(pf.membersOf(g.id).map((i) => i.id), ['ust']);
    });

    test('화면 순서 — 묶음 먼저, 그다음 묶지 않은 종목', () {
      final pf = pension();
      final order = [
        for (final n in pf.tree) n.isGroup ? n.group!.name : n.item!.id
      ];
      expect(order, ['주식', '채권', 'gold']);
    });
  });

  group('판정', () {
    test('묶음이 없으면 종목 단위 판정 그대로 (시안: 최대 −3.91 → 비중 유지)', () {
      final pf = pension(grouped: false);
      final checks = Rebalancer.checks(pf);
      expect(checks.every((c) => c.scope == DriftScope.item), isTrue);
      final old = Rebalancer.allDrifts(pf);
      expect(checks.map((c) => c.key), old.map((d) => d.item.id));
      expect(checks.first.key, 'ktb');
      expect(checks.first.drift, closeTo(-3.91, 0.01));
      expect(Rebalancer.needsAdjusting(pf), isEmpty);
    });

    test('묶으면 채권 안 미국채가 +11.9%p로 조정 필요', () {
      final pf = pension();
      final over = Rebalancer.needsAdjusting(pf);
      expect(over.map((c) => c.key), ['ust']);
      final top = over.first;
      expect(top.scope, DriftScope.inner);
      expect(top.group!.name, '채권');
      expect(top.currentWeight, closeTo(51.92, 0.01));
      expect(top.drift, closeTo(11.92, 0.01));
      expect(top.tolerance, 10);

      final byKey = {for (final c in Rebalancer.checks(pf)) c.key: c};
      final stocks = pf.groups.firstWhere((g) => g.name == '주식');
      expect(byKey['group:${stocks.id}']!.drift, closeTo(2.46, 0.01));
      expect(byKey['ktb']!.drift, closeTo(-8.04, 0.01)); // 허용 10 안
      expect(byKey['gold']!.drift, closeTo(-0.30, 0.01));
    });

    test('허용 폭 대비로 줄 세운다 — 묶음 안이 먼저 온다', () {
      final pf = pension();
      final checks = Rebalancer.checks(pf);
      expect(checks.first.key, 'ust');
      for (var i = 1; i < checks.length; i++) {
        expect(checks[i - 1].severity >= checks[i].severity, isTrue);
      }
    });

    test('묶음 허용 편차를 넓히면 조정 필요가 풀린다', () {
      final pf = pension();
      pf.groups.firstWhere((g) => g.name == '채권').threshold = 12;
      expect(Rebalancer.needsAdjusting(pf), isEmpty);
    });

    test('묶음 허용 편차 0이면 조금만 벗어나도 걸린다', () {
      final pf = pension();
      pf.groups.firstWhere((g) => g.name == '주식').threshold = 0;
      final keys = Rebalancer.needsAdjusting(pf).map((c) => c.key);
      expect(keys, containsAll(['spx', 'k200', 'ust']));
    });

    test('포트끼리 견줄 때 — 허용 0인 포트의 작은 편차가 큰 편차를 가리지 않는다', () {
      // 자산 첫 화면 「조정 필요」 카드는 가장 벗어난 포트 하나만 적는다.
      // 허용 편차가 0이면 허용 폭 대비 크기가 무한대라 0.3%p가 12%p를 이겼다.
      Portfolio two(String id, double a, double threshold) =>
          Portfolio(id: id, name: id, rebalancingThreshold: threshold, items: [
            for (final (k, w) in [('a', a), ('b', 100 - a)])
              PortfolioItem(
                  id: '$id$k',
                  name: '$id$k',
                  ticker: '$id$k',
                  market: 'KR',
                  targetWeight: 50,
                  shares: w,
                  currentPrice: 10000),
          ]);
      DriftCheck top(Portfolio pf) => Rebalancer.needsAdjusting(pf).first;
      final small = top(two('허용0', 50.3, 0)); // +0.3%p, 허용 0
      final big = top(two('허용5', 62, 5)); // +12%p, 허용 5
      expect(big.worseThan(small), isTrue);
      expect(small.worseThan(big), isFalse);

      // 둘 다 허용 폭이 있으면 예전대로 허용 폭 대비 크기
      final wide = top(two('허용10', 64, 10)); // +14%p, 1.4배
      expect(big.worseThan(wide), isTrue); // 2.4배
      expect(wide.worseThan(big), isFalse);
    });

    test('조정 계산의 방아쇠도 묶음 판정을 쓴다', () {
      // 묶음이 없으면 허용 안 → 거래 없음
      expect(Rebalancer.calculate(pension(grouped: false))!.hasChanges, isFalse);
      // 묶으면 채권 안이 벗어났으므로 전 종목을 목표로 맞춘다
      final r = Rebalancer.calculate(pension())!;
      expect(r.hasChanges, isTrue);
      final ust = r.results.firstWhere((x) => x.id == 'ust');
      expect(ust.delta, lessThan(0)); // 미국채를 판다
      final ktb = r.results.firstWhere((x) => x.id == 'ktb');
      expect(ktb.delta, greaterThan(0)); // 국채를 산다
    });

    test('「조정 후」 비중을 넣어 같은 판정을 쓴다', () {
      final pf = pension();
      final w = {for (final i in pf.items) i.id: i.targetWeight};
      final after = Rebalancer.checks(pf, weights: w);
      expect(after.every((c) => c.drift.abs() < 1e-9), isTrue);
    });

    test('주식 · 금을 빼면 채권 안에서만 맞춘다 (조정 제안 묶음 체크)', () {
      final pf = pension();
      final rb = Rebalancer.calculate(pf,
          excludeIds: {'spx', 'k200', 'gold'})!;
      final r = {for (final x in rb.results) x.id: x};
      for (final id in ['spx', 'k200', 'gold']) {
        expect(r[id]!.delta, 0, reason: '$id는 그대로');
      }
      const bonds = ['ust', 'ktb', 'corp'];
      final now = bonds.fold(0.0, (s, id) => s + r[id]!.currentWeight);
      final after = bonds.fold(0.0, (s, id) => s + r[id]!.finalWeight);
      // 채권 돈은 채권 안에서만 돈다 — 남는 잔돈(한 주 값 미만)만 빠진다
      expect(after, lessThanOrEqualTo(now + 1e-9));
      expect(now - after, lessThan(0.2));
      // 채권 안 비중이 목표(40 · 40 · 20) 가까이로
      final inner = {for (final id in bonds) id: r[id]!.finalWeight / after * 100};
      expect(inner['ust'], closeTo(40, 1));
      expect(inner['ktb'], closeTo(40, 1));
      expect(inner['corp'], closeTo(20, 1));
      // 조정 후 판정 — 채권 안은 허용 안
      final checks = Rebalancer.checks(pf,
          weights: {for (final x in rb.results) x.id: x.finalWeight});
      expect(
          checks.where((c) => c.scope == DriftScope.inner && c.group!.name == '채권')
              .every((c) => !c.exceeds),
          isTrue);
    });
  });

  // 시안 예시(연금저축)는 원화 · 국내 종목뿐이다. 달러 종목은 환율을 곱해서,
  // 비중에 넣은 예수금은 분모에 함께 세는지 따로 본다 (2026-12-24).
  group('달러 종목 · 환율 · 예수금이 섞인 포트', () {
    // 원화로: SPY 840만 · KODEX 461.5만 · TLT 504만 · 국고채 222.5만 ·
    // 금 108.05만 · 예수금 150만 = 2,286.05만
    Portfolio mixed({String currency = 'KRW', double add = 0}) {
      final usd = currency == 'USD';
      PortfolioItem i(String id, String m, double target, double sh, double px) =>
          PortfolioItem(id: id, name: id, ticker: id, market: m,
              targetWeight: target, shares: sh, currentPrice: px);
      final pf = Portfolio(
        id: 'm',
        name: '섞인 포트',
        currency: currency,
        exchangeRate: 1400,
        exchangeAuto: false,
        fractionalEnabled: true, // 한 주 단위로 깎이지 않게 — 비중만 본다
        rebalancingThreshold: 5,
        additionalInvestment: usd ? add / 1400 : add,
        items: [
          i('spy', 'US', 30, 10, 600),
          i('k200', 'KR', 20, 100, 46150),
          i('tlt', 'US', 20, 40, 90),
          i('ktb', 'KR', 10, 20, 111250),
          i('gold', 'KR', 10, 50, 21610),
          PortfolioItem(id: 'cash', name: '예수금', isCash: true,
              targetWeight: 10, shares: usd ? 1500000 / 1400 : 1500000),
        ],
      );
      pf.createGroup('주식', ['spy', 'k200']);
      pf.createGroup('채권', ['tlt', 'ktb']);
      return pf;
    }

    for (final currency in ['KRW', 'USD']) {
      test('$currency 기준 — 묶음 비중은 예수금까지 넣은 총액에서 잰다', () {
        final pf = mixed(currency: currency);
        final c = {for (final x in Rebalancer.checks(pf)) x.key: x};
        final stock = pf.groups[0], bond = pf.groups[1];
        const total = 22860500.0;
        expect(c['group:${stock.id}']!.currentWeight,
            closeTo((8400000 + 4615000) / total * 100, 1e-6)); // 56.93%
        expect(c['group:${bond.id}']!.currentWeight,
            closeTo((5040000 + 2225000) / total * 100, 1e-6)); // 31.78%
        // 묶음 안 비중은 예수금과 상관없다
        expect(c['spy']!.currentWeight,
            closeTo(8400000 / 13015000 * 100, 1e-6)); // 64.54%
        expect(c['spy']!.targetWeight, closeTo(60, 1e-9));
        expect(c['ktb']!.currentWeight,
            closeTo(2225000 / 7265000 * 100, 1e-6)); // 30.63%
        // 묶지 않은 것 — 금과 예수금
        expect(c['cash']!.currentWeight,
            closeTo(1500000 / total * 100, 1e-6)); // 6.56%
      });

      for (final add in [0.0, 5000000.0]) {
        test('$currency 기준 · 추가 입금 ₩${add.round()} — 조정하면 묶음 · 묶음 안 '
            '모두 목표에 앉는다', () {
          final pf = mixed(currency: currency, add: add);
          final rb = Rebalancer.calculate(pf)!;
          final after = Rebalancer.checks(pf,
              weights: {for (final x in rb.results) x.id: x.finalWeight});
          expect(after, hasLength(2 + 4 + 2)); // 묶음 2 · 묶음 안 4 · 금 · 예수금
          for (final x in after) {
            expect(x.drift.abs(), lessThan(0.01), reason: x.key);
          }
        });
      }
    }
  });

  group('알림', () {
    test('묶음 안 종목 키로 기억하고, 문구는 「채권 안」', () {
      final pf = pension();
      final r = DriftAlert.evaluate(pf, DriftMemo.empty,
          DateTime(2026, 12, 17, 16));
      expect(r.fresh.map((c) => c.key), ['ust']);
      expect(r.memo.items, {'ust'});
      final body = DriftAlert.body(pf, r.fresh, isKo: true);
      expect(body, contains('채권 안 TIGER 미국채10년선물'));
    });
  });

  group('결산 묶음 합계', () {
    SettlementItemContribution c(String id, double start, double end,
            {double flow = 0, double contribution = 0}) =>
        SettlementItemContribution(
          itemId: id,
          name: id,
          startValue: start,
          endValue: end,
          contribution: contribution,
          itemReturnPct: 0,
          itemAbsoluteReturn: end - start - flow,
        );
    SettlementResult result(List<SettlementItemContribution> cs) =>
        SettlementResult(
          period: SettlementPeriod.monthly,
          key: const PeriodKey(2026, 11),
          periodStart: DateTime(2026, 11, 1),
          periodEnd: DateTime(2026, 11, 30),
          startValue: 1000,
          endValue: 1000,
          absoluteReturn: 0,
          returnRate: 0,
          rateAvailable: true,
          netCashFlow: 0,
          isCurrentPeriod: false,
          contributions: cs,
        );

    test('손익 · 기여 · 기초 · 기말은 더하고, 수익률은 합에 같은 규칙', () {
      final pf = pension();
      final r = result([
        c('ust', 100, 110, contribution: 1),
        c('ktb', 200, 190, contribution: -1),
      ]);
      final t = SettlementService.groupTotals(pf, r, r.contributions);
      expect(t.startValue, 300);
      expect(t.endValue, 300);
      expect(t.absoluteReturn, 0);
      expect(t.contribution, 0);
      expect(t.returnRate, closeTo(0, 1e-9));
      expect(t.rateAvailable, isTrue);
      // 종목 하나뿐인 묶음은 그 종목 수익률
      final one = SettlementService.groupTotals(pf, r, [r.contributions.first]);
      expect(one.returnRate, closeTo(10, 1e-9));
    });

    test('기간 중에 산 돈은 수익으로 치지 않는다 (Modified Dietz)', () {
      final pf = pension();
      // 11/16에 ₩100어치 더 삼 — 기간 29일 중 끝까지 14일
      item(pf, 'ust').transactions.add(StockTransaction(
          id: 'mid', date: DateTime(2026, 11, 16), quantity: 10, price: 10));
      final r = result([
        c('ust', 100, 220, flow: 100),
        c('ktb', 200, 200),
      ]);
      final t = SettlementService.groupTotals(pf, r, r.contributions);
      expect(t.absoluteReturn, closeTo(20, 1e-9));
      expect(t.returnRate, closeTo(20 / (300 + 100 * 14 / 29) * 100, 1e-9));
    });

    // 기여 큰 순으로 든 결산 (서비스가 그렇게 준다)
    // 주식 안에서 spx는 벌고 k200은 잃었다 — 묶음 합에서 서로 상쇄된다
    SettlementResult sample() => result([
          c('spx', 1000, 1300, contribution: 3), // 주식
          c('gold', 1000, 1150, contribution: 1.5), // 묶지 않음
          c('ust', 1000, 980, contribution: -0.2), // 채권
          c('k200', 1000, 950, contribution: -0.5), // 주식
          c('ktb', 1000, 900, contribution: -1), // 채권
        ]);

    test('묶음 줄 · 묶지 않은 종목을 기여 큰 순으로, 펼친 묶음만 종목까지', () {
      final pf = pension();
      final r = sample();
      final stocks = pf.groups.firstWhere((g) => g.name == '주식').id;

      final closed = contributionLines(pf, r);
      expect(closed.map((l) => l.line.name),
          ['주식', 'gold', '채권']);
      expect(closed.first.groupId, stocks);
      expect(closed.first.line.absoluteReturn, 250);
      expect(closed.first.line.contribution, closeTo(2.5, 1e-9));
      expect(closed.first.line.expanded, isFalse);
      expect(closed[1].groupId, isNull);
      expect(closed.last.line.absoluteReturn, -120);

      // 「기여 N%」는 맨 윗줄끼리 — 더하면 100%. 종목 절댓값 합(620)을
      // 분모로 쓰면 주식 안의 상쇄 때문에 (250+150+120)/620 = 84%에 그쳤다.
      const topAbs = 250 + 150 + 120.0;
      expect(closed.first.line.share, closeTo(250 / topAbs, 1e-9));
      expect(closed.fold(0.0, (s, l) => s + l.line.share), closeTo(1, 1e-9));

      final open = contributionLines(pf, r, open: {stocks});
      // 펼친 종목도 같은 잣대 — 잃은 쪽이 있으면 묶음보다 길 수 있다
      expect(open[1].line.share, closeTo(300 / topAbs, 1e-9));
      expect(open.map((l) => l.line.name), [
        '주식',
        'spx',
        'k200',
        'gold',
        '채권',
      ]);
      expect(open.first.line.expanded, isTrue);
      expect(open[1].line.member, isTrue);

      // 그림이 넘칠 때 — 묶음 안은 안 싣는다
      final collapsed =
          contributionLines(pf, r, open: {stocks}, collapseAll: true);
      expect(collapsed, hasLength(3));
    });

    test('묶음이 없으면 예전 그대로 종목 줄만', () {
      final lines = contributionLines(pension(grouped: false), sample());
      expect(lines.map((l) => l.line.name), hasLength(5));
      // 분모는 종목 손익 절댓값 합 그대로
      expect(lines.first.line.share, closeTo(300 / 620, 1e-9));
      expect(lines.every((l) => l.groupId == null), isTrue);
      expect(lines.every((l) => l.line.expanded == null), isTrue);
    });
  });
}
