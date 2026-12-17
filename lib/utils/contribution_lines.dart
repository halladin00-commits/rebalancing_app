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
/// 「기여 N%」의 분모는 **맨 윗줄들**(묶음 · 묶지 않은 종목) 손익 절댓값의
/// 합이다 — 보이는 맨 윗줄을 더하면 100%가 된다(전체 결산의 포트별 기여와
/// 같은 규칙). 종목 절댓값 합을 쓰면 묶음 안에서 번 것과 잃은 것이 상쇄돼
/// 합이 96%처럼 모자랐다. 펼친 종목도 같은 분모다 — 한 목록 안의 막대는 한
/// 잣대로 잰다. 묶음이 없으면 종목 절댓값 합 그대로(예전과 같다).
List<ContributionLine> contributionLines(
  Portfolio pf,
  SettlementResult r, {
  Set<String> open = const {},
  bool collapseAll = false,
}) {
  var sumAbs = 0.0;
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
    sumAbs = r.contributions
        .fold(0.0, (s, c) => s + c.itemAbsoluteReturn.abs());
    return [for (final c in r.contributions) (line: itemLine(c), groupId: null)];
  }

  // r.contributions는 이미 기여 큰 순이다 — 묶음 안도 그 순서 그대로
  final byGroup = <String, List<SettlementItemContribution>>{};
  final loose = <SettlementItemContribution>[];
  for (final c in r.contributions) {
    final gid = _groupIdOf(pf, c.itemId);
    if (gid == null) {
      loose.add(c);
    } else {
      (byGroup[gid] ??= []).add(c);
    }
  }
  final sums = {
    for (final e in byGroup.entries)
      e.key: SettlementService.groupTotals(pf, r, e.value),
  };
  // 분모를 먼저 — 줄을 만들 때 막대 길이가 정해진다
  sumAbs = loose.fold(0.0, (s, c) => s + c.itemAbsoluteReturn.abs()) +
      sums.values.fold(0.0, (s, t) => s + t.absoluteReturn.abs());

  final top = <({double contribution, ContributionLine line})>[
    for (final c in loose)
      (contribution: c.contribution, line: (line: itemLine(c), groupId: null)),
  ];
  for (final e in byGroup.entries) {
    final g = pf.groupById(e.key)!;
    final sum = sums[e.key]!;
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
