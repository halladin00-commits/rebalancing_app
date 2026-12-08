/// 물타기 · 평단가 계산기의 계산 (2026-12-08).
///
/// 화면에서 떼어 둔다 — 돈 계산이라 시험으로 못 박는다
/// (`test/avg_cost_calc_test.dart`).
///
/// **수수료·세금은 넣지 않는다.** 앱이 종목 평단가를 내는 기준과 같아야
/// 「이대로 거래 기록」 뒤 종목 화면의 평단가가 계산기 결과와 맞는다.
library;

/// 추가 매수 한 건.
class CalcBuy {
  final double price;
  final double qty;

  const CalcBuy(this.price, this.qty);

  /// 매수가와 수량이 둘 다 들어 있다. 하나라도 비면 계산에서 뺀다.
  bool get filled => price > 0 && qty > 0;

  double get cost => price * qty;
}

/// 계산을 못 하는 까닭. 화면이 문구로 바꾼다.
enum AvgCalcIssue {
  /// 아직 덜 넣었다. 잘못이 아니라 안내다.
  incomplete,

  /// 지금 보유의 평단가와 수량 중 하나만 넣었다.
  holdingHalf,

  /// 목표 평단가: 지금 보유가 없으면 낮출 평단가도 없다.
  needHolding,

  /// 목표가 지금 평단가보다 낮지 않다 — 더 사서 내리는 계산이 아니다.
  targetNotBelowAvg,

  /// 매수가가 목표보다 낮지 않다 — 그 값에 사서는 목표까지 못 내려간다.
  priceNotBelowTarget,
}

/// 계산 결과 또는 못 한 까닭. **둘 중 하나만 있다.**
class CalcOutcome<T> {
  final T? result;
  final AvgCalcIssue? issue;

  const CalcOutcome.ok(T this.result) : issue = null;
  const CalcOutcome.fail(AvgCalcIssue this.issue) : result = null;
}

/// 「평단가 계산」 — 지금 보유(없어도 된다)에 추가 매수 여러 건을 더한다.
class AverageResult {
  /// 지금 보유. 없으면 둘 다 0.
  final double holdQty;
  final double holdAvg;

  /// 값이 다 찬 매수만, 넣은 순서대로.
  final List<CalcBuy> buys;

  const AverageResult({
    required this.holdQty,
    required this.holdAvg,
    required this.buys,
  });

  bool get hasHolding => holdQty > 0;

  double get buyQty => buys.fold(0.0, (s, b) => s + b.qty);
  double get buyCost => buys.fold(0.0, (s, b) => s + b.cost);
  double get totalQty => holdQty + buyQty;
  double get totalCost => holdQty * holdAvg + buyCost;
  double get avg => totalCost / totalQty;

  /// 수익률을 재는 값 — **마지막 매수가.** 종목에서 열면 첫 매수가 칸에
  /// 현재가가 채워져 있으므로 「지금 사면」의 수익률이 된다.
  double get lastPrice => buys.last.price;

  /// 새 평단가 − 지금 평단가. 지금 보유가 없으면 null.
  double? get avgChange => hasHolding ? avg - holdAvg : null;

  /// [avgChange]를 지금 평단가에 대한 비율로. 0.1 = 10%.
  double? get avgChangeRate => hasHolding ? (avg - holdAvg) / holdAvg : null;

  /// 산 뒤 수익률 (마지막 매수가 기준). 0.1 = +10%.
  double get returnAfter => (lastPrice - avg) / avg;

  /// 사기 전 수익률 (같은 값 기준). 지금 보유가 없으면 null.
  double? get returnBefore =>
      hasHolding ? (lastPrice - holdAvg) / holdAvg : null;

  /// 본전까지 올라야 할 비율. 이미 본전 위면 null.
  double? get toBreakEven => avg > lastPrice ? avg / lastPrice - 1 : null;
}

/// 「목표 평단가」 — 그 값에 몇 주를 사야 평단가가 목표까지 내려가는가.
class TargetResult {
  final double holdQty;
  final double holdAvg;
  final double price;
  final double target;

  /// 목표에 딱 맞는 수량. 보통 소수다.
  final double exactQty;

  /// 실제로 살 수량 — [exactQty]를 **올림**한다. 내림하면 평단가가 목표보다
  /// 조금 높게 남는다. 목표 「이하」를 지키는 쪽으로 둔다.
  final double qty;

  const TargetResult({
    required this.holdQty,
    required this.holdAvg,
    required this.price,
    required this.target,
    required this.exactQty,
    required this.qty,
  });

  double get cost => qty * price;
  double get totalQty => holdQty + qty;
  double get totalCost => holdQty * holdAvg + cost;
  double get avg => totalCost / totalQty;

  /// 올림해서 [exactQty]와 달라졌는가. 같으면 「딱 맞는 수량」 줄을 안 쓴다.
  bool get roundedUp => (qty - exactQty).abs() > _eps;
}

/// 부동소수 찌꺼기. `91.99999999` 같은 값을 92로 본다.
const double _eps = 1e-9;

/// 평단가와 수량 중 하나만 들어 있다.
bool _half(double qty, double avg) => (qty > 0) != (avg > 0);

/// 「평단가 계산」.
///
/// 지금 보유는 **둘 다 넣거나 둘 다 비운다** — 처음 사는 종목이면 비운다.
/// 추가 매수는 값이 다 찬 것만 센다(덜 넣은 칸은 없는 것으로).
CalcOutcome<AverageResult> calcAverage({
  required double holdQty,
  required double holdAvg,
  required List<CalcBuy> buys,
}) {
  if (_half(holdQty, holdAvg)) {
    return const CalcOutcome.fail(AvgCalcIssue.holdingHalf);
  }
  final filled = buys.where((b) => b.filled).toList();
  if (filled.isEmpty) return const CalcOutcome.fail(AvgCalcIssue.incomplete);
  final has = holdQty > 0 && holdAvg > 0;
  return CalcOutcome.ok(AverageResult(
    holdQty: has ? holdQty : 0,
    holdAvg: has ? holdAvg : 0,
    buys: filled,
  ));
}

/// 「목표 평단가」.
///
/// 지금 `Q`주를 평단 `A`에 들고 있고 값 `P`에 `x`주를 더 사서 평단을 `T`로
/// 만들려면 `(Q·A + x·P) / (Q + x) = T` → `x = Q·(A − T) / (T − P)`.
/// 물타기 계산이므로 `P < T < A`여야 한다.
CalcOutcome<TargetResult> calcTarget({
  required double holdQty,
  required double holdAvg,
  required double price,
  required double target,
}) {
  if (_half(holdQty, holdAvg)) {
    return const CalcOutcome.fail(AvgCalcIssue.holdingHalf);
  }
  if (holdQty <= 0) return const CalcOutcome.fail(AvgCalcIssue.needHolding);
  if (price <= 0 || target <= 0) {
    return const CalcOutcome.fail(AvgCalcIssue.incomplete);
  }
  if (target >= holdAvg) {
    return const CalcOutcome.fail(AvgCalcIssue.targetNotBelowAvg);
  }
  if (price >= target) {
    return const CalcOutcome.fail(AvgCalcIssue.priceNotBelowTarget);
  }
  final exact = holdQty * (holdAvg - target) / (target - price);
  return CalcOutcome.ok(TargetResult(
    holdQty: holdQty,
    holdAvg: holdAvg,
    price: price,
    target: target,
    exactQty: exact,
    qty: (exact - _eps).ceilToDouble(),
  ));
}
