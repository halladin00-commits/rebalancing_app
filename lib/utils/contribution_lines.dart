import '../models/portfolio.dart';
import '../services/settlement_service.dart';
import '../widgets/settlement_capture_card.dart';

/// 결산 기여 한 줄 — [groupId]가 있으면 묶음 머리줄(누르면 펼침).
typedef ContributionLine = ({CaptureRow line, String? groupId});

/// 지금 묶여 있는 종목인지 — 결산 뒤에 지운 종목은 묶지 않은 줄로.
String? _groupIdOf(Portfolio pf, String itemId) {
  for (final i in pf.items) {
    if (i.id == itemId) return pf.groupOf(i)?.id;
  }
  return null;
}

/// 묶음 줄로 보일 것이 있는가 — 묶인 종목이 이 기간 기여에 하나라도 있으면.
bool hasGroupContributions(Portfolio pf, SettlementResult r) =>
    pf.hasGroups &&
    r.contributions.any((c) => _groupIdOf(pf, c.itemId) != null);

/// 결산 기여 줄 — **화면과 그림이 같이 쓴다.**
///
/// 묶음이 없으면 지금처럼 종목 줄만(기여 큰 순). 묶음이 있으면 묶음
/// 머리줄(종목 합계)과 묶지 않은 종목을 **기여 큰 순**으로 — 결산은 무엇이
/// 벌고 잃었는지의 순위라 트리 순서가 아니라 기여 순이다. [open]에 든 묶음은
/// 그 아래에 종목을 기여 큰 순으로. [collapseAll]이면 묶음 안은 안 싣는다.
///
/// 막대 분모([sumAbs])는 종목 손익 절댓값의 합 그대로다 — 묶음 줄도 같은 잣대.
List<ContributionLine> contributionLines(
  Portfolio pf,
  SettlementResult r, {
  required double sumAbs,
  Set<String> open = const {},
  bool collapseAll = false,
}) {
  double share(double abs) => sumAbs > 0 ? abs.abs() / sumAbs : 0.0;
  CaptureRow itemLine(SettlementItemContribution c, {bool member = false}) =>
      CaptureRow(
        name: c.name,
        absoluteReturn: c.itemAbsoluteReturn,
        returnRate: c.itemReturnPct,
        rateAvailable: true,
        startValue: c.startValue,
        endValue: c.endValue,
        share: share(c.itemAbsoluteReturn),
        contribution: c.contribution,
        member: member,
      );

  if (!hasGroupContributions(pf, r)) {
    return [for (final c in r.contributions) (line: itemLine(c), groupId: null)];
  }

  // r.contributions는 이미 기여 큰 순이다 — 묶음 안도 그 순서 그대로
  final byGroup = <String, List<SettlementItemContribution>>{};
  final top = <({double contribution, ContributionLine line})>[];
  for (final c in r.contributions) {
    final gid = _groupIdOf(pf, c.itemId);
    if (gid == null) {
      top.add((contribution: c.contribution, line: (line: itemLine(c), groupId: null)));
    } else {
      (byGroup[gid] ??= []).add(c);
    }
  }
  for (final e in byGroup.entries) {
    final g = pf.groupById(e.key)!;
    final sum = SettlementService.groupTotals(pf, r, e.value);
    top.add((
      contribution: sum.contribution,
      line: (
        line: CaptureRow(
          name: g.name,
          absoluteReturn: sum.absoluteReturn,
          returnRate: sum.returnRate,
          rateAvailable: sum.rateAvailable,
          startValue: sum.startValue,
          endValue: sum.endValue,
          share: share(sum.absoluteReturn),
          contribution: sum.contribution,
          expanded: !collapseAll && open.contains(e.key),
        ),
        groupId: e.key,
      ),
    ));
  }
  top.sort((a, b) => b.contribution.compareTo(a.contribution));

  return [
    for (final t in top) ...[
      t.line,
      if (t.line.groupId != null && t.line.line.expanded == true)
        for (final c in byGroup[t.line.groupId]!)
          (line: itemLine(c, member: true), groupId: null),
    ],
  ];
}
