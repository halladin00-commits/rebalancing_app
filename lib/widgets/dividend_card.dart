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
/// (2026-12-05 사용자 결정). 포트 결산은 종목별, 전체 결산은 포트별
/// 합계다. 세전·수익률 미포함 같은 단서는 제목 옆 물음표 안에 있다.
///
/// 여러 번 받은 종목(월배당을 연간으로 보면 열두 번)은 **한 줄로 묶고**,
/// 그 줄을 누르면 날짜별로 펼친다 (2026-12-06 사용자 결정). 같은 이름이
/// 열 줄 넘게 반복되던 것을 정리했다.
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

  /// 날짜별로 펼쳐 둔 종목 ([DividendLine.itemId])
  final Set<String> openItems;
  final ValueChanged<String>? onToggleItem;

  const DividendCard({
    super.key,
    required this.estimate,
    this.byPortfolio = false,
    required this.expanded,
    required this.onToggle,
    this.openItems = const {},
    this.onToggleItem,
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
              DividendRows(
                estimate: e,
                byPortfolio: byPortfolio,
                openItems: openItems,
                onToggleItem: onToggleItem,
              ),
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

/// 펼친 세부. 포트 결산은 종목별, 전체 결산은 포트별 합계. 큰 것부터.
///
/// 같은 종목을 여러 번 받았으면 한 줄로 묶어 「11회 · 회당 평균」을 쓰고,
/// [openItems]에 든 종목만 그 아래에 날짜별로 한 줄씩 펼친다. 한 번만
/// 받은 종목은 묶을 것이 없으니 날짜 · 1주당 × 수량을 바로 쓴다.
///
/// [maxRows]를 주면(공유 그림) 큰 것만 남기고 나머지는 「그 외 N건 합계」로
/// 묶는다. 펼친 종목의 날짜별 줄도 [capturePayments]개까지만 싣는다.
class DividendRows extends StatelessWidget {
  final DividendEstimate estimate;
  final bool byPortfolio;

  /// 날짜별로 펼친 종목 ([DividendLine.itemId])
  final Set<String> openItems;

  /// 묶은 줄을 눌렀을 때. null이면 못 누른다(공유 그림) — 화살표도 없다.
  final ValueChanged<String>? onToggleItem;

  final int? maxRows;

  /// 공유 그림에 싣는 한 종목의 날짜별 줄 상한. 월배당 1년이 12번이고,
  /// 매주 주는 미국 ETF는 1년에 52번이라 그대로 실으면 그림이 끝이 없다.
  static const capturePayments = 12;

  const DividendRows({
    super.key,
    required this.estimate,
    this.byPortfolio = false,
    this.openItems = const {},
    this.onToggleItem,
    this.maxRows,
  });

  /// 화면에서는 요약 줄 끝에 펼침 화살표가 있다. 아래 줄도 그만큼 비워
  /// 금액 열을 맞춘다 (요약 줄: 간격 4 + 화살표 20).
  static const double _chevronSpace = 24;

  bool get _tappable => onToggleItem != null;

  @override
  Widget build(BuildContext context) {
    final e = estimate;
    final all = byPortfolio && e.byPortfolio.length > 1
        ? [
            for (final p in e.byPortfolio)
              (id: p.id, name: p.name, amount: p.amount, lines: <DividendLine>[])
          ]
        : _groupByItem(e.lines);
    final groups = _keepLargest(all, maxRows, (g) => g.amount);

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final g in groups.shown) ..._group(context, g),
          if (groups.hidden > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  DS.cardPaddingH, 8, DS.cardPaddingH, 8),
              child: _others(context, groups.hidden, groups.hiddenSum),
            ),
        ],
      ),
    );
  }

  /// 종목 하나 = 묶음 하나. 큰 것부터, 같으면 먼저 받은 것부터.
  /// 묶음 안은 [DividendEstimate.lines]의 날짜순 그대로다.
  static List<_Group> _groupByItem(List<DividendLine> lines) {
    final by = <String, List<DividendLine>>{};
    for (final l in lines) {
      by.putIfAbsent(l.itemId, () => []).add(l);
    }
    final out = [
      for (final ls in by.values)
        (
          id: ls.first.itemId,
          name: ls.first.name,
          amount: ls.fold(0.0, (s, l) => s + l.amount),
          lines: ls,
        )
    ];
    out.sort((a, b) {
      final c = b.amount.compareTo(a.amount);
      return c != 0 ? c : a.lines.first.exDate.compareTo(b.lines.first.exDate);
    });
    return out;
  }

  /// [items]가 [max]개를 넘으면 큰 것 [max]개만 **원래 순서대로** 남긴다.
  static ({List<T> shown, int hidden, double hiddenSum}) _keepLargest<T>(
      List<T> items, int? max, double Function(T) size) {
    if (max == null || items.length <= max) {
      return (shown: items, hidden: 0, hiddenSum: 0.0);
    }
    final bySize = [for (var i = 0; i < items.length; i++) i]
      ..sort((a, b) => size(items[b]).compareTo(size(items[a])));
    final keep = bySize.take(max).toSet();
    var sum = 0.0;
    for (var i = 0; i < items.length; i++) {
      if (!keep.contains(i)) sum += size(items[i]);
    }
    return (
      shown: [
        for (var i = 0; i < items.length; i++)
          if (keep.contains(i)) items[i]
      ],
      hidden: items.length - max,
      hiddenSum: sum,
    );
  }

  List<Widget> _group(BuildContext context, _Group g) {
    final l10n = context.l10n;
    final cur = estimate.currency;
    final many = g.lines.length > 1;
    final open = many && openItems.contains(g.id);

    final String? sub = g.lines.isEmpty
        ? null
        : many
            ? l10n.dividendGroupSub(
                g.lines.length, fmtMoney(g.amount / g.lines.length, cur))
            : _lineText(context, g.lines.single);

    Widget row = _row(
      context,
      g.name,
      sub,
      fmtMoney(g.amount, cur),
      chevron: _tappable && many
          ? (open ? Icons.expand_less : Icons.expand_more)
          : null,
    );
    if (_tappable && many) {
      row = Semantics(
        container: true,
        button: true,
        expanded: open,
        child: InkWell(onTap: () => onToggleItem!(g.id), child: row),
      );
    }
    if (!open) return [row];

    final pays = _keepLargest(
        g.lines, maxRows == null ? null : capturePayments, (l) => l.amount);
    return [
      row,
      Padding(
        // 들여 써서 위 종목의 세부임을 보인다. 금액은 위 줄 금액과 같은 열.
        padding: EdgeInsets.fromLTRB(DS.cardPaddingH + 12, 0,
            DS.cardPaddingH + (_tappable ? _chevronSpace : 0), 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final l in pays.shown)
              _payment(context, _lineText(context, l), fmtMoney(l.amount, cur)),
            if (pays.hidden > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _others(context, pays.hidden, pays.hiddenSum),
              ),
          ],
        ),
      ),
    ];
  }

  /// 「10.29 · ₩35 × 7014주」
  String _lineText(BuildContext context, DividendLine l) {
    final l10n = context.l10n;
    return l10n.dividendLine(
        fmtMonthDay(l.exDate, dateLang(context)),
        _fmtPerShare(l.perShare, l.market),
        l10n.sharesCount(l.shares, formatShares(l.shares)));
  }

  Widget _others(BuildContext context, int count, double sum) {
    return Text(
      context.l10n
          .captureOthersSum(count, '+${fmtMoney(sum, estimate.currency)}'),
      style: TextStyle(
          fontSize: DS.caption,
          fontWeight: FontWeight.w600,
          color: context.textTertiary),
    );
  }

  Widget _row(BuildContext context, String name, String? sub, String amount,
      {IconData? chevron}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(DS.cardPaddingH, 8, DS.cardPaddingH, 8),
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
          if (_tappable)
            SizedBox(
              width: _chevronSpace,
              child: chevron == null
                  ? null
                  : Align(
                      alignment: Alignment.centerRight,
                      child: Icon(chevron,
                          size: 20, color: context.textTertiary),
                    ),
            ),
        ],
      ),
    );
  }

  /// 펼친 날짜별 한 줄. 종목 이름은 위에 한 번만 있으니 되풀이하지 않는다.
  Widget _payment(BuildContext context, String text, String amount) {
    final style = TextStyle(
        fontSize: DS.body,
        fontWeight: FontWeight.w500,
        color: context.textSecondary,
        fontFeatures: const [FontFeature.tabularFigures()]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          ),
          const SizedBox(width: 10),
          Text(amount, style: style.copyWith(fontWeight: FontWeight.w600)),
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

/// 세부의 한 줄 묶음. 포트별 합계 줄은 [lines]가 비어 있다.
typedef _Group = ({
  String id,
  String name,
  double amount,
  List<DividendLine> lines,
});
