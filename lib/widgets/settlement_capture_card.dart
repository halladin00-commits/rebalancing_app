import 'package:flutter/material.dart';

import 'settlement_header.dart';

import '../services/dividend_service.dart';
import '../main.dart';
import '../models/portfolio.dart';
import '../theme/design_system.dart';
import '../utils/money_format.dart';
import 'settlement_chart.dart';

import '../services/settlement_service.dart';
import 'app_logo.dart';
import 'dividend_card.dart';
import 'excluded_banner.dart';
import 'list_card.dart';
import 'contribution_row.dart';

/// 기여 한 줄. 포트별이든 종목별이든 같은 모양으로 그린다.
class CaptureRow {
  final String name;
  final double absoluteReturn;
  final double returnRate;
  final bool rateAvailable;
  final double startValue;
  final double endValue;

  /// 기간 손익 전체에서 이 줄이 차지하는 몫 (0~1). 막대 길이.
  ///
  /// **예전에는 이 값이 없었다.** 그래서 캡처에만 막대와 「기여 86%」가
  /// 통째로 빠져, 화면과 그림이 달랐다.
  final double share;

  /// 포트 수익률에 보탠 값 (%p).
  final double contribution;

  /// 묶음 머리줄이면 펼쳤는지(화면과 같은 화살표), 종목 줄이면 null.
  final bool? expanded;

  /// 묶음 안 종목 줄 — 들여 쓴다.
  final bool member;

  const CaptureRow({
    required this.name,
    required this.absoluteReturn,
    required this.returnRate,
    required this.rateAvailable,
    required this.startValue,
    required this.endValue,
    required this.share,
    required this.contribution,
    this.expanded,
    this.member = false,
  });
}

/// 그림 한 장에 싣는 기여 줄 수. 스무 줄이면 그림 세로가 가로의 여섯 배쯤이다.
const captureMaxRows = 20;

/// 그림에 실을 줄을 고른다 — 넘치면 **금액이 작은 줄부터** 뺀다.
///
/// 예전에는 앞에서 여덟 줄만 남겼다. 종목별 기여는 번 순서로 늘어서 있어서
/// 잘리는 것이 늘 **가장 많이 잃은 종목**이었다 — 10종목 ISA에서 손실 1·2위
/// (합쳐 −23만 원)가 그림에서 사라지고, 그림 속 금액을 더해도 맨 위 손익과
/// 맞지 않았다. 번 쪽이든 잃은 쪽이든 큰 것은 남기고, 뺀 줄은 합계로 적는다.
///
/// 남긴 줄의 순서는 받은 그대로다.
({List<CaptureRow> rows, int hidden, double hiddenSum}) fitCaptureRows(
    List<CaptureRow> all,
    {int max = captureMaxRows}) {
  if (all.length <= max) return (rows: all, hidden: 0, hiddenSum: 0.0);
  final bySize = [for (var i = 0; i < all.length; i++) i]
    ..sort((a, b) =>
        all[b].absoluteReturn.abs().compareTo(all[a].absoluteReturn.abs()));
  final keep = bySize.take(max).toSet();
  var sum = 0.0;
  for (var i = 0; i < all.length; i++) {
    if (!keep.contains(i)) sum += all[i].absoluteReturn;
  }
  return (
    rows: [
      for (var i = 0; i < all.length; i++)
        if (keep.contains(i)) all[i]
    ],
    hidden: all.length - max,
    hiddenSum: sum,
  );
}

/// 저장·공유할 결산 이미지.
///
/// 화면과 **같은 것을 보여준다.** 예전에는 손익 하나와 종목 이름·금액만 담아,
/// 공유한 그림이 앱에서 보던 화면과 아예 달랐다. 수익률도 없고 얼마에서
/// 얼마가 됐는지도 없어 받은 사람이 크기를 가늠할 수 없었다.
///
/// 광고와 탭바만 뺀다 — 그건 화면의 것이지 결산의 것이 아니다.
class SettlementCaptureCard extends StatelessWidget {
  /// `📈 위탁계좌` 또는 `전체 결산`.
  final String title;

  /// `9월` — 화면 머리글이 「$periodLabel 손익 · $rangeLabel」로 조립한다.
  final String periodLabel;

  /// `9.01 – 9.30`.
  final String rangeLabel;

  final double? absoluteReturn;
  final double returnRate;
  final bool rateAvailable;
  final double startValue;
  final double endValue;
  final double netCashFlow;
  final bool inProgress;
  final String currency;

  /// 기여 목록 제목 — `포트별 기여` / `종목별 기여`.
  final String rowsTitle;

  /// 구역 제목 오른쪽의 보조 설명 (`수수료 전 값`처럼).
  ///
  /// **화면에는 있는데 그림에만 없던 것**이다. 「수수료 전 값」이 빠지면
  /// 그림을 보는 사람은 수수료가 반영된 값으로 읽는다.
  final String? rowsNote;

  /// 결산에서 빠진 종목. 비어 있으면 띠를 안 그린다.
  ///
  /// **그림에 꼭 들어가야 한다.** 결산 숫자가 일부 종목을 빼고 낸 값인데
  /// 그 사실이 그림에 없으면, 받아 본 사람은 **틀린 숫자를 맞는 줄 알고**
  /// 본다. 화면에는 띠가 있었는데 그림에만 없었다.
  final List<PortfolioItem> excludedItems;

  /// 빠진 종목의 평가액 합계 (서식 입힌 문자열).
  final String excludedAmount;

  /// 배당 추정. 없거나 비었으면 안 그린다. 화면의 접힌 카드와 같은 한 줄이다.
  final DividendEstimate? dividend;

  /// 화면에서 배당 카드를 펼쳐 둔 채 내보냈으면 세부도 싣는다.
  final bool dividendDetails;
  final bool dividendByPortfolio;

  /// 화면에서 날짜별로 펼쳐 둔 종목. 그림에도 펼친 채로 싣는다.
  final Set<String> dividendOpenItems;

  /// 기여 줄 **전부.** 자르지 말고 넘긴다 — 넘치면 이 카드가
  /// [fitCaptureRows]로 고르고, 뺀 줄의 수와 합계를 마지막에 적는다.
  final List<CaptureRow> rows;

  /// 화면에 있는 막대그래프. 없으면 그리지 않는다.
  ///
  /// 화면의 절반을 차지하는 요소라 빠지면 다른 그림이 된다 —
  /// 「이번 달 얼마」만 남고 「지난 달들과 견주면 어떤가」가 사라진다.
  final List<SettlementBar> bars;
  final PeriodKey? selectedBar;
  final bool showYearBoundary;

  /// 차트 카드 위에 적는 기간 (`2026.09.01 – 09.30`).
  final String chartRangeLabel;

  // ── 아래 셋은 **반드시 밖에서 받는다** ──
  //
  // 이 카드는 `captureFromWidget`이 만드는 **딴 트리**에서 그려진다. 거기에는
  // Provider도 Localizations도 조상으로 없어서, 안에서 찾으면 빌드가 터지고
  // 릴리즈 빌드에서는 그냥 **회색 사각형**이 저장된다(실제로 그렇게 나왔다).
  final bool isKo;

  /// 기여 목록(**밝은 카드 위**)에 쓰는 손익색.
  final Color positiveColor;
  final Color negativeColor;

  /// 머리글(**딥그린 위**)에 쓰는 손익색 묶음.
  ///
  /// 위 둘과 다른 색이다 — 밝은 바탕용 진한 색을 딥그린에 쓰면 대비가
  /// 무너진다. 실제로 그렇게 나가 있었다.
  final PnlColorNotifier pnlColors;

  const SettlementCaptureCard({
    super.key,
    required this.title,
    required this.periodLabel,
    required this.rangeLabel,
    required this.absoluteReturn,
    required this.returnRate,
    required this.rateAvailable,
    required this.startValue,
    required this.endValue,
    required this.netCashFlow,
    required this.inProgress,
    required this.currency,
    required this.rowsTitle,
    this.rowsNote,
    this.excludedItems = const [],
    this.excludedAmount = '',
    this.dividend,
    this.dividendDetails = false,
    this.dividendByPortfolio = false,
    this.dividendOpenItems = const {},
    this.bars = const [],
    this.selectedBar,
    this.showYearBoundary = false,
    this.chartRangeLabel = '',
    required this.rows,
    required this.isKo,
    required this.positiveColor,
    required this.negativeColor,
    required this.pnlColors,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 380,
      color: context.scaffoldBg,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // ── 딥그린 헤더 (화면과 같은 블록) ──
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: context.appBarBg,
            borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(DS.headerRadius)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: Colors.white),
                    overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 10),
              const AppLogo(iconSize: 18, textColor: Colors.white),
            ]),
            const SizedBox(height: 14),
            // **화면과 같은 위젯을 쓴다.**
            //
            // 예전에는 여기에 같은 머리글을 손으로 옮겨 적었다. 그 사이
            // 조용히 갈라져서, 캡처만 **밝은 바탕용 손익색**을 딥그린 위에
            // 쓰고(대비가 무너진다) 금액 크기·자간·「수익률」 라벨 색까지
            // 달라졌다. 나란히 놓고 볼 일이 없어 사용자가 지적할 때까지
            // 몰랐다 — 이 앱에서 네 번째다.
            //
            // 색은 넘겨받는다. 캡처는 Provider가 없는 딴 트리에서 그려진다.
            SettlementHeaderBody(
              periodLabel: periodLabel,
              rangeLabel: rangeLabel,
              absoluteReturn: absoluteReturn,
              returnRate: returnRate,
              rateAvailable: rateAvailable,
              startValue: startValue,
              endValue: endValue,
              netCashFlow: netCashFlow,
              partial: false,
              inProgress: inProgress,
              currency: currency,
              pnlColors: pnlColors,
            ),
          ]),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // ── 막대그래프 (화면의 카드와 같은 모양) ──
            if (bars.isNotEmpty && selectedBar != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                decoration: BoxDecoration(
                  color: context.cardBg,
                  borderRadius: BorderRadius.circular(DS.cardRadius),
                  border: Border.all(color: context.cardBorder),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(chartRangeLabel,
                          style: TextStyle(
                              fontSize: DS.sectionTitle,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              color: context.textPrimary)),
                      const SizedBox(height: 10),
                      SettlementChart(
                        bars: bars,
                        selected: selectedBar!,
                        onSelect: (_) {},
                        showYearBoundary: showYearBoundary,
                      ),
                    ]),
              ),
              const SizedBox(height: 14),
            ],

            // ── 결산에서 빠진 종목 ──
            if (excludedItems.isNotEmpty) ...[
              // 누르는 링크는 뺀다 — 그림에서는 못 누른다
              ExcludedBanner(items: excludedItems, amountText: excludedAmount),
              const SizedBox(height: 14),
            ],

            // ── 배당 (화면의 접힌 카드와 같은 줄) ──
            if (dividend != null && !dividend!.isEmpty) ...[
              Container(
                decoration: BoxDecoration(
                  color: context.cardBg,
                  borderRadius: BorderRadius.circular(DS.cardRadius),
                  border: Border.all(color: context.cardBorder),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DividendSummary(estimate: dividend!),
                      if (dividendDetails) ...[
                        Divider(height: 1, color: context.dividerColor),
                        DividendRows(
                            estimate: dividend!,
                            byPortfolio: dividendByPortfolio,
                            openItems: dividendOpenItems,
                            maxRows: 6),
                      ],
                    ]),
              ),
              const SizedBox(height: 14),
            ],

            // ── 기여 ──
            if (rows.isNotEmpty) ...[
              // 화면이 쓰는 구역 제목 위젯 그대로
              SectionTitle(title: rowsTitle, trailing: rowsNote),
              const SizedBox(height: 9),
              Container(
                decoration: BoxDecoration(
                  color: context.cardBg,
                  borderRadius: BorderRadius.circular(DS.cardRadius),
                  border: Border.all(color: context.cardBorder),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: DS.cardPaddingH),
                child: Builder(builder: (context) {
                  final fit = fitCaptureRows(rows);
                  return Column(children: [
                    for (var i = 0; i < fit.rows.length; i++)
                      _row(context, fit.rows[i],
                          isLast:
                              fit.hidden == 0 && i == fit.rows.length - 1),
                    if (fit.hidden > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        child: Text(
                          context.l10n.captureOthersSum(
                              fit.hidden,
                              '${fit.hiddenSum >= 0 ? '+' : '−'}'
                              '${fmtMoney(fit.hiddenSum.abs(), currency)}'),
                          style: TextStyle(
                              fontSize: DS.caption,
                              fontWeight: FontWeight.w600,
                              color: context.textTertiary),
                        ),
                      ),
                  ]);
                }),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  /// **화면이 쓰는 위젯을 그대로 부른다.** 여기서 따로 그리면 또 어긋난다.
  Widget _row(BuildContext context, CaptureRow r, {required bool isLast}) {
    return ContributionRow(
      name: r.name,
      absoluteReturn: r.absoluteReturn,
      returnRate: r.returnRate,
      rateAvailable: r.rateAvailable,
      startValue: r.startValue,
      endValue: r.endValue,
      share: r.share,
      contribution: r.contribution,
      currency: currency,
      isKo: isKo,
      positiveColor: positiveColor,
      negativeColor: negativeColor,
      isLast: isLast,
      expanded: r.expanded,
      member: r.member,
      // onTap 없음 — 그림에서는 못 누르니 화살표를 두면 거짓말이 된다
    );
  }
}
