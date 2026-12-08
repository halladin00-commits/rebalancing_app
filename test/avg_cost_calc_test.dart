import 'package:flutter_test/flutter_test.dart';

import 'package:rebalancing_app/utils/avg_cost_calc.dart';
import 'package:rebalancing_app/utils/money_format.dart';

/// 물타기 · 평단가 계산기의 계산 (2026-12-08).
///
/// 숫자는 사용자에게 보여 준 시안(만져 보는 화면)에서 확인한 값 그대로다 —
/// KODEX 2차전지산업 120주 @ ₩21,350, 현재가 ₩17,080.
void main() {
  group('평단가 계산', () {
    test('시안 예: 120주 @21,350 + 60주 @17,080', () {
      final out = calcAverage(
          holdQty: 120, holdAvg: 21350, buys: const [CalcBuy(17080, 60)]);
      final r = out.result!;
      expect(out.issue, isNull);
      expect(r.buyCost, 1024800);
      expect(r.totalQty, 180);
      expect(r.totalCost, 3586800);
      expect(fmtMoney(r.avg, 'KRW'), '₩19,927');
      expect(fmtSigned(r.avgChange!, 'KRW'), '−₩1,423');
      expect(fmtRate(r.avgChangeRate!), '−6.67%');
      expect(fmtRate(r.returnBefore!), '−20.00%');
      expect(fmtRate(r.returnAfter), '−14.29%');
      expect(fmtRate(r.toBreakEven!), '+16.67%');
    });

    test('처음 사는 종목 — 지금 보유를 비우면 매수만의 평균', () {
      final r = calcAverage(holdQty: 0, holdAvg: 0, buys: const [
        CalcBuy(100, 10),
        CalcBuy(80, 30),
      ]).result!;
      expect(r.hasHolding, isFalse);
      expect(r.avg, 85); // (1,000 + 2,400) / 40
      expect(r.avgChange, isNull);
      expect(r.returnBefore, isNull);
      expect(r.lastPrice, 80, reason: '수익률은 마지막 매수가로 잰다');
    });

    test('덜 넣은 매수 칸은 없는 것으로 친다', () {
      final r = calcAverage(holdQty: 10, holdAvg: 100, buys: const [
        CalcBuy(90, 10),
        CalcBuy(80, 0), // 수량을 아직 안 넣었다
      ]).result!;
      expect(r.buys.length, 1);
      expect(r.avg, 95);
      expect(r.lastPrice, 90);
    });

    test('본전 위로 사면 「본전까지」가 없다', () {
      final r = calcAverage(
              holdQty: 10, holdAvg: 100, buys: const [CalcBuy(120, 10)])
          .result!;
      expect(r.avg, 110);
      expect(r.toBreakEven, isNull);
      expect(r.returnAfter, greaterThan(0));
    });

    test('평단가와 수량 중 하나만 넣으면 계산하지 않는다', () {
      expect(
          calcAverage(holdQty: 0, holdAvg: 21350, buys: const [CalcBuy(1, 1)])
              .issue,
          AvgCalcIssue.holdingHalf);
      expect(
          calcAverage(holdQty: 120, holdAvg: 0, buys: const [CalcBuy(1, 1)])
              .issue,
          AvgCalcIssue.holdingHalf);
    });

    test('매수를 하나도 안 넣었으면 안내 (잘못이 아니다)', () {
      final out = calcAverage(
          holdQty: 120, holdAvg: 21350, buys: const [CalcBuy(17080, 0)]);
      expect(out.result, isNull);
      expect(out.issue, AvgCalcIssue.incomplete);
    });
  });

  group('목표 평단가', () {
    test('시안 예: 19,500까지 내리려면 17,080에 92주', () {
      final r = calcTarget(
              holdQty: 120, holdAvg: 21350, price: 17080, target: 19500)
          .result!;
      expect(r.exactQty, closeTo(91.7355, 0.0001));
      expect(r.qty, 92, reason: '올림한다');
      expect(r.roundedUp, isTrue);
      expect(r.cost, 1571360);
      expect(r.totalQty, 212);
      expect(r.totalCost, 4133360);
      expect(fmtMoney(r.avg, 'KRW'), '₩19,497');
      expect(r.avg, lessThanOrEqualTo(19500), reason: '목표 이하를 지킨다');
    });

    test('내림(91주)이면 목표를 넘는다 — 그래서 올림이다', () {
      const hold = 120 * 21350.0;
      expect((hold + 91 * 17080) / 211, greaterThan(19500));
    });

    test('딱 나누어떨어지면 그대로', () {
      final r = calcTarget(
              holdQty: 100, holdAvg: 10000, price: 8000, target: 9000)
          .result!;
      expect(r.qty, 100);
      expect(r.roundedUp, isFalse);
      expect(r.avg, 9000);
    });

    test('부동소수 찌꺼기로 한 주를 더 사라고 하지 않는다', () {
      // 0.1 / 0.1 이 부동소수로는 1.0000000000000011 — 올리면 8주가 된다
      final r =
          calcTarget(holdQty: 7, holdAvg: 1.1, price: 0.9, target: 1.0).result!;
      expect(r.qty, 7);
    });

    test('지금 보유가 없으면 낮출 평단가가 없다', () {
      expect(
          calcTarget(holdQty: 0, holdAvg: 0, price: 17080, target: 19500)
              .issue,
          AvgCalcIssue.needHolding);
      expect(
          calcTarget(holdQty: 120, holdAvg: 0, price: 17080, target: 19500)
              .issue,
          AvgCalcIssue.holdingHalf);
    });

    test('목표가 지금 평단가 이상이면 안 된다', () {
      expect(
          calcTarget(holdQty: 120, holdAvg: 21350, price: 17080, target: 21350)
              .issue,
          AvgCalcIssue.targetNotBelowAvg);
    });

    test('매수가가 목표 이상이면 목표까지 못 내려간다', () {
      expect(
          calcTarget(holdQty: 120, holdAvg: 21350, price: 19500, target: 19500)
              .issue,
          AvgCalcIssue.priceNotBelowTarget);
    });

    test('매수가나 목표가 비었으면 안내', () {
      expect(
          calcTarget(holdQty: 120, holdAvg: 21350, price: 17080, target: 0)
              .issue,
          AvgCalcIssue.incomplete);
    });
  });
}
