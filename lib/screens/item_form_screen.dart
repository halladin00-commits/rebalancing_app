import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../models/portfolio.dart';
import '../theme/design_system.dart';
import '../utils/share_format.dart';
import '../widgets/custom_date_picker.dart';
import '../widgets/group_name_dialog.dart';
import '../widgets/group_picker_sheet.dart';
import '../widgets/list_card.dart';
import '../widgets/word_text.dart';
import '../utils/date_label.dart';

/// 종목 직접 등록 · 편집.
///
/// 개편 전에는 다이얼로그 안에 검색창까지 들어 있었다. 검색은 이제
/// `ItemSearchScreen`이 맡으므로 여기는 **입력만** 한다.
/// 거래 추가 화면(v15a)과 같은 골격을 쓴다 — 두 입력이 같은 문법이어야 한다.
class ItemFormScreen extends StatefulWidget {
  /// 편집할 종목. 없으면 새로 만든다.
  final PortfolioItem? item;

  /// 미리 채워 둘 값 (검색 결과에서 넘어올 때).
  final PortfolioItem? preset;

  final String currency;

  /// **이 종목을 뺀** 나머지 종목들의 목표 비중 합.
  ///
  /// 여기서 합계를 막지는 않는다 — 종목을 하나씩 넣는 동안 합계가 100이
  /// 아닌 건 정상이고, 막으면 첫 종목부터 못 넣는다. 대신 넣는 자리에서
  /// **얼마가 남았는지 보여준다.** 안 보여주면 60%짜리 하나만 넣어 두고
  /// 조정 제안 화면에서 막다른 길에 부딪힌 뒤에야 알게 된다.
  final double otherWeights;

  final void Function(PortfolioItem) onSave;

  /// 고치는 종목이 든 묶음 — 이름을 보여 주는 데만 쓴다.
  final ItemGroup? group;

  /// 새 종목을 넣을 수 있는 묶음과 그 종목 수. 비어 있으면(묶음을 안 쓰는
  /// 포트) 「묶음」 줄을 아예 안 그린다 — 묶음을 안 쓰는 사람의 폼은 그대로.
  final List<ItemGroup> groups;
  final Map<String, int> groupSizes;

  /// 새 종목을 묶음에 넣어 저장할 때 [onSave] 대신 불린다.
  final void Function(PortfolioItem item, GroupPick pick)? onSaveToGroup;

  const ItemFormScreen({
    super.key,
    this.item,
    this.preset,
    this.currency = 'KRW',
    this.otherWeights = 0,
    this.group,
    this.groups = const [],
    this.groupSizes = const {},
    this.onSaveToGroup,
    required this.onSave,
  });

  @override
  State<ItemFormScreen> createState() => _ItemFormScreenState();
}

/// 새 종목을 넣을 묶음 — 있는 묶음([groupId]) 또는 새로 만들 묶음([newName]).
class GroupPick {
  final String? groupId;
  final String? newName;
  const GroupPick({this.groupId, this.newName});
}

class _ItemFormScreenState extends State<ItemFormScreen> {
  late final TextEditingController _nameCtl;
  late final TextEditingController _weightCtl;
  late final TextEditingController _sharesCtl;
  late final TextEditingController _avgCtl;
  late final TextEditingController _priceCtl;

  late bool _isCash;

  /// 예수금을 비중에 넣을지. 예수금일 때만 쓴다.
  late bool _inWeight;
  late String _market;
  late String _ticker;
  DateTime _purchaseDate = DateTime.now();
  String? _error;

  bool get _isEdit => widget.item != null;

  /// 새 종목을 넣을 묶음. 둘 다 null이면 묶지 않음.
  String? _pickGroupId;
  String? _pickNewName;

  /// 「묶음」 줄을 그리는가 — 새 종목이고, 예수금이 아니고, 포트에 묶음이 있을 때.
  bool get _canPickGroup =>
      !_isEdit &&
      !_isCash &&
      widget.groups.isNotEmpty &&
      widget.onSaveToGroup != null;

  /// 묶인 종목인가. 목표는 **묶음 목표 × 묶음 안 비중**이라 여기서 못 고친다 —
  /// 한 종목만 바꾸면 묶음 안 합이 100%에서 벗어난다. 묶음 안 비중 화면에서
  /// 함께 고친다.
  bool get _grouped => widget.item?.groupId != null;

  /// 편집일 때 수량은 잠근다 — 보유 수량은 거래 내역에서 계산되는 결과다.
  /// 여기서 직접 고치면 거래와 어긋난다.
  bool get _sharesLocked => _isEdit && widget.item!.transactions.isNotEmpty;

  /// 현재가를 손으로 넣어야 하는 종목인가 — 티커가 없어 시세를 받을 수 없다.
  ///
  /// 예전에는 포트의 「시세 자동」이 켜져 있으면 이 칸을 통째로 숨겼다.
  /// 그래서 검색에 없어 직접 입력한 종목은 현재가가 0으로 저장됐고,
  /// 현재가 0인 종목이 하나라도 있으면 조정 제안이 계산되지 않았다.
  bool get _manualPrice => !_isCash && _ticker.isEmpty;

  @override
  void initState() {
    super.initState();
    final src = widget.item ?? widget.preset;
    _isCash = src?.isCash ?? false;
    _inWeight = src?.inWeight ?? true;
    _market = src?.market ?? 'KR';
    _ticker = src?.ticker ?? '';
    _nameCtl = TextEditingController(text: src?.name ?? '');
    _weightCtl = TextEditingController(
        text: (src?.targetWeight ?? 0) == 0 ? '' : _trim(src!.targetWeight));
    _sharesCtl = TextEditingController(
        text: (src?.shares ?? 0) == 0 ? '' : formatShares(src!.shares));
    _avgCtl = TextEditingController(
        text: (src?.avgPrice ?? 0) == 0 ? '' : _trim(src!.avgPrice));
    _priceCtl = TextEditingController(
        text: (src?.currentPrice ?? 0) == 0 ? '' : _trim(src!.currentPrice));
    _weightCtl.addListener(_onWeightChanged);
  }

  void _onWeightChanged() => setState(() {});

  /// 목표 비중 칸 옆에 적을 안내.
  ///
  /// **경고가 아니라 안내다.** 종목을 하나씩 넣는 동안 합계가 100이 아닌 건
  /// 정상이므로 저장을 막지 않는다. 다만 얼마가 남았는지는 넣는 자리에서
  /// 보여야 한다 — 안 그러면 조정 제안 화면에서 막힌 뒤에야 알게 된다.
  String? _weightNote(dynamic l10n) {
    // 현금은 목표 비중을 안 쓰는 포트가 많고, 비어 있으면 아직 안 정한 것이다
    if (_weightCtl.text.trim().isEmpty && widget.otherWeights == 0) return null;
    final sum = _weightSum;
    final left = 100 - sum;
    if (left.abs() < 0.01) return _isKo ? '합계 100%' : 'Total 100%';
    return left > 0
        ? (_isKo
            ? '합계 ${_trim(sum)}% · ${_trim(left)}% 남음'
            : 'Total ${_trim(sum)}% · ${_trim(left)}% left')
        : (_isKo
            ? '합계 ${_trim(sum)}% · ${_trim(-left)}% 초과'
            : 'Total ${_trim(sum)}% · ${_trim(-left)}% over');
  }

  /// 묶인 종목의 목표 칸 옆 — 「채권 안 40%」.
  String _groupNote() {
    final gw = _trim(widget.item?.groupWeight ?? 0);
    final name = widget.group?.name;
    if (name == null) return _isKo ? '묶음 안 $gw%' : '$gw% in group';
    return _isKo ? '$name 안 $gw%' : '$gw% of $name';
  }

  Color _weightNoteColor(BuildContext context) =>
      (_weightSum - 100).abs() < 0.01
          ? context.brandOnLight
          : context.warningText;

  bool get _isKo => Localizations.localeOf(context).languageCode == 'ko';

  /// 이 종목까지 넣었을 때의 목표 비중 합
  double get _weightSum =>
      widget.otherWeights +
      (double.tryParse(_weightCtl.text.trim().replaceAll(',', '')) ?? 0);

  @override
  void dispose() {
    _weightCtl.removeListener(_onWeightChanged);
    for (final c in [_nameCtl, _weightCtl, _sharesCtl, _avgCtl, _priceCtl]) {
      c.dispose();
    }
    super.dispose();
  }

  String _trim(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  String _uid() =>
      DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
      DateTime.now().microsecond.toRadixString(36);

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
              if (!_isEdit) _buildKindSegment(context),
              if (!_isEdit) const SizedBox(height: 9),
              ListCard(rows: [
                _textRow(context, l10n.itemName, _nameCtl,
                    hint: l10n.itemNameHint),
                // 비중에서 뺀 예수금은 목표 비중이 없다 — 칸을 두면
                // 넣으라는 말이 되고, 넣어도 아무 데도 안 쓰인다.
                if (_grouped)
                  _numRow(context, l10n.targetWeight, _weightCtl,
                      suffix: '%',
                      enabled: false,
                      note: _groupNote())
                else if (!_isCash || _inWeight)
                  _numRow(context, l10n.targetWeight, _weightCtl,
                      suffix: '%',
                      note: _weightNote(l10n),
                      noteColor: _weightNoteColor(context)),
                if (!_isCash) ...[
                  _numRow(context, l10n.holdingQty, _sharesCtl,
                      suffix: l10n.unitShares,
                      enabled: !_sharesLocked,
                      note: _sharesLocked ? l10n.basedOnTransactions : null),
                  _numRow(context, l10n.avgCost, _avgCtl, prefix: _sym),
                  if (_manualPrice)
                    _numRow(context, l10n.currentPrice, _priceCtl,
                        prefix: _sym),
                ] else ...[
                  _numRow(context, l10n.evaluationAmount, _sharesCtl,
                      prefix: _sym),
                  // 만들 때부터 고를 수 있어야 한다. 예전에는 무조건 비중을
                  // 가진 채로 만들어져서, 넣자마자 목표 비중 합이 100%를
                  // 넘고 그제서야 수정 시트에서 꺼야 했다.
                  _switchRow(context, l10n.cashInWeightTitle, _inWeight,
                      (v) => setState(() => _inWeight = v)),
                ],
                if (!_isEdit && !_isCash) _dateRow(context),
                if (_canPickGroup) _groupRow(context),
              ]),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.destructive)),
              ],
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, size: 15, color: context.textTertiary),
                const SizedBox(width: 7),
                Expanded(
                  child: WordText(
                    // 편집 중에는 수량이 잠겨 있으므로 "수량을 넣으면"이라는
                    // 말이 맞지 않는다. 왜 잠겼는지를 대신 알려준다.
                    _isCash
                        // 스위치를 껐는데 「비중 계산에 함께 잡힙니다」라고
                        // 하면 화면이 제 상태와 반대로 말하는 것이 된다.
                        ? (_inWeight ? l10n.cashFormNote : l10n.cashFormNoteOff)
                        : [
                            if (_grouped)
                              _isKo
                                  ? '묶인 종목의 목표는 리밸런싱 화면에서 묶음을 펼쳐 바꿉니다.'
                                  : 'For a grouped holding, change the target by opening its group on the Rebalance screen.',
                            _sharesLocked
                                ? l10n.itemEditNote
                                : l10n.itemFormNote,
                          ].join('\n'),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        height: 1.55,
                        color: context.textSecondary),
                  ),
                ),
              ]),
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
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Text(_isEdit ? l10n.editItem : l10n.addStock,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: Colors.white)),
              ),
              if (!_isCash && _ticker.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(DS.chipRadius),
                  ),
                  child: Text(_ticker,
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ),
              const SizedBox(width: 14),
            ]),
          ),
        ),
      ),
    );
  }

  String get _sym => _isCash
      ? (widget.currency == 'USD' ? '\$' : '₩')
      : (_market == 'US' ? '\$' : '₩');

  // ── 종류 (국내 / 해외 / 현금) ──

  Widget _buildKindSegment(BuildContext context) {
    final l10n = context.l10n;
    final kinds = <(String, String)>[
      ('KR', l10n.filterKr),
      ('US', l10n.filterUs),
      ('CASH', l10n.cash),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.trackBg,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(children: [
        for (final (code, label) in kinds) ...[
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() {
                _isCash = code == 'CASH';
                if (!_isCash) _market = code;
                _error = null;
              }),
              behavior: HitTestBehavior.opaque,
              child: Container(
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: (_isCash ? 'CASH' : _market) == code
                      ? context.brand
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(label,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: (_isCash ? 'CASH' : _market) == code
                            ? FontWeight.w800
                            : FontWeight.w700,
                        color: (_isCash ? 'CASH' : _market) == code
                            ? Colors.white
                            : context.textSecondary)),
              ),
            ),
          ),
          if (code != 'CASH') const SizedBox(width: 6),
        ],
      ]),
    );
  }

  // ── 입력 행 ──

  /// 켜고 끄는 행. 다른 행들과 **같은 모양**으로 낸다 — 라벨은 왼쪽,
  /// 값은 오른쪽.
  Widget _switchRow(BuildContext context, String label, bool value,
      ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(
          flex: 2,
          child: Text(label,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
        ),
        Expanded(
          flex: 3,
          child: Align(
            alignment: Alignment.centerRight,
            child: Switch(
              value: value,
              activeThumbColor: Colors.white,
              activeTrackColor: context.brand,
              onChanged: onChanged,
            ),
          ),
        ),
      ]),
    );
  }

  Widget _textRow(BuildContext context, String label,
      TextEditingController ctl,
      {String? hint}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          flex: 2,
          child: Text(label,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
        ),
        Expanded(
          flex: 3,
          child: TextField(
            controller: ctl,
            textAlign: TextAlign.right,
            onChanged: (_) => setState(() => _error = null),
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              hintText: hint,
              hintStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: context.textHint),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _numRow(BuildContext context, String label,
      TextEditingController ctl,
      {String? prefix,
      String? suffix,
      bool enabled = true,
      String? note,
      Color? noteColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        // 라벨이 Expanded로 공간을 다 먹으면 안내가 `…`로 잘린다.
        // 안내가 있을 때는 몫을 2:3으로 나눈다.
        Expanded(
          flex: note == null ? 1 : 2,
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
        ),
        if (note != null) ...[
          Expanded(
            flex: 3,
            child: Text(note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: noteColor ?? context.textTertiary)),
          ),
          const SizedBox(width: 8),
        ],
        if (prefix != null)
          Text(prefix,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: enabled ? context.textPrimary : context.textDisabled)),
        SizedBox(
          width: 120,
          child: TextField(
            controller: ctl,
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.right,
            onChanged: (_) => setState(() => _error = null),
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: enabled ? context.textPrimary : context.textDisabled),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 10),
              hintText: '0',
            ),
          ),
        ),
        if (suffix != null) ...[
          const SizedBox(width: 3),
          Text(suffix,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
        ],
      ]),
    );
  }

  Widget _dateRow(BuildContext context) {
    final l10n = context.l10n;
    return InkWell(
      onTap: () async {
        final picked =
            await showCustomDatePicker(context, initialDate: _purchaseDate);
        if (picked != null) setState(() => _purchaseDate = picked);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(children: [
          Expanded(
            child: Text(l10n.purchaseDateLabel,
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: context.textSecondary)),
          ),
          Text(
            fmtDate(_purchaseDate, dateLang(context)),
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.textPrimary),
          ),
          const SizedBox(width: 8),
          Icon(Icons.calendar_month, size: 18, color: context.brand),
        ]),
      ),
    );
  }

  // ── 묶음 고르기 (새 종목) ──

  String get _groupValue {
    if (_pickNewName != null) {
      return _isKo ? '새 묶음 「$_pickNewName」' : 'New "$_pickNewName"';
    }
    for (final g in widget.groups) {
      if (g.id == _pickGroupId) return g.name;
    }
    return _isKo ? '묶지 않음' : 'None';
  }

  Widget _groupRow(BuildContext context) {
    return InkWell(
      onTap: _pickGroup,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(children: [
          Text(_isKo ? '묶음' : 'Group',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(_groupValue,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary)),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, size: 20, color: context.textTertiary),
        ]),
      ),
    );
  }

  /// 「어느 묶음에 넣을까요?」 — 묶지 않음 · 있는 묶음 · 새 묶음 만들기.
  ///
  /// 목표 비중은 위 칸에 넣은 전체 대비 숫자 그대로다. 묶음 목표가 그만큼
  /// 늘어난다(종목 정리의 「묶음으로 옮기기」와 같은 규칙).
  Future<void> _pickGroup() async {
    final picked = await showGroupPickerSheet(
      context,
      groups: widget.groups,
      sizes: widget.groupSizes,
      current: _pickNewName != null
          ? groupPickCreate
          : (_pickGroupId ?? groupPickNone),
      createLabel: _pickNewName != null
          ? (_isKo ? '새 묶음 「$_pickNewName」' : 'New "$_pickNewName"')
          : (_isKo ? '새 묶음 만들기' : 'New group'),
    );
    if (picked == null || !mounted) return;
    if (picked == groupPickCreate) {
      final name = await askGroupName(context,
          groups: widget.groups, initial: _pickNewName ?? '');
      if (name == null || !mounted) return;
      setState(() {
        _pickNewName = name;
        _pickGroupId = null;
      });
      return;
    }
    setState(() {
      _pickNewName = null;
      _pickGroupId = picked == groupPickNone ? null : picked;
    });
  }

  // ── 저장 ──

  Widget _buildCta(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      color: context.scaffoldBg,
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 16 + MediaQuery.of(context).padding.bottom),
      child: SizedBox(
        width: double.infinity,
        height: DS.buttonHeight,
        child: ElevatedButton(
          onPressed: _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: context.brand,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DS.buttonRadius)),
          ),
          child: Text(_isEdit ? l10n.saveChanges : l10n.add,
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  void _save() {
    final l10n = context.l10n;
    if (_nameCtl.text.trim().isEmpty) {
      setState(() => _error = l10n.validationNameRequired);
      return;
    }
    final weight = double.tryParse(_weightCtl.text.trim()) ?? 0;
    final shares = double.tryParse(_sharesCtl.text.trim()) ?? 0;
    final price = _isCash ? 1.0 : (double.tryParse(_priceCtl.text.trim()) ?? 0);
    final avg = _isCash ? 0.0 : (double.tryParse(_avgCtl.text.trim()) ?? 0);

    if (weight < 0 || shares < 0 || avg < 0) {
      setState(() => _error = l10n.validationNonNegative);
      return;
    }
    if (_manualPrice && price <= 0) {
      setState(() => _error = l10n.validationPositive);
      return;
    }

    // 새로 만들면서 수량을 넣으면 그만큼의 매수 거래를 하나 만들어 둔다.
    // 그래야 결산이 이 종목을 계산에 넣을 수 있다.
    var txs = widget.item?.transactions ?? const <StockTransaction>[];
    if (!_isEdit && !_isCash && shares > 0) {
      txs = [
        StockTransaction(
            id: _uid(), date: _purchaseDate, quantity: shares, price: avg),
      ];
    }

    final saved = PortfolioItem(
      id: widget.item?.id ?? _uid(),
      name: _nameCtl.text.trim(),
      ticker: _isCash ? '' : _ticker,
      market: _isCash ? 'CASH' : _market,
      isCash: _isCash,
      inWeight: _isCash ? _inWeight : true,
      cashUpdatedAt: _isCash
          ? (shares != (widget.item?.shares ?? -1)
              ? DateTime.now().millisecondsSinceEpoch
              : widget.item?.cashUpdatedAt)
          : null,
      // 묶인 종목은 목표를 묶음이 정한다 — 그대로 두고, 묶음도 그대로 갖고 간다
      targetWeight: _grouped
          ? widget.item!.targetWeight
          : (_isCash && !_inWeight) ? 0 : weight,
      groupId: widget.item?.groupId,
      groupWeight: widget.item?.groupWeight ?? 0,
      shares: shares,
      currentPrice: _isCash ? 1.0 : price,
      avgPrice: avg,
      transactions: List.of(txs),
    );
    if (_canPickGroup && (_pickGroupId != null || _pickNewName != null)) {
      widget.onSaveToGroup!(
          saved, GroupPick(groupId: _pickGroupId, newName: _pickNewName));
    } else {
      widget.onSave(saved);
    }
    Navigator.pop(context);
  }
}
