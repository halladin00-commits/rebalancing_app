import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../main.dart';
import '../models/portfolio.dart';
import '../services/ad_service.dart';
import '../theme/design_system.dart';
import '../utils/avg_cost_calc.dart';
import '../utils/grouped_number_input.dart';
import '../utils/money_format.dart';
import '../utils/share_format.dart';
import '../widgets/bottom_banner_ad.dart';
import '../widgets/brand_header.dart';
import '../widgets/brand_stat_tile.dart';
import '../widgets/dashed_border_box.dart';
import '../widgets/field_row.dart';
import '../widgets/item_mini_card.dart';
import '../widgets/list_card.dart';
import 'transaction_form_screen.dart';

/// 물타기 · 평단가 계산기 (2026-12-08, 사용자가 시안을 보고 「가자」).
///
/// 「물타기 계산기」·「평단가 계산기」는 「리밸런싱 계산기」보다 수십 배 많이
/// 찾는다(네이버 상대값 67 · 24 대 0.005). 그 검색으로 깐 사람은 **종목을
/// 등록하지 않고** 바로 쓰고, 이미 쓰는 사람은 종목 화면에서 그 종목 숫자가
/// 채워진 채로 연다.
///
/// - 결과는 딥그린 머리에 크게 둔다. 입력하는 동안(키보드가 올라오면) 한
///   줄로 줄여 칸 자리를 넓힌다.
/// - 계산은 `utils/avg_cost_calc.dart`에 있다 — 이 화면은 칸과 글자만 맡는다.
/// - 종목이 있으면 「이대로 거래 기록」이 거래 추가 화면을 그 값으로 채워 연다.
///
/// ## 종목 없이 열면 — 먼저 고르게 한다 (2026-12-08 사용자 지적)
///
/// 처음에는 빈 계산기 위에 「내 종목에서 불러오기」 한 줄을 두었다. 폰에서
/// 보니 그 줄이 다른 칸과 똑같이 생겨서, 앱에 이미 있는 숫자를 손으로 다시
/// 치게 된다. 그래서 종목이 있는 사람에게는 **내 종목 목록을 먼저** 보인다
/// ([_HoldingPicker]). 고르면 그 종목으로 채운 계산기가 **새 화면으로** 열리고,
/// 뒤로 가면 목록이다. 목록에 없는 종목(다른 계좌 · 처음 사는 종목)은
/// 「직접 입력」. 종목이 하나도 없으면(검색으로 막 깐 사람) 곧바로 빈 계산기다.
class AvgCostCalculatorScreen extends StatefulWidget {
  /// 종목 화면에서 열면 그 종목. 없으면 내 종목 목록부터(첫 화면 · 더보기 · 새 기능 띠).
  final String? portfolioId;
  final String? itemId;

  /// 「직접 입력」 — 목록을 건너뛰고 빈 계산기.
  final bool manual;

  /// 목록에서 골라 들어왔다 — 종목 카드에 「바꾸기」(목록으로 돌아가기)를 단다.
  final bool fromPicker;

  const AvgCostCalculatorScreen({
    super.key,
    this.portfolioId,
    this.itemId,
    this.manual = false,
    this.fromPicker = false,
  });

  @override
  State<AvgCostCalculatorScreen> createState() =>
      _AvgCostCalculatorScreenState();
}

enum _Mode { average, target }

/// 추가 매수 한 건의 칸 (매수가 · 수량).
class _BuyFields {
  final price = TextEditingController();
  final qty = TextEditingController();

  void dispose() {
    price.dispose();
    qty.dispose();
  }
}

/// 한 번 계산해서 화면에 그릴 것.
class _View {
  final String label;
  final String side;
  final String? big;
  final String? message;

  /// [message]가 잘못이 아니라 안내인가 (흐린 글자).
  final bool soft;
  final List<BrandStatTile> tiles;
  final List<Widget> details;

  /// 「이대로 거래 기록」에 넘길 값. 거래 하나로 옮길 수 없으면 null.
  final ({double price, double qty})? record;

  const _View({
    required this.label,
    this.side = '',
    this.big,
    this.message,
    this.soft = false,
    required this.tiles,
    required this.details,
    this.record,
  });
}

/// 매수는 다섯 번까지 — 나눠 사기(1차·2차…)에 충분하고 화면이 끝없이 길어지지 않는다.
const int _maxBuys = 5;

class _AvgCostCalculatorScreenState extends State<AvgCostCalculatorScreen> {
  _Mode _mode = _Mode.average;

  /// 종목이 없을 때만 바꿀 수 있다. 종목이 있으면 그 종목 통화다.
  String _currency = 'KRW';
  bool get _usd => _currency == 'USD';

  final _holdAvg = TextEditingController();
  final _holdQty = TextEditingController();
  final _buyAt = TextEditingController();
  final _target = TextEditingController();
  final List<_BuyFields> _buys = [_BuyFields()];

  /// 종목에서 채운 칸의 **정확한 값.** 칸에는 반올림해 보이지만(₩12,739)
  /// 손대지 않았으면 계산은 저장된 값(12,739.37)으로 한다 — 그래야
  /// 「이대로 거래 기록」 뒤 종목 화면의 평단가와 맞는다.
  final Map<TextEditingController, (String, double)> _exact = {};

  @override
  void initState() {
    super.initState();
    final pfId = widget.portfolioId, itemId = widget.itemId;
    if (pfId != null && itemId != null) {
      final pf = context.read<PortfolioProvider>().getPortfolio(pfId);
      final item = pf?.items.where((i) => i.id == itemId).firstOrNull;
      if (pf != null && item != null) _load(pf, item);
    }
    // 채운 뒤에 단다 — initState 안에서 setState가 불리면 안 된다
    for (final c in [_holdAvg, _holdQty, _buyAt, _target]) {
      c.addListener(_changed);
    }
    _listen(_buys.first);
  }

  @override
  void dispose() {
    for (final c in [_holdAvg, _holdQty, _buyAt, _target]) {
      c.dispose();
    }
    for (final b in _buys) {
      b.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {});

  void _listen(_BuyFields b) {
    b.price.addListener(_changed);
    b.qty.addListener(_changed);
  }

  /// 종목 숫자로 채운다. 매수가 칸에는 현재가 — 「지금 사면」이 기본이다.
  void _load(Portfolio pf, PortfolioItem item) {
    _currency = item.market == 'US' ? 'USD' : 'KRW';
    _fill(_holdAvg, item.avgPrice, money: true);
    _fill(_holdQty, item.shares, money: false);
    if (item.currentPrice > 0) {
      _fill(_buys.first.price, item.currentPrice, money: true);
      _fill(_buyAt, item.currentPrice, money: true);
    }
  }

  void _fill(TextEditingController c, double v, {required bool money}) {
    final text = v <= 0
        ? ''
        : money
            ? groupedText(v, decimals: _usd ? 2 : 0)
            : formatSharesGrouped(v);
    c.text = text;
    if (text.isEmpty) {
      _exact.remove(c);
    } else {
      _exact[c] = (text, v);
    }
  }

  double _val(TextEditingController c) {
    final e = _exact[c];
    if (e != null && e.$1 == c.text) return e.$2;
    return parseGrouped(c.text);
  }

  (Portfolio, PortfolioItem)? _source(PortfolioProvider p) {
    final pfId = widget.portfolioId, itemId = widget.itemId;
    if (pfId == null || itemId == null) return null;
    final pf = p.getPortfolio(pfId);
    final item = pf?.items.where((i) => i.id == itemId).firstOrNull;
    if (pf == null || item == null) return null;
    return (pf, item);
  }

  // ── 글자 ──

  String _money(double v) => fmtMoney(v, _currency);

  String _shares(AppLocalizations l10n, double n) =>
      l10n.sharesCount(n, formatSharesGrouped(n));

  String _issueText(AppLocalizations l10n, AvgCalcIssue issue) =>
      switch (issue) {
        AvgCalcIssue.incomplete => l10n.avgCalcHintEmpty,
        AvgCalcIssue.holdingHalf => l10n.avgCalcErrHalf,
        AvgCalcIssue.needHolding => l10n.avgCalcErrNeedHolding,
        AvgCalcIssue.targetNotBelowAvg => l10n.avgCalcErrTargetHigh,
        AvgCalcIssue.priceNotBelowTarget => l10n.avgCalcErrPriceHigh,
      };

  // ── 계산 → 그릴 것 ──

  _View _averageView(AppLocalizations l10n, PnlColorNotifier pnl, bool src) {
    final out = calcAverage(
      holdQty: _val(_holdQty),
      holdAvg: _val(_holdAvg),
      buys: [for (final b in _buys) CalcBuy(_val(b.price), _val(b.qty))],
    );
    final r = out.result;
    if (r == null) {
      return _View(
        label: l10n.avgCalcNewAvg,
        message: _issueText(l10n, out.issue!),
        soft: out.issue == AvgCalcIssue.incomplete,
        tiles: [
          BrandStatTile.text(label: l10n.avgCalcBuyCost, value: '—'),
          BrandStatTile.text(label: l10n.avgCalcReturn, value: '—'),
        ],
        details: _emptyDetails(l10n),
      );
    }

    final change = r.avgChange;
    final before = r.returnBefore;
    final breakEven = r.toBreakEven;
    return _View(
      label: l10n.avgCalcNewAvg,
      side: change != null
          ? '${fmtSigned(change, _currency)} (${fmtRate(r.avgChangeRate!)})'
          : (r.buys.length > 1 ? l10n.avgCalcAvgOfBuys(r.buys.length) : ''),
      big: _money(r.avg),
      tiles: [
        BrandStatTile.text(label: l10n.avgCalcBuyCost, value: _money(r.buyCost)),
        BrandStatTile.text(
          label: l10n.avgCalcReturn,
          side: before == null ? null : l10n.avgCalcReturnNow(fmtRate(before)),
          value: fmtRate(r.returnAfter),
          valueColor: r.returnAfter >= 0
              ? pnl.onBrandPositive
              : pnl.onBrandNegative,
        ),
      ],
      details: [
        KeyValueRow(label: l10n.avgCalcTotalQty, value: _shares(l10n, r.totalQty)),
        KeyValueRow(label: l10n.avgCalcTotalCost, value: _money(r.totalCost)),
        if (breakEven != null)
          KeyValueRow(
            label: l10n.avgCalcToBreakEven,
            note: r.buys.length > 1
                ? l10n.avgCalcFromLastBuy
                : l10n.avgCalcFromBuyPrice,
            noteBelow: true,
            value: fmtRate(breakEven),
          ),
        _sumRow(l10n, r.totalCost, r.totalQty, r.avg),
      ],
      // 거래 하나로 옮길 수 있을 때만 — 매수 칸이 여럿이면 어느 것을
      // 기록할지 알 수 없다
      record: src && _buys.length == 1
          ? (price: r.buys.first.price, qty: r.buys.first.qty)
          : null,
    );
  }

  _View _targetView(AppLocalizations l10n, bool src) {
    final out = calcTarget(
      holdQty: _val(_holdQty),
      holdAvg: _val(_holdAvg),
      price: _val(_buyAt),
      target: _val(_target),
    );
    final r = out.result;
    if (r == null) {
      return _View(
        label: l10n.avgCalcNeededQty,
        message: _issueText(l10n, out.issue!),
        soft: out.issue == AvgCalcIssue.incomplete,
        tiles: [
          BrandStatTile.text(label: l10n.avgCalcNeededCost, value: '—'),
          BrandStatTile.text(label: l10n.avgCalcNewAvg, value: '—'),
        ],
        details: _emptyDetails(l10n),
      );
    }
    return _View(
      label: l10n.avgCalcNeededQty,
      side: l10n.avgCalcIfBuyAt(_money(r.price)),
      big: _shares(l10n, r.qty),
      tiles: [
        BrandStatTile.text(label: l10n.avgCalcNeededCost, value: _money(r.cost)),
        BrandStatTile.text(label: l10n.avgCalcNewAvg, value: _money(r.avg)),
      ],
      details: [
        KeyValueRow(label: l10n.avgCalcTotalQty, value: _shares(l10n, r.totalQty)),
        KeyValueRow(label: l10n.avgCalcTotalCost, value: _money(r.totalCost)),
        // 올림한 까닭을 숨기지 않는다 — 91.74주를 92주로 샀다
        if (r.roundedUp)
          KeyValueRow(
            label: l10n.avgCalcExactQty,
            note: l10n.avgCalcRoundedUp(_shares(l10n, r.qty)),
            noteBelow: true,
            value: l10n.sharesCount(r.exactQty, r.exactQty.toStringAsFixed(2)),
          ),
        _sumRow(l10n, r.totalCost, r.totalQty, r.avg),
      ],
      record: src ? (price: r.price, qty: r.qty) : null,
    );
  }

  List<Widget> _emptyDetails(AppLocalizations l10n) => [
        KeyValueRow(label: l10n.avgCalcTotalQty, value: '—'),
        KeyValueRow(label: l10n.avgCalcTotalCost, value: '—'),
      ];

  /// `₩3,586,800 ÷ 180주 = ₩19,927` — 어떻게 나온 숫자인지 보여 준다.
  Widget _sumRow(AppLocalizations l10n, double cost, double qty, double avg) {
    return Padding(
      padding: const EdgeInsets.only(top: 9, bottom: 11),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          '${_money(cost)} ÷ ${_shares(l10n, qty)} = ${_money(avg)}',
          textAlign: TextAlign.right,
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: context.textTertiary),
        ),
      ),
    );
  }

  // ── 화면 ──

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = context.watch<PortfolioProvider>();
    // 종목 없이 열었는데 고를 종목이 있으면 — 목록부터
    if (widget.portfolioId == null && !widget.manual) {
      final groups = loadableHoldings(provider);
      if (groups.isNotEmpty) return _HoldingPicker(groups: groups);
    }
    final pnl = context.watch<PnlColorNotifier>();
    final src = _source(provider);
    final view = _mode == _Mode.average
        ? _averageView(l10n, pnl, src != null)
        : _targetView(l10n, src != null);
    final record = view.record;
    // 키보드가 올라오면 결과를 한 줄로 줄인다 — 칸 자리를 넓힌다
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final sourceArea = _buildSource(context, provider, src);

    return Scaffold(
      backgroundColor: context.scaffoldBg,
      // 버튼이 맨 아래, 광고는 그 위 (리밸런싱 화면과 같은 배치).
      // `bottomNavigationBar`에 두어야 스낵바가 광고를 덮지 않는다.
      bottomNavigationBar: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BottomBannerAd(slot: AdSlot.work),
            if (src != null && record != null)
              _buildRecordButton(context, src, record),
          ],
        ),
      ),
      body: Column(children: [
        _buildHeader(context, view, compact: typing, locked: src != null),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 20),
            children: [
              _buildModeSegment(context),
              if (sourceArea != null) ...[
                const SizedBox(height: 9),
                sourceArea,
              ],
              _section(
                l10n.avgCalcHolding,
                trailing:
                    _mode == _Mode.average ? l10n.avgCalcHoldingHint : null,
              ),
              ListCard(rows: [
                _moneyField(l10n.avgCost, _holdAvg),
                _qtyField(context, provider, _holdQty),
              ]),
              if (_mode == _Mode.average) ...[
                _section(l10n.avgCalcBuys),
                for (var i = 0; i < _buys.length; i++) ...[
                  if (i > 0) const SizedBox(height: DS.cardGap),
                  ListCard(rows: [_buildBuy(context, provider, i)]),
                ],
                const SizedBox(height: 10),
                // 다섯 번이 차면 흐리게 — 없애면 「버튼이 어디 갔지」가 된다
                IgnorePointer(
                  ignoring: _buys.length >= _maxBuys,
                  child: Opacity(
                    opacity: _buys.length >= _maxBuys ? 0.45 : 1,
                    child: DashedAddButton(
                        label: l10n.avgCalcAddBuy, onTap: _addBuy),
                  ),
                ),
              ] else ...[
                _section(l10n.avgCalcTarget),
                ListCard(rows: [
                  _moneyField(l10n.avgCalcBuyPrice, _buyAt),
                  _moneyField(l10n.avgCalcModeTarget, _target),
                ]),
              ],
              _section(l10n.avgCalcDetails),
              ListCard(rows: view.details),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                child: Row(children: [
                  Icon(Icons.info_outline,
                      size: 15, color: context.textTertiary),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(l10n.avgCalcFootnote,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            height: 1.55,
                            color: context.textSecondary)),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _section(String title, {String? trailing}) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 9),
        child: SectionTitle(title: title, trailing: trailing),
      );

  // ── 머리 (결과) ──

  Widget _buildHeader(BuildContext context, _View v,
      {required bool compact, required bool locked}) {
    final l10n = context.l10n;
    final second = context.onBrandSecondary;
    return BrandHeader(
      titleSize: 15,
      titleWeight: FontWeight.w700,
      leading: IconButton(
        tooltip: l10n.a11yBack,
        icon: const Icon(Icons.arrow_back, color: Colors.white),
        onPressed: () => Navigator.pop(context),
      ),
      title: l10n.avgCalcTitle,
      actions: [_currencyChip(context, locked), const SizedBox(width: 10)],
      childPadding: EdgeInsets.fromLTRB(22, 2, 22, compact ? 12 : 18),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text(v.label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: second)),
              const SizedBox(width: 10),
              Expanded(
                child: v.side.isEmpty
                    ? const SizedBox.shrink()
                    : Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(v.side,
                              maxLines: 1,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: second)),
                        ),
                      ),
              ),
            ]),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(v.big ?? '—',
                  style: TextStyle(
                      fontSize: compact ? 26 : DS.displayAmount,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -1.5,
                      height: 1.08)),
            ),
            if (v.message != null) ...[
              const SizedBox(height: 6),
              Text(v.message!,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: v.soft ? FontWeight.w600 : FontWeight.w700,
                      color: v.soft ? second : context.onBrandWarning)),
            ],
            if (!compact) ...[
              const SizedBox(height: 13),
              Row(children: [
                Expanded(child: v.tiles[0]),
                const SizedBox(width: 9),
                Expanded(child: v.tiles[1]),
              ]),
            ],
          ],
        ),
      ),
    );
  }

  /// 어느 통화로 계산하는지 못 박아 둔다. 종목이 없을 때만 눌러서 바꾼다.
  Widget _currencyChip(BuildContext context, bool locked) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(DS.chipRadius),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(_currency,
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.white)),
        if (!locked) ...[
          const SizedBox(width: 3),
          const Icon(Icons.swap_horiz, size: 14, color: Colors.white),
        ],
      ]),
    );
    if (locked) return chip;
    return Tooltip(
      message: context.l10n.avgCalcSwitchCurrency,
      child: InkWell(
        borderRadius: BorderRadius.circular(DS.chipRadius),
        onTap: () => setState(() => _currency = _usd ? 'KRW' : 'USD'),
        // 칩은 작다 — 누르는 자리는 위아래로 넓힌다
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: chip,
        ),
      ),
    );
  }

  // ── 모드 ──

  Widget _buildModeSegment(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.trackBg,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(children: [
        _modeTab(context, l10n.avgCalcModeAverage, _Mode.average),
        const SizedBox(width: 6),
        _modeTab(context, l10n.avgCalcModeTarget, _Mode.target),
      ]),
    );
  }

  Widget _modeTab(BuildContext context, String label, _Mode mode) {
    final on = _mode == mode;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _mode = mode),
          child: Container(
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? context.cardBg : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: on
                  ? const [
                      BoxShadow(
                          color: Color(0x1416130F),
                          blurRadius: 2,
                          offset: Offset(0, 1)),
                    ]
                  : null,
            ),
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w700,
                    color: on ? context.brand : context.textSecondary)),
          ),
        ),
      ),
    );
  }

  // ── 종목 ──

  /// 이 종목 카드. 목록에서 골라 왔으면 「바꾸기」 — 목록으로 돌아간다
  /// (뒤로 가기와 같다). 종목 화면에서 열었으면 바꿀 것이 없다.
  Widget? _buildSource(BuildContext context, PortfolioProvider provider,
      (Portfolio, PortfolioItem)? src) {
    if (src == null) return null;
    return ItemMiniCard(
      item: src.$2,
      trailing: widget.fromPicker
          ? TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(
                foregroundColor: context.brand,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, DS.minTouch),
              ),
              child: Text(context.l10n.avgCalcChangeItem,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
            )
          : null,
    );
  }

  // ── 칸 ──

  GroupedNumberFormatter get _moneyFormat =>
      GroupedNumberFormatter(decimal: _usd, maxDecimals: 2);

  Widget _moneyField(String label, TextEditingController c) => FieldRow(
        label: label,
        controller: c,
        prefix: _usd ? '\$' : '₩',
        decimal: _usd,
        inputFormatters: [_moneyFormat],
      );

  /// 수량 소수점은 달러 종목, 또는 소수점 거래를 켠 계좌의 종목만.
  Widget _qtyField(BuildContext context, PortfolioProvider provider,
      TextEditingController c) {
    final pf = _source(provider)?.$1;
    final decimal = _usd || (pf?.fractionalEnabled ?? false);
    return FieldRow(
      label: context.l10n.transactionQty,
      controller: c,
      suffix: context.l10n.unitShares,
      decimal: decimal,
      inputFormatters: [
        GroupedNumberFormatter(decimal: decimal, maxDecimals: sharesDecimals),
      ],
    );
  }

  Widget _buildBuy(BuildContext context, PortfolioProvider provider, int i) {
    final l10n = context.l10n;
    final b = _buys[i];
    final price = _val(b.price), qty = _val(b.qty);
    final divider =
        Divider(height: 1, thickness: 1, color: context.dividerColor);
    return Column(children: [
      if (_buys.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Expanded(
              child: Text(l10n.avgCalcBuyN(i + 1),
                  style: TextStyle(
                      fontSize: DS.groupLabel,
                      fontWeight: FontWeight.w800,
                      color: context.textTertiary)),
            ),
            Transform.translate(
              offset: const Offset(10, 0),
              child: IconButton(
                tooltip: l10n.avgCalcRemoveBuy(i + 1),
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 18, color: context.textTertiary),
                onPressed: () => _removeBuy(i),
              ),
            ),
          ]),
        ),
      _moneyField(l10n.avgCalcBuyPrice, b.price),
      divider,
      _qtyField(context, provider, b.qty),
      divider,
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(children: [
          Expanded(
            child: Text(l10n.avgCalcAmount,
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: context.textSecondary)),
          ),
          Text(price > 0 && qty > 0 ? _money(price * qty) : '—',
              style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: context.textPrimary)),
        ]),
      ),
    ]);
  }

  /// 새 매수 칸은 바로 위 매수가로 채운다 — 나눠 살 때 값이 비슷하다.
  void _addBuy() {
    if (_buys.length >= _maxBuys) return;
    final b = _BuyFields();
    b.price.text = _buys.last.price.text;
    _listen(b);
    setState(() => _buys.add(b));
  }

  void _removeBuy(int i) {
    final b = _buys[i];
    setState(() => _buys.removeAt(i));
    _exact.remove(b.price);
    _exact.remove(b.qty);
    // 칸이 화면에서 빠진 뒤에 버린다 — 그 전에 버리면 칸이 쓰다 만 것을 쓴다
    WidgetsBinding.instance.addPostFrameCallback((_) => b.dispose());
  }

  // ── 거래로 옮기기 ──

  Widget _buildRecordButton(BuildContext context,
      (Portfolio, PortfolioItem) src, ({double price, double qty}) r) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: SizedBox(
        width: double.infinity,
        height: DS.buttonHeight,
        child: ElevatedButton(
          onPressed: () => _record(src.$1, src.$2, r.price, r.qty),
          style: ElevatedButton.styleFrom(
            backgroundColor: context.brand,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DS.buttonRadius)),
          ),
          child: Text(context.l10n.avgCalcRecord,
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  /// 거래 추가 화면을 이 값으로 채워 연다. 저장하면 계산기도 닫는다 —
  /// 돌아왔을 때 옛 숫자가 그대로 있으면 저장이 됐는지 헷갈린다.
  Future<void> _record(
      Portfolio pf, PortfolioItem item, double price, double qty) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TransactionFormScreen(
          portfolio: pf,
          item: item,
          initialPrice: price,
          initialQuantity: qty,
        ),
      ),
    );
    if (saved != true || !mounted) return;
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(
      content: Text(l10n.avgCalcRecorded),
      duration: const Duration(seconds: 2),
    ));
  }
}

/// 계산기에 불러올 수 있는 종목 — 예수금과 다 판 종목은 뺀다. 계좌별로 묶는다.
List<(Portfolio, List<PortfolioItem>)> loadableHoldings(PortfolioProvider p) {
  bool ok(PortfolioItem i) => !i.isCash && i.shares > sharesEpsilon;
  return [
    for (final pf in p.portfolios)
      if (pf.items.any(ok)) (pf, pf.items.where(ok).toList()),
  ];
}

/// 종목 없이 계산기를 열면 먼저 보이는 화면 — 「어느 종목을 계산할까요?」
///
/// 빈 계산기 위에 「불러오기」 한 줄을 두었더니 그 줄을 지나쳐 숫자를 손으로
/// 쳤다(2026-12-08 사용자 지적). 종목이 있는 사람에게 맞는 길은 고르기라서
/// 목록을 먼저 보인다. 고르면 그 종목으로 채운 계산기가 새 화면으로 열린다.
/// 계좌가 여럿이면 계좌별로 묶는다 — 같은 종목이 두 계좌에 있을 수 있다.
class _HoldingPicker extends StatelessWidget {
  final List<(Portfolio, List<PortfolioItem>)> groups;

  const _HoldingPicker({required this.groups});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: context.scaffoldBg,
      bottomNavigationBar: const SafeArea(
          top: false, child: BottomBannerAd(slot: AdSlot.work)),
      body: Column(children: [
        BrandHeader(
          titleSize: 15,
          titleWeight: FontWeight.w700,
          leading: IconButton(
            tooltip: l10n.a11yBack,
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: l10n.avgCalcTitle,
          childPadding: const EdgeInsets.fromLTRB(22, 2, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(l10n.avgCalcPickTitle,
                    maxLines: 1,
                    style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: Colors.white)),
              ),
              const SizedBox(height: 4),
              Text(l10n.avgCalcPickDesc,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.onBrandSecondary)),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            children: [
              // 목록에 없는 종목(다른 계좌 · 처음 사는 종목)은 손으로 —
              // 목록이 길어도 찾게 맨 위에 둔다
              InkWell(
                borderRadius: BorderRadius.circular(DS.badgeRadius),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          const AvgCostCalculatorScreen(manual: true)),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: DS.minTouch),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    // 한 문장으로 묶는다 — 좁은 폰 · 큰 글씨에서는 통째로
                    // 다음 줄로 넘어가고, 넘치지 않는다
                    child: Row(children: [
                      Flexible(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: '${l10n.avgCalcNotListed}  '),
                            TextSpan(
                                text: l10n.avgCalcManual,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: context.brand)),
                          ]),
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: context.textSecondary),
                        ),
                      ),
                      Icon(Icons.chevron_right,
                          size: 18, color: context.brand),
                    ]),
                  ),
                ),
              ),
              for (final (pf, items) in groups) ...[
                if (groups.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 7),
                    child: Text(pf.name,
                        style: TextStyle(
                            fontSize: DS.groupLabel,
                            fontWeight: FontWeight.w800,
                            color: context.sectionLabel)),
                  )
                else
                  const SizedBox(height: 4),
                ListCard(rows: [
                  for (final item in items) _row(context, pf, item),
                ]),
                const SizedBox(height: 6),
              ],
            ],
          ),
        ),
      ]),
    );
  }

  Widget _row(BuildContext context, Portfolio pf, PortfolioItem item) {
    final l10n = context.l10n;
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AvgCostCalculatorScreen(
              portfolioId: pf.id, itemId: item.id, fromPicker: true),
        ),
      ),
      // 이름 아래 줄에 수량 · 평단가 — 다른 종목 목록과 같은 배치다.
      // 이름 옆에 나란히 두면 좁은 폰 · 큰 글씨에서 넘친다.
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  MarketChip(market: item.market, label: item.market),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(item.displayName(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: context.textPrimary)),
                  ),
                ]),
                const SizedBox(height: 4),
                // 보유 수량 · 평단가 — 계산기에 채워질 두 숫자
                Text(
                    '${l10n.sharesCount(item.shares, formatSharesGrouped(item.shares))}'
                    ' · ${fmtPrice(item.avgPrice, item.market)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: DS.body,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Transform.translate(
            offset: const Offset(4, 0),
            child: Icon(Icons.chevron_right,
                size: 18, color: context.textTertiary),
          ),
        ]),
      ),
    );
  }
}
