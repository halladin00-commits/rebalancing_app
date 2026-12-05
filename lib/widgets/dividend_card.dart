import 'package:flutter/material.dart';

import '../main.dart';
import '../services/dividend_service.dart';
import '../theme/design_system.dart';
import '../utils/date_label.dart';
import '../utils/money_format.dart';
import '../utils/share_format.dart';

/// 결산 화면의 「배당(추정)」 한 장.
///
/// 평소에는 **총액 한 줄**이고, 누르면 세부가 아래로 펼쳐진다
/// (2026-12-05 사용자 결정). 포트 결산은 배당 한 건씩, 전체 결산은 포트별
/// 합계다. 세전·수익률 미포함 같은 단서는 제목 옆 물음표 안에 있다.
///
/// 펼침 상태는 **화면이 들고 있다** — 펼친 채로 내보내면 공유 그림에도
/// 세부가 들어간다. 보이는 대로 나간다.
///
/// 배당이 하나도 없으면 아무것도 그리지 않는다. 배당을 안 주는 종목만
/// 가진 사람에게 빈 카드는 소음이다.
class DividendCard extends StatelessWidget {
  final DividendEstimate? estimate;

  /// 전체 결산이면 포트별 합계를 줄로 쓴다
  final bool byPortfolio;

  final bool expanded;
  final VoidCallback onToggle;

  const DividendCard({
    super.key,
    required this.estimate,
    this.byPortfolio = false,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final e = estimate;
    if (e == null || e.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: context.cardBg,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DS.cardRadius),
          side: BorderSide(color: context.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              button: true,
              expanded: expanded,
              child: InkWell(
                onTap: onToggle,
                child: DividendSummary(
                  estimate: e,
                  expanded: expanded,
                  onInfo: () => _showInfo(context),
                ),
              ),
            ),
            if (expanded) ...[
              Divider(height: 1, color: context.dividerColor),
              DividendRows(estimate: e, byPortfolio: byPortfolio),
            ],
          ],
        ),
      ),
    );
  }

  void _showInfo(BuildContext context) {
    final l10n = context.l10n;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.dividendInfoTitle),
        content: SingleChildScrollView(child: Text(l10n.dividendInfoBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
          ),
        ],
      ),
    );
  }
}

/// 「배당(추정) ⓘ   +₩123,456 ⌄」 한 줄. **화면과 공유 그림이 같이 쓴다.**
///
/// 배당 기록을 못 받은 종목이 있으면 총액이 모자란 값이므로, 접혀 있어도
/// 그림에서도 그 사실을 밑에 적는다.
class DividendSummary extends StatelessWidget {
  final DividendEstimate estimate;

  /// 펼침 화살표. null이면 안 그린다 — 그림에서는 못 누른다.
  final bool? expanded;

  /// 물음표. null이면 안 그린다 — 그림에서는 못 누른다.
  final VoidCallback? onInfo;

  const DividendSummary(
      {super.key, required this.estimate, this.expanded, this.onInfo});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final e = estimate;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          DS.cardPaddingH, onInfo != null ? 4 : 13, DS.cardPaddingH,
          onInfo != null ? 4 : 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                l10n.dividendTitle,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: context.textPrimary),
              ),
              if (onInfo != null)
                IconButton(
                  tooltip: l10n.a11yDividendInfo,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.help_outline,
                      size: 16, color: context.textTertiary),
                  onPressed: onInfo,
                ),
              const Spacer(),
              const SizedBox(width: 8),
              Text(
                '+${fmtMoney(e.total, e.currency)}',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: context.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()]),
              ),
              if (expanded != null) ...[
                const SizedBox(width: 4),
                Icon(expanded! ? Icons.expand_less : Icons.expand_more,
                    size: 20, color: context.textTertiary),
              ],
            ],
          ),
          if (e.failed > 0)
            Padding(
              padding: EdgeInsets.only(top: 4, bottom: onInfo != null ? 8 : 0),
              child: Text(
                l10n.dividendFailed(e.failed),
                style: TextStyle(
                    fontSize: DS.body,
                    fontWeight: FontWeight.w600,
                    color: context.warningText),
              ),
            ),
        ],
      ),
    );
  }
}

/// 펼친 세부. 포트 결산은 배당 한 건씩, 전체 결산은 포트별 합계.
///
/// [maxRows]를 주면(공유 그림) 큰 것만 남기고 나머지는 「그 외 N건 합계」로
/// 묶는다 — 연간 결산에 매달 나오는 ETF가 여럿이면 그림이 끝없이 길어진다.
/// 남긴 줄은 원래 순서(날짜순) 그대로다.
class DividendRows extends StatelessWidget {
  final DividendEstimate estimate;
  final bool byPortfolio;
  final int? maxRows;

  const DividendRows(
      {super.key,
      required this.estimate,
      this.byPortfolio = false,
      this.maxRows});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lang = dateLang(context);
    final e = estimate;

    final all = <({String name, String? sub, double amount})>[
      if (byPortfolio && e.byPortfolio.length > 1)
        for (final p in e.byPortfolio)
          (name: p.name, sub: null, amount: p.amount)
      else
        for (final l in e.lines)
          (
            name: l.name,
            sub: l10n.dividendLine(
                fmtMonthDay(l.exDate, lang),
                _fmtPerShare(l.perShare, l.market),
                l10n.sharesCount(l.shares, formatShares(l.shares))),
            amount: l.amount,
          ),
    ];

    var shown = all;
    var hidden = 0;
    var hiddenSum = 0.0;
    final max = maxRows;
    if (max != null && all.length > max) {
      final bySize = [for (var i = 0; i < all.length; i++) i]
        ..sort((a, b) => all[b].amount.compareTo(all[a].amount));
      final keep = bySize.take(max).toSet();
      shown = [
        for (var i = 0; i < all.length; i++)
          if (keep.contains(i)) all[i]
      ];
      hidden = all.length - max;
      for (var i = 0; i < all.length; i++) {
        if (!keep.contains(i)) hiddenSum += all[i].amount;
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(DS.cardPaddingH, 4, DS.cardPaddingH, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in shown)
            _row(context, r.name, r.sub, fmtMoney(r.amount, e.currency)),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                l10n.captureOthersSum(
                    hidden, '+${fmtMoney(hiddenSum, e.currency)}'),
                style: TextStyle(
                    fontSize: DS.caption,
                    fontWeight: FontWeight.w600,
                    color: context.textTertiary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String name, String? sub, String amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: context.textPrimary),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: DS.body,
                        fontWeight: FontWeight.w500,
                        color: context.textSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            amount,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: context.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
    );
  }

  /// 1주당 배당. 미국 배당은 센트 아래까지 오므로(0.267달러) 두 자리로
  /// 자르면 곱이 안 맞아 보인다 — 넷째 자리까지, 끝의 0은 뗀다.
  static String _fmtPerShare(double v, String market) {
    if (market != 'US') return fmtPrice(v, market);
    var s = v.toStringAsFixed(4);
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = '${s}00';
    final dot = s.indexOf('.');
    if (s.length - dot - 1 < 2) s = s.padRight(dot + 3, '0');
    return '\$$s';
  }
}
