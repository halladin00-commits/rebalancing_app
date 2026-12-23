import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../utils/money_format.dart';
import '../models/portfolio.dart';
import '../theme/design_system.dart';
import '../utils/rebalancer.dart';
import '../widgets/list_card.dart';
import '../widgets/word_text.dart';

/// 목표 비중 · 허용 편차 설정 (시안 v18c · 묶음 2026-12-17).
///
/// 개편 전에는 종목을 하나씩 열어 목표 비중을 고쳐야 했다. 합계가 100이 됐는지는
/// 다 고치고 나서야 알 수 있었다. 한 화면에 모아 **합계를 보면서** 고친다.
///
/// 두 가지로 쓴다.
/// - [groupId]가 없으면 **포트 전체** — 묶음과 묶지 않은 종목의 목표, 포트 허용 편차.
/// - 있으면 **그 묶음 안** — 묶음 안 비중(합 100%)과 그 묶음의 허용 편차.
class TargetWeightsScreen extends StatefulWidget {
  final String portfolioId;
  final String? groupId;
  const TargetWeightsScreen(
      {super.key, required this.portfolioId, this.groupId});

  @override
  State<TargetWeightsScreen> createState() => _TargetWeightsScreenState();
}

/// 고칠 칸 하나 — 묶음이거나 종목이다.
class _Entry {
  final String key; // 종목 id, 묶음이면 `group:<id>`
  final String id;
  final bool isGroup;
  final int count; // 묶음에 든 종목 수
  const _Entry(this.key, this.id, {this.isGroup = false, this.count = 0});
}

class _TargetWeightsScreenState extends State<TargetWeightsScreen> {
  final _ctls = <String, TextEditingController>{};

  /// 처음 채운 글자와 그 원래 값.
  ///
  /// 묶음 안 비중은 나눗셈이라 `33.3333…`인데 칸에는 `33.33`으로 적는다.
  /// 적힌 숫자를 더하면 99.99%라 **아무것도 안 고쳤는데 저장이 막힌다** —
  /// 비중이 같은 종목 셋을 묶으면 그랬다. 하나도 안 고쳤으면 원래 값을 쓰고,
  /// 하나라도 고치면 모든 칸을 적힌 숫자로 센다(보이는 숫자의 합이 합계다).
  final _initial = <String, ({String text, double value})>{};
  late final TextEditingController _thresholdCtl;
  late final List<_Entry> _entries;
  bool _ready = false;

  bool get _inGroup => widget.groupId != null;

  @override
  void initState() {
    super.initState();
    final pf = context.read<PortfolioProvider>().getPortfolio(widget.portfolioId);
    final group = pf?.groupById(widget.groupId);
    _entries = pf == null ? const [] : _entriesOf(pf);
    for (final e in _entries) {
      final double v;
      if (_inGroup) {
        v = pf!.items.firstWhere((i) => i.id == e.id).groupWeight;
      } else if (e.isGroup) {
        v = pf!.groupById(e.id)!.targetWeight;
      } else {
        v = pf!.items.firstWhere((i) => i.id == e.id).targetWeight;
      }
      final text = _trim(_round2(v));
      _initial[e.key] = (text: text, value: v);
      _ctls[e.key] = TextEditingController(text: text)
        ..addListener(() => setState(() {}));
    }
    _thresholdCtl = TextEditingController(
        text: _trim(_inGroup
            ? (group?.threshold ?? ItemGroup.defaultThreshold)
            : (pf?.rebalancingThreshold ?? 0)));
    // 묶음이 사라졌으면(다른 화면에서 풀었으면) 고칠 것이 없다
    _ready = pf != null && (!_inGroup || group != null);
  }

  /// 고칠 칸들. 포트 전체면 화면 순서([Portfolio.tree]) — 묶음은 한 칸.
  /// 비중에서 뺀 예수금은 목표가 없으므로 안 넣는다.
  List<_Entry> _entriesOf(Portfolio pf) {
    if (_inGroup) {
      return [
        for (final i in pf.membersOf(widget.groupId!)) _Entry(i.id, i.id)
      ];
    }
    final weighed = {for (final i in pf.weighedItems) i.id};
    return [
      for (final n in pf.tree)
        if (n.group case final g?)
          _Entry('group:${g.id}', g.id, isGroup: true, count: n.members.length)
        else if (weighed.contains(n.item!.id))
          _Entry(n.item!.id, n.item!.id),
    ];
  }

  @override
  void dispose() {
    for (final c in _ctls.values) {
      c.dispose();
    }
    _thresholdCtl.dispose();
    super.dispose();
  }

  String _trim(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  /// 묶음 안 비중은 나눗셈으로 나와 `33.333333…`이 된다. 칸에는 둘째 자리까지.
  static double _round2(double v) => double.parse(v.toStringAsFixed(2));

  /// 비중 칸을 하나도 안 고쳤나.
  bool get _untouched => _ctls.entries
      .every((e) => e.value.text.trim() == _initial[e.key]!.text);

  double _valueOf(String key) => _untouched
      ? _initial[key]?.value ?? 0
      : double.tryParse(_ctls[key]?.text.trim() ?? '') ?? 0;

  double get _sum => _ctls.keys.fold(0.0, (s, k) => s + _valueOf(k));

  /// 칸마다 지금 비중 — 포트 전체면 포트 대비, 묶음 안이면 묶음 안 비중.
  /// 시세를 못 받았으면 비어 있다.
  Map<String, double> _currentOf(Portfolio pf) {
    final w = {
      for (final d in Rebalancer.allDrifts(pf)) d.item.id: d.currentWeight
    };
    if (w.isEmpty) return const {};
    if (_inGroup) {
      final members = pf.membersOf(widget.groupId!);
      final sum = members.fold(0.0, (s, i) => s + (w[i.id] ?? 0));
      if (sum <= 0) return const {};
      return {for (final i in members) i.id: (w[i.id] ?? 0) / sum * 100};
    }
    return {
      for (final e in _entries)
        e.key: e.isGroup
            ? pf.membersOf(e.id).fold(0.0, (s, i) => s + (w[i.id] ?? 0))
            : (w[e.id] ?? 0),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Consumer<PortfolioProvider>(
      builder: (context, provider, _) {
        final pf = provider.getPortfolio(widget.portfolioId);
        final group = pf?.groupById(widget.groupId);
        if (pf == null || !_ready || (_inGroup && group == null)) {
          return Scaffold(body: Center(child: Text(l10n.portfolioNotFound)));
        }
        // 현재 비중을 함께 보여준다 — 목표를 정할 때 지금 어떤지가 기준이 된다
        final current = _currentOf(pf);

        return Scaffold(
          backgroundColor: context.scaffoldBg,
          body: Column(children: [
            _buildHeader(context, pf, group),
            _buildSumBar(context, current),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),
                children: [
                  if (group != null) ...[
                    _note(context, _groupIntro(group)),
                    const SizedBox(height: 10),
                  ],
                  ListCard(rows: [
                    for (final e in _entries)
                      _buildRow(context, pf, group, e, current[e.key]),
                  ]),
                  if (group == null && pf.hasGroups) ...[
                    const SizedBox(height: 8),
                    _note(
                        context,
                        _isKo
                            ? '묶음 안 비중은 리밸런싱 화면에서 묶음을 펼쳐 정합니다.'
                            : 'Set weights within a group by opening it on the Rebalance screen.'),
                  ],
                  const SizedBox(height: 18),
                  SectionTitle(
                      title: group == null
                          ? l10n.rebalancingThresholdLabel
                          : (_isKo
                              ? '${group.name} 안 허용 편차'
                              : 'Tolerance within ${group.name}')),
                  const SizedBox(height: DS.cardGap),
                  ListCard(rows: [
                    _thresholdRow(context),
                  ]),
                  const SizedBox(height: 8),
                  if (group != null)
                    _note(context, _groupThresholdNote(pf, group))
                  else ...[
                    if (pf.hasGroups) ...[
                      _note(
                          context,
                          _isKo
                              ? '묶음과 묶지 않은 종목에 씁니다. 묶음 안은 묶음마다 따로 정합니다.'
                              : 'Applies to groups and ungrouped holdings. Each group has its own tolerance inside.'),
                      const SizedBox(height: 4),
                    ],
                    _note(context, l10n.thresholdNote),
                  ],
                ],
              ),
            ),
            _buildCta(context, pf, group),
          ]),
        );
      },
    );
  }

  Widget _note(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: WordText(text,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.55,
                color: context.textSecondary)),
      );

  String _groupIntro(ItemGroup g) {
    final t = '${_trim(_round2(g.targetWeight))}%';
    return _isKo
        ? '${g.name} $t를 아래 비율로 나눕니다.\n종목 목표 = $t × ${g.name} 안 비중'
        : 'Splits ${g.name}\'s $t by these shares.\nHolding target = $t × share in ${g.name}';
  }

  /// 묶음 허용 편차 설명 — 지금 칸의 값으로 「30~50% 사이면 그대로」를 든다.
  String _groupThresholdNote(Portfolio pf, ItemGroup g) {
    final th = double.tryParse(_thresholdCtl.text.trim()) ?? 0;
    final example = _entries.isEmpty ? 0.0 : _valueOf(_entries.first.key);
    final lo = (example - th).clamp(0, 100);
    final hi = (example + th).clamp(0, 100);
    // 문장마다 줄을 나눈다 — 한 덩어리로 두면 「사이면」이 「사 / 이면」으로
    // 갈라진다(에뮬레이터에서 봄).
    final range = th > 0 && example > 0
        ? (_isKo
            ? '\n${_trim(_round2(example))}%인 종목은 ${_trim(_round2(lo.toDouble()))}~${_trim(_round2(hi.toDouble()))}% 사이면 그대로 둡니다.'
            : '\nA ${_trim(_round2(example))}% holding stays between ${_trim(_round2(lo.toDouble()))}–${_trim(_round2(hi.toDouble()))}%.')
        : '';
    return _isKo
        ? '${g.name} 안 비중이 이만큼 벗어나면 조정 필요로 봅니다.$range\n'
            '${g.name} 전체의 허용 편차는 「목표 비중 · 허용 편차 바꾸기」에서 정합니다.'
        : 'Needs adjusting when a share within ${g.name} drifts this far.$range\n'
            'The tolerance for ${g.name} as a whole is set under "Change targets & tolerance".';
  }

  Widget _buildHeader(BuildContext context, Portfolio pf, ItemGroup? group) {
    final l10n = context.l10n;
    final title = group == null
        ? l10n.targetWeightsTitle
        : (_isKo ? '${group.name} 안 비중' : 'Within ${group.name}');
    final subtitle = group == null
        ? pf.name
        : (_isKo
            ? '${pf.name} · ${group.name} 목표 ${_trim(_round2(group.targetWeight))}%'
            : '${pf.name} · ${group.name} target ${_trim(_round2(group.targetWeight))}%');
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
                    Text(title,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: Colors.white),
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 1),
                    Text(subtitle,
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

  bool get _isKo => Localizations.localeOf(context).languageCode == 'ko';

  /// 전 칸에 100을 고르게 나눈다.
  ///
  /// 나눠떨어지지 않으면 **마지막 칸이 나머지를 받는다** — 소수점 둘째에서
  /// 반올림만 하면 합계가 99.99나 100.01이 되어 저장이 막힌다.
  void _distributeEvenly() {
    final ids = _ctls.keys.toList();
    if (ids.isEmpty) return;
    final each = (100 / ids.length * 100).floorToDouble() / 100;
    var assigned = 0.0;
    for (var i = 0; i < ids.length; i++) {
      final v = i == ids.length - 1
          ? (100 - assigned)
          : each;
      assigned += v;
      _ctls[ids[i]]!.text = _trim(double.parse(v.toStringAsFixed(2)));
    }
    setState(() {});
  }

  /// 합계 막대. 100이 아니면 저장할 수 없으므로 늘 보이게 위에 붙인다.
  Widget _buildSumBar(BuildContext context, Map<String, double> current) {
    final l10n = context.l10n;
    final sum = _sum;
    final ok = (sum - 100).abs() < 0.01;
    final sumRow = Row(children: [
      Icon(ok ? Icons.check_circle : Icons.error_outline,
          size: 17, color: ok ? context.brandOnLight : context.warningText),
      const SizedBox(width: 8),
      Expanded(
        child: Text(_inGroup ? (_isKo ? '합계' : 'Total') : l10n.targetSum,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: ok ? context.onTintTitle : context.onWarningTitle)),
      ),
      Text('${_trim(_round2(sum))}%',
          style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: ok ? context.brandOnLight : context.warningText)),
    ]);
    // 열 칸을 손으로 채우는 대신 한 번에 맞추는 두 가지.
    //
    // **균등 배분** — 흔한 운용 방식이다(이 사용자의 ISA가 10종목 균등).
    // **현재 비중으로** — 「지금 구성이 마음에 든다, 이걸 유지하자」에
    //   답한다. 감으로 만든 포트를 앱이 그 자리에 붙들어 두게 하는 것이라
    //   어떤 포트에서든 쓸모가 있다. 시세를 못 받으면 현재 비중을 모르므로
    //   그때는 안 낸다.
    //
    // 합계와 한 줄에 두면 좁은 폰 · 큰 글씨에서 넘친다(320dp · 1.3배에서
    // 실제로 넘쳤다). 합계 아래 줄 오른쪽에 둔다.
    final actions = _ctls.length > 1
        ? Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 6,
            children: [
              if (current.isNotEmpty)
                _sumAction(context, _isKo ? '현재 비중으로' : 'Use current',
                    () => _copyCurrent(current)),
              _sumAction(
                  context, _isKo ? '균등 배분' : 'Split evenly', _distributeEvenly),
            ],
          )
        : null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: ok ? context.brandTint : context.warningBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sumRow,
          if (actions != null) ...[const SizedBox(height: 8), actions],
        ],
      ),
    );
  }

  Widget _sumAction(BuildContext context, String label, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: context.cardBg,
            borderRadius: BorderRadius.circular(DS.chipRadius),
            border: Border.all(color: context.borderColor),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: context.brandOnLight)),
        ),
      );

  /// 지금 비중을 그대로 목표로 삼는다.
  ///
  /// 반올림하면 합계가 99.99나 100.01이 되어 저장이 막힌다.
  /// **가장 큰 칸이 나머지를 받는다** — 거기서 흡수하는 오차가 가장 작다.
  void _copyCurrent(Map<String, double> current) {
    final ids = _ctls.keys.where(current.containsKey).toList();
    if (ids.isEmpty) return;
    ids.sort((a, b) => current[b]!.compareTo(current[a]!));

    var assigned = 0.0;
    for (var i = 1; i < ids.length; i++) {
      final v = double.parse(current[ids[i]]!.toStringAsFixed(2));
      assigned += v;
      _ctls[ids[i]]!.text = _trim(v);
    }
    // 가장 큰 것이 마지막에 나머지를 받는다
    _ctls[ids.first]!.text =
        _trim(double.parse((100 - assigned).toStringAsFixed(2)));

    // 현재 비중을 못 구한 칸은 0으로 둔다 — 지어내지 않는다
    for (final id in _ctls.keys.where((k) => !current.containsKey(k))) {
      _ctls[id]!.text = '0';
    }
    setState(() {});
  }

  Widget _buildRow(BuildContext context, Portfolio pf, ItemGroup? group,
      _Entry e, double? current) {
    final l10n = context.l10n;
    final name = e.isGroup
        ? pf.groupById(e.id)!.name
        : pf.items.firstWhere((i) => i.id == e.id).displayName(context);
    final nameStyle = TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: context.textPrimary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (e.isGroup)
              Text.rich(
                  TextSpan(text: name, children: [
                    TextSpan(
                      text: _isKo ? ' · ${e.count}종목' : ' · ${e.count}',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: context.textTertiary),
                    ),
                  ]),
                  style: nameStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)
            else
              WordText(name, maxLines: 2, style: nameStyle),
            if (group != null) ...[
              const SizedBox(height: 3),
              // 묶음 안 칸은 **포트 전체에서 얼마인지**가 안 보이면 감이
              // 안 온다 — 40%라고 적어도 실제로는 채권 40%의 40%, 16%다.
              Text(
                [
                  if (current != null)
                    l10n.currentWeightIs(current.toStringAsFixed(1)),
                  _isKo
                      ? '전체 목표 ${(group.targetWeight * _valueOf(e.key) / 100).toStringAsFixed(1)}%'
                      : 'overall ${(group.targetWeight * _valueOf(e.key) / 100).toStringAsFixed(1)}%',
                ].join(' · '),
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.textSecondary),
              ),
            ] else if (current != null) ...[
              const SizedBox(height: 3),
              // 현재값만 회색으로 적어 두면, 열 종목이 전부 `10`으로 똑같이
              // 보여 **어디가 얼마나 벌어져 있는지** 이 화면에서 알 수 없다.
              // 고쳐야 할 곳이 목록을 훑는 것만으로 보이게 차이를 적는다.
              Builder(builder: (_) {
                final gap = current - _valueOf(e.key);
                final big = gap.abs() >= 5;
                return Text(
                  '${l10n.currentWeightIs(current.toStringAsFixed(2))}'
                  '  ${fmtPp(gap, _isKo)}',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: big ? FontWeight.w800 : FontWeight.w600,
                      color: big
                          ? context.warningText
                          : context.textSecondary),
                );
              }),
            ],
          ]),
        ),
        SizedBox(
          width: 78,
          child: TextField(
            controller: _ctls[e.key],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.right,
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: context.textPrimary),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 10),
              hintText: '0',
            ),
          ),
        ),
        const SizedBox(width: 3),
        Text('%',
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.textSecondary)),
      ]),
    );
  }

  Widget _thresholdRow(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: WordText(l10n.rebalancingThresholdHint,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
        ),
        SizedBox(
          width: 78,
          child: TextField(
            controller: _thresholdCtl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.right,
            // 설명 문구의 「30~50% 사이」가 칸을 따라 바뀐다
            onChanged: (_) => setState(() {}),
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.textPrimary),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 10),
              hintText: '0',
            ),
          ),
        ),
        const SizedBox(width: 3),
        Text(ppUnit(_isKo),
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.textSecondary)),
      ]),
    );
  }

  Widget _buildCta(BuildContext context, Portfolio pf, ItemGroup? group) {
    final l10n = context.l10n;
    final ok = (_sum - 100).abs() < 0.01;
    return Container(
      color: context.scaffoldBg,
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 16 + MediaQuery.of(context).padding.bottom),
      child: SizedBox(
        width: double.infinity,
        height: DS.buttonHeight,
        child: ElevatedButton(
          // 합계가 100이 아니면 리밸런싱 계산 자체가 불가능하다. 막아 둔다.
          onPressed: ok ? () => _save(pf) : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: context.brand,
            foregroundColor: Colors.white,
            disabledBackgroundColor: context.disabledFill,
            disabledForegroundColor: context.textDisabled,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DS.buttonRadius)),
          ),
          child: Text(ok ? l10n.save : l10n.targetSumMustBe100,
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Future<void> _save(Portfolio pf) async {
    final provider = context.read<PortfolioProvider>();
    final th = double.tryParse(_thresholdCtl.text.trim());
    // 한 번에 고치고 한 번 저장한다 — 묶음 목표와 묶음 안 비중이 함께
    // 맞아야 종목 목표가 난다(저장할 때 `syncGroupTargets`).
    await provider.editPortfolio(pf.id, (p) {
      for (final e in _entries) {
        final v = _valueOf(e.key);
        if (_inGroup) {
          p.items.firstWhere((i) => i.id == e.id).groupWeight = v;
        } else if (e.isGroup) {
          p.groupById(e.id)?.targetWeight = v;
        } else {
          p.items.firstWhere((i) => i.id == e.id).targetWeight = v;
        }
      }
      if (th != null && th >= 0) {
        if (_inGroup) {
          p.groupById(widget.groupId)?.threshold = th;
        } else {
          p.rebalancingThreshold = th;
        }
      }
    });
    if (mounted) Navigator.pop(context);
  }
}
