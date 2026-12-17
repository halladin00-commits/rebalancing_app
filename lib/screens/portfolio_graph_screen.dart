import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import '../main.dart';
import '../theme/design_system.dart';
import '../widgets/app_menu.dart';
import '../widgets/brand_header.dart';
import '../models/portfolio.dart';
import '../widgets/app_logo.dart';
import '../services/ad_service.dart';
import '../widgets/bottom_banner_ad.dart';


Color _colorForItem(Portfolio pf, String itemId) {
  final hex = pf.graphColors[itemId];
  if (hex != null && hex.isNotEmpty) {
    try {
      return Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
    } catch (_) {}
  }
  final hash = itemId.codeUnits.fold(0, (a, b) => a * 31 + b).abs();
  return chartPalette[hash % chartPalette.length];
}

String _nameForItem(Portfolio pf, PortfolioItem item, BuildContext context) {
  return pf.graphNames[item.id]?.isNotEmpty == true
      ? pf.graphNames[item.id]!
      : item.displayName(context);
}

/// 도넛 한 조각 — 종목 하나, 또는 묶음 하나(그 종목들의 합).
///
/// [key]가 색 · 표시 이름을 저장하는 열쇠다(`graphColors` · `graphNames`).
/// 종목이면 종목 id, 묶음이면 묶음 id.
class _Slice {
  final String key;
  final String name;
  final double weight;
  final bool isGroup;

  /// 묶음 조각이면 그 종목들 — 범례에 들여 써서 보인다.
  final List<({String id, String name, double weight})> members;

  const _Slice({
    required this.key,
    required this.name,
    required this.weight,
    this.isGroup = false,
    this.members = const [],
  });
}

/// 도넛 조각들. 묶음이 있으면 **묶음 단위** — 다른 화면과 같은 묶음이고,
/// 자산군 비중을 보여 주려는 그림이다. 묶음 순서는 그 묶음의 첫 종목이
/// 놓인 자리(`graphSortedItems` 순서)를 따른다.
List<_Slice> _slicesOf(BuildContext context, Portfolio pf,
    List<PortfolioItem> sorted, double Function(PortfolioItem) weightOf) {
  _Slice itemSlice(PortfolioItem i) => _Slice(
      key: i.id, name: _nameForItem(pf, i, context), weight: weightOf(i));
  if (!pf.hasGroups) return [for (final i in sorted) itemSlice(i)];

  final out = <_Slice>[];
  final seen = <String>{};
  for (final i in sorted) {
    final g = pf.groupOf(i);
    if (g == null) {
      out.add(itemSlice(i));
      continue;
    }
    if (!seen.add(g.id)) continue;
    final members = [
      for (final m in sorted)
        if (m.groupId == g.id)
          (id: m.id, name: _nameForItem(pf, m, context), weight: weightOf(m)),
    ];
    out.add(_Slice(
      key: g.id,
      name: pf.graphNames[g.id]?.isNotEmpty == true
          ? pf.graphNames[g.id]!
          : g.name,
      weight: members.fold(0.0, (s, m) => s + m.weight),
      isGroup: true,
      members: members,
    ));
  }
  return out;
}

class _DonutPainter extends CustomPainter {
  final List<_Slice> items;
  final Portfolio portfolio;
  _DonutPainter({required this.items, required this.portfolio});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = min(cx, cy) * 0.88;
    final innerR = r * 0.54;
    final strokeW = r - innerR;
    final total = items.fold(0.0, (s, i) => s + i.weight);
    if (total <= 0) return;
    double startAngle = -pi / 2;
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final sweep = (item.weight / total) * 2 * pi;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..color = _colorForItem(portfolio, item.key);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: r - strokeW / 2),
        startAngle, sweep, false, paint,
      );
      if (items.length > 1) {
        final gapPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Colors.white.withValues(alpha: 0.6);
        final x1 = cx + innerR * cos(startAngle);
        final y1 = cy + innerR * sin(startAngle);
        final x2 = cx + r * cos(startAngle);
        final y2 = cy + r * sin(startAngle);
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), gapPaint);
      }
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}

class PortfolioGraphScreen extends StatefulWidget {
  final String portfolioId;
  const PortfolioGraphScreen({super.key, required this.portfolioId});

  @override
  State<PortfolioGraphScreen> createState() => _PortfolioGraphScreenState();
}

class _PortfolioGraphScreenState extends State<PortfolioGraphScreen> {
  bool _editMode = false;
  bool _showCurrent = false;
  bool _noticeNoData = false;
  bool _saving = false;
  bool _sharing = false;
  final ScreenshotController _screenshotCtrl = ScreenshotController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureColors());
  }

  void _ensureColors() {
    final provider = context.read<PortfolioProvider>();
    final pf = provider.getPortfolio(widget.portfolioId);
    if (pf == null) return;
    final items = pf.items
        .where((i) => !i.isCash)
        .toList()
      ..sort((a, b) => b.targetWeight.compareTo(a.targetWeight));
    final newColors = Map<String, String>.from(pf.graphColors);
    bool changed = false;
    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      if (!newColors.containsKey(item.id) || newColors[item.id]!.isEmpty) {
        final color = chartPalette[i % chartPalette.length];
        newColors[item.id] =
            color.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase();
        changed = true;
      }
    }
    // 묶음 조각 색 — 묶지 않은 종목과 같은 도넛에 놓이므로 그 색은 피한다
    String hex(Color c) => c
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .substring(2)
        .toUpperCase();
    final used = {
      for (final i in pf.ungroupedItems)
        if (!i.isCash && newColors[i.id] != null) newColors[i.id]!,
    };
    final groups = [...pf.groups]
      ..sort((a, b) => b.targetWeight.compareTo(a.targetWeight));
    var p = 0;
    for (final g in groups) {
      if (newColors[g.id]?.isNotEmpty == true) continue;
      while (p < chartPalette.length && used.contains(hex(chartPalette[p]))) {
        p++;
      }
      final c = hex(chartPalette[p % chartPalette.length]);
      newColors[g.id] = c;
      used.add(c);
      p++;
      changed = true;
    }
    if (changed) {
      provider.updatePortfolio(pf.id, pf.copyWith(graphColors: newColors));
    }
  }

  void _enterEdit() => setState(() => _editMode = true);
  void _exitEdit() => setState(() => _editMode = false);

  Future<void> _confirmExitEdit() async {
    final l10n = context.l10n;
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l10n.editExitTitle),
        content: Text(l10n.editExitContent),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.exit)),
        ],
      ),
    );
    if (result == true) _exitEdit();
  }
  Future<void> _saveImage(Portfolio pf) async {
    if (_saving) return;
    final l10n = context.l10n;
    setState(() => _saving = true);
    try {
      final Uint8List? imageBytes = await _screenshotCtrl.capture(pixelRatio: 3.0);
      if (imageBytes == null) {
        if (mounted) _showToast(l10n.captureFailed, context.destructive);
        setState(() => _saving = false);
        return;
      }
      final result = await ImageGallerySaverPlus.saveImage(
        imageBytes,
        name: 'rebalancing_${pf.name}_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) {
        final ok = result['isSuccess'] == true || result['filePath'] != null;
        _showToast(ok ? l10n.savedToGallery : l10n.saveFailed,
            ok ? context.brand : context.destructive);
      }
    } catch (e) {
      if (mounted) _showToast(l10n.saveFailedError(e.toString()), context.destructive);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _shareImage(Portfolio pf) async {
    if (_sharing) return;
    final l10n = context.l10n;
    setState(() => _sharing = true);
    try {
      final Uint8List? imageBytes = await _screenshotCtrl.capture(pixelRatio: 3.0);
      if (imageBytes == null) {
        if (mounted) _showToast(l10n.captureFailed, context.destructive);
        return;
      }
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/rebalancing_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(imageBytes);
      await Share.shareXFiles([XFile(file.path)]);
    } catch (e) {
      if (mounted) _showToast(l10n.saveFailedError(e.toString()), context.destructive);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  void _showToast(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, textAlign: TextAlign.center),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    ));
  }

  void _showTitleEdit(Portfolio pf) {
    final l10n = context.l10n;
    final ctrl = TextEditingController(
        text: pf.graphTitle.isNotEmpty ? pf.graphTitle : pf.name);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.cardBg,
        title: Text(l10n.editCenterText,
            style: TextStyle(color: context.textPrimary, fontSize: 15)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(color: context.textPrimary),
          decoration: InputDecoration(
            filled: true,
            fillColor: context.fieldFill,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: context.borderColor)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () {
              context.read<PortfolioProvider>()
                  .updatePortfolio(pf.id, pf.copyWith(graphTitle: ctrl.text.trim()));
              Navigator.pop(context);
            },
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
  }

  /// 조각 하나의 표시 이름 · 색 — 종목이든 묶음이든 [key]로 저장한다.
  void _showItemEdit(Portfolio pf, _Slice slice) {
    final l10n = context.l10n;
    final key = slice.key;
    final nameCtrl = TextEditingController(text: slice.name);
    Color selected = _colorForItem(pf, key);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDlg) {
        return AlertDialog(
          backgroundColor: context.cardBg,
          title: Text(l10n.editItem,
              style: TextStyle(color: context.textPrimary, fontSize: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.displayName,
                  style: TextStyle(fontSize: 12, color: context.textSecondary)),
              const SizedBox(height: 4),
              TextField(
                controller: nameCtrl,
                style: TextStyle(color: context.textPrimary),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: context.fieldFill,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: context.borderColor)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Text(l10n.colorLabel,
                  style: TextStyle(fontSize: 12, color: context.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: chartPalette.map((c) {
                  final isSel = selected.value == c.value;
                  return GestureDetector(
                    onTap: () => setDlg(() => selected = c),
                    child: Container(
                      width: 28, height: 28,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(6),
                        border: isSel ? Border.all(color: Colors.white, width: 3) : null,
                      ),
                      child: isSel ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
            TextButton(
              onPressed: () {
                final provider = context.read<PortfolioProvider>();
                final newColors = Map<String, String>.from(pf.graphColors);
                final newNames = Map<String, String>.from(pf.graphNames);
                newColors[key] = selected.value
                    .toRadixString(16).padLeft(8, '0').substring(2).toUpperCase();
                newNames[key] = nameCtrl.text.trim();
                provider.updatePortfolio(pf.id,
                    pf.copyWith(graphColors: newColors, graphNames: newNames));
                Navigator.pop(ctx);
              },
              child: Text(l10n.confirm),
            ),
          ],
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Consumer<PortfolioProvider>(builder: (context, provider, _) {
      final pf = provider.getPortfolio(widget.portfolioId);
      if (pf == null) {
        return Scaffold(body: Center(child: Text(l10n.portfolioEmpty)));
      }

      final sortedItems = pf.graphSortedItems;
      final centerText = pf.graphTitle.isNotEmpty ? pf.graphTitle : pf.name;
      final total = sortedItems.fold(0.0, (s, i) => s + i.targetWeight);

      final Map<String, double> currentValues = {};
      for (final item in sortedItems) {
        if (item.isCash) continue;
        final val = item.market == 'US'
            ? item.currentPrice * item.shares * pf.exchangeRate
            : item.currentPrice * item.shares;
        currentValues[item.id] = val;
      }
      final totalCurrentVal = currentValues.values.fold(0.0, (a, b) => a + b);
      final hasCurrent = totalCurrentVal > 0;

      final current = _showCurrent && hasCurrent;
      final displayTotal = current ? 100.0 : total;
      final displayItems = _slicesOf(
          context,
          pf,
          sortedItems,
          (item) => current
              ? (currentValues[item.id] ?? 0) / totalCurrentVal * 100
              : item.targetWeight);

      return PopScope(
        canPop: !_editMode,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _confirmExitEdit();
        },
        child: Scaffold(
          backgroundColor: context.scaffoldBg,
          // **`bottomNavigationBar`에 둔다.** 본문 안에 붙이면 Scaffold가
          // 배너의 존재를 몰라서, 새로고침 알림(스낵바)이 광고를 그대로
          // 덮는다. 광고를 가리는 건 구글 정책 위반이고, 가려진 노출은
          // 무효 트래픽으로 잡힐 수 있다.
          bottomNavigationBar: const SafeArea(
              top: false, child: BottomBannerAd(slot: AdSlot.detail)),
          body: Column(
            children: [
              // 다른 화면과 같은 딥그린 헤더를 쓴다. 시안은 AppBar를 쓰지 않는다.
              BrandHeader(
                title: l10n.portfolioGraph,
                titleSize: 17,
                titleWeight: FontWeight.w700,
                leading: IconButton(
                  tooltip: context.l10n.a11yBack,
              icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                actions: [
                  // 편집 중에는 **끝내기만** 남긴다 — 편집하다 말고 저장하면
                  // 무엇이 저장된 그림인지 알 수 없다.
                  if (_editMode)
                    IconButton(
                      icon: Icon(Icons.check, color: context.onBrandAccent),
                      tooltip: l10n.editCompleteTooltip,
                      onPressed: _exitEdit,
                    )
                  else ...[
                    CaptureMenu(
                      busy: _sharing || _saving,
                      onSave: () => _saveImage(pf),
                      onShare: () => _shareImage(pf),
                    ),
                    AppMenu(entries: [
                      MenuAction(Icons.edit_outlined, l10n.editTooltip,
                          _enterEdit),
                    ]),
                  ],
                ],
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                      16, 16, 16, 40 + MediaQuery.paddingOf(context).bottom),
            child: Column(children: [
              // 전환 버튼은 **캡처 영역 밖**에 둔다.
              //
              // 전에는 이 버튼이 캡처 안에 있어서 편집 모드에서만 보였다.
              // 그래서 평소 화면은 목표 비중을 그리면서 **그게 목표라는 표시가
              // 어디에도 없었다** — 실제 90/10인 포트가 60/40으로 보였고,
              // 그 그림이 공유·저장 버튼으로 밖으로 나갔다.
              Container(
                decoration: BoxDecoration(
                  color: context.rowBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.borderColor),
                ),
                child: Row(children: [
                  _segBtn(context, l10n.targetWeight, !_showCurrent,
                      () => setState(() {
                        _showCurrent = false;
                        _noticeNoData = false;
                      })),
                  _segBtn(context, l10n.currentWeight,
                      _showCurrent && hasCurrent,
                      hasCurrent
                          ? () => setState(() {
                              _showCurrent = true;
                              _noticeNoData = false;
                            })
                          : () => setState(() => _noticeNoData = true)),
                ]),
              ),
              if (_noticeNoData && !hasCurrent)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(l10n.noPriceInfo,
                      style: TextStyle(fontSize: 11, color: context.warningText),
                      textAlign: TextAlign.center),
                ),
              const SizedBox(height: 12),
              Screenshot(
                controller: _screenshotCtrl,
                child: Container(
                  color: context.cardBg,
                  padding: const EdgeInsets.all(20),
                  child: Column(children: [
                    // 내보낸 그림도 **무엇을 그린 것인지 스스로 말해야 한다.**
                    // 라벨이 없으면 목표 비중 그림이 현재 자산 구성으로 읽힌다.
                    Text(
                      _showCurrent && hasCurrent
                          ? l10n.currentWeight
                          : l10n.targetWeight,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                          color: context.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    AspectRatio(
                      aspectRatio: 1,
                      child: Stack(alignment: Alignment.center, children: [
                        // 차트는 캔버스에 그려져 **스크린 리더가 읽을 게 없다.**
                        // 그림 대신 읽을 문장을 준다 — 무엇을 몇 %로 담았는지가
                        // 이 그림이 전하려는 전부다.
                        Semantics(
                          label: [
                            _showCurrent && hasCurrent
                                ? l10n.currentWeight
                                : l10n.targetWeight,
                            for (final it in displayItems)
                              '${it.name} '
                                  '${(displayTotal > 0 ? it.weight / displayTotal * 100 : 0).toStringAsFixed(1)}%',
                          ].join(', '),
                          image: true,
                          child: ExcludeSemantics(
                            child: CustomPaint(
                              painter: _DonutPainter(
                                  items: displayItems, portfolio: pf),
                              child: Container(),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => _showTitleEdit(pf),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                centerText,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: context.textPrimary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (_editMode) ...[
                                const SizedBox(height: 4),
                                Text(l10n.tapToEdit,
                                    style: TextStyle(
                                        fontSize: 11, color: context.brand)),
                              ],
                            ],
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 16),
                    _editMode
                        ? _buildReorderableLegend(context, pf, displayItems, displayTotal)
                        : _buildStaticLegend(context, pf, displayItems, displayTotal),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        // 크림 배경 위라 아이콘 색(민트·크림)은 묻힌다. 한 색으로 그린다.
                        AppLogo(
                            iconSize: 14,
                            textColor: context.textSecondary,
                            mono: true),
                      ],
                    ),
                  ]),
                ),
              ),
              if (_editMode)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(l10n.dragToReorder,
                      style: TextStyle(fontSize: 12, color: context.textHint),
                      textAlign: TextAlign.center),
                ),
            ]),
                ),   // SingleChildScrollView
              ),     // Expanded
            ],       // Column children
          ),         // Column
        ),
      );
    });
  }

  Widget _segBtn(BuildContext context, String label, bool selected, VoidCallback? onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? context.brand : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          alignment: Alignment.center,
          child: Text(label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? Colors.white
                  : onTap == null ? context.textHint : context.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  /// 범례 — 묶음 조각이면 그 아래에 종목을 들여 쓴다(전체 대비 %).
  Widget _buildStaticLegend(BuildContext context, Portfolio pf,
      List<_Slice> items, double total) {
    String pct(double w) =>
        '${(total > 0 ? w / total * 100 : 0.0).toStringAsFixed(1)}%';
    return Column(
      children: [
        for (final item in items) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Container(
                width: 12, height: 12,
                decoration: BoxDecoration(
                  color: _colorForItem(pf, item.key),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(item.name,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          item.isGroup ? FontWeight.w700 : FontWeight.w400,
                      color: context.textPrimary),
                  overflow: TextOverflow.ellipsis)),
              Text(pct(item.weight),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          item.isGroup ? FontWeight.w700 : FontWeight.w400,
                      color: context.textSecondary)),
            ]),
          ),
          for (final m in item.members)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 2, 0, 3),
              child: Row(children: [
                Expanded(child: Text(m.name,
                    style: TextStyle(fontSize: 12, color: context.textSecondary),
                    overflow: TextOverflow.ellipsis)),
                Text(pct(m.weight),
                    style: TextStyle(fontSize: 12, color: context.textTertiary)),
              ]),
            ),
        ],
      ],
    );
  }

  Widget _buildReorderableLegend(BuildContext context, Portfolio pf,
      List<_Slice> items, double total) {
    final l10n = context.l10n;
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      onReorder: (oldIndex, newIndex) {
        if (newIndex > oldIndex) newIndex--;
        final slices = [...items];
        final moved = slices.removeAt(oldIndex);
        slices.insert(newIndex, moved);
        // 순서는 지금처럼 **종목 id 목록**으로 저장한다 — 묶음 조각은 그
        // 종목들을 한데 모아 넣는다. 저장 형식이 그대로다.
        final newOrder = [
          for (final s in slices)
            if (s.isGroup) ...s.members.map((m) => m.id) else s.key,
        ];
        context.read<PortfolioProvider>()
            .updatePortfolio(pf.id, pf.copyWith(graphOrder: newOrder));
      },
      itemBuilder: (ctx, i) {
        final item = items[i];
        final pct = total > 0 ? item.weight / total * 100 : 0.0;
        return ListTile(
          key: ValueKey(item.key),
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.drag_handle, size: 18, color: context.textTertiary),
            const SizedBox(width: 6),
            Container(
              width: 12, height: 12,
              decoration: BoxDecoration(
                color: _colorForItem(pf, item.key),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ]),
          title: Text(item.name,
              style: TextStyle(fontSize: 13, color: context.textPrimary),
              overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('${pct.toStringAsFixed(1)}%',
                style: TextStyle(fontSize: 13, color: context.textSecondary)),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => _showItemEdit(pf, item),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.brandTint,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(l10n.edit,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: context.brandOnLight)),
              ),
            ),
          ]),
        );
      },
    );
  }
}
