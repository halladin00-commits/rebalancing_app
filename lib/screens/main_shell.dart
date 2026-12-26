import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import '../main.dart';
import '../l10n/app_localizations.dart';
import '../services/ad_service.dart';
import '../services/background_check.dart';
import '../services/consent_service.dart';
import '../services/market_close.dart';
import '../services/settlement_service.dart';
import '../services/notification_service.dart';
import 'notification_settings_screen.dart';
import 'portfolio_rebalance_screen.dart';
import '../theme/design_system.dart';
import '../widgets/bottom_banner_ad.dart';
import 'portfolio_list_screen.dart';
import 'all_settlement_screen.dart';
import 'rebalance_tab_screen.dart';
import 'more_screen.dart';

/// 앱의 최상위 셸 — 하단 4탭(자산 / 리밸런싱 / 결산 / 더보기).
///
/// - `IndexedStack`으로 각 탭의 상태를 보존한다(결산 탭의 기간 선택 등).
/// - 배너 광고는 하단 탭바 **바로 위**에 고정한다.
/// - 시스템 뒤로가기는 여기 한 곳에서 처리한다.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  /// 자산 탭 번호.
  static const assetsTab = 0;

  /// 결산 탭 번호.
  static const settlementTab = 2;

  /// 다른 화면이 「이 탭으로 옮겨 달라」고 할 때. 공지사항의 「결산 보기」
  /// 버튼처럼, 탭 밖에서 열린 화면이 탭을 바꿔야 할 때 쓴다.
  static final tabRequest = ValueNotifier<int?>(null);

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final _listKey = GlobalKey<PortfolioListScreenState>();

  /// 자산 탭에서 넘어온 「이 기간을 열어달라」 요청.
  SettlementJump? _jump;
  int _jumpSeq = 0;

  // 종료 확인 팝업에 붙는 광고
  BannerAd? _exitBanner;
  bool _exitBannerLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadExitAd();
    // 꺼져 있다가 알림으로 켜진 경우. 화면이 뜬 뒤에 옮겨야 한다.
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openFromNotification(NotificationService.takePending()));
    // 떠 있는 동안 누른 경우
    NotificationService.tapped.addListener(_onNotificationTapped);
    MainShell.tabRequest.addListener(_onTabRequest);
    // 다른 앱(증권사 · 파일 고르기)에 다녀와 화면이 다시 보이면 시세를 받는다
    // (2026-12-10 사용자 결정). 알림창만 내렸다 올린 것은 화면이 숨지 않아 안 돈다.
    _lifecycle = AppLifecycleListener(onShow: _refreshIfIdle);
  }

  late final AppLifecycleListener _lifecycle;

  /// 시세가 오래됐으면 새로 받는다 — **탭 화면이 맨 위일 때만.**
  ///
  /// 시세 자동 새로고침은 자산 탭이 앱을 켤 때만 돌아서, 뒤에 떠 있던 앱으로
  /// 돌아오면 몇 시간 전 시세 그대로였다. 다른 화면이 위에 떠 있으면 받지
  /// 않는다 — 조정 제안을 보고 증권사에서 주문을 내고 돌아왔는데 그사이 시세가
  /// 바뀌면 제안 수량이 달라지고, 「일괄 기록」이 낸 주문과 다른 수량을 적는다.
  /// 편집 · 불러오기 중인 화면도 같다. 그 화면을 닫은 뒤에는 새로고침 버튼으로.
  void _refreshIfIdle() {
    if (!mounted || Navigator.of(context).canPop()) return;
    _listKey.currentState?.refreshIfStale();
  }

  void _onTabRequest() {
    final i = MainShell.tabRequest.value;
    MainShell.tabRequest.value = null;
    if (i != null && mounted) setState(() => _index = i);
  }

  void _onNotificationTapped() {
    final p = NotificationService.tapped.value;
    NotificationService.tapped.value = null;
    _openFromNotification(p);
  }

  /// 알림이 부른 자리로 데려간다.
  ///
  /// 그냥 앱만 열어 주면 무엇을 보라고 부른 건지 사용자가 다시 찾아야 한다.
  void _openFromNotification(String? payload) {
    if (payload == null || !mounted) return;

    if (payload.startsWith(NotificationService.payloadStopPrefix)) {
      unawaited(_stopFromNotification(
          payload.substring(NotificationService.payloadStopPrefix.length)));
      return;
    }
    // **시세부터 새로 받는다** — 알림의 수익률 · 허용 편차와 화면이 어긋나지
    // 않게(2026-12-10 검토). 결산 알림이 여는 진행 중인 주도 지금 가격으로
    // 계산한다. 앱으로 돌아올 때의 새로고침과 겹치면 한 번만 받는다.
    _refreshIfIdle();

    // 장 마감 알림 — 자산 탭. 위에서 받은 시세로 전일대비가 보인다.
    if (NotificationService.marketOfPayload(payload) != null) {
      setState(() => _index = 0);
      return;
    }
    // 허용 편차 알림 — 그 포트의 리밸런싱 화면. 포트를 지웠으면 리밸런싱 탭.
    final driftId = NotificationService.portfolioOfDriftPayload(payload);
    if (driftId != null) {
      final exists = context
          .read<PortfolioProvider>()
          .portfolios
          .any((p) => p.id == driftId);
      if (!exists) {
        setState(() => _index = 1);
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => PortfolioRebalanceScreen(portfolioId: driftId)));
      return;
    }
    if (payload == NotificationService.payloadRebalance) {
      setState(() => _index = 1);
      return;
    }
    if (!payload.startsWith(NotificationService.payloadSettlementPrefix)) return;

    final type =
        payload.substring(NotificationService.payloadSettlementPrefix.length);
    final period = switch (type) {
      'monthly' => SettlementPeriod.monthly,
      'quarterly' => SettlementPeriod.quarterly,
      'yearly' => SettlementPeriod.yearly,
      _ => SettlementPeriod.weekly,
    };

    // 주간 알림은 **토요일**에 온다 — 그 주의 장이 다 끝난 날이라, 알리는
    // 대상은 지난주가 아니라 **이번 주**다. 나머지는 다음 기간 첫날에 오므로
    // 직전 기간이 대상이다.
    final key = period == SettlementPeriod.weekly
        ? SettlementService.currentKey(period)
        : SettlementService.shiftKey(
            period, SettlementService.currentKey(period), -1);

    setState(() {
      _jump = SettlementJump(period: period, key: key, nonce: ++_jumpSeq);
      _index = 2;
    });
  }

  /// 알림의 「그만 받기」 — **그 알림만** 끄고, 꺼진 것을 알림 설정 화면에서
  /// 보여 준다(2026-12-09 사용자 결정). [target]은 원래 알림의 payload.
  Future<void> _stopFromNotification(String target) async {
    final m = NotificationService.marketOfPayload(target);
    final drift = NotificationService.portfolioOfDriftPayload(target) != null;
    if (m == null && !drift) return;
    final provider = context.read<PortfolioProvider>();
    if (m != null) {
      await NotificationService.setMarketClose(m, false);
    } else {
      // 허용 편차는 포트마다 오지만 끄는 것은 통째로 — 설정 화면의 스위치가 하나다
      await NotificationService.setDrift(false);
    }
    await BackgroundCheck.sync(provider.portfolios);
    if (!mounted) return;
    final l10n = context.l10n;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NotificationSettingsScreen(
        notice: switch (m) {
          Market.kr => l10n.notifMarketKrStopped,
          Market.us => l10n.notifMarketUsStopped,
          null => l10n.notifDriftStopped,
        },
      ),
    ));
  }

  Future<void> _loadExitAd() async {
    // 배너와 같은 규칙 — 동의를 알기 전에는 요청하지 않는다.
    await ConsentService.resolved;
    if (!mounted || !ConsentService.canShowAds) return;
    _exitBanner = AdService.createBanner(
      adUnitId: AdService.exitBannerId,
      size: AdSize.mediumRectangle,
      onLoaded: () {
        if (mounted) setState(() => _exitBannerLoaded = true);
      },
      onFailed: () {
        _exitBanner = null;
      },
    );
  }

  @override
  void dispose() {
    NotificationService.tapped.removeListener(_onNotificationTapped);
    MainShell.tabRequest.removeListener(_onTabRequest);
    _lifecycle.dispose();
    _exitBanner?.dispose();
    super.dispose();
  }

  // ── 뒤로가기 ──

  void _handleBackPress() {
    // 순서 변경은 별도 화면이 됐으므로(v16c) 여기서 따로 볼 편집 모드가 없다.
    // 1) 다른 탭이면 자산 탭으로
    if (_index != 0) {
      setState(() => _index = 0);
      return;
    }
    // 2) 자산 탭이면 앱 종료 확인
    _showExitConfirm();
  }

  Future<void> _showExitConfirm() async {
    final l10n = context.l10n;
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: context.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.appExitContent,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary),
              ),
              if (_exitBannerLoaded && _exitBanner != null) ...[
                const SizedBox(height: 20),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: _exitBanner!.size.width.toDouble(),
                    height: _exitBanner!.size.height.toDouble(),
                    child: AdWidget(ad: _exitBanner!),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: context.borderColor),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(l10n.cancel,
                        style: TextStyle(
                            color: context.textSecondary,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.destructive,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(l10n.exit,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
    if (result == true) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final portfolios = context.watch<PortfolioProvider>().portfolios;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackPress();
      },
      child: Scaffold(
        backgroundColor: context.scaffoldBg,
        body: IndexedStack(
          index: _index,
          children: [
            PortfolioListScreen(
              key: _listKey,
              onNavigateToTab: (i) => setState(() => _index = i),
              onOpenSettlement: (period, key) => setState(() {
                _jump = SettlementJump(
                    period: period, key: key, nonce: ++_jumpSeq);
                _index = 2;
              }),
            ),
            const RebalanceTabScreen(),
            AllSettlementScreen(
                portfolios: portfolios, jump: _jump, active: _index == 2),
            const MoreScreen(),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BottomBannerAd(),
            _buildNavBar(context, l10n,
                RebalanceTabScreen.needsAdjustingCount(portfolios)),
          ],
        ),
      ),
    );
  }

  Widget _buildNavBar(
      BuildContext context, AppLocalizations l10n, int adjustBadge) {
    const icons = [
      Icons.account_balance_wallet_outlined,
      Icons.balance_outlined,
      Icons.bar_chart_outlined,
      Icons.more_horiz,
    ];
    final labels = [
      l10n.tabAssets,
      l10n.tabRebalancing,
      l10n.tabSettlement,
      l10n.tabMore,
    ];

    return Container(
      decoration: BoxDecoration(
        color: context.cardBg,
        border: Border(top: BorderSide(color: context.borderColor)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: DS.bottomNavHeight,
          child: Row(
            children: List.generate(icons.length, (i) {
              final selected = _index == i;
              final color = selected ? context.brand : context.textSecondary;
              return Expanded(
                child: InkWell(
                  onTap: () => setState(() => _index = i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // 리밸런싱 탭에만 조정 필요 개수를 띄운다
                      (i == 1 && adjustBadge > 0)
                          ? Badge(
                              backgroundColor: context.warningText,
                              offset: const Offset(8, -1),
                              label: Text(
                                '$adjustBadge',
                                style: const TextStyle(
                                    fontSize: DS.caption,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white),
                              ),
                              child:
                                  Icon(icons[i], size: DS.navIcon, color: color),
                            )
                          : Icon(icons[i], size: DS.navIcon, color: color),
                      const SizedBox(height: 3),
                      Text(
                        labels[i],
                        style: TextStyle(
                          fontSize: DS.navLabel,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
