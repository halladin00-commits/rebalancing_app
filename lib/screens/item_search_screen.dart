import 'dart:async';

import 'package:flutter/material.dart';

import '../utils/josa.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/portfolio.dart';
import '../services/api_service.dart';
import '../services/stock_search_service.dart';
import '../theme/design_system.dart';
import 'holdings_import_screen.dart';
import 'item_form_screen.dart';
import '../widgets/list_card.dart';

/// 종목 추가 · 검색 (시안 v13a).
///
/// 다이얼로그 안에 검색창을 넣으면 키보드가 올라올 자리가 없다.
/// 시안은 전체 화면이다 — 검색 → 시장 필터 → 결과에서 바로 담기.
/// 목록에 없으면 직접 등록으로 빠진다.
class ItemSearchScreen extends StatefulWidget {
  final Portfolio portfolio;
  const ItemSearchScreen({super.key, required this.portfolio});

  @override
  State<ItemSearchScreen> createState() => _ItemSearchScreenState();
}

enum _Filter { all, kr, us, cash }

class _ItemSearchScreenState extends State<ItemSearchScreen> {
  final _ctl = TextEditingController();
  _Filter _filter = _Filter.all;
  List<StockSearchResult> _results = [];
  bool _loading = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    if (q.trim().isEmpty) {
      setState(() {
        _results = [];
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    // 글자마다 API를 때리지 않는다
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    final found = await StockSearchService.search(q);
    if (!mounted) return;
    setState(() {
      _results = found;
      _loading = false;
    });
  }

  List<StockSearchResult> get _filtered => switch (_filter) {
        _Filter.kr => _results.where((r) => r.market == 'KR').toList(),
        _Filter.us => _results.where((r) => r.market == 'US').toList(),
        _ => _results,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cashMode = _filter == _Filter.cash;

    return Scaffold(
      backgroundColor: context.scaffoldBg,
      resizeToAvoidBottomInset: true,
      body: Column(children: [
        _buildHeader(context),
        // 찾기 시작했으면 치운다 — 키보드가 올라오면 결과 볼 자리가 모자란다
        if (holdingsCaptureOffered(context) &&
            !cashMode &&
            _ctl.text.trim().isEmpty)
          _buildCaptureCard(context),
        _buildSearchField(context),
        _buildFilters(context),
        Expanded(
          child: cashMode
              ? _buildCashPane(context)
              : _buildResults(context, l10n),
        ),
        _buildManualEntry(context),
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
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.addStock,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: Colors.white)),
                    const SizedBox(height: 1),
                    // 어느 포트에 담는지 밝힌다
                    Text(widget.portfolio.name,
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

  // ── 잔고 캡처 ──

  /// 종목을 하나씩 찾아 담기 전에, **한꺼번에 담는 길**을 먼저 보여 준다.
  ///
  /// 포트 메뉴 안에만 있을 때는 만든 사람도 못 찾았다. 종목을 담으러 온
  /// 사람이 가장 먼저 보는 자리가 여기다.
  Widget _buildCaptureCard(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 0),
      child: Material(
        color: context.brand,
        borderRadius: BorderRadius.circular(DS.tileRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(DS.tileRadius),
          onTap: () => _openCapture(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(children: [
              const Icon(Icons.document_scanner_outlined,
                  size: 22, color: Colors.white),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.captureCardTitle,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              color: Colors.white)),
                      const SizedBox(height: 2),
                      Text(l10n.captureCardDesc,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: context.onBrandSecondary)),
                    ]),
              ),
              const Icon(Icons.chevron_right, size: 20, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _openCapture(BuildContext context) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final added = await nav.push<int?>(MaterialPageRoute(
        builder: (_) =>
            HoldingsImportScreen(portfolioId: widget.portfolio.id)));
    if (!mounted || added == null || added == 0) return;
    // 한꺼번에 담았으면 더 찾을 것이 없다 — 포트로 돌려보낸다
    messenger.showSnackBar(SnackBar(content: Text(l10n.holdingsAdded(added))));
    nav.pop();
  }

  // ── 검색창 ──

  Widget _buildSearchField(BuildContext context) {
    return Padding(
      // **열쇠를 떼지 않는다.** 바로 위의 캡처 카드는 첫 글자를 치는 순간
      // 사라진다. 열쇠가 없으면 플러터가 카드가 있던 자리에 입력칸을 새로
      // 만들어, 첫 글자에 글자판이 닫히고 치던 글자도 이어지지 않는다.
      key: const ValueKey('stock-search-field'),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 0),
      child: TextField(
        controller: _ctl,
        // **자동 포커스를 쓰지 않는다.** 키보드가 즉시 올라오면 화면 맨 아래
        // `직접 입력해서 추가`를 덮는다. 티커를 모르는 종목(비상장·소형주)에는
        // 그쪽이 주 경로인데, 키보드에 가려 있으면 없는 것과 같다.
        // 검색이 목적인 사람은 어차피 검색창을 누른다.
        autofocus: false,
        onChanged: _onChanged,
        style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: context.textPrimary),
        decoration: InputDecoration(
          hintText: context.l10n.searchHint,
          hintStyle: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w500, color: context.textHint),
          prefixIcon: Icon(Icons.search, size: 20, color: context.textTertiary),
          suffixIcon: _ctl.text.isEmpty
              ? null
              : IconButton(
                  tooltip: context.l10n.a11yClearInput,
              icon: Icon(Icons.cancel,
                      size: 18, color: context.textTertiary),
                  onPressed: () {
                    _ctl.clear();
                    _onChanged('');
                  },
                ),
          filled: true,
          fillColor: context.cardBg,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DS.tileRadius),
              borderSide: BorderSide(color: context.borderColor)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DS.tileRadius),
              borderSide: BorderSide(color: context.borderColor)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DS.tileRadius),
              borderSide: BorderSide(color: context.brand, width: 1.5)),
        ),
      ),
    );
  }

  // ── 시장 필터 ──

  Widget _buildFilters(BuildContext context) {
    final l10n = context.l10n;
    final items = <(_Filter, String)>[
      (_Filter.all, l10n.filterAll),
      (_Filter.kr, l10n.filterKr),
      (_Filter.us, l10n.filterUs),
      (_Filter.cash, l10n.cash),
    ];
    return SizedBox(
      height: 50,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 0),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final (f, label) = items[i];
          final active = _filter == f;
          return GestureDetector(
            onTap: () => setState(() => _filter = f),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? context.brand : context.cardBg,
                borderRadius: BorderRadius.circular(DS.chipRadius),
                border: Border.all(
                    color: active ? context.brand : context.borderColor),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : context.textSecondary)),
            ),
          );
        },
      ),
    );
  }

  // ── 결과 ──

  Widget _buildResults(BuildContext context, dynamic l10n) {
    if (_loading) {
      return Center(
          child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: context.brand)));
    }
    if (_ctl.text.trim().isEmpty) {
      return _hint(context, Icons.search, l10n.searchPrompt);
    }
    final list = _filtered;
    if (list.isEmpty) {
      // 결과가 0건이면 다음 행동은 하나뿐이다. 화면 아래 링크를 찾게 두지 않고
      // 여기로 올린다.
      return _hint(context, Icons.search_off, l10n.searchNoResult,
          action: _filter == _Filter.cash ? null : () => _openForm(context),
          actionLabel: l10n.manualEntryHint);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 11, 16, 16),
      children: [
        ListCard(rows: [for (final r in list) _buildResultRow(context, r)]),
      ],
    );
  }

  Widget _buildResultRow(BuildContext context, StockSearchResult r) {
    return ListRow(
      leading: MarketChip(market: r.market, label: r.market),
      title: r.name,
      titleSize: 14.5,
      // 「애플」로 찾았는데 줄에는 Apple Inc.만 보이면 맞게 찾았는지 모른다
      subtitle: Text(
          r.koName != null &&
                  Localizations.localeOf(context).languageCode == 'ko'
              ? '${r.ticker} · ${r.koName}'
              : r.ticker,
          style: TextStyle(
              fontSize: DS.body,
              fontWeight: FontWeight.w600,
              color: context.textSecondary)),
      amount: '',
      padding: const EdgeInsets.symmetric(vertical: 12),
      onTap: () => _add(context, r),
      trailing: Icon(Icons.add_circle, size: 22, color: context.brand),
    );
  }

  Widget _hint(BuildContext context, IconData icon, String text,
      {VoidCallback? action, String? actionLabel}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 30, color: context.textDisabled),
          const SizedBox(height: 10),
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  height: 1.6,
                  fontWeight: FontWeight.w600,
                  color: context.textTertiary)),
          if (action != null && actionLabel != null) ...[
            const SizedBox(height: 16),
            GestureDetector(
              onTap: action,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                decoration: BoxDecoration(
                  color: context.brand,
                  borderRadius: BorderRadius.circular(DS.chipRadius),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.edit_note, size: 18, color: Colors.white),
                  const SizedBox(width: 7),
                  Text(actionLabel,
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  /// 현금(예수금)은 검색 대상이 아니라 바로 만드는 항목이다.
  Widget _buildCashPane(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.cashAddHint,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  height: 1.6,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
          const SizedBox(height: 14),
          SizedBox(
            height: DS.buttonHeight,
            child: ElevatedButton(
              onPressed: () => _openForm(context, isCash: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.brand,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(DS.buttonRadius)),
                padding: const EdgeInsets.symmetric(horizontal: 22),
              ),
              child: Text(l10n.cashAddButton,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      ),
    );
  }

  // ── 직접 등록 ──

  Widget _buildManualEntry(BuildContext context) {
    if (_filter == _Filter.cash) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: InkWell(
        onTap: () => _openForm(context),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.borderColor)),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.edit_note, size: 20, color: context.brand),
            const SizedBox(width: 7),
            Text(context.l10n.manualEntryHint,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.brand)),
          ]),
        ),
      ),
    );
  }

  // ── 담기 ──

  Future<void> _add(BuildContext context, StockSearchResult r) async {
    final pf = widget.portfolio;
    // 이미 있는 종목이면 그 종목으로 돌려보낸다 — 중복으로 담기지 않게
    final dup = pf.items.where((i) => i.ticker == r.ticker).firstOrNull;
    if (dup != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.alreadyInPortfolio(
            withJosa(r.name, Josa.eunNeun, korean: Localizations.localeOf(context).languageCode == 'ko'),
          )),
        ),
      );
      return;
    }

    // 현재가를 미리 받아 둔다 — 실패해도 0으로 두고 진행한다
    double price = 0;
    final res = await ApiService.fetchStockPrice(r.ticker, r.market);
    if (res.ok && res.data != null) price = res.data!.currentPrice;
    if (!mounted) return;

    _openForm(context,
        preset: PortfolioItem(
          id: DateTime.now().millisecondsSinceEpoch.toRadixString(36),
          name: r.name,
          ticker: r.ticker,
          market: r.market,
          currentPrice: price,
        ));
  }

  void _openForm(BuildContext context,
      {PortfolioItem? preset, bool isCash = false}) {
    // 검색 화면은 여러 종목을 연달아 넣는 동안 열려 있다 — 방금 넣으면서 만든
    // 묶음도 보이게 저장소에서 지금 것을 읽는다.
    final pf = context
            .read<PortfolioProvider>()
            .getPortfolio(widget.portfolio.id) ??
        widget.portfolio;
    void added(PortfolioItem item) {
      // 검색 화면은 **닫지 않는다.** 종목을 열 개 담으려면 열 번
      // 처음부터 들어와야 했다. 폼은 스스로 닫히므로 여기 남아
      // 바로 다음 종목을 담을 수 있다. 다 담았으면 사용자가 닫는다.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(context.l10n.itemAdded(item.name)),
          duration: const Duration(seconds: 2),
        ));
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItemFormScreen(
          preset: preset ??
              (isCash
                  ? PortfolioItem(
                      id: DateTime.now().millisecondsSinceEpoch.toRadixString(36),
                      name: context.l10n.cash,
                      market: 'CASH',
                      isCash: true,
                    )
                  : null),
          otherWeights:
              pf.weighedItems.fold<double>(0, (s, i) => s + i.targetWeight),
          currency: pf.currency,
          groups: pf.groups,
          groupSizes: {
            for (final g in pf.groups) g.id: pf.membersOf(g.id).length
          },
          onSave: (item) {
            context.read<PortfolioProvider>().addItem(pf.id, item);
            added(item);
          },
          onSaveToGroup: (item, pick) {
            context.read<PortfolioProvider>().addItem(pf.id, item,
                groupId: pick.groupId, newGroupName: pick.newName);
            added(item);
          },
        ),
      ),
    );
  }
}
