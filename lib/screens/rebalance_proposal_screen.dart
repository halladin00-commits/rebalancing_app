import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:flutter/material.dart';
import '../utils/widget_capture.dart';
import '../widgets/app_menu.dart';
import '../widgets/capture_frame.dart';
import '../widgets/money_line.dart';
import '../widgets/word_text.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../main.dart';
import '../utils/josa.dart';
import '../utils/money_format.dart';
import '../models/portfolio.dart';
import '../theme/design_system.dart';
import '../utils/rebalancer.dart';
import '../utils/share_format.dart';
import 'bulk_transaction_screen.dart';

/// 예수금 칸의 한 줄. 색이 null이면 본문색.
typedef _LedgerLine = ({String label, String value, Color? color});

/// 조정 제안 (시안 v20a·v20b).
///
/// 이 화면은 **주문을 내지 않는다.** 무엇을 얼마나 사고팔면 목표에 닿는지 보여주고,
/// 실제 체결 후 거래 내역으로 기록하게 한다.
///
/// 시안과 다른 점 하나 — 시안은 추가 입금액을 세그먼트로만 나눠 두었지만,
/// 금액을 받을 곳이 있어야 계산이 되므로 `추가 입금으로` 모드에서 입력칸을 펼친다.
class RebalanceProposalScreen extends StatefulWidget {
  final String portfolioId;
  const RebalanceProposalScreen({super.key, required this.portfolioId});

  @override
  State<RebalanceProposalScreen> createState() =>
      _RebalanceProposalScreenState();
}

class _RebalanceProposalScreenState extends State<RebalanceProposalScreen> {
  late final TextEditingController _investCtl;

  /// 체크를 끈 종목. 이 종목들은 건드리지 않고 나머지만 다시 맞춘다 (시안 v20).
  final _excluded = <String>{};

  /// 뺀 종목의 몫을 나머지 종목에 나눠줄지 (시안 v20b).
  ///
  /// **켜는 것이 기본이다.** 끄면 뺀 종목이 붙잡은 돈까지 다시 쓰려 들어
  /// 낼 수 없는 계획이 나올 수 있다. 그래도 고를 수 있게 둔 건, 남는 돈을
  /// 정말 예수금으로 두고 싶은 경우가 있기 때문이다.
  bool _redistribute = true; // ignore: prefer_final_fields

  @override
  void initState() {
    super.initState();
    final pf = context.read<PortfolioProvider>().getPortfolio(widget.portfolioId);
    final add = pf?.additionalInvestment ?? 0;
    _investCtl =
        TextEditingController(text: add == 0 ? '' : add.toStringAsFixed(0));
    // 지난번에 넣어 둔 입금액이 있으면 그 모드로 연다
    _addMode = add != 0;
  }

  @override
  void dispose() {
    _investCtl.dispose();
    super.dispose();
  }

  /// `추가 입금으로` 모드인가.
  ///
  /// 예전에는 입력칸에 글자가 있는지로 판단했는데, **입력칸 자체가 이
  /// 모드에서만 나타난다.** 그래서 켤 방법이 없었다 — 눌러도 글자가
  /// 없으니 안 켜지고, 안 켜지니 입력칸이 안 나온다.
  bool _addMode = false;

  bool _capturing = false;

  // ── 서식 ──


  String _pct(double n) => '${n.toStringAsFixed(2)}%';
  String _pp(double n) =>
      fmtPp(n, Localizations.localeOf(context).languageCode == 'ko');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Consumer<PortfolioProvider>(
      builder: (context, provider, _) {
        final pf = provider.getPortfolio(widget.portfolioId);
        if (pf == null) {
          return Scaffold(body: Center(child: Text(l10n.portfolioNotFound)));
        }
        final rb = Rebalancer.calculate(pf,
            excludeIds: _excluded, redistributeExcluded: _redistribute);

        // 뺀 것이 있으면 빼기 전 계획과 견줘 어떤 줄이 다시 계산됐는지 보인다.
        Map<String, double>? baseDeltas;
        if (_excluded.isNotEmpty) {
          final base = Rebalancer.calculate(pf);
          if (base != null) {
            baseDeltas = {for (final b in base.results) b.id: b.delta};
          }
        }
        final trades = rb == null
            ? <RebalanceItemResult>[]
            : rb.results.where((r) => !r.isCash && r.delta != 0).toList();

        // 체크를 끈 종목은 delta가 0이 되어 trades에서 빠진다. 목록에서까지 없어지면
        // 다시 켤 수가 없으므로 회색으로 남겨 두되, **원래 자리에** 남긴다.
        // 맨 뒤로 보내면 방금 누른 행이 화면 밖으로 밀려 사라진 것과 같아진다.
        final shown = rb == null
            ? <RebalanceItemResult>[]
            : rb.results
                .where((r) =>
                    !r.isCash && (r.delta != 0 || _excluded.contains(r.id)))
                .toList();

        return Scaffold(
          backgroundColor: context.scaffoldBg,
          body: Column(
            children: [
              _buildHeader(context, pf, trades),
              Expanded(
                child: rb == null
                    ? _buildCannotCalculate(context, pf)
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),
                        children: [
                          _buildModeSegment(context, pf),
                          const SizedBox(height: 9),
                          _buildFractionalSwitch(context, pf),
                          const SizedBox(height: 9),
                          if (shown.isEmpty)
                            _buildNothingToDo(context)
                          else ...[
                            // 이렇게 되고 → 이걸 주문하고 → 돈은 이만큼.
                            // 예전에는 거래 대금이 주문 목록보다 위에 있어,
                            // 정작 보러 온 수량이 아래로 밀려 있었다.
                            _buildHeadline(context, pf, rb, trades),
                            const SizedBox(height: 9),
                            ...?_buildSpreadChoice(context, pf, rb, baseDeltas),
                            _buildSectionTitle(context, trades.length),
                            const SizedBox(height: 7),
                            _buildProposalCard(
                                context, pf, rb, shown, baseDeltas),
                            if (pf.hasGroups) _buildGroupNote(context),
                            const SizedBox(height: 9),
                            ...?_buildCashLedger(context, pf, rb, trades),
                            ...?_buildOrderNote(context, pf, trades),
                            _buildRoundingNote(context, pf, rb, trades),
                          ],
                          const SizedBox(height: 9),
                          _buildDisclaimer(context),
                        ],
                      ),
              ),
              if (trades.isNotEmpty) _buildCta(context, pf, rb!, trades),
            ],
          ),
        );
      },
    );
  }

  // ── 헤더 (라운드 없는 딥그린 · 제목 + 부제) ──

  Widget _buildHeader(
      BuildContext context, Portfolio pf, List<RebalanceItemResult> trades) {
    final l10n = context.l10n;
    // 시안 v20a/v20b — 뺀 것이 없으면 몇 종목을 함께 다루는지,
    // 빼둔 것이 있으면 몇 건을 하고 몇 건을 빼는지 보여준다.
    final subtitle = _excluded.isEmpty
        ? l10n.driftedTogether(trades.length)
        : l10n.selectedExcluded(trades.length, _excluded.length);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: ColoredBox(
        color: context.appBarBg,
        child: SafeArea(
          bottom: false,
          // 큰 글씨 설정(접근성)에서 제목+부제가 52px를 넘는다. 고정이면
          // `BOTTOM OVERFLOWED`가 뜬다 — 최소 높이만 정하고 늘어나게 둔다.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(children: [
              IconButton(
                tooltip: context.l10n.a11yBack,
              icon: const Icon(Icons.arrow_back, color: Colors.white, size: 22),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.proposalTitle,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: Colors.white)),
                    const SizedBox(height: 1),
                    Text(
                      trades.isEmpty && _excluded.isEmpty
                          ? pf.name
                          : '${pf.name} · $subtitle',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.onBrandSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // 다른 화면과 **같은 자리**에 둔다. 예전에는 여기만 우하단에
              // 공유 버튼이 있었다. 이 화면은 그림이 아니라 **글**을
              // 내보낸다 — 증권사 앱에 수량을 옮겨 적으라고. 그래도 자리가
              // 다를 이유는 아니다.
              if (trades.isNotEmpty)
                CaptureMenu(
                  busy: _capturing,
                  onSave: () => _emit(share: false),
                  onShare: () => _emit(share: true),
                ),
              const SizedBox(width: 4),
            ]),
          ),
        ),
      ),
    );
  }


  /// 저장·공유할 조정 제안 그림.
  ///
  /// **화면을 그대로 찍지 않는다.** 주문이 열 건이면 화면 밖으로 이어지고
  /// 그 아래는 그림에 안 들어간다. 여기서 스크롤 없이 전부 다시 그린다.
  Widget _buildCapture(
      BuildContext context, Portfolio pf, RebalanceResult rb) {
    final l10n = context.l10n;
    final trades =
        rb.results.where((r) => !r.isCash && r.delta != 0).toList();

    // **화면과 같은 목록을 그린다.** 뺀 줄도 자리에 남긴다 — 화면은
    // 「제외 · 그대로 두기」로 남겨 두는데 그림에서만 사라지면, 분명 있던
    // 줄이 어디 갔는지 알 수 없다. 돈 합계와 「함께 실행할 N건」은 그대로
    // `trades`(실제로 주문할 것)로 센다.
    final shown = rb.results
        .where((r) => !r.isCash && (r.delta != 0 || _excluded.contains(r.id)))
        .toList();
    Map<String, double>? baseDeltas;
    if (_excluded.isNotEmpty) {
      final base = Rebalancer.calculate(pf);
      if (base != null) {
        baseDeltas = {for (final b in base.results) b.id: b.delta};
      }
    }
    final ledger = _ledgerOf(context, pf, rb, trades);

    Widget line(_LedgerLine l, {bool bold = false}) => MoneyLine(
        label: l.label,
        value: l.value,
        color: l.color,
        bold: bold,
        padding: const EdgeInsets.symmetric(vertical: 3));

    return CaptureFrame(
      title: l10n.proposalTitle,
      subtitle: pf.name,
      // 화면이 쓰는 머리글 그대로 — 따로 그리면 또 어긋난다. 실제로
      // 편차 숫자가 22 대 24로 갈라졌고, 허용 배지와 「N건을 모두
      // 주문했을 때」 줄이 그림에서 빠져 있었다.
      headerBody: _buildHeadline(context, pf, rb, trades),
      children: [
        // 줄마다 좌우 여백을 이미 갖고 있다(화면과 같은 줄). 카드가 또 띄우면
        // 묶음 머리 띠가 카드 안쪽에 떠 보이고 종목 이름이 더 일찍 잘린다.
        CaptureCard(
          title: l10n.togetherNTrades(trades.length),
          padding: EdgeInsets.zero,
          children:
              _tradeRows(context, pf, rb, shown, baseDeltas, tappable: false),
        ),
        const SizedBox(height: 14),
        CaptureCard(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          children: [
            for (final l in ledger.flows) line(l),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Divider(height: 1, color: context.dividerColor),
            ),
            line(ledger.result, bold: true),
          ],
        ),
      ],
    );
  }


  // ── 모드 세그먼트 ──

  /// 계좌 설정의 소수점 스위치와 **같은 스위치**다 — 여기서 바꾸면 설정도
  /// 바뀐다. 평소에는 소수점까지 맞추다가 실제로 주문할 때는 한 주 단위로
  /// 내려는 사람이 설정 화면까지 다녀오지 않게 한다 (2026-11-16 사용자 결정).
  Widget _buildFractionalSwitch(BuildContext context, Portfolio pf) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D16130F), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: Row(children: [
        Expanded(
          child: Text(context.l10n.fractionalUse,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: context.textPrimary)),
        ),
        Switch(
          value: pf.fractionalEnabled,
          onChanged: (v) => context
              .read<PortfolioProvider>()
              .updateSettings(pf.id, fractionalEnabled: v),
        ),
      ]),
    );
  }

  Widget _buildModeSegment(BuildContext context, Portfolio pf) {
    final l10n = context.l10n;
    final add = _addMode;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: context.trackBg,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(children: [
            _segment(context, l10n.modeHoldings, !add, () {
              _investCtl.clear();
              context
                  .read<PortfolioProvider>()
                  .setAdditionalInvestment(pf.id, 0);
              setState(() => _addMode = false);
            }),
            const SizedBox(width: 6),
            _segment(context, l10n.modeAddCash, add,
                () => setState(() => _addMode = true)),
          ]),
        ),
        if (add) ...[
          const SizedBox(height: 9),
          _buildInvestField(context, pf),
        ],
      ],
    );
  }

  Widget _segment(
      BuildContext context, String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? context.brand : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w700,
                  color: active ? Colors.white : context.textSecondary)),
        ),
      ),
    );
  }

  /// 시안에는 없지만 금액을 받을 곳이 필요하다 — `추가 입금으로`에서만 펼친다.
  Widget _buildInvestField(BuildContext context, Portfolio pf) {
    final l10n = context.l10n;
    final sym = pf.currency == 'USD' ? '\$' : '₩';
    return TextField(
      controller: _investCtl,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(signed: true),
      style: TextStyle(color: context.textPrimary, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        prefixText: '$sym ',
        prefixStyle:
            TextStyle(color: context.textPrimary, fontWeight: FontWeight.w600),
        hintText: l10n.additionalInvestmentHint,
        hintStyle: TextStyle(color: context.textHint),
        filled: true,
        fillColor: context.cardBg,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DS.tileRadius),
            borderSide: BorderSide(color: context.borderColor)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DS.tileRadius),
            borderSide: BorderSide(color: context.borderColor)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DS.tileRadius),
            borderSide: BorderSide(color: context.brand, width: 1.5)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      onChanged: (v) {
        final parsed = double.tryParse(v) ?? 0;
        context.read<PortfolioProvider>().setAdditionalInvestment(pf.id, parsed);
      },
    );
  }

  // ── 조정 카드 ──

  Widget _buildProposalCard(BuildContext context, Portfolio pf,
      RebalanceResult rb,
      List<RebalanceItemResult> shown, Map<String, double>? baseDeltas) {
    return Container(
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D16130F), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: _tradeRows(context, pf, rb, shown, baseDeltas)),
    );
  }

  /// 매매 줄들 — **화면과 그림이 같이 쓴다.**
  ///
  /// 묶음이 있으면 다른 화면과 같은 트리 순서(묶음 → 묶지 않은 종목)로,
  /// 묶음마다 머리줄을 단다. 묶음 안 종목은 **묶음 안 비중**으로 보인다 —
  /// 리밸런싱 화면이 그렇게 보여 줬으니 여기서 갑자기 전체 비중이면 숫자가
  /// 안 이어진다. 거래도 제외도 없는 묶음(이미 목표에 딱 맞음)은 머리줄도 없다.
  List<Widget> _tradeRows(BuildContext context, Portfolio pf,
      RebalanceResult rb, List<RebalanceItemResult> shown,
      Map<String, double>? baseDeltas,
      {bool tappable = true}) {
    if (!pf.hasGroups) {
      return [
        for (final r in shown)
          _buildTradeBlock(context, pf, r, baseDeltas,
              tappable: tappable, last: r.id == shown.last.id),
      ];
    }
    final byId = {for (final r in rb.results) r.id: r};
    final shownIds = {for (final r in shown) r.id};
    // 화면 순서로 맨 끝에 오는 종목 — 그 줄 아래에는 선을 긋지 않는다
    final lastId = [
      for (final node in pf.tree)
        for (final m in node.isGroup ? node.members : [node.item!])
          if (shownIds.contains(m.id) && byId[m.id] != null) m.id,
    ].lastOrNull;
    final out = <Widget>[];
    for (final node in pf.tree) {
      if (!node.isGroup) {
        final r = byId[node.item!.id];
        if (r != null && shownIds.contains(r.id)) {
          out.add(_buildTradeBlock(context, pf, r, baseDeltas,
              tappable: tappable, last: r.id == lastId));
        }
        continue;
      }
      final rows = [
        for (final m in node.members)
          if (shownIds.contains(m.id) && byId[m.id] != null) byId[m.id]!,
      ];
      if (rows.isEmpty) continue;
      double now = 0, after = 0;
      for (final m in node.members) {
        now += byId[m.id]?.currentWeight ?? 0;
        after += byId[m.id]?.finalWeight ?? 0;
      }
      out.add(_groupHeaderRow(context, node.group!, node.members, rows,
          now: now, after: after, tappable: tappable));
      for (final r in rows) {
        out.add(_buildTradeBlock(context, pf, r, baseDeltas,
            tappable: tappable,
            groupNow: now,
            groupAfter: after,
            last: r.id == lastId));
      }
    }
    return out;
  }

  /// 묶음 머리줄 — 「주식 · 2건 · 52.46% → 50.09%」 + 묶음 통째 체크.
  ///
  /// 체크를 끄면 그 묶음 종목이 **전부** 빠진다(거래가 없던 종목까지 —
  /// 그래야 「이 묶음은 건드리지 마」가 된다). 일부만 빠져 있으면 반쯤 찬
  /// 표시를 하고, 누르면 전부 뺀다. 전부 빠져 있을 때 누르면 전부 넣는다.
  Widget _groupHeaderRow(BuildContext context, ItemGroup g,
      List<PortfolioItem> members, List<RebalanceItemResult> rows,
      {required double now, required double after, required bool tappable}) {
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final ids = [for (final m in members) m.id];
    final offCount = ids.where(_excluded.contains).length;
    final allOff = offCount == ids.length;
    final someOff = offCount > 0 && !allOff;
    final trades = rows.where((r) => !_excluded.contains(r.id) && r.delta != 0);
    final count = trades.length;
    final countText = isKo ? '$count건' : '$count ${count == 1 ? 'trade' : 'trades'}';

    final icon = allOff
        ? Icons.radio_button_unchecked
        : (someOff ? Icons.remove_circle : Icons.check_circle);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: context.subtleFill,
        border: Border(bottom: BorderSide(color: context.dividerColor)),
      ),
      child: Row(children: [
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: g.name,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      color: allOff ? context.textTertiary : context.textPrimary)),
              TextSpan(
                  text: ' · $countText · ${_pct(now)} → ${_pct(after)}',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.textSecondary)),
            ]),
          ),
        ),
        if (tappable) ...[
          const SizedBox(width: 8),
          Semantics(
            button: true,
            checked: !allOff,
            label: isKo ? '${g.name} 묶음 전체' : 'Whole ${g.name} group',
            child: GestureDetector(
              onTap: () => setState(() {
                if (allOff) {
                  _excluded.removeAll(ids);
                } else {
                  _excluded.addAll(ids);
                }
              }),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(icon,
                    size: 21,
                    color: allOff ? context.textDisabled : context.brand),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  /// 목록 아래 — 묶음 머리 체크가 무엇을 하는지.
  Widget _buildGroupNote(BuildContext context) {
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final style = TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.55,
        color: context.textSecondary);
    // 문장마다 줄을 나눈다 — 좁은 폰에서 문장 중간이 끊기지 않게.
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(isKo
            ? '묶음 체크를 끄면 그 묶음이 통째로 빠집니다.'
            : 'Uncheck a group to leave all of it as is.',
            style: style),
        Text(isKo
            ? '나머지를 끄면 한 묶음 안에서만 맞춥니다.'
            : 'Uncheck the rest to rebalance inside one group.',
            style: style),
      ]),
    );
  }

  /// 이 화면의 결론 (시안 v20a).
  ///
  /// v18d에서는 남는 편차가 맨 아래 작게 있고 개별 수량이 가장 큰 글자였다.
  /// 여러 종목을 한 번에 조정하는 화면에서 사용자가 알아야 할 건
  /// "이걸 다 하면 포트가 어디에 서는가" 하나이므로 맨 위로 올리고 키웠다.
  Widget _buildHeadline(BuildContext context, Portfolio pf, RebalanceResult rb,
      List<RebalanceItemResult> trades) {
    if (pf.hasGroups) return _buildGroupHeadline(context, pf, rb, trades);
    final l10n = context.l10n;
    final threshold = pf.rebalancingThreshold;

    double maxNow = 0, maxAfter = 0;
    final outOfRange = <String>[];
    String? firstOutName;
    for (final r in rb.results) {
      final item = pf.items.firstWhere((i) => i.id == r.id);
      final now = r.currentWeight - item.targetWeight;
      final after = r.finalWeight - item.targetWeight;
      if (now.abs() > maxNow.abs()) maxNow = now;
      if (after.abs() > maxAfter.abs()) maxAfter = after;
      if (threshold > 0 && after.abs() >= threshold) {
        outOfRange.add(item.id);
        firstOutName ??= item.displayName(context);
      }
    }
    final within = threshold <= 0 || maxAfter.abs() < threshold;
    // 남은 편차가 **뺀 종목 때문만**이면 그렇다고 말해준다 —
    // 아무것도 잘못하지 않았는데 빨간 숫자를 보는 것과는 다르다.
    final onlyExcludedOut = outOfRange.isNotEmpty &&
        outOfRange.every(_excluded.contains) &&
        firstOutName != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D16130F), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(l10n.maxDriftAfter,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.textStrong)),
            ),
            if (threshold > 0)
              Text(l10n.toleranceLabel(_trimZero(threshold)),
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.textTertiary)),
          ],
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            // 좁은 폰 · 큰 글씨(320dp · 1.3배)에서는 배지와 한 줄에 안 들어간다 —
            // 숫자가 자리에 맞게 줄어든다.
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(_pp(maxNow),
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: context.warningText)),
                    const SizedBox(width: 9),
                    Icon(Icons.arrow_forward,
                        size: 17, color: context.textHint),
                    const SizedBox(width: 9),
                    Text(_pp(maxAfter),
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: within
                                ? context.brandOnLight
                                : context.warningText)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (threshold > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: within ? context.pnlUpTint : context.pnlDownTint,
                  borderRadius: BorderRadius.circular(DS.chipRadius),
                ),
                child: Text(
                    within
                        ? l10n.withinTolerance
                        : l10n.nOutOfRange(outOfRange.length),
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color:
                            within ? context.brandOnLight : context.warningText)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          // 「허용 안」은 옆 배지가 이미 말했다. 같은 말을 두 번 하지 않는다.
          onlyExcludedOut
              ? '${l10n.planMustRunAll(trades.length)} — '
                  '${l10n.excludedOnlyOutside(firstOutName)}'
              : l10n.planMustRunAll(trades.length),
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              height: 1.55,
              color: context.textSecondary),
        ),
      ]),
    );
  }

  /// 묶음이 있을 때의 결론 — 「묶음」 줄과 「채권 안」 줄 (자산군 묶기 시안).
  ///
  /// 허용 폭이 둘이라(포트 · 묶음마다) 숫자 하나로는 말할 수 없다.
  /// 윗줄은 묶음과 묶지 않은 종목(포트 허용 편차), 아랫줄은 **지금이든 조정
  /// 후든 가장 벗어난 묶음 하나**의 안쪽(그 묶음 허용 편차). 한 줄 안에서는
  /// 같은 범위의 지금 → 후를 견준다.
  Widget _buildGroupHeadline(BuildContext context, Portfolio pf,
      RebalanceResult rb, List<RebalanceItemResult> trades) {
    final l10n = context.l10n;
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final now = Rebalancer.checks(pf,
        weights: {for (final r in rb.results) r.id: r.currentWeight});
    final after = Rebalancer.checks(pf,
        weights: {for (final r in rb.results) r.id: r.finalWeight});

    // checks는 이미 허용 폭 대비 큰 순이다
    DriftCheck? first(Iterable<DriftCheck> cs) => cs.isEmpty ? null : cs.first;
    final topNow = first(now.where((c) => c.scope != DriftScope.inner));
    final topAfter = first(after.where((c) => c.scope != DriftScope.inner));
    final worstInner =
        first([...now, ...after].where((c) => c.scope == DriftScope.inner)
            .toList()
          ..sort((a, b) {
            final s = b.severity.compareTo(a.severity);
            return s != 0 ? s : b.drift.abs().compareTo(a.drift.abs());
          }));
    final g = worstInner?.group;
    final innerNow = g == null
        ? null
        : first(now.where(
            (c) => c.scope == DriftScope.inner && c.group!.id == g.id));
    final innerAfter = g == null
        ? null
        : first(after.where(
            (c) => c.scope == DriftScope.inner && c.group!.id == g.id));

    bool outside(DriftCheck c) => c.tolerance > 0 && c.exceeds;
    final out = after.where(outside).toList();
    final within = out.isEmpty;
    // 남은 편차가 **뺀 종목 때문만**이면 그렇다고 말해준다
    bool fromExcluded(DriftCheck c) => c.item != null
        ? _excluded.contains(c.item!.id)
        : pf.membersOf(c.group!.id).every((m) => _excluded.contains(m.id));
    final onlyExcludedOut = out.isNotEmpty && out.every(fromExcluded);

    Widget line(String label, DriftCheck? n, DriftCheck? a, int digits) {
      if (n == null || a == null) return const SizedBox.shrink();
      final tol = n.tolerance;
      // 좁은 폰 · 큰 글씨에서는 허용 폭이 아래로 내려간다 (넘치지 않게).
      // 폭을 꽉 채워야 spaceBetween이 허용 폭을 오른쪽 끝으로 민다 —
      // Column 안의 Wrap은 제 내용 폭으로 줄어든다.
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 2,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 64),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.textSecondary)),
                  ),
                ),
                Text.rich(TextSpan(children: [
                  TextSpan(
                      text: fmtPp(n.drift, isKo, digits: digits),
                      style: TextStyle(
                          fontWeight:
                              outside(n) ? FontWeight.w800 : FontWeight.w600,
                          color: outside(n)
                              ? context.warningText
                              : context.textStrong)),
                  TextSpan(
                      text: '  →  ',
                      style: TextStyle(color: context.textHint)),
                  TextSpan(
                      text: fmtPp(a.drift, isKo, digits: digits),
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: outside(a)
                              ? context.warningText
                              : context.brandOnLight)),
                ]), style: const TextStyle(fontSize: 15, letterSpacing: -0.3)),
              ],
            ),
            if (tol > 0)
              Text(l10n.toleranceLabel(_trimZero(tol)),
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.textTertiary)),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D16130F), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(l10n.maxDriftAfter,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.textStrong)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: within ? context.pnlUpTint : context.pnlDownTint,
              borderRadius: BorderRadius.circular(DS.chipRadius),
            ),
            child: Text(
                within
                    ? (isKo ? '모두 허용 안' : 'All within')
                    : l10n.nOutOfRange(out.length),
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: within ? context.brandOnLight : context.warningText)),
          ),
        ]),
        const SizedBox(height: 4),
        line(isKo ? '묶음' : 'Groups', topNow, topAfter, 2),
        if (g != null)
          line(isKo ? '${g.name} 안' : 'In ${g.name}', innerNow, innerAfter, 1),
        const SizedBox(height: 8),
        Text(
          onlyExcludedOut
              ? '${l10n.planMustRunAll(trades.length)} — '
                  '${l10n.excludedOnlyOutside(out.first.name(isKo))}'
              : l10n.planMustRunAll(trades.length),
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              height: 1.55,
              color: context.textSecondary),
        ),
      ]),
    );
  }

  /// `함께 실행할 3건` · 우측에 `체크를 끄면 재계산`
  Widget _buildSectionTitle(BuildContext context, int count) {
    final l10n = context.l10n;
    // 좁은 폰 · 큰 글씨(320dp · 1.3배)에서는 한 줄에 둘이 안 들어간다 —
    // 오른쪽 안내가 아래 줄로 내려간다.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(l10n.togetherNTrades(count),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                  color: context.textPrimary)),
          Text(l10n.uncheckToRecalc,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
        ],
      ),
    );
  }

  /// 종목 통화 → 포트 통화 환산 금액.
  double _amountOf(Portfolio pf, PortfolioItem item, double delta) {
    double fx = 1.0;
    if (item.market == 'US' && pf.currency == 'KRW') {
      fx = pf.exchangeRate;
    } else if (item.market == 'KR' && pf.currency == 'USD') {
      fx = 1.0 / pf.exchangeRate;
    }
    return delta.abs() * item.currentPrice * fx;
  }

  /// 예수금 칸에 적는 줄 — **화면과 그림이 같이 쓴다.** 오가는 돈([flows])과
  /// 맨 아래 결론([result]) 한 줄.
  ///
  /// 매수 대금을 **무엇으로 내는지** 다 센다. 하나라도 빼먹으면 가진 돈으로
  /// 사는 주문에 「더 필요」가 뜬다 — 실제로 두 번 그랬다.
  ///
  /// - `추가 입금으로`에 넣은 돈(뺄 돈은 음수). 조정 계산이 총액에 더해 수량을
  ///   잡는다. 보유 안에서 모드는 입금액을 0으로 되돌리므로 따로 안 가른다.
  /// - 매도 대금.
  /// - 비중에 넣은 **예수금** 가운데 이 계획이 쓰기로 한 몫(`cashDelta`) —
  ///   목표보다 많이 든 만큼이다. 그 몫으로도 모자랄 때만 「더 필요」다.
  ///
  /// 남을 예수금 잔액은 말하지 않는다(2026-09-07 사용자 결정) — 이 주문들로
  /// 예수금에서 나갈 돈까지만 말한다.
  ({List<_LedgerLine> flows, _LedgerLine result}) _ledgerOf(
      BuildContext context,
      Portfolio pf,
      RebalanceResult rb,
      List<RebalanceItemResult> trades) {
    final l10n = context.l10n;
    final minus = context.watch<PnlColorNotifier>().negativeColor;
    final plus = context.brandOnLight;
    String money(double v) => fmtMoney(v, pf.currency);

    double proceeds = 0, cost = 0;
    for (final r in trades) {
      final item = pf.items.firstWhere((i) => i.id == r.id);
      final amt = _amountOf(pf, item, r.delta);
      if (r.delta > 0) {
        cost += amt;
      } else {
        proceeds += amt;
      }
    }
    final deposit = pf.additionalInvestment;
    final diff = deposit + proceeds - cost;
    final planned = rb.results
        .where((r) => r.isCash && r.cashDelta < 0)
        .fold(0.0, (s, r) => s - r.cashDelta);

    // 예수금 목표를 원 단위로 반올림한 찌꺼기 · 소수점 계산 찌꺼기는 0이다.
    final unit = pf.currency == 'USD' ? 0.01 : 1.0;
    final need = -diff < unit ? 0.0 : -diff;
    final short = need - planned < unit ? 0.0 : need - planned;
    final fromCash = need - short;

    return (
      flows: [
        if (deposit > 0)
          (label: l10n.ledgerDeposit, value: '+${money(deposit)}', color: plus),
        if (deposit < 0)
          (
            label: l10n.ledgerWithdraw,
            value: '−${money(-deposit)}',
            color: minus
          ),
        if (proceeds > 0)
          (label: l10n.sellProceeds, value: '+${money(proceeds)}', color: plus),
        if (cost > 0)
          (
            label: l10n.buyCostN(trades.where((r) => r.delta > 0).length),
            value: '−${money(cost)}',
            color: minus
          ),
        if (short > 0 && fromCash > 0)
          (label: l10n.ledgerFromCash, value: '+${money(fromCash)}', color: plus),
      ],
      result: short > 0
          ? (
              label: l10n.tradeMoneyNeeded,
              value: money(short),
              color: context.warningText
            )
          : fromCash > 0
              ? (
                  label: l10n.tradeMoneyFromCash,
                  value: money(fromCash),
                  color: null
                )
              : (
                  label: l10n.tradeMoneyLeft,
                  value: money(diff < 0 ? 0 : diff),
                  color: plus
                ),
    );
  }

  /// 거래 한 줄 (시안 v20a·v20b).
  ///
  /// v18d는 수량을 24px로 크게 뽑았지만, 결론이 편차로 옮겨간 이상 줄마다
  /// 수량을 크게 둘 이유가 없다. 17px로 나란히 두고 한 줄에 담는다.
  ///
  /// 뺀 종목 때문에 수량이 바뀐 줄은 `재계산` 배지와 함께 **직전 값을 취소선으로**
  /// 남긴다 — 무엇이 왜 움직였는지 보이지 않으면 숫자를 믿을 수 없다.
  /// 매매 한 줄 — **화면과 캡처가 같이 쓴다.**
  ///
  /// `tappable: false`면 캡처용이다. 끄고 켜는 동그라미를 빼는 것 말고는
  /// 화면과 같다 — 그림에서는 못 누르니 있으면 거짓말이 된다.
  ///
  /// `last`면 아래 선을 긋지 않는다 — 그림의 카드는 테두리가 있어서 선이
  /// 두 겹으로 겹쳤다.
  Widget _buildTradeBlock(BuildContext context, Portfolio pf,
      RebalanceItemResult r, Map<String, double>? baseDeltas,
      {bool tappable = true,
      double? groupNow,
      double? groupAfter,
      bool last = false}) {
    final pnlColors = context.watch<PnlColorNotifier>();
    final l10n = context.l10n;
    final item = pf.items.firstWhere((i) => i.id == r.id);
    final off = _excluded.contains(r.id);
    final isBuy = r.delta > 0;

    // 묶음 안 종목은 묶음 안 비중(한 자리)으로 — 리밸런싱 화면과 같은 숫자.
    final inner = groupNow != null && groupAfter != null;
    final String weightText;
    if (inner) {
      final isKo = Localizations.localeOf(context).languageCode == 'ko';
      String p1(double v) => '${v.toStringAsFixed(1)}%';
      final nowIn = groupNow > 0 ? r.currentWeight / groupNow * 100 : 0.0;
      final afterIn = groupAfter > 0 ? r.finalWeight / groupAfter * 100 : 0.0;
      weightText = off
          ? l10n.keptAsIsDrift(
              p1(nowIn), fmtPp(nowIn - item.groupWeight, isKo, digits: 1))
          : '${p1(nowIn)} → ${p1(afterIn)}';
    } else {
      weightText = off
          ? l10n.keptAsIsDrift(_pct(r.currentWeight),
              _pp(r.currentWeight - item.targetWeight))
          : '${_pct(r.currentWeight)} → ${_pct(r.finalWeight)}';
    }

    final prev = baseDeltas?[r.id];
    final changed = !off &&
        prev != null &&
        (prev.abs() - r.delta.abs()).abs() > sharesEpsilon;

    String sharesText(double d) =>
        l10n.sharesCount(d.abs(), formatShares(d.abs()));

    return Container(
      // 배지가 카드 모서리에 붙지 않게 좌우를 띄운다
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: context.dividerColor)),
      ),
      child: Row(children: [
        Container(
          width: 34,
          padding: const EdgeInsets.symmetric(vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: off
                ? context.subtleFill
                : (isBuy ? context.pnlUpTint : context.pnlDownTint),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(off ? l10n.excludedShort : (isBuy ? l10n.buy : l10n.sell),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: off
                      ? context.textTertiary
                      : (isBuy ? pnlColors.positiveColor
                               : pnlColors.negativeColor))),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                // 주문할 종목이다 — 「TIGER 미…」로 잘리면 다른 것을 산다
                child: WordText(item.name,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: off ? context.textTertiary : context.textPrimary),
                    maxLines: 2),
              ),
              if (changed) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: context.subtleFill,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(l10n.recalculated,
                      style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: context.textSecondary)),
                ),
              ],
            ]),
            const SizedBox(height: 3),
            // 자르지 않고 줄인다 — 「51.9% → 4…」면 조정 뒤 비중이 안 보인다
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(weightText,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.textSecondary)),
            ),
          ]),
        ),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              // 직전 값 — 뺐거나 재계산됐을 때만
              if (off && prev != null && prev.abs() > sharesEpsilon ||
                  changed) ...[
                Text(sharesText(prev),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: context.textTertiary,
                        color: context.textTertiary)),
                const SizedBox(width: 5),
              ],
              if (!off)
                Text(sharesText(r.delta),
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: context.textPrimary))
              else
                Text(l10n.keepAsIs,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: context.textTertiary)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
              fmtMoney(
                  _amountOf(pf, item, off ? (prev ?? 0) : r.delta), pf.currency),
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  decoration: off ? TextDecoration.lineThrough : null,
                  decorationColor: context.textTertiary,
                  color: context.textSecondary)),
        ]),
        if (tappable) ...[
          const SizedBox(width: 8),
          // 끄면 그 종목을 빼고 나머지를 다시 계산한다
          GestureDetector(
            onTap: () => setState(() {
              if (!_excluded.remove(r.id)) _excluded.add(r.id);
            }),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                  off ? Icons.radio_button_unchecked : Icons.check_circle,
                  size: 21,
                  color: off ? context.textDisabled : context.brand),
            ),
          ),
        ],
      ]),
    );
  }

  /// 조정 뒤 가장 벗어난 줄 — 묶음 판정과 같은 기준(허용 폭 대비 크기).
  /// 묶음이 없으면 편차가 가장 큰 종목이다.
  DriftCheck? _worstAfter(Portfolio pf, RebalanceResult rb) {
    final cs = Rebalancer.checks(pf,
        weights: {for (final r in rb.results) r.id: r.finalWeight});
    return cs.isEmpty ? null : cs.first;
  }

  /// 뺀 몫을 어디로 보낼까 (시안 v20b).
  ///
  /// 종목을 빼면 그 종목이 쓰려던 돈이 남는다. 그 돈을 나머지 종목에 나눠줄지
  /// 예수금에 둘지에 따라 **나머지 수량이 달라진다.** 앱이 대신 정하면
  /// 사용자는 왜 이 수량인지 알 수 없으므로 물어본다.
  List<Widget>? _buildSpreadChoice(BuildContext context, Portfolio pf,
      RebalanceResult rb, Map<String, double>? baseDeltas) {
    if (_excluded.isEmpty || baseDeltas == null) return null;
    final l10n = context.l10n;
    final isKo = Localizations.localeOf(context).languageCode == 'ko';

    // 뺀 종목들이 원래 움직였을 금액
    double amount = 0;
    String? firstName;
    for (final id in _excluded) {
      PortfolioItem? item;
      for (final i in pf.items) {
        if (i.id == id) {
          item = i;
          break;
        }
      }
      if (item == null) continue;
      amount += _amountOf(pf, item, baseDeltas[id] ?? 0);
      firstName ??= item.name;
    }
    if (amount <= 0) return null;

    final who = _excluded.length == 1
        ? (firstName ?? '')
        : l10n.excludedNItems(_excluded.length);
    final money =
        withJosa(fmtMoney(amount, pf.currency), Josa.eulReul, korean: isKo);

    // 고르지 않은 쪽이 **더 나쁠 때만** 말해준다.
    // 두 쪽 결과가 같으면(남는 편차가 뺀 종목 자체 때문일 때가 그렇다)
    // 경고를 띄우는 게 오히려 거짓말이 된다.
    final other = Rebalancer.calculate(pf,
        excludeIds: _excluded, redistributeExcluded: !_redistribute);
    String? consequence;
    if (other != null) {
      final d = _worstAfter(pf, other);
      final now = _worstAfter(pf, rb);
      // 허용 폭이 같으면(묶음 없음) |d| > |now| + 0.005 와 같다
      if (d != null &&
          d.tolerance > 0 &&
          d.exceeds &&
          d.drift.abs() > (now?.severity ?? 0) * d.tolerance + 0.005) {
        final inner = d.scope == DriftScope.inner;
        final v = fmtPp(d.drift, isKo, digits: inner ? 1 : 2);
        consequence = l10n.wouldExceedBy(inner
            ? (isKo ? '${d.group!.name} 안 $v' : '$v in ${d.group!.name}')
            : v);
      }
    }

    Widget option(String label, bool selected, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? context.brand : context.cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: selected ? context.brand : context.borderColor),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                      color:
                          selected ? Colors.white : context.textSecondary)),
            ),
          ),
        );

    return [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
        decoration: BoxDecoration(
          color: context.subtleFill,
          borderRadius: BorderRadius.circular(DS.listCardRadius),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.calculate_outlined, size: 16, color: context.textSecondary),
            const SizedBox(width: 7),
            Expanded(
              child: Text(l10n.whereToSendShare(who, money),
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                      color: context.textPrimary)),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            option(l10n.toRemainingItems, _redistribute,
                () => setState(() => _redistribute = true)),
            const SizedBox(width: 8),
            option(l10n.keepInCash, !_redistribute,
                () => setState(() => _redistribute = false)),
          ]),
          if (consequence != null) ...[
            const SizedBox(height: 8),
            Text(
                '${_redistribute ? l10n.keepInCash : l10n.toRemainingItems} · '
                '$consequence',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.warningText)),
          ],
        ]),
      ),
      const SizedBox(height: 9),
    ];
  }

  /// 예수금 가계부 (시안 v20a).
  ///
  /// 매수가 여러 건이면 **같은 예수금을 나눠 쓴다.** 종목별로 따로 보면 왜
  /// 이 금액인지 알 수 없다. 이 화면이 왜 한 장이어야 하는지를 숫자로 보이는 자리다.
  /// 매수가 한 건뿐이면 나눠 쓸 일이 없으므로 내지 않는다.
  List<Widget>? _buildCashLedger(BuildContext context, Portfolio pf,
      RebalanceResult rb, List<RebalanceItemResult> trades) {
    final l10n = context.l10n;

    PortfolioItem? cash;
    for (final i in pf.items) {
      if (i.isCash) {
        cash = i;
        break;
      }
    }
    // **거래가 있으면 항상 낸다.** 「N건을 모두 실행해야 성립」이라고 말하면서
    // 그 N건의 돈이 맞는지는 안 보여주면, 사용자가 일곱 줄을 손으로 더해야 한다.
    //
    // 예수금 종목이 없는 포트는 `조정 후 예수금` 대신 매도−매수 차액만 낸다.
    // 매수가 하나뿐이면 「같은 예수금을 나눠 쓴다」는 설명만 뺀다.
    if (trades.isEmpty) return null;

    final buyCount = trades.where((r) => r.delta > 0).length;

    final ledger = _ledgerOf(context, pf, rb, trades);

    RebalanceItemResult? cashResult;
    if (cash != null) {
      for (final r in rb.results) {
        if (r.id == cash.id) {
          cashResult = r;
          break;
        }
      }
    }

    // 캡처와 **같은 위젯**을 쓴다. 각자 그리던 때 11.5 대 12.5로 갈라졌다.
    Widget line(_LedgerLine l, {bool bold = false}) => MoneyLine(
        label: l.label, value: l.value, color: l.color, bold: bold);

    return [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
        decoration: BoxDecoration(
          color: context.cardBg,
          borderRadius: BorderRadius.circular(DS.listCardRadius),
          boxShadow: const [
            BoxShadow(
                color: Color(0x0D16130F), blurRadius: 2, offset: Offset(0, 1)),
          ],
        ),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                    buyCount >= 2
                        ? l10n.cashLedgerTitle(buyCount)
                        : l10n.tradeMoneyTitle,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary)),
              ),
              if (cashResult != null)
                Text(
                    '${_pct(cashResult.currentWeight)} → '
                    '${_pct(cashResult.finalWeight)}',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: context.textTertiary)),
            ],
          ),
          const SizedBox(height: 9),
          for (final (i, l) in ledger.flows.indexed) ...[
            if (i > 0) const SizedBox(height: 5),
            line(l),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Divider(height: 1, color: context.dividerColor),
          ),
          // **「조정 후 예수금」이라고 말하지 않는다.** 세금·체결가까지는 알
          // 수 없어서 잔액을 단언하면 틀린다. 이 카드가 말할 수 있는 것은
          // 「이 주문들로 오가는 돈」까지다.
          line(ledger.result, bold: true),
          if (buyCount >= 2) ...[
            const SizedBox(height: 9),
            WordText(l10n.cashSharedNote,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.55,
                    color: context.textSecondary)),
          ],
        ]),
      ),
      const SizedBox(height: 9),
    ];
  }

  /// 실행 순서 안내 (시안 v20a). 해외 종목이 섞였을 때만 낸다 —
  /// 환전이 하루 이틀 걸릴 수 있어 매도를 먼저 해야 매수 대금이 맞는다.
  List<Widget>? _buildOrderNote(
      BuildContext context, Portfolio pf, List<RebalanceItemResult> trades) {
    final hasSell = trades.any((r) => r.delta < 0);
    final hasBuy = trades.any((r) => r.delta > 0);
    if (!hasSell || !hasBuy) return null;

    final crossesFx = trades.any((r) {
      final item = pf.items.firstWhere((i) => i.id == r.id);
      return (item.market == 'US' && pf.currency == 'KRW') ||
          (item.market == 'KR' && pf.currency == 'USD');
    });
    if (!crossesFx) return null;

    return [
      const SizedBox(height: 9),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.schedule, size: 15, color: context.textTertiary),
          const SizedBox(width: 7),
          Expanded(
            child: Text(context.l10n.sellFirstNote,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.55,
                    color: context.textSecondary)),
          ),
        ]),
      ),
    ];
  }

  String _trimZero(double v) => v == v.roundToDouble()
      ? v.toStringAsFixed(0)
      : v.toStringAsFixed(1);

  /// 수수료율 표기. `0.015`처럼 **셋째 자리까지** 간다.
  ///
  /// 허용 편차용 `_trimZero`는 한 자리에서 잘라 `0.015`를 `0.0`으로
  /// 만든다 — 화면이 「수수료 0.0%는 빼고 계산했습니다」라고 말하게 된다.
  String _rate(double v) =>
      v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  // ── 반올림 안내 ──

  Widget _buildRoundingNote(BuildContext context, Portfolio pf,
      RebalanceResult rb, List<RebalanceItemResult> trades) {
    final l10n = context.l10n;
    // **접어 둔다.** 세 문단이 화면 절반을 먹고 있었다. 그렇다고 지울 수는
    // 없다 — 이 숫자를 믿고 증권사에서 주문을 내기 전에 알아야 할 것들이다.
    // 기본은 한 줄, 궁금하면 펼친다.
    return Container(
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D16130F), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          iconColor: context.textSecondary,
          collapsedIconColor: context.textSecondary,
          title: Row(children: [
            Icon(Icons.rule, size: 17, color: context.textSecondary),
            const SizedBox(width: 9),
            Text(l10n.calcBasisTitle,
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary)),
          ]),
          children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // 아래 두 항목과 **같은 모양으로** 낸다. 예전에는 설명만 Row 바깥에
        // 붙어 있어 아이콘 너비만큼 왼쪽으로 튀어나왔다.
        _noteRow(
          context,
          Icons.rule,
          pf.fractionalEnabled
              ? l10n.roundingFractional
              : l10n.roundingWholeShares,
          pf.fractionalEnabled
              ? l10n.roundingFractionalDesc(sharesDecimals)
              : l10n.roundingWholeSharesDesc,
        ),

        // **이 숫자를 믿기 전에 알아야 할 것**을 같은 자리에 모은다.
        //
        // 사용자는 이 화면을 보고 증권사에서 실제로 주문을 낸다. 그런데
        // 화면은 `8건을 모두 실행하면 −0.70%p`라고 확신에 차서 말할 뿐,
        // 그 수량이 **언제 시세로 뽑은 것인지**도, **세금이 빠져 있다**는
        // 것도 말하지 않았다. 둘 다 실제 체결과 어긋나는 원인이다.
        _noteDivider(context),
        _noteRow(
          context,
          Icons.schedule,
          l10n.proposalBasisTitle,
          pf.lastUpdated == null
              ? l10n.proposalBasisNever
              : '${l10n.proposalBasisAt(_stamp(pf.lastUpdated!))}\n'
                  '${l10n.proposalBasisNote}',
        ),
        _noteDivider(context),
        _noteRow(
          context,
          Icons.receipt_long_outlined,
          l10n.proposalCostTitle,
          pf.commissionEnabled && pf.commissionRate > 0
              ? l10n.proposalCostWith(_rate(pf.commissionRate))
              : l10n.proposalCostWithout,
        ),
      ]),
          ],
        ),
      ),
    );
  }

  Widget _noteDivider(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Divider(height: 1, thickness: 1, color: context.dividerColor),
      );

  Widget _noteRow(
      BuildContext context, IconData icon, String title, String body) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 18, color: context.textSecondary),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary)),
          const SizedBox(height: 5),
          Text(body,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.55,
                  color: context.textSecondary)),
        ]),
      ),
    ]);
  }

  /// `08.30 15:11`
  String _stamp(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.month)}.${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }


  // ── 안내 · 빈 상태 · CTA ──

  Widget _buildDisclaimer(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.info_outline, size: 15, color: context.textTertiary),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: WordText(context.l10n.proposalDisclaimer,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.55,
                  color: context.textSecondary)),
        ),
      ]),
    );
  }

  Widget _buildNothingToDo(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D16130F), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: Row(children: [
        Icon(Icons.check_circle_outline, size: 20, color: context.brandOnLight),
        const SizedBox(width: 10),
        Expanded(
          child: Text(context.l10n.noAdjustmentNeeded,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.textStrong)),
        ),
      ]),
    );
  }

  Widget _buildCannotCalculate(BuildContext context, Portfolio pf) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          (pf.weightSum - 100).abs() > 0.01
              ? context.l10n.weightWarning(_pct(pf.weightSum))
              : context.l10n.cannotCalculate,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13,
              height: 1.6,
              fontWeight: FontWeight.w600,
              color: context.textSecondary),
        ),
      ),
    );
  }

  Widget _buildCta(BuildContext context, Portfolio pf, RebalanceResult rb,
      List<RebalanceItemResult> trades) {
    final count = trades.length;
    return Container(
      color: context.scaffoldBg,
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 16 + MediaQuery.of(context).padding.bottom),
      child: SizedBox(
        // **폭을 반드시 지정한다.** 공유 버튼을 빼면서 Row를 없앴는데,
        // Row 밖에서는 자식이 저절로 가로를 채우지 않는다. 리밸런싱 화면에서
        // 똑같이 겪고도 또 빠뜨렸다.
        width: double.infinity,
        height: 50,
        child: ElevatedButton(
          onPressed: () async {
            // 시안 v20c — 거래 추가 화면을 N번 여는 대신 한 장에서 한꺼번에
            final ok = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                  builder: (_) => BulkTransactionScreen(pf: pf, rb: rb)),
            );
            if (ok == true && context.mounted) Navigator.pop(context);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: context.brand,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DS.buttonRadius)),
          ),
          child: Text(context.l10n.recordNTransactions(count),
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }


  // ── 이미지 저장 · 공유 ──
  //
  // **화면을 그대로 찍는다.** 캡처용 카드를 따로 그리면 화면이 바뀔 때마다
  // 두 곳을 맞춰야 하고, 어긋나면 공유한 그림이 앱과 달라 보인다.
  Future<void> _emit({required bool share}) async {
    if (_capturing) return;
    final l10n = context.l10n;
    setState(() => _capturing = true);
    try {
      final pf = context.read<PortfolioProvider>()
          .getPortfolio(widget.portfolioId);
      if (pf == null) return;
      final rb = Rebalancer.calculate(pf,
          excludeIds: _excluded, redistributeExcluded: _redistribute);
      if (rb == null) return;
      final bytes = await captureWidget(context, _buildCapture(context, pf, rb));
      if (bytes == null) {
        // 그림을 못 만들었다. **말없이 끝내지 않는다** — 시트는 닫혔는데
        // 아무 일도 안 일어나면 저장된 줄 알고 앨범을 찾게 된다.
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(l10n.saveFailed),
            duration: const Duration(seconds: 2),
          ));
        }
        return;
      }
      if (!mounted) return;
      if (share) {
        final dir = await getTemporaryDirectory();
        final f = File(
            '${dir.path}/proposal_${DateTime.now().millisecondsSinceEpoch}.png');
        await f.writeAsBytes(bytes);
        await Share.shareXFiles([XFile(f.path)]);
      } else {
        final r = await ImageGallerySaverPlus.saveImage(bytes,
            name: 'proposal_${DateTime.now().millisecondsSinceEpoch}');
        if (!mounted) return;
        final ok = r['isSuccess'] == true || r['filePath'] != null;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ok ? l10n.savedToGallery : l10n.saveFailed),
          duration: const Duration(seconds: 2),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(l10n.saveFailedError(e.toString())),
          duration: const Duration(seconds: 2),
        ));
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

}
