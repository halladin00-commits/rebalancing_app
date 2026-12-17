import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/portfolio.dart';
import '../theme/design_system.dart';
import '../utils/money_format.dart';
import '../utils/share_format.dart';
import '../widgets/app_menu.dart';
import '../widgets/list_card.dart';

/// 종목 정리 — 순서 바꾸기 · 묶기 (시안 2026-12-17).
///
/// 예전 「종목 목록 편집」(끌어서 순서 · 수정 · 삭제)을 대신한다. 거기에
/// **골라서 묶기**를 얹었다 — 종목을 고르면 아래에 「새 묶음 만들기」 ·
/// 「묶음으로 옮기기」 · 「묶음에서 빼기」가 뜬다.
///
/// 바꾸는 즉시 저장한다(예전 편집과 같다). 묶기 · 옮기기 · 풀기는
/// **종목의 목표 비중을 바꾸지 않는다**([Portfolio.createGroup]).
class OrganizeItemsScreen extends StatefulWidget {
  final String portfolioId;

  /// 종목 수정 · 삭제 — 자산 화면이 쓰던 것을 그대로 받는다.
  final void Function(Portfolio pf, PortfolioItem item) onEdit;
  final void Function(Portfolio pf, PortfolioItem item) onDelete;

  const OrganizeItemsScreen({
    super.key,
    required this.portfolioId,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<OrganizeItemsScreen> createState() => _OrganizeItemsScreenState();
}

class _OrganizeItemsScreenState extends State<OrganizeItemsScreen> {
  final Set<String> _selected = {};

  bool get _isKo => Localizations.localeOf(context).languageCode == 'ko';

  PortfolioProvider get _provider => context.read<PortfolioProvider>();

  @override
  Widget build(BuildContext context) {
    return Consumer<PortfolioProvider>(builder: (context, provider, _) {
      final pf = provider.getPortfolio(widget.portfolioId);
      if (pf == null) {
        return Scaffold(
            body: Center(child: Text(context.l10n.portfolioNotFound)));
      }
      // 지워진 종목 · 묶을 수 없는 예수금은 고른 것에서 뺀다
      _selected.removeWhere((id) =>
          !pf.items.any((i) => i.id == id && !i.isCash));

      final groups = [
        for (final g in pf.groups)
          if (pf.membersOf(g.id).isNotEmpty) g
      ];
      final loose = pf.ungroupedItems;

      return Scaffold(
        backgroundColor: context.scaffoldBg,
        bottomNavigationBar:
            _selected.isEmpty ? null : _buildSelectionBar(context, pf),
        body: Column(children: [
          _buildHeader(context, pf),
          Expanded(
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    _isKo
                        ? '≡를 끌어 순서를 바꾸고, 종목을 골라 묶습니다.'
                        : 'Drag ≡ to reorder. Select holdings to group them.',
                    style: TextStyle(
                        fontSize: DS.body,
                        fontWeight: FontWeight.w500,
                        height: 1.5,
                        color: context.textSecondary),
                  ),
                ),
              ),
              for (var gi = 0; gi < groups.length; gi++) ...[
                _sectionHeader(context,
                    title: groups[gi].name,
                    count: pf.membersOf(groups[gi].id).length,
                    menu: _groupMenu(pf, groups, gi)),
                _section(context, pf, pf.membersOf(groups[gi].id)),
              ],
              if (loose.isNotEmpty) ...[
                _sectionHeader(context,
                    title: _isKo ? '묶지 않음' : 'Not grouped',
                    count: loose.where((i) => !i.isCash).length),
                _section(context, pf, loose),
              ],
              SliverToBoxAdapter(
                  child: SizedBox(
                      height: 24 + MediaQuery.paddingOf(context).bottom)),
            ]),
          ),
        ]),
      );
    });
  }

  // ── 머리 ──

  Widget _buildHeader(BuildContext context, Portfolio pf) {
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(children: [
              IconButton(
                tooltip: context.l10n.a11yBack,
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_isKo ? '종목 정리' : 'Organize holdings',
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: Colors.white)),
                    const SizedBox(height: 1),
                    Text(pf.name,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: context.onBrandSecondary),
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              // 바꾸는 즉시 저장된다 — 「완료」는 나가는 길일 뿐이다
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.l10n.done,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 4),
            ]),
          ),
        ),
      ),
    );
  }

  // ── 묶음 · 묶지 않음 구역 ──

  Widget _sectionHeader(BuildContext context,
      {required String title, required int count, Widget? menu}) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
      sliver: SliverToBoxAdapter(
        child: SizedBox(
          height: 36,
          child: Row(children: [
            Flexible(
              child: Text.rich(
                TextSpan(text: title, children: [
                  TextSpan(
                    text: _isKo ? ' · $count종목' : ' · $count',
                    style: TextStyle(
                        fontSize: DS.body + 1,
                        fontWeight: FontWeight.w500,
                        color: context.textTertiary),
                  ),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: DS.rowName,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: context.textPrimary),
              ),
            ),
            if (menu != null) menu,
          ]),
        ),
      ),
    );
  }

  /// 한 구역의 종목들 — 구역 안에서만 끌어 옮긴다. 다른 묶음으로 보내는 건
  /// 골라서 「묶음으로 옮기기」다. 끌어서 넘기면 실수로 묶음이 바뀐다.
  Widget _section(BuildContext context, Portfolio pf, List<PortfolioItem> rows) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverReorderableList(
        itemCount: rows.length,
        onReorder: (o, n) => _reorderWithin(pf, rows, o, n),
        proxyDecorator: (child, _, __) => Material(
          color: Colors.transparent,
          elevation: 4,
          borderRadius: BorderRadius.circular(DS.listCardRadius),
          child: child,
        ),
        itemBuilder: (context, i) =>
            _row(context, pf, rows[i], i, key: ValueKey(rows[i].id)),
      ),
    );
  }

  Widget _row(BuildContext context, Portfolio pf, PortfolioItem item, int index,
      {required Key key}) {
    final selectable = !item.isCash;
    final selected = _selected.contains(item.id);
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? context.brandTint : context.cardBg,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(DS.listCardRadius),
          onTap: selectable ? () => _toggle(item.id) : null,
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 4, 2, 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(DS.listCardRadius),
              border: Border.all(
                  color: selected ? context.brandOnLight : context.cardBorder),
            ),
            child: Row(children: [
              // 예수금은 묶지 않는다 — 고를 칸도 두지 않는다
              SizedBox(
                width: 44,
                child: selectable
                    ? Checkbox(
                        value: selected,
                        onChanged: (_) => _toggle(item.id),
                        activeColor: context.brand,
                        semanticLabel: _isKo
                            ? '${item.name} 고르기'
                            : 'Select ${item.name}',
                      )
                    : null,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      MarketChip(
                        market: item.isCash ? 'CASH' : item.market,
                        label: item.isCash
                            ? context.l10n.cash
                            : (item.market == 'US' ? 'US' : 'KR'),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(item.displayName(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: context.textPrimary)),
                      ),
                    ]),
                    const SizedBox(height: 3),
                    Text(
                      [
                        _isKo
                            ? '목표 ${_pct(item.targetWeight)}'
                            : 'target ${_pct(item.targetWeight)}',
                        if (item.isCash)
                          fmtMoney(item.shares, pf.currency)
                        else
                          context.l10n.sharesCount(
                              item.shares, formatShares(item.shares)),
                      ].join(' · '),
                      style: TextStyle(
                          fontSize: DS.body,
                          fontWeight: FontWeight.w600,
                          color: context.textSecondary),
                    ),
                  ],
                ),
              ),
              // 예전 편집과 같다 — 삭제는 한 탭 거리에 두지 않는다
              AppMenu(
                onBrand: false,
                iconSize: 20,
                entries: [
                  MenuAction(Icons.edit_outlined, context.l10n.edit,
                      () => widget.onEdit(pf, item)),
                  MenuAction(Icons.delete_outline, context.l10n.delete,
                      () => widget.onDelete(pf, item),
                      danger: true),
                ],
              ),
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  child: Icon(Icons.drag_handle,
                      size: 22,
                      color: context.textTertiary,
                      semanticLabel: _isKo ? '끌어서 순서 바꾸기' : 'Drag to reorder'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  static String _pct(double v) =>
      '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)}%';

  void _toggle(String id) => setState(() {
        if (!_selected.remove(id)) _selected.add(id);
      });

  /// 구역 안 순서만 바꾼다 — 그 구역 종목이 있던 자리에 새 순서로 채운다.
  /// 다른 종목의 자리는 그대로다.
  void _reorderWithin(
      Portfolio pf, List<PortfolioItem> rows, int from, int to) {
    if (to > from) to--;
    if (from == to) return;
    final reordered = List.of(rows);
    reordered.insert(to, reordered.removeAt(from));
    final ids = {for (final i in rows) i.id};
    var k = 0;
    final list = [
      for (final i in pf.items) ids.contains(i.id) ? reordered[k++] : i
    ];
    _provider.reorderItems(pf.id, list);
  }

  // ── 묶음 ⋮ ──

  Widget _groupMenu(Portfolio pf, List<ItemGroup> groups, int gi) {
    final g = groups[gi];
    return AppMenu(
      onBrand: false,
      iconSize: 20,
      tooltip: _isKo ? '${g.name} 묶음 메뉴' : '${g.name} group menu',
      entries: [
        MenuAction(Icons.edit_outlined, _isKo ? '이름 바꾸기' : 'Rename',
            () => _rename(pf, g)),
        if (gi > 0)
          MenuAction(Icons.arrow_upward, _isKo ? '위로 옮기기' : 'Move up',
              () => _moveGroup(pf, g, -1)),
        if (gi < groups.length - 1)
          MenuAction(Icons.arrow_downward, _isKo ? '아래로 옮기기' : 'Move down',
              () => _moveGroup(pf, g, 1)),
        MenuAction(Icons.call_split, _isKo ? '묶음 풀기' : 'Ungroup',
            () => _dissolve(pf, g)),
      ],
    );
  }

  void _moveGroup(Portfolio pf, ItemGroup g, int step) {
    _provider.editPortfolio(pf.id, (p) {
      final i = p.groups.indexWhere((x) => x.id == g.id);
      final j = i + step;
      if (i < 0 || j < 0 || j >= p.groups.length) return;
      final t = p.groups[i];
      p.groups[i] = p.groups[j];
      p.groups[j] = t;
    });
  }

  Future<void> _rename(Portfolio pf, ItemGroup g) async {
    final name = await _askName(pf, initial: g.name, except: g.id);
    if (name == null || name == g.name) return;
    await _provider.editPortfolio(pf.id, (p) => p.groupById(g.id)?.name = name);
  }

  Future<void> _dissolve(Portfolio pf, ItemGroup g) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isKo ? '「${g.name}」 묶음을 풀까요?' : 'Ungroup "${g.name}"?'),
        content: Text(_isKo
            ? '종목은 「묶지 않음」으로 갑니다.\n목표 비중은 그대로입니다.'
            : 'Its holdings move to "Not grouped".\nTarget weights stay the same.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancel)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_isKo ? '풀기' : 'Ungroup')),
        ],
      ),
    );
    if (ok != true) return;
    await _provider.editPortfolio(pf.id, (p) => p.dissolveGroup(g.id));
  }

  // ── 고른 종목 ──

  Widget _buildSelectionBar(BuildContext context, Portfolio pf) {
    final anyGrouped = pf.items
        .any((i) => _selected.contains(i.id) && i.groupId != null);
    final hasGroups = pf.groups.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: context.cardBg,
        border: Border(top: BorderSide(color: context.dividerColor)),
      ),
      padding: EdgeInsets.fromLTRB(
          16, 8, 16, 12 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                _isKo
                    ? '${_selected.length}종목 선택'
                    : '${_selected.length} selected',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary),
              ),
            ),
            TextButton(
              onPressed: () => setState(_selected.clear),
              child: Text(_isKo ? '선택 해제' : 'Clear',
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: context.textSecondary)),
            ),
          ]),
          // 좁은 폰 · 큰 글씨에서 셋이 한 줄에 안 들어가면 다음 줄로 간다
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (anyGrouped)
                _barButton(context, _isKo ? '묶음에서 빼기' : 'Remove from group',
                    () => _ungroupSelected(pf)),
              if (hasGroups)
                _barButton(context, _isKo ? '묶음으로 옮기기' : 'Move to group',
                    () => _moveSelected(pf)),
              _barButton(context, _isKo ? '새 묶음 만들기' : 'New group',
                  () => _createGroup(pf),
                  primary: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _barButton(BuildContext context, String label, VoidCallback onTap,
      {bool primary = false}) {
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DS.buttonRadius));
    const pad = EdgeInsets.symmetric(horizontal: 14, vertical: 12);
    final text = Text(label,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700));
    return primary
        ? ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
                backgroundColor: context.brand,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: pad,
                shape: shape),
            child: text)
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
                foregroundColor: context.brandOnLight,
                side: BorderSide(color: context.borderColor),
                padding: pad,
                shape: shape),
            child: text);
  }

  Future<void> _createGroup(Portfolio pf) async {
    final name = await _askName(pf);
    if (name == null) return;
    final ids = Set.of(_selected);
    await _provider.editPortfolio(pf.id, (p) => p.createGroup(name, ids));
    if (!mounted) return;
    setState(_selected.clear);
    _toast(_isKo
        ? '「$name」 묶음을 만들었어요 · 목표 비중은 그대로예요'
        : 'Group "$name" created · target weights unchanged');
  }

  Future<void> _moveSelected(Portfolio pf) async {
    final groups = [
      for (final g in pf.groups)
        if (pf.membersOf(g.id).isNotEmpty) g
    ];
    final target = await showModalBottomSheet<ItemGroup>(
      context: context,
      backgroundColor: context.cardBg,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          // 시트도 아래 네비바에 가린다
          padding: EdgeInsets.only(
              bottom: 8 + MediaQuery.paddingOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(_isKo ? '어느 묶음으로 옮길까요?' : 'Move to which group?',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary)),
              ),
            ),
            for (final g in groups)
              ListTile(
                title: Text(g.name,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(_isKo
                    ? '${pf.membersOf(g.id).length}종목 · 목표 ${_pct(g.targetWeight)}'
                    : '${pf.membersOf(g.id).length} · target ${_pct(g.targetWeight)}'),
                onTap: () => Navigator.pop(ctx, g),
              ),
          ]),
        ),
      ),
    );
    if (target == null) return;
    final ids = Set.of(_selected);
    await _provider.editPortfolio(pf.id, (p) => p.moveToGroup(ids, target.id));
    if (!mounted) return;
    setState(_selected.clear);
    _toast(_isKo
        ? '「${target.name}」로 옮겼어요 · 목표 비중은 그대로예요'
        : 'Moved to "${target.name}" · target weights unchanged');
  }

  Future<void> _ungroupSelected(Portfolio pf) async {
    final ids = Set.of(_selected);
    await _provider.editPortfolio(pf.id, (p) => p.ungroupItems(ids));
    if (!mounted) return;
    setState(_selected.clear);
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      duration: const Duration(seconds: 3),
    ));
  }

  /// 묶음 이름을 묻는다. 비었거나 이미 있는 이름이면 다시 묻는다.
  Future<String?> _askName(Portfolio pf,
      {String initial = '', String? except}) async {
    final ctl = TextEditingController(text: initial);
    String? error;
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        void submit() {
          final v = ctl.text.trim();
          if (v.isEmpty) {
            setLocal(() => error = _isKo ? '이름을 넣어 주세요' : 'Enter a name');
            return;
          }
          if (pf.groups.any((g) => g.id != except && g.name == v)) {
            setLocal(() =>
                error = _isKo ? '같은 이름의 묶음이 있어요' : 'That name is taken');
            return;
          }
          Navigator.pop(ctx, v);
        }

        return AlertDialog(
          title: Text(_isKo ? '묶음 이름' : 'Group name'),
          content: TextField(
            controller: ctl,
            autofocus: true,
            maxLength: ItemGroup.maxNameLength,
            decoration: InputDecoration(
              hintText: _isKo ? '예: 채권' : 'e.g. Bonds',
              errorText: error,
            ),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.l10n.cancel)),
            TextButton(onPressed: submit, child: Text(context.l10n.save)),
          ],
        );
      }),
    );
    // 여기서 dispose하지 않는다 — 대화상자가 닫히는 애니메이션 동안 칸이
    // 아직 이 컨트롤러를 쓴다(쓰고 나서 버린 것을 건드려 오류가 난다).
    return name;
  }
}
