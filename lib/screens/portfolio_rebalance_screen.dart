import 'dart:io';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:flutter/material.dart';
import '../utils/widget_capture.dart';

import '../utils/josa.dart';
import 'package:provider/provider.dart';
import '../main.dart';
import '../utils/money_format.dart';
import '../models/portfolio.dart';
import '../theme/design_system.dart';
import '../utils/rebalancer.dart';
import 'target_weights_screen.dart';
import '../services/ad_service.dart';
import '../widgets/bottom_banner_ad.dart';
import '../widgets/app_menu.dart';
import '../widgets/capture_frame.dart';
import '../widgets/brand_header.dart';
import '../widgets/weight_bar.dart';
import '../widgets/word_text.dart';
import 'rebalance_proposal_screen.dart';

/// 포트폴리오 하나의 편차 진단 (v18b · 묶음 트리 2026-12-17).
///
/// "무엇이 얼마나 어긋났는가"만 보여준다.
/// 실제 매매 수량 제안은 조정 제안 화면이 맡는다.
///
/// 묶음이 있으면 **묶음 줄 아래에 묶음 안 비중**을 접어 둔다. 묶음이 없는
/// 포트는 예전 「종목별 비중」 그대로다.
class PortfolioRebalanceScreen extends StatefulWidget {
  final String portfolioId;

  const PortfolioRebalanceScreen({super.key, required this.portfolioId});

  @override
  State<PortfolioRebalanceScreen> createState() =>
      _PortfolioRebalanceScreenState();
}

class _PortfolioRebalanceScreenState extends State<PortfolioRebalanceScreen> {
  bool _capturing = false;

  /// 사용자가 직접 펼치거나 접은 묶음. 손대지 않은 묶음은
  /// **안에서 벗어났으면 펼쳐 둔다** — 조정할 곳이 접힌 채 숨으면 안 된다.
  final Map<String, bool> _open = {};

  bool _isOpen(Portfolio pf, String groupId, Set<String> overKeys) =>
      _open[groupId] ??
      pf.membersOf(groupId).any((i) => overKeys.contains(i.id));

  @override
  Widget build(BuildContext context) {
    final isKo = Localizations.localeOf(context).languageCode == 'ko';

    return Consumer<PortfolioProvider>(
      builder: (context, provider, _) {
        final pf = provider.portfolios
            .where((p) => p.id == widget.portfolioId)
            .cast<Portfolio?>()
            .firstWhere((p) => true, orElse: () => null);

        if (pf == null) {
          return Scaffold(
              body: Center(child: Text(context.l10n.portfolioNotFound)));
        }

        final checks = Rebalancer.checks(pf);
        final over = Rebalancer.needsAdjusting(pf);

        return Scaffold(
          backgroundColor: context.scaffoldBg,
          // **`bottomNavigationBar`에 둔다.** 본문 안에 붙이면 Scaffold가
          // 배너의 존재를 몰라서, 새로고침 알림(스낵바)이 광고를 그대로
          // 덮는다. 광고를 가리는 건 구글 정책 위반이고, 가려진 노출은
          // 무효 트래픽으로 잡힐 수 있다.
          // **버튼을 화면 맨 아래에 못 박고, 광고는 그 위에 둔다.**
          //
          // 예전에는 버튼이 본문 끝, 광고가 그 아래였다. 광고가 안 붙는
          // 날에는 자리가 사라지면서 버튼이 아래로 툭 내려간다 — 쓰는
          // 사람에게는 광고 사정이 안 보이므로 **버튼이 혼자 움직이는**
          // 것으로만 읽힌다.
          //
          // `bottomNavigationBar`의 마지막 자식은 늘 화면 맨 아래다.
          // 광고가 붙든 말든 버튼 자리는 그대로고, 대신 본문이 밀린다.
          bottomNavigationBar: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BottomBannerAd(slot: AdSlot.work),
                if (checks.isNotEmpty) _buildCta(context, pf, isKo),
              ],
            ),
          ),
          body: Column(
            children: [
              BrandHeader(
                title: pf.name,
                titleSize: 17,
                titleWeight: FontWeight.w700,
                childPadding: const EdgeInsets.fromLTRB(22, 2, 22, 18),
                leading: IconButton(
                  tooltip: context.l10n.a11yBack,
              icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                actions: [
                  IconButton(
                    tooltip: context.l10n.a11yRefresh,
                    icon: provider.refreshing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.refresh, color: Colors.white),
                    onPressed: provider.refreshing ? null : provider.refreshAll,
                  ),
                  CaptureMenu(
                    busy: _capturing,
                    onSave: () => _emit(share: false),
                    onShare: () => _emit(share: true),
                  ),
                  // 목표 비중은 처음 정할 때 쓰고 그 뒤로는 거의 안 건드린다.
                  // 늘 보이는 자리를 내줄 만큼 자주 쓰는 동작이 아니다.
                  AppMenu(entries: [
                    MenuAction(Icons.balance, context.l10n.targetWeightsTitle,
                        () => _openTargets(pf)),
                  ]),
                ],
                child: _buildMaxDrift(context, pf, checks, over, isKo),
              ),
              Expanded(
                child: checks.isEmpty
                    ? _buildNoPrices(context, isKo)
                    : _buildList(context, pf, checks, over, isKo),
              ),
            ],
          ),
        );
      },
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
      final bytes = await captureWidget(context, _buildCapture(context, pf));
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
            '${dir.path}/rebalance_pf_${DateTime.now().millisecondsSinceEpoch}.png');
        await f.writeAsBytes(bytes);
        await Share.shareXFiles([XFile(f.path)]);
      } else {
        final r = await ImageGallerySaverPlus.saveImage(bytes,
            name: 'rebalance_pf_${DateTime.now().millisecondsSinceEpoch}');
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


  /// 저장·공유할 편차 그림.
  ///
  /// **화면을 그대로 찍지 않는다.** 종목 목록이 화면 밖으로 이어지면 그
  /// 아래가 그림에 안 들어가고, 경계 안에 배경이 없어 검게 찍힌다.
  /// 여기서 스크롤 없이 전부 다시 그린다. 묶음은 **화면에서 펼친 그대로**다.
  Widget _buildCapture(BuildContext context, Portfolio pf) {
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final checks = Rebalancer.checks(pf);
    final over = Rebalancer.needsAdjusting(pf);
    return CaptureFrame(
      title: pf.name,
      // 화면이 쓰는 머리글 그대로 — 따로 그리면 또 어긋난다.
      // 실제로 편차 숫자가 35 대 26으로 갈라졌고, 상태줄이 빠져 있었다.
      headerBody:
          _buildMaxDrift(context, pf, checks, over, isKo, forCapture: true),
      children: [
        if (checks.isNotEmpty) ...[
          CaptureCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
            children: [
              _buildBar(context, pf, checks, over, isKo, forCapture: true),
            ],
          ),
          const SizedBox(height: 14),
          CaptureCard(
            title: _listTitle(pf, isKo),
            // 두 퍼센트 중 어느 쪽이 지금인지 알려주는 말. 화면에만 있었다.
            titleNote: isKo ? '현재 → 목표' : 'current → target',
            // 화면이 쓰는 행을 그대로 쓴다 — 여기서 따로 그리면 또 어긋난다.
            // 실제로 평가금액이 빠진 채 나갔다.
            children:
                _treeRows(context, pf, checks, over, isKo, forCapture: true),
          ),
        ] else ...[
          // **빈 그림을 내보내지 않는다.** 시세가 없으면 머리글만 남아
          // 딥그린 띠 한 줄짜리 그림이 저장됐다 — 받은 사람은 그게 뭔지
          // 알 수가 없다. 화면이 하는 말을 그림에도 그대로 싣는다.
          CaptureCard(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
            children: [_buildNoPrices(context, isKo)],
          ),
        ],
      ],
    );
  }


  // ── 헤더: 최대 편차 ──

  /// 최대 편차 머리글 — **화면과 캡처가 같이 쓴다.**
  ///
  /// 「최대」는 **허용 폭 대비** 가장 벗어난 줄이다([Rebalancer.checks]의 첫째).
  /// 묶음 안 종목이면 「채권 안 최대 편차」처럼 어디 안의 편차인지 밝힌다 —
  /// 묶음 안 비중은 포트 비중과 단위가 달라 그냥 두면 숫자를 오해한다.
  ///
  /// `forCapture: true`면 허용 편차 칩이 안 눌리고 화살표도 빠진다.
  /// 예전에는 캡처가 이 블록을 손으로 옮겨 적어 **편차 숫자가 35 대 26으로**
  /// 갈라졌고, 「조정 필요/유지」 상태줄도 그림에서 빠져 있었다.
  Widget _buildMaxDrift(BuildContext context, Portfolio pf,
      List<DriftCheck> checks, List<DriftCheck> over, bool isKo,
      {bool forCapture = false}) {
    if (checks.isEmpty) {
      return Text(
        isKo ? '시세를 받으면 편차를 계산합니다' : 'Drift needs current prices',
        style: TextStyle(
            fontSize: DS.body,
            fontWeight: FontWeight.w500,
            color: context.onBrandSecondary),
      );
    }

    final worst = checks.first;
    final inner = worst.scope == DriftScope.inner;
    final groupName = worst.group?.name ?? '';
    final name = worst.name(isKo);
    final needsAdjusting = over.isNotEmpty;
    final valueColor =
        needsAdjusting ? context.onBrandWarning : context.onBrandAccent;
    final more = worst.drift >= 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // **결론을 먼저 낸다.** 편차 숫자만 두면 허용치와 견줘 봐야
            // 알 수 있어서 「한눈에」가 아니다.
            if (pf.items.length >= 2)
              _statusPill(context, needsAdjusting, isKo),
            const Spacer(),
            // **허용 편차가 앱에서 보이는 유일한 자리다.** 여기가 안 눌리면
            // 고치러 갈 길이 ⋮ 메뉴뿐이라 사실상 못 찾는다.
            // 화살표를 붙여 눌리는 것임을 밝힌다 — 칩은 보통 안 눌린다.
            //
            // **아래 숫자를 판정한 허용 폭을 적는다.** 「채권 안」 편차에 포트의
            // ±5%p를 적으면 +6%p가 「유지」인 까닭을 알 수 없다. 누르면 그
            // 허용 폭을 고치는 화면으로 간다.
            GestureDetector(
              onTap: forCapture
                  ? null
                  : () => _openTargets(pf,
                      groupId: inner ? worst.group!.id : null),
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(DS.chipRadius),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                    isKo
                        ? '허용 ±${_trimZero(worst.tolerance)}%p'
                        : '±${_trimZero(worst.tolerance)}pp',
                    style: TextStyle(
                        fontSize: DS.caption,
                        fontWeight: FontWeight.w700,
                        color: context.onBrandSecondary),
                  ),
                  // 그림에서는 못 누르니 화살표를 빼야 거짓말이 안 된다
                  if (!forCapture)
                    Icon(Icons.chevron_right,
                        size: 15, color: context.onBrandSecondary),
                ]),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // 좁은 폰 · 큰 글씨에서는 이름표(「채권 안 최대 편차」)가 숫자 아래
        // 줄로 내려간다 — 잘라서 「채권 안 최…」로 두면 뜻이 사라진다.
        // 숫자 하나가 폭을 넘으면 그때만 줄여 넣는다.
        LayoutBuilder(
          builder: (context, c) => Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: c.maxWidth),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    fmtPp(worst.drift, isKo, digits: inner ? 1 : 2),
                    style: TextStyle(
                      fontSize: DS.displayAmount,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                      height: 1.08,
                      color: valueColor,
                    ),
                  ),
                ),
              ),
              Padding(
                // 큰 숫자의 글자 바닥선 언저리에 맞춘다
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  inner
                      ? (isKo ? '$groupName 안 최대 편차' : 'largest in $groupName')
                      : (isKo ? '최대 편차' : 'largest drift'),
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.onBrandSecondary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        WordText(
          needsAdjusting
              ? (isKo
                  ? '${withJosa(name, Josa.iGa)} ${inner ? '$groupName 안 ' : ''}목표보다 ${more ? '많습니다' : '적습니다'}'
                  : '$name is ${more ? 'over' : 'under'} target${inner ? ' in $groupName' : ''}')
              // 종목이 하나뿐이면 "편차 안에 있다"는 말이 거짓이다 —
              // 옮길 데가 없어서 조정을 못 하는 것뿐이다.
              : pf.items.length < 2
                  ? context.l10n.needMoreItems
                  : (isKo
                      ? '모든 종목이 허용 편차 안에 있습니다'
                      : 'All holdings within tolerance'),
          style: TextStyle(
              fontSize: DS.body,
              fontWeight: FontWeight.w500,
              color: context.onBrandSecondary),
        ),
      ],
    );
  }

  /// 종목 목록 맨 끝에 다는 「바꾸러 가기」 줄.
  ///
  /// 이 카드는 종목마다 「현재 → 목표」를 늘어놓는다. 다 읽고 나면 그
  /// 목표를 바꾸고 싶어지는데, 지금까지는 그 길이 ⋮ 메뉴뿐이었다.
  Widget _targetsRow(BuildContext context, Portfolio pf, bool isKo) {
    return InkWell(
      onTap: () => _openTargets(pf),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.dividerColor)),
        ),
        child: Row(children: [
          Icon(Icons.balance, size: 17, color: context.brand),
          const SizedBox(width: 9),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                isKo ? '목표 비중 · 허용 편차 바꾸기' : 'Change targets & tolerance',
                style: TextStyle(
                    fontSize: DS.rowName,
                    fontWeight: FontWeight.w600,
                    color: context.brand),
              ),
            ),
          ),
          Icon(Icons.chevron_right, size: 18, color: context.textTertiary),
        ]),
      ),
    );
  }

  /// 목표 비중·허용 편차를 고치는 화면으로. [groupId]를 주면 그 묶음 안
  /// 비중과 묶음 허용 편차를 고친다.
  ///
  /// **둘은 같은 화면에서 고친다.** 그런데 이 화면은 처음부터 끝까지 목표
  /// 비중 이야기(「허용 ±3%p」, 「현재 → 목표」)면서 정작 아무것도 안 눌렸다.
  /// 읽을 수만 있고 손댈 수는 없는 화면이었다.
  void _openTargets(Portfolio pf, {String? groupId}) {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) =>
              TargetWeightsScreen(portfolioId: pf.id, groupId: groupId)),
    );
  }

  Widget _statusPill(BuildContext context, bool needsAdjusting, bool isKo) {
    final color =
        needsAdjusting ? context.onBrandWarning : context.onBrandAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(DS.chipRadius),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
            needsAdjusting
                ? Icons.error_outline
                : Icons.check_circle_outline,
            size: 15,
            color: color),
        const SizedBox(width: 5),
        Text(
          needsAdjusting
              ? (isKo ? '조정 필요' : 'Needs adjusting')
              : (isKo ? '비중 유지' : 'On target'),
          style: TextStyle(
              fontSize: 12.5, fontWeight: FontWeight.w800, color: color),
        ),
      ]),
    );
  }

  // ── 비중 막대 ──

  /// 전체 비중 한눈에 — 묶음이 있으면 **묶음 단위** 칸이다.
  ///
  /// 칸 순서는 화면 순서다([Portfolio.tree]). 묶음은 허용 안이어도
  /// 안에서 벗어난 종목이 있으면 옅은 경고색이다.
  Widget _buildBar(BuildContext context, Portfolio pf, List<DriftCheck> checks,
      List<DriftCheck> over, bool isKo, {bool forCapture = false}) {
    final segments = weightSegmentsOf(pf);
    final anyInside = segments.any((s) => s.insideDrift);
    final note = TextStyle(
        fontSize: DS.body,
        fontWeight: FontWeight.w500,
        color: context.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WeightBar(threshold: pf.rebalancingThreshold, segments: segments),
        const SizedBox(height: 10),
        Row(children: [
          // 막대 읽는 법
          Expanded(
            child: Text(isKo ? '세로선이 목표 비중' : 'Vertical lines are targets',
                style: note),
          ),
          // 옅은 경고색이 무슨 뜻인지 — 그런 칸이 있을 때만 적는다
          if (anyInside) ...[
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: context.innerDriftFill,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 5),
            Text(_insideLabel(isKo), style: note),
          ],
        ]),
      ],
    );
  }

  // ── 종목별 · 묶음별 비중 ──

  String _listTitle(Portfolio pf, bool isKo) => pf.hasGroups
      ? (isKo ? '묶음별 비중' : 'Weight by group')
      : (isKo ? '종목별 비중' : 'Weight by holding');

  static String _insideLabel(bool isKo) =>
      isKo ? '안에서 벗어남' : 'Drifting inside';

  Widget _buildList(BuildContext context, Portfolio pf,
      List<DriftCheck> checks, List<DriftCheck> over, bool isKo) {
    // 목표 비중 합이 100%여야 조정 제안을 계산할 수 있다
    final weightsReady = (pf.weightSum - 100).abs() <= 0.01;

    return ListView(
      // 아래는 배너가 자리를 잡는다 (배너가 SafeArea를 쓴다).
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        // 전체 비중 한눈에
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
          decoration: BoxDecoration(
            color: context.cardBg,
            borderRadius: BorderRadius.circular(DS.cardRadius),
            border: Border.all(color: context.cardBorder),
          ),
          child: _buildBar(context, pf, checks, over, isKo),
        ),
        const SizedBox(height: DS.cardGap),

        Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
          child: Row(
            children: [
              Text(
                _listTitle(pf, isKo),
                style: TextStyle(
                    fontSize: DS.sectionTitle,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: context.textPrimary),
              ),
              const Spacer(),
              Text(
                isKo ? '현재 → 목표' : 'current → target',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.textTertiary),
              ),
            ],
          ),
        ),

        Container(
          decoration: BoxDecoration(
            color: context.cardBg,
            borderRadius: BorderRadius.circular(DS.cardRadius),
            border: Border.all(color: context.cardBorder),
          ),
          padding: const EdgeInsets.symmetric(horizontal: DS.cardPaddingH),
          child: Column(
            children: [
              ..._treeRows(context, pf, checks, over, isKo),
              // **목표들을 다 훑고 난 자리다.** 「이 목표는 누가 정했나,
              // 바꾸려면 어디로 가나」가 생기는 지점이 바로 여기다.
              _targetsRow(context, pf, isKo),
            ],
          ),
        ),

        // 목표 비중 합이 100%가 아니면 조정 제안을 계산할 수 없다.
        // 예전에는 그걸 알면서도 버튼을 눌리게 뒀고, 누르면 빈 화면에
        // "100%가 아닙니다" 한 줄만 나왔다 — 고치러 갈 길도 없었다.
        // 여기서 미리 말하고, 버튼도 고치러 가는 것으로 바꾼다.
        if (!weightsReady) ...[
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
            decoration: BoxDecoration(
              color: context.warningBg,
              borderRadius: BorderRadius.circular(DS.listCardRadius),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, size: 17, color: context.warningText),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                    context.l10n.weightSumNotice(
                        '${pf.weightSum.toStringAsFixed(2)}%'),
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.55,
                        color: context.warningText)),
              ),
            ]),
          ),
        ],
      ],
    );
  }

  /// 카드 안 줄들 — **화면과 그림이 같이 쓴다.**
  ///
  /// 윗줄은 묶음 · 묶지 않은 종목이 섞여 **편차 큰 순**이다(둘은 같은 허용
  /// 편차로 재므로 견줄 수 있다). 묶음 안은 그 묶음 안에서 편차 큰 순.
  /// 화면에서는 끝에 「바꾸기」 줄이 붙으므로 마지막 줄도 아래 선을 둔다.
  List<Widget> _treeRows(BuildContext context, Portfolio pf,
      List<DriftCheck> checks, List<DriftCheck> over, bool isKo,
      {bool forCapture = false}) {
    final overKeys = {for (final o in over) o.key};
    final top = [
      for (final c in checks)
        if (c.scope != DriftScope.inner) c
    ];
    final inner = <String, List<DriftCheck>>{};
    for (final c in checks) {
      if (c.scope == DriftScope.inner) {
        inner.putIfAbsent(c.group!.id, () => []).add(c);
      }
    }
    for (final l in inner.values) {
      l.sort((a, b) => b.drift.abs().compareTo(a.drift.abs()));
    }
    final grouped = pf.hasGroups;

    return [
      for (var i = 0; i < top.length; i++)
        if (top[i].scope == DriftScope.group)
          _groupBlock(context, pf, top[i], inner[top[i].group!.id] ?? const [],
              overKeys, isKo,
              open: _isOpen(pf, top[i].group!.id, overKeys),
              isLast: forCapture && i == top.length - 1,
              forCapture: forCapture)
        else
          Container(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: forCapture && i == top.length - 1
                ? null
                : BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: context.dividerColor))),
            child: Row(children: [
              // 묶음 이름과 줄을 맞춘다 — 화살표 자리만큼 비운다
              if (grouped) const SizedBox(width: _chevronW),
              Expanded(
                child: _lineBody(context, pf,
                    name: top[i].name(isKo),
                    drift: top[i].drift,
                    current: top[i].currentWeight,
                    target: top[i].targetWeight,
                    value: _valueOf(pf, top[i].item!),
                    exceeds: overKeys.contains(top[i].key)),
              ),
            ]),
          ),
    ];
  }

  static const _chevronW = 26.0;

  /// 묶음 줄 + (펼치면) 묶음 안 비중.
  Widget _groupBlock(BuildContext context, Portfolio pf, DriftCheck g,
      List<DriftCheck> inner, Set<String> overKeys, bool isKo,
      {required bool open, required bool isLast, required bool forCapture}) {
    final group = g.group!;
    final members = pf.membersOf(group.id);
    final insideOut = inner.any((c) => overKeys.contains(c.key));
    final value = members.fold(0.0, (s, i) => s + _valueOf(pf, i));

    final head = Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: _chevronW,
          child: Align(
            alignment: Alignment.topLeft,
            child: AnimatedRotation(
              turns: open ? 0.25 : 0,
              duration: const Duration(milliseconds: 150),
              child: Icon(Icons.chevron_right,
                  size: 20, color: context.textStrong),
            ),
          ),
        ),
        Expanded(
          child: _lineBody(context, pf,
              name: group.name,
              count: fmtHoldings(members.length, isKo),
              chip: insideOut ? _insideChip(context, isKo) : null,
              drift: g.drift,
              current: g.currentWeight,
              target: g.targetWeight,
              value: value,
              exceeds: overKeys.contains(g.key)),
        ),
      ]),
    );

    return Container(
      decoration: isLast
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: context.dividerColor))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (forCapture)
            head
          else
            Semantics(
              button: true,
              expanded: open,
              child: InkWell(
                onTap: () => setState(() => _open[group.id] = !open),
                child: head,
              ),
            ),
          if (open)
            _innerBlock(context, pf, group, inner, overKeys, isKo,
                forCapture: forCapture),
        ],
      ),
    );
  }

  /// 펼친 묶음 안 — 묶음 안 비중과 그 묶음의 허용 편차.
  Widget _innerBlock(BuildContext context, Portfolio pf, ItemGroup group,
      List<DriftCheck> inner, Set<String> overKeys, bool isKo,
      {required bool forCapture}) {
    return Container(
      margin: const EdgeInsets.fromLTRB(_chevronW - 6, 0, 0, 13),
      padding: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        color: context.rowBg,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
            child: Row(children: [
              Expanded(
                child: Text(
                  isKo ? '${group.name} 안 비중' : 'Within ${group.name}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: context.textStrong),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isKo
                    ? '허용 ±${_trimZero(group.threshold)}%p'
                    : '±${_trimZero(group.threshold)}pp',
                style: TextStyle(
                    fontSize: DS.body,
                    fontWeight: FontWeight.w600,
                    color: context.textSecondary),
              ),
            ]),
          ),
          for (final c in inner)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: _lineBody(context, pf,
                  name: c.name(isKo),
                  drift: c.drift,
                  current: c.currentWeight,
                  target: c.targetWeight,
                  value: _valueOf(pf, c.item!),
                  exceeds: overKeys.contains(c.key),
                  digits: 1,
                  small: true),
            ),
          if (forCapture)
            const SizedBox(height: 6)
          else
            InkWell(
              onTap: () => _openTargets(pf, groupId: group.id),
              child: Container(
                margin: const EdgeInsets.only(top: 2),
                padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: context.borderColor)),
                ),
                child: Row(children: [
                  // 묶음 이름은 바로 위 「채권 안 비중」이 이미 말한다 —
                  // 여기 또 넣으면 좁은 폰에서 두 줄로 갈라진다.
                  Expanded(
                    child: Text(
                      isKo ? '비중 · 허용 편차 바꾸기' : 'Change weights & tolerance',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: context.brand),
                    ),
                  ),
                  Icon(Icons.chevron_right,
                      size: 18, color: context.textTertiary),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _insideChip(BuildContext context, bool isKo) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: context.warningBg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          _insideLabel(isKo),
          style: TextStyle(
              fontSize: DS.caption,
              fontWeight: FontWeight.w700,
              color: context.warningText),
        ),
      );

  // ── 화면 아래 고정 버튼 ──

  Widget _buildCta(BuildContext context, Portfolio pf, bool isKo) {
    // 목표 비중 합이 100%여야 조정 제안을 계산할 수 있다
    final weightsReady = (pf.weightSum - 100).abs() <= 0.01;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: context.scaffoldBg,
        border: Border(top: BorderSide(color: context.dividerColor)),
      ),
      child: SizedBox(
        // **폭을 반드시 지정한다.** 예전에는 이 버튼이 ListView 안에 있어
        // 저절로 가로를 꽉 채웠는데, 스크롤 밖 Column으로 옮기면서 그게
        // 사라졌다 — Column은 자식을 가운데에 내용 너비만큼만 놓는다.
        width: double.infinity,
        height: DS.buttonHeight,
        child: ElevatedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => weightsReady
                  ? RebalanceProposalScreen(portfolioId: pf.id)
                  : TargetWeightsScreen(portfolioId: pf.id),
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: context.brand,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DS.buttonRadius)),
          ),
          child: Text(
            weightsReady
                ? (isKo ? '조정 제안 보기' : 'See adjustment plan')
                : context.l10n.fixTargetWeights,
            style:
                const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  /// 한 줄의 내용 — 이름 · 편차 / 현재 → 목표 · 평가금액.
  ///
  /// 묶음 줄 · 종목 줄 · 묶음 안 줄이 모두 이것을 쓴다. [small]은 묶음 안.
  Widget _lineBody(BuildContext context, Portfolio pf,
      {required String name,
      String? count,
      Widget? chip,
      required double drift,
      required double current,
      required double target,
      required double value,
      required bool exceeds,
      int digits = 2,
      bool small = false}) {
    // 편차 색은 손익이 아니므로 PnlColorNotifier를 쓰지 않는다.
    // (빨강/파랑 스킴에서 초과 종목이 파랗게 나오면 뜻이 뒤집힌다)
    // 허용 안이면 무채색으로 두어 조정할 종목만 눈에 띄게 한다.
    // 색은 **「손봐야 하나」만** 말한다. 어느 쪽으로 벗어났는지는 부호(+/−)와
    // 아래 `현재 → 목표` 줄이 이미 말해준다.
    //
    // 방향에 따라 초록·빨강을 나누면 안 된다. 비중은 합이 100%로 묶여 있어서
    // 한 종목이 초과면 다른 종목은 **반드시** 미달이다 — 열 종목이 전부 오른
    // 날에도 절반은 미달로 나온다. 미달은 「떨어졌다」가 아니라 「남들보다 덜
    // 올랐다」인데, 손익 색을 쓰면 같은 줄에서 손익과 편차가 서로 다른 색을
    // 말하게 된다. 게다가 초과는 **팔 것**이라 초록으로 칠하면 신호가 거꾸로다.
    final driftColor = exceeds ? context.warningText : context.textTertiary;
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final nameStyle = TextStyle(
        fontSize: small ? 13.5 : DS.rowName,
        fontWeight: small ? FontWeight.w600 : FontWeight.w700,
        letterSpacing: -0.2,
        color: context.textPrimary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              // 좁은 폰 · 큰 글씨에서 「안에서 벗어남」이 안 들어가면 이름
              // 아래 줄로 내려간다
              child: Wrap(
                spacing: 6,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (count == null)
                    WordText(name, style: nameStyle, maxLines: 2)
                  else
                    Text.rich(
                      TextSpan(text: name, children: [
                        TextSpan(
                          text: ' · $count',
                          style: TextStyle(
                              fontSize: DS.body + 1,
                              fontWeight: FontWeight.w500,
                              color: context.textTertiary),
                        ),
                      ]),
                      style: nameStyle,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  if (chip != null) chip,
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              fmtPp(drift, isKo, digits: digits),
              style: TextStyle(
                  fontSize: DS.returnPct,
                  fontWeight: exceeds ? FontWeight.w800 : FontWeight.w700,
                  color: driftColor),
            ),
          ],
        ),
        SizedBox(height: small ? 3 : 4),
        Row(
          children: [
            Text(
              '${current.toStringAsFixed(digits)}%',
              style: TextStyle(
                  fontSize: DS.body,
                  fontWeight: FontWeight.w700,
                  color: context.textStrong),
            ),
            const SizedBox(width: 5),
            Icon(Icons.arrow_forward, size: 12, color: context.textHint),
            const SizedBox(width: 5),
            Text(
              '${target.toStringAsFixed(digits)}%',
              style: TextStyle(
                  fontSize: DS.body,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary),
            ),
            const SizedBox(width: 8),
            // 남은 폭에 오른쪽으로 붙인다. 좁은 폰 · 큰 글씨에서 안 들어가면
            // 금액만 줄여 넣는다 — 비중 숫자가 이 줄의 주인공이다.
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    fmtMoney(value, pf.currency),
                    style: TextStyle(
                        fontSize: DS.body,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNoPrices(BuildContext context, bool isKo) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          isKo
              ? '시세가 없어 편차를 계산할 수 없습니다\n새로고침으로 현재가를 받아오세요'
              : 'Cannot compute drift without prices\nRefresh to fetch current prices',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: DS.rowName,
              fontWeight: FontWeight.w500,
              height: 1.5,
              color: context.textHint),
        ),
      ),
    );
  }

  static double _valueOf(Portfolio pf, PortfolioItem item) =>
      item.isCash ? item.shares : item.shares * _priceInBase(pf, item);

  static double _priceInBase(Portfolio pf, PortfolioItem item) {
    if (item.isCash) return 1;
    if (item.market == 'US' && pf.currency == 'KRW') {
      return item.currentPrice * pf.exchangeRate;
    }
    if (item.market == 'KR' && pf.currency == 'USD') {
      return item.currentPrice / pf.exchangeRate;
    }
    return item.currentPrice;
  }


  static String _trimZero(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}
