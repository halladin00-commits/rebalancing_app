import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../services/undo_service.dart';
import '../utils/rebalancer.dart';
import '../models/portfolio.dart';
import '../services/asset_backfill_service.dart';
import '../services/review_service.dart';
import '../theme/design_system.dart';
import '../utils/money_format.dart';
import '../utils/share_format.dart';
import '../widgets/word_text.dart';

/// 조정 제안을 거래 내역으로 한 번에 기록하는 화면 (시안 v20c).
///
/// 예전에는 다이얼로그였다. 3건을 기록하려고 거래 추가 화면을 세 번 여는 대신
/// **한 장에서 수량·단가만 고쳐** 한꺼번에 넣는다.
///
/// 제안은 주문을 내지 않는다 — 증권사에서 실제로 체결한 수량·단가로 고쳐 넣어야
/// 다음 조정이 정확해진다. 단가는 제안 시점 현재가를 채워 두기만 한다.
class BulkTransactionScreen extends StatefulWidget {
  final Portfolio pf;
  final RebalanceResult rb;

  const BulkTransactionScreen({super.key, required this.pf, required this.rb});

  @override
  State<BulkTransactionScreen> createState() => _BulkTransactionScreenState();
}

class _BulkTransactionScreenState extends State<BulkTransactionScreen> {
  late final List<RebalanceItemResult> _tradeable;
  late final Map<String, TextEditingController> _qtyCtrl;
  late final Map<String, TextEditingController> _priceCtrl;
  late final Map<String, bool> _isBuyMap;

  /// 거래일은 **한 번만** 고른다 — 같은 날 한 묶음으로 체결한 것이므로.
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _tradeable =
        widget.rb.results.where((r) => !r.isCash && r.delta != 0).toList();
    _qtyCtrl = {
      for (final r in _tradeable)
        r.id: TextEditingController(text: formatShares(r.delta.abs()))
    };
    _priceCtrl = {
      for (final r in _tradeable)
        r.id: TextEditingController(
            text: _priceStr(
                widget.pf.items.firstWhere((i) => i.id == r.id).currentPrice))
    };
    _isBuyMap = {for (final r in _tradeable) r.id: r.delta > 0};
  }

  @override
  void dispose() {
    for (final c in _qtyCtrl.values) {
      c.dispose();
    }
    for (final c in _priceCtrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _priceStr(double p) =>
      p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toStringAsFixed(2);

  String _trimZero(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(3);

  double _qty(String id) => double.tryParse(_qtyCtrl[id]!.text) ?? 0;
  double _price(String id) => double.tryParse(_priceCtrl[id]!.text) ?? 0;

  /// 종목 통화 → 포트 통화 환산 배수.
  double _fx(PortfolioItem item) {
    if (item.market == 'US' && widget.pf.currency == 'KRW') {
      return widget.pf.exchangeRate;
    }
    if (item.market == 'KR' && widget.pf.currency == 'USD') {
      return 1.0 / widget.pf.exchangeRate;
    }
    return 1.0;
  }

  /// 포트 통화 기준 거래 금액.
  double _amount(RebalanceItemResult r) {
    final item = widget.pf.items.firstWhere((i) => i.id == r.id);
    return _qty(r.id) * _price(r.id) * _fx(item);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: context.scaffoldBg,
      body: Column(children: [
        _buildHeader(context),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),
            children: [
              _buildDateCard(context),
              const SizedBox(height: 9),
              for (final r in _tradeable) ...[
                _buildTradeCard(context, r),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 1),
              _buildSummary(context),
              _note(context, l10n.priceIsProposalNote),
              // 예수금 항목이 없으면 고칠 것도 없다 — 그런 사람에게
              // 「예수금을 고쳐 주세요」라고 할 이유가 없다.
              if (widget.pf.items.any((i) => i.isCash))
                _note(context, l10n.cashCheckAfterTrade),
            ],
          ),
        ),
        _buildCta(context),
      ]),
    );
  }

  // ── 헤더 ──

  Widget _buildHeader(BuildContext context) {
    final l10n = context.l10n;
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
                tooltip: context.l10n.a11yClose,
              icon: const Icon(Icons.close, color: Colors.white, size: 22),
                onPressed: () => Navigator.pop(context, false),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.recordNTradesTitle(_tradeable.length),
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: Colors.white)),
                    const SizedBox(height: 1),
                    Text('${widget.pf.name} · ${l10n.fromProposal}',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: context.onBrandSecondary),
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 12),
            ]),
          ),
        ),
      ),
    );
  }

  // ── 거래일 (한 번만 고른다) ──

  Widget _buildDateCard(BuildContext context) {
    final l10n = context.l10n;
    return GestureDetector(
      onTap: _pickDate,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 13),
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
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l10n.transactionDate,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.textStrong)),
              const SizedBox(height: 3),
              Text(l10n.appliedToAllN(_tradeable.length),
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: context.textTertiary)),
            ]),
          ),
          Text(
              '${_date.year}.${_date.month.toString().padLeft(2, '0')}'
              '.${_date.day.toString().padLeft(2, '0')}',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: context.textPrimary)),
          const SizedBox(width: 8),
          Icon(Icons.edit_calendar, size: 20, color: context.brand),
        ]),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  // ── 거래 한 건 ──

  Widget _buildTradeCard(BuildContext context, RebalanceItemResult r) {
    final l10n = context.l10n;
    final item = widget.pf.items.firstWhere((i) => i.id == r.id);
    final isBuy = _isBuyMap[r.id]!;
    final crossesFx = _fx(item) != 1.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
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
          _sideToggle(r.id, isBuy),
          const SizedBox(width: 10),
          Expanded(
            // 어느 종목 값을 적는지 모르면 안 된다 — 두 줄까지 쓴다
            child: WordText(item.displayName(context),
                maxLines: 2,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: context.textPrimary)),
          ),
          const SizedBox(width: 8),
          Text(fmtMoney(_amount(r), widget.pf.currency),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: context.textPrimary)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: _field(l10n.transactionQty, _qtyCtrl[r.id]!,
                  // 소수점을 쓸지는 계좌의 스위치 하나가 정한다
                  isInt: !Rebalancer.allowsFractional(widget.pf, item))),
          const SizedBox(width: 8),
          // **단가에 통화를 붙인다.** 금액은 포트 통화(₩)로 적으면서 단가는
          // 종목 통화(NVIDIA면 $)라, 표시가 없으면 같은 행에 두 통화가
          // 섞인 채로 구분이 안 된다. 고쳐 넣다가 원화 금액을 달러 칸에
          // 적기 쉽다.
          Expanded(
              child: _field(l10n.transactionPrice, _priceCtrl[r.id]!,
                  prefix: item.market == 'US' ? '\$' : '₩')),
        ]),
        if (crossesFx) ...[
          const SizedBox(height: 8),
          Text(
              l10n.fxConverted(
                  fmtPrice(widget.pf.exchangeRate, widget.pf.currency),
                  fmtMoney(_amount(r), widget.pf.currency)),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: context.textTertiary)),
        ],
      ]),
    );
  }

  Widget _field(String label, TextEditingController ctl,
      {bool isInt = false, String? prefix}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: context.textSecondary)),
      const SizedBox(height: 4),
      TextField(
        controller: ctl,
        keyboardType: TextInputType.numberWithOptions(decimal: !isInt),
        textAlign: TextAlign.right,
        // 금액이 바로 따라 움직여야 무엇을 고치는지 보인다
        onChanged: (_) => setState(() {}),
        style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: context.textPrimary),
        decoration: InputDecoration(
          filled: true,
          fillColor: context.fieldFill,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DS.tileRadius),
              borderSide: BorderSide(color: context.borderColor)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DS.tileRadius),
              borderSide: BorderSide(color: context.borderColor)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DS.tileRadius),
              borderSide: BorderSide(color: context.brand, width: 1.5)),
          prefixIcon: prefix == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(left: 10, right: 2),
                  child: Text(prefix,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: context.textSecondary)),
                ),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 0, minHeight: 0),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          isDense: true,
        ),
      ),
    ]);
  }

  Widget _sideToggle(String id, bool isBuy) {
    final l10n = context.l10n;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: context.borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _sideBtn(id, true, isBuy, l10n.transactionBuy, context.brandOnLight,
            context.pnlUpTint),
        Container(width: 1, color: context.borderColor),
        _sideBtn(id, false, isBuy, l10n.transactionSell,
            context.watch<PnlColorNotifier>().negativeColor,
            context.pnlDownTint),
      ]),
    );
  }

  Widget _sideBtn(String id, bool targetBuy, bool currentBuy, String label,
      Color fg, Color bg) {
    final selected = targetBuy == currentBuy;
    return GestureDetector(
      onTap: () => setState(() => _isBuyMap[id] = targetBuy),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        color: selected ? bg : Colors.transparent,
        child: Text(label,
            style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? fg : context.textTertiary)),
      ),
    );
  }

  // ── 합계 ──

  /// 수수료 요약. **포트 설정을 따르므로** 여기서 고칠 수 없다.
  Widget _buildSummary(BuildContext context) {
    final l10n = context.l10n;
    final pf = widget.pf;

    double commission = 0;
    if (pf.commissionEnabled) {
      for (final r in _tradeable) {
        commission += _amount(r) * pf.commissionRate / 100;
      }
    }

    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.textSecondary)),
            ),
            Text(value,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary)),
          ]),
        );

    // **숫자를 내는 자리다.** 「조정 후 예수금」을 뺀 뒤로 낼 것이 수수료
    // 하나뿐이라, 수수료도 없으면 상자를 만들지 않는다 — 예전에는 빈 상자에
    // 경고문만 남아 안내 하나가 이유 없이 상자를 두르고 있었다.
    if (!pf.commissionEnabled) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 13),
      decoration: BoxDecoration(
        color: context.subtleFill,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        line(
            l10n.commissionAutoSum(
                _trimZero(pf.commissionRate), _tradeable.length),
            fmtMoney(commission, pf.currency)),
      ]),
    );
  }

  /// ⓘ 한 줄짜리 안내. 같은 級의 말은 같은 모양으로 낸다.
  Widget _note(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline, size: 15, color: context.textTertiary),
        const SizedBox(width: 7),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.55,
                  color: context.textSecondary)),
        ),
      ]),
    );
  }

  // ── 기록 ──

  Widget _buildCta(BuildContext context) {
    return Container(
      color: context.scaffoldBg,
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 16 + MediaQuery.of(context).padding.bottom),
      child: SizedBox(
        width: double.infinity,
        height: 50,
        child: ElevatedButton(
          onPressed: _saving ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: context.brand,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DS.buttonRadius)),
          ),
          child: Text(context.l10n.recordNButton(_tradeable.length),
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    final provider = context.read<PortfolioProvider>();
    final stamp = DateTime.now().millisecondsSinceEpoch;

    // 되돌리기용으로 **바꾸기 전 상태**를 먼저 붙잡는다.
    // 기록한 뒤에 읽으면 이미 바뀐 값이라 되돌릴 수가 없다.
    final pfNow = provider.getPortfolio(widget.pf.id);
    final undoTx = <({String itemId, String txId})>[];
    final lastRebalancedBefore = pfNow?.lastRebalancedAt;

    for (var i = 0; i < _tradeable.length; i++) {
      final r = _tradeable[i];
      final qty = _qty(r.id);
      final price = _price(r.id);
      if (qty <= 0 || price <= 0) continue;
      final tx = StockTransaction(
        id: '${stamp}_$i',
        date: _date,
        quantity: qty * (_isBuyMap[r.id]! ? 1.0 : -1.0),
        price: price,
      );
      await provider.upsertTransaction(widget.pf.id, r.id, tx);
      undoTx.add((itemId: r.id, txId: tx.id));
    }

    // **예수금은 건드리지 않는다.** 세금·체결가·환율·이자까지 앱이 알 수
    // 없어서 계산해 봐야 매번 조금씩 틀리고, 그 오차가 조정할 때마다 쌓인다.
    // 기록이 끝나면 사용자가 증권사에서 확인해 직접 적는다.
    //
    // 추가 입금액은 이번 조정에 쓴 값이라 0으로 되돌린다.
    await provider.setAdditionalInvestment(widget.pf.id, 0);

    // **여기가 리밸런싱을 실행한 순간이다.** 이 시각을 남겨야 「마지막으로
    // 언제 손봤나」에 답할 수 있다 — 밴드(허용 편차)만 있고 기간이 없으면
    // 반년·1년마다 하는 규율을 지킬 수가 없다.
    //
    // 거래 하나를 따로 넣는 화면에서는 찍지 않는다. 종목 하나를 사는 건
    // 리밸런싱이 아니고, 아무 거래에나 찍으면 이 값이 아무 뜻도 없어진다.
    await provider.markRebalanced(widget.pf.id, _date);

    // 한 번에 수십 건이 들어간다. 잘못 눌렀거나 실제로는 체결이 안 됐으면
    // 하나씩 지우게 두지 않는다.
    await UndoService.save(UndoBatch(
      portfolioId: widget.pf.id,
      kind: UndoBatch.kindProposal,
      at: stamp,
      transactions: undoTx,
      // 예수금은 이제 앱이 안 건드리므로 되돌릴 것도 없다.
      // (예전 배치에는 값이 들어 있어 되돌리기가 그대로 동작한다)
      lastRebalancedBefore: lastRebalancedBefore,
    ));

    if (!mounted) return;
    ReviewService.onRebalancingApplied(
        firstTransaction:
            AssetBackfillService.firstTransactionDay(provider.portfolios));
    Navigator.pop(context, true);
    // 여기서는 전면 광고를 띄우지 않는다.
    //
    // 방금 **돈을 기록한 사람**이다. 계좌를 맞춘 직후가 이 앱을 가장 믿는
    // 순간인데, 거기에 광고를 끼우면 그 신뢰를 판 것이 된다. 게다가 조정은
    // 한 달에 한두 번이라 노출도 얼마 안 된다 — 잃는 것에 비해 얻는 게 없다.
    // (전면 광고는 이제 앱을 켤 때만 뜬다 — `full_screen_ads.dart`.)
    // 대신 별점 창은 이 순간에 묻는다(`ReviewService`) — 앱이 할 일을 다 한 때다.
  }
}
