import 'package:flutter/material.dart';

import '../main.dart';
import '../services/dividend_service.dart';
import '../theme/design_system.dart';
import '../utils/date_label.dart';
import '../utils/money_format.dart';
import '../utils/share_format.dart';

/// 결산 화면의 「배당 · 세전 추정」 한 장.
///
/// 평소에는 **총액 한 줄**이고, 누르면 세부가 아래로 펼쳐진다
/// (2026-12-05 사용자 결정). 포트 결산은 배당 한 건씩, 전체 결산은 포트별
/// 합계다. 수익률에는 넣지 않는다 — 설명은 펼친 안쪽 맨 아래에 있다.
///
/// 배당이 하나도 없으면 아무것도 그리지 않는다. 배당을 안 주는 종목만
/// 가진 사람에게 빈 카드는 소음이다.
class DividendCard extends StatefulWidget {
  final DividendEstimate? estimate;

  /// 전체 결산이면 포트별 합계를 줄로 쓴다
  final bool byPortfolio;

  const DividendCard({super.key, required this.estimate, this.byPortfolio = false});

  @override
  State<DividendCard> createState() => _DividendCardState();
}

class _DividendCardState extends State<DividendCard> {
  bool _expanded = false;

  @override
  void didUpdateWidget(DividendCard old) {
    super.didUpdateWidget(old);
    // 다른 기간으로 넘어가면 접은 상태로 돌아간다
    if (!identical(old.estimate, widget.estimate)) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.estimate;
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
              expanded: _expanded,
              child: InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                child: DividendSummary(estimate: e, expanded: _expanded),
              ),
            ),
            if (_expanded) ...[
              Divider(height: 1, color: context.dividerColor),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    DS.cardPaddingH, 4, DS.cardPaddingH, 0),
                child: Column(children: _rows(context, e)),
              ),
              _infoLink(context),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _rows(BuildContext context, DividendEstimate e) {
    if (widget.byPortfolio && e.byPortfolio.length > 1) {
      return [
        for (final p in e.byPortfolio)
          _row(context, p.name, null, fmtMoney(p.amount, e.currency)),
      ];
    }
    final l10n = context.l10n;
    final lang = dateLang(context);
    return [
      for (final l in e.lines)
        _row(
          context,
          l.name,
          l10n.dividendLine(
              fmtMonthDay(l.exDate, lang),
              _fmtPerShare(l.perShare, l.market),
              l10n.sharesCount(l.shares, formatShares(l.shares))),
          fmtMoney(l.amount, e.currency),
        ),
    ];
  }

  Widget _infoLink(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: DS.cardPaddingH),
          foregroundColor: context.textTertiary,
        ),
        onPressed: () => _showInfo(context),
        icon: const Icon(Icons.help_outline, size: 15),
        label: Text(
          context.l10n.dividendNote,
          style:
              const TextStyle(fontSize: DS.body, fontWeight: FontWeight.w600),
        ),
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

/// 「배당 · 세전 추정   +₩123,456」 한 줄. **화면과 공유 그림이 같이 쓴다.**
///
/// 배당 기록을 못 받은 종목이 있으면 총액이 모자란 값이므로, 접혀 있어도
/// 그림에서도 그 사실을 밑에 적는다.
class DividendSummary extends StatelessWidget {
  final DividendEstimate estimate;

  /// 펼침 화살표. null이면 안 그린다 — 그림에서는 못 누른다.
  final bool? expanded;

  const DividendSummary({super.key, required this.estimate, this.expanded});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final e = estimate;
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: DS.cardPaddingH, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.dividendTitle,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: context.textPrimary),
                ),
              ),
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
          if (e.failed > 0) ...[
            const SizedBox(height: 4),
            Text(
              l10n.dividendFailed(e.failed),
              style: TextStyle(
                  fontSize: DS.body,
                  fontWeight: FontWeight.w600,
                  color: context.warningText),
            ),
          ],
        ],
      ),
    );
  }
}
