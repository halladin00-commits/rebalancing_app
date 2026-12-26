import 'dart:io';
import 'package:flutter/material.dart';
import '../utils/widget_capture.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:path_provider/path_provider.dart';
import '../main.dart';
import '../utils/money_format.dart';
import '../models/portfolio.dart';
import '../services/asset_history_service.dart';
import '../theme/design_system.dart';
import '../utils/rebalancer.dart';
import 'portfolio_form_screen.dart';
import 'item_search_screen.dart';
import 'portfolio_reorder_screen.dart';
import 'transaction_import_screen.dart';
import 'holdings_import_screen.dart';
import '../widgets/app_logo.dart';
import '../widgets/backup_reminder.dart';
import '../widgets/whats_new_card.dart';
import '../widgets/brand_stat_tile.dart';
import '../widgets/app_menu.dart';
import '../widgets/collapsing_header.dart';
import '../widgets/sparkline_panel.dart';
import '../services/settlement_service.dart';
import '../widgets/dashed_border_box.dart';
import '../widgets/list_card.dart';
import 'avg_cost_calculator_screen.dart';
import 'notices_screen.dart';
import 'portfolio_detail_screen.dart';
import '../utils/date_label.dart';

class PortfolioListScreen extends StatefulWidget {
  /// 액션 카드에서 다른 탭으로 보내기 위한 콜백 (MainShell이 넘긴다).
  final void Function(int index)? onNavigateToTab;

  /// 결산 탭을 **특정 기간**으로 연다.
  ///
  /// `결산 준비` 카드는 지난달 숫자를 적어 두는데, 그냥 탭만 바꾸면
  /// 이번 달이 열려 카드가 말한 값을 화면에서 찾을 수 없다.
  final void Function(SettlementPeriod period, PeriodKey key)? onOpenSettlement;

  const PortfolioListScreen({
    super.key,
    this.onNavigateToTab,
    this.onOpenSettlement,
  });
  @override
  State<PortfolioListScreen> createState() => PortfolioListScreenState();
}

class PortfolioListScreenState extends State<PortfolioListScreen> {
  /// MainShell의 뒤로가기 처리용 — 편집 모드면 종료 확인을 먼저 띄운다.

  bool _savingMain = false;
  bool _sharingMain = false;

  /// 총자산 추이 (헤더 스파크라인용)
  List<AssetPoint> _history = const [];

  String _uid() =>
      DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
      (DateTime.now().microsecond).toRadixString(36);

  @override
  void initState() {
    super.initState();
    _loadHistory();
    WidgetsBinding.instance.addPostFrameCallback((_) => refreshIfStale());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 시세가 오래됐으면 새로 받는다 — 앱을 켤 때, 그리고 알림을 눌러 들어올
  /// 때(셸이 부른다). 이 탭은 앱을 켤 때 한 번 만들어지고 마니, 뒤에 떠 있던
  /// 앱으로 돌아오는 길에는 누가 불러 줘야 한다.
  void refreshIfStale() {
    if (context.read<PortfolioProvider>().needsRefresh()) _doRefreshAll();
  }

  Future<void> _doRefreshAll() async {
    final provider = context.read<PortfolioProvider>();
    await provider.refreshAll();
    await _loadHistory();
    if (!mounted) return;
    // 실패해도 마지막 값을 유지하므로 화면은 멀쩡해 보인다.
    // 실패 사실을 말해주지 않으면 낡은 시세를 최신인 줄 알고 판단하게 된다.
    final failed = provider.lastRefreshFailed;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(failed == 0
            ? context.l10n.updateSuccessCount(provider.lastRefreshTried)
            : context.l10n.refreshPartialFail(failed)),
        backgroundColor: failed == 0 ? null : context.warningText,
      ),
    );
  }

  SparkPeriod _sparkPeriod = SparkPeriod.month;

  /// 전월 결산 수익률. 계산 전에는 null — 첫 화면이 이걸 기다리지 않는다.
  double? _lastMonthReturn;

  /// [_lastMonthReturn]을 낼 때의 달 · 거래 기록 · 환율. 달라지면 다시 낸다.
  ///
  /// 예전에는 앱을 켤 때 한 번만 냈다. 지난달 거래를 고치거나 백업을 복원해도
  /// 옛 수익률이 남았고, 켜 둔 채 달이 바뀌면 카드에는 「12월」이라고 적혔는데
  /// 숫자는 11월 것이었다.
  int? _lastMonthFor;

  /// 지난달 수익률이 지금 기록으로 낸 것인지 보고, 아니면 다시 낸다.
  /// 첫 화면을 막지 않도록 화면이 그려진 뒤에 받는다.
  void _syncLastMonth(PortfolioProvider provider) {
    // 새로고침은 포트마다 환율을 하나씩 바꾼다 — 다 끝난 뒤 한 번만
    if (provider.refreshing && _lastMonthFor != null) return;
    final portfolios = provider.portfolios;
    final key = SettlementService.shiftKey(
        SettlementPeriod.monthly,
        SettlementService.currentKey(SettlementPeriod.monthly),
        -1);
    final stamp = Object.hash(key, SettlementService.inputsOf(portfolios),
        SettlementService.ratesOf(portfolios, 'KRW'));
    if (stamp == _lastMonthFor) return;
    _lastMonthFor = stamp;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || stamp != _lastMonthFor) return;
      // 결산은 종목마다 기간 시작·끝 주가를 받아야 해서 느리다. 지난달은 이미
      // 마감된 기간이라 캐시가 들으므로 월초에 한 번만 계산된다.
      final r = await SettlementService.calculateCombined(
          portfolios, SettlementPeriod.monthly, key);
      if (!mounted || stamp != _lastMonthFor) return;
      if (_lastMonthReturn != r?.returnRate) {
        setState(() => _lastMonthReturn = r?.returnRate);
      }
    });
  }

  Future<void> _loadHistory() async {
    final h = await AssetHistoryService.loadRecent(days: _sparkPeriod.days);
    if (!mounted) return;
    setState(() => _history = h);
  }



  void _openDetail(BuildContext context, String id) {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => PortfolioDetailScreen(portfolioId: id)));
  }

  /// 자산 탭 메뉴 — **목록에 대한 동작**만 담는다.
  ///
  /// 예전에는 순서 변경 하나뿐이었고, 정작 목록을 정리하는 일(이름·복제·
  /// 삭제)은 포트 **상세** 메뉴에 있었다. 편집하러 온 사람이 포트마다
  /// 들어갔다 나와야 했다.
  List<MenuEntry> _listMenu(List<Portfolio> portfolios) {
    final l10n = context.l10n;
    return [
      if (portfolios.isNotEmpty)
        MenuAction(Icons.tune, l10n.editPortfolios, () {
          Navigator.push(context,
              MaterialPageRoute(builder: (_) => const PortfolioReorderScreen()));
        }),
    ];
  }

  void _showCreateDialog(BuildContext context,
      {AfterCreate next = AfterCreate.search}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PortfolioFormScreen(
          next: next,
          onSave: (name) {
            // 새 포트는 합계 표시 통화를 따른다 — 한국어가 아닌 기기는 달러
            final pf = Portfolio(
                id: _uid(),
                name: name,
                currency: context.read<MainCurrencyNotifier>().currency);
            context.read<PortfolioProvider>().addPortfolio(pf);
            // 빈 포트만 덩그러니 남기지 않는다 — 바로 종목을 담게 이어준다.
            //
            // onSave는 폼이 pop 되기 **전에** 불린다. 여기서 바로 push 하면
            // 검색 화면이 폼 위에 얹히고, 이어지는 pop이 그 검색 화면을 닫는다.
            // 프레임이 끝난 뒤(=폼이 사라진 뒤)에 민다.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) return;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => switch (next) {
                    // 파일로 시작 — 종목까지 파일이 만들어 준다
                    AfterCreate.upload =>
                      TransactionImportScreen(portfolioId: pf.id),
                    AfterCreate.capture =>
                      HoldingsImportScreen(portfolioId: pf.id),
                    AfterCreate.search => ItemSearchScreen(portfolio: pf),
                  },
                ),
              ).then((r) {
                // 캡처로 담고 돌아왔으면 몇 개 담겼는지 알린다
                if (next != AfterCreate.capture || r is! int || r == 0) return;
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(context.l10n.holdingsAdded(r))));
              });
            });
          },
        ),
      ),
    );
  }

  // ── Main image save/share ──
  Future<void> _saveMainImage(List<Portfolio> portfolios) async {
    if (_savingMain) return;
    final l10n = context.l10n;
    setState(() => _savingMain = true);
    try {
      final bytes = await captureWidget(context, _buildMainCapture(portfolios));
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
      final r = await ImageGallerySaverPlus.saveImage(
        bytes,
        name: 'portfolio_main_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (!mounted) return;
      final ok = r['isSuccess'] == true || r['filePath'] != null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? l10n.savedToGallery : l10n.saveFailed),
        duration: const Duration(seconds: 2),
      ));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(l10n.saveFailedError(e.toString())),
          duration: const Duration(seconds: 2),
        ));
    } finally {
      if (mounted) setState(() => _savingMain = false);
    }
  }

  Future<void> _shareMainImage(List<Portfolio> portfolios) async {
    if (_sharingMain) return;
    final l10n = context.l10n;
    setState(() => _sharingMain = true);
    try {
      final bytes = await captureWidget(context, _buildMainCapture(portfolios));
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
      final dir = await getTemporaryDirectory();
      final file = File(
          '${dir.path}/portfolio_main_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)]);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(l10n.saveFailedError(e.toString())),
          duration: const Duration(seconds: 2),
        ));
    } finally {
      if (mounted) setState(() => _sharingMain = false);
    }
  }

  /// 저장·공유할 자산 이미지.
  ///
  /// **화면과 같은 것을 보여준다.** 예전에는 크림색 카드에 「평가금액」이라는
  /// 화면에 있지도 않은 제목을 달고 배치도 달랐다 — 받은 사람에게는 다른 앱의
  /// 그림이다. 딥그린 헤더 · 총 자산 · 두 타일 · 포트 목록까지 화면을 따른다.
  ///
  /// 광고와 탭바, 조정/결산 카드만 뺀다. 그건 화면의 것이지 자산의 것이 아니다.
  ///
  /// 머리글과 행은 **화면이 쓰는 것을 그대로 부른다.** 예전에는 여기서
  /// 값을 다시 세고 같은 모양을 손으로 옮겨 적었는데, 화면만 고쳐지는 사이
  /// 총액이 35 대 28로, 환율 배지는 아예 없는 그림이 나갔다.
  Widget _buildMainCapture(List<Portfolio> portfolios) {
    final sort = context.read<PortfolioSortNotifier>().sort;
    final ordered = sortPortfolios(portfolios, sort);


    return Container(
      width: 380,
      color: context.scaffoldBg,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // ── 딥그린 헤더 (화면과 같은 블록) ──
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: context.appBarBg,
            borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(DS.headerRadius)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AppLogo(iconSize: 20, textColor: Colors.white),
            const SizedBox(height: 14),
            // 화면이 쓰는 머리글을 그대로 쓴다 — 여기서 따로 그리면 또
            // 어긋난다. 실제로 총액 35→28, 환율 배지 누락으로 갈라졌었다.
            _buildTotalAssets(context, portfolios, forCapture: true),
          ]),
        ),

        // ── 포트 목록 (화면의 카드와 같은 모양) ──
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Container(
            decoration: BoxDecoration(
              color: context.cardBg,
              borderRadius: BorderRadius.circular(DS.cardRadius),
              border: Border.all(color: context.cardBorder),
            ),
            padding: const EdgeInsets.symmetric(horizontal: DS.cardPaddingH),
            // 화면이 쓰는 행을 그대로 쓴다 — 여기서 따로 그리면 또 어긋난다.
            child: Column(children: [
              for (var i = 0; i < ordered.length; i++)
                _buildPortfolioRow(context, ordered[i],
                    isLast: i == ordered.length - 1, tappable: false),
            ]),
          ),
        ),
      ]),
    );
  }


  /// 마지막으로 반영한 기록 갱신 번호.
  int _seenHistorySeq = 0;

  // ── 접히는 헤더 ──
  //
  // 딥그린 헤더가 세로의 34%를 먹는다. 조정·결산 카드 10%, 광고·탭바·시스템
  // 내비 17%를 빼면 정작 포트 목록에 22%밖에 안 남는다 — 세 개만 돼도 스크롤이다.
  // 목록을 올리는 동안에는 총자산 한 줄만 남기고 접는다.

  final ScrollController _scroll = ScrollController();

  /// 헤더 본문(총자산 블록)의 실제 높이.
  ///
  /// 글자 크기 설정과 내용에 따라 달라져 상수로 박을 수 없다. 재서 넘기되,
  /// **스크롤 중에는 미룬다** — 접히는 도중에 최대 높이가 바뀌면 접힘 비율과
  /// 실제 높이가 어긋나 헤더가 중간에 멈추거나 안이 텅 빈다.
  final HeaderBody _body = HeaderBody();

  void _setBodyH(double h) {
    if (mounted && _body.update(h, _scroll)) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PortfolioProvider>(
      builder: (context, provider, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _body.flush(_scroll)) setState(() {});
        });
        // 빈 날을 메우고 나면 다시 읽는다 — 안 그러면 다음에 앱을 켤 때까지
        // 방금 채운 날들이 화면에 안 나온다.
        if (provider.historySeq != _seenHistorySeq) {
          _seenHistorySeq = provider.historySeq;
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _loadHistory());
        }
        if (!provider.loaded) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        _syncLastMonth(provider);
        // 정렬 규칙대로 줄 세운다 (시안 v16c)
        final portfolios = sortPortfolios(
            provider.portfolios, context.watch<PortfolioSortNotifier>().sort);
        return Scaffold(
          backgroundColor: context.scaffoldBg,
          body: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                // 멈추면 끝까지 접거나 끝까지 편다
                delegate: CollapsingHeaderDelegate(
                  background: context.appBarBg,
                  topInset: MediaQuery.paddingOf(context).top,
                  titleHeight: 48 *
                      MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6),
                  bodyHeight: _body.value,
                  // 시안 기준 21px · 글자는 흰색 78% — 로고가 총자산 금액을 이기지 않게 한다
                  expandedTitle: AppLogo(
                      iconSize: 21, textColor: context.onBrandSecondary),
                  // 접히면 로고 자리에 총자산을 올린다. 스크롤 중에 알아야 하는 건
                  // 앱 이름이 아니라 지금 얼마인지다.
                  collapsedTitle: _buildCompactTotal(context, portfolios),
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
                      onPressed: provider.refreshing ? null : _doRefreshAll,
                    ),
                    // 캡처는 **밖에 둔다.** 결산·자산 이미지가 이 앱의
                    // 가장 좋은 홍보물인데 메뉴에 넣으면 아무도 못 찾는다.
                    if (portfolios.isNotEmpty)
                      CaptureMenu(
                        busy: _sharingMain || _savingMain,
                        onSave: () => _saveMainImage(portfolios),
                        onShare: () => _shareMainImage(portfolios),
                      ),
                    AppMenu(entries: _listMenu(portfolios)),
                  ],
                  body: MeasureSize(
                    onHeight: _setBodyH,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
                      // 포트가 없을 때도 `총 자산 ₩0`을 보인다 (시안 v17d) —
                      // 첫 진입만 헤더가 다르면 다른 앱처럼 보인다.
                      child: _buildTotalAssets(context, portfolios),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    if (portfolios.isNotEmpty) ...[
                      // 업데이트로 생긴 큰 기능을 한 번 알린다. 알릴 게 없으면
                      // 그 자리에 백업 알림 — 기록은 이 폰에만 있다.
                      WhatsNewCard(
                        onOpen: _openWhatsNew,
                        fallback: BackupReminder(portfolios: portfolios),
                      ),
                      _buildActionCards(context, portfolios),
                      const SizedBox(height: 10),
                      _buildPortfolioCard(context, portfolios),
                      const SizedBox(height: 10),
                    ] else
                      _buildFirstRun(context),
                    _buildAddCard(context),
                  ]),
                ),
              ),
              CollapseTailSliver(collapseRange: _body.value),
            ],
          ),
        );
      },
    );
  }

  // ── 딥그린 헤더: 총자산 ──

  /// 접힌 헤더의 한 줄 — 총자산과 전일대비.
  ///
  /// 목록을 훑는 동안 필요한 건 그 둘뿐이다. 평가손익·자산 추이·기간 탭은
  /// 맨 위로 올리면 다시 나온다.
  Widget _buildCompactTotal(BuildContext context, List<Portfolio> portfolios) {
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final pnlColors = context.watch<PnlColorNotifier>();
    final displayCur = context.watch<MainCurrencyNotifier>().currency;

    if (portfolios.isEmpty) {
      return AppLogo(iconSize: 21, textColor: context.onBrandSecondary);
    }

    // 합계 통화로 바로 더한다 — 결산 탭과 같은 비율(`combineFx`).
    // 예전에는 원화로 모은 뒤 평균 환율로 나눠, 달러 계좌만 있어도 계좌마다
    // 환율이 조금씩 다르면 합계가 계좌 합과 몇 센트 어긋날 수 있었다.
    double total = 0, day = 0;
    var hasDay = false;
    for (final pf in portfolios) {
      final fx = SettlementService.combineFx(pf, portfolios, displayCur);
      total += pf.totalValue * fx;
      if (pf.hasDayData) {
        day += pf.dayPnL * fx;
        hasDay = true;
      }
    }
    final dayPct = (total - day) > 0 ? day / (total - day) * 100 : 0.0;
    final up = day >= 0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              fmtMoney(total, displayCur),
              maxLines: 1,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.6,
              ),
            ),
          ),
        ),
        if (hasDay) ...[
          const SizedBox(width: 9),
          Text(
            '${up ? '+' : '−'}${dayPct.abs().toStringAsFixed(2)}%',
            style: TextStyle(
              fontSize: DS.caption,
              fontWeight: FontWeight.w700,
              color: up ? pnlColors.onBrandPositive : pnlColors.onBrandNegative,
            ),
          ),
          const SizedBox(width: 2),
          Text(
            isKo ? '전일대비' : 'today',
            style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: context.onBrandSecondary),
          ),
        ],
      ],
    );
  }

  /// 총자산 머리글 — **화면과 캡처가 같이 쓴다.**
  ///
  /// `forCapture: true`면 그림용이다. 기간을 바꾸는 동작과 「만드는 중」
  /// 표시만 빠지고 나머지는 같다.
  ///
  /// 예전에는 캡처가 이 블록을 손으로 옮겨 적었다. 그 사이 화면만 고쳐져
  /// **총액이 35 대 28로, 「총 자산」이 12.5 대 11.5로 갈라졌고, 환율
  /// 배지(1 USD = ₩1,439)는 그림에서 통째로 빠졌다.**
  Widget _buildTotalAssets(BuildContext context, List<Portfolio> portfolios,
      {bool forCapture = false}) {
    final l10n = context.l10n;
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final pnlColors = context.watch<PnlColorNotifier>();
    final displayCur = context.watch<MainCurrencyNotifier>().currency;

    // 포트가 없으면 총자산만 간결하게 낸다 (시안 v17d).
    // 스파크라인 안내와 기간 칩은 보여줄 것이 없는데 자리만 차지해서,
    // 정작 골라야 할 세 갈래를 화면 아래로 밀어낸다.
    if (portfolios.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(isKo ? '총 자산' : 'Total assets',
            style: TextStyle(
                fontSize: DS.body,
                fontWeight: FontWeight.w600,
                color: context.onBrandSecondary)),
        const SizedBox(height: 4),
        Text(fmtMoney(0, displayCur),
            style: const TextStyle(
                fontSize: DS.displayAmount,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -1.5,
                height: 1.08)),
      ]);
    }

    final hasAnyPrice = portfolios.any((p) => p.hasPriceData);

    // 합계 통화로 바로 더한다 — 결산 탭과 같은 비율(`combineFx`)
    double total = 0, pnl = 0, day = 0;
    bool hasAvg = false, hasDay = false;
    for (final pf in portfolios) {
      final fx = SettlementService.combineFx(pf, portfolios, displayCur);
      total += pf.totalValue * fx;
      if (pf.hasAvgData) {
        pnl += pf.unrealizedPnL * fx;
        hasAvg = true;
      }
      if (pf.hasDayData) {
        day += pf.dayPnL * fx;
        hasDay = true;
      }
    }

    final pnlPct = (total - pnl) > 0 ? pnl / (total - pnl) * 100 : 0.0;
    final dayPct = (total - day) > 0 ? day / (total - day) * 100 : 0.0;

    // 환율 칩은 **환산이 실제로 일어날 때만** 낸다. 예전에는 「해외 종목이
    // 있으면」이었어서, 달러 계좌만 있고 달러로 보는 사람에게도
    // 「1 USD = ₩1335」가 떴다 — 그 사람의 숫자에는 환율이 하나도 안 낀다.
    final hasForeign =
        SettlementService.needsExchangeRate(portfolios, displayCur);
    final avgRate = SettlementService.averageRate(portfolios);


    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              isKo ? '총 자산' : 'Total assets',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.onBrandSecondary),
            ),
            const Spacer(),
            if (hasForeign)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(DS.chipRadius),
                ),
                child: Text(
                  '1 USD = ₩${avgRate.toStringAsFixed(0)}',
                  style: const TextStyle(
                      fontSize: DS.caption,
                      fontWeight: FontWeight.w700,
                      color: Colors.white),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            hasAnyPrice ? fmtMoney(total, displayCur) : '—',
            style: const TextStyle(
              fontSize: DS.displayAmount,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -1.5,
              height: 1.08,
            ),
          ),
        ),
        if (hasAnyPrice && (hasAvg || hasDay)) ...[
          const SizedBox(height: 13),
          Row(
            children: [
              if (hasAvg)
                Expanded(
                    child: BrandStatTile(
                        label: l10n.profitLoss,
                        amount: pnl,
                        pct: pnlPct,
                        currency: displayCur,
                        pnlColors: pnlColors)),
              if (hasAvg && hasDay) const SizedBox(width: 9),
              if (hasDay)
                Expanded(
                    child: BrandStatTile(
                        label: l10n.dayChange,
                        amount: day,
                        pct: dayPct,
                        currency: displayCur,
                        pnlColors: pnlColors)),
            ],
          ),
        ],
        const SizedBox(height: 14),
        SparklinePanel(
          forCapture: forCapture,
          points: _history,
          period: _sparkPeriod,
          onPeriodChanged: forCapture
              ? null
              : (p) {
                  setState(() => _sparkPeriod = p);
                  _loadHistory();
                },
          building:
              forCapture ? false : context.watch<PortfolioProvider>().backfilling,
          asOf: _captureAsOf(portfolios),
          color: _history.length >= 2 &&
                  _history.last.totalKrw >= _history.first.totalKrw
              ? pnlColors.onBrandPositive
              : pnlColors.onBrandNegative,
        ),
      ],
    );
  }

  /// 스파크라인 아래에 적을 「언제 시세인가」.
  ///
  /// 화면과 캡처가 **같은 것을 쓴다.** 따로 계산하면 어느 한쪽만 고쳐도
  /// 눈치채지 못한 채 둘이 갈라진다 — 지금까지 캡처에서 반복된 모양이다.
  ///
  /// 갱신에 실패했으면 시각만 적지 않고 실패 사실을 함께 적는다. 그림은
  /// 남한테 보내는 것이고 받는 쪽은 새로고침을 눌러 볼 수도 없다. 낡은
  /// 시세를 최신인 줄 알고 보게 두면 안 된다.
  String _captureAsOf(List<Portfolio> portfolios) {
    final l10n = context.l10n;
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final oldest = portfolios
        .where((p) => p.lastUpdated != null)
        .map((p) => p.lastUpdated!)
        .fold<int?>(null, (m, t) => m == null || t < m ? t : m);
    if (oldest == null) return l10n.neverUpdated;
    final d = DateTime.fromMillisecondsSinceEpoch(oldest);
    final time = fmtMonthDayTime(d, dateLang(context));
    if (context.read<PortfolioProvider>().lastRefreshFailed > 0) {
      return l10n.refreshFailedNote(time);
    }
    return isKo ? '$time 기준' : 'as of $time';
  }

  // ── 액션 카드 2장 ──

  Widget _buildActionCards(BuildContext context, List<Portfolio> portfolios) {
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    final l10n = context.l10n;

    // 허용 편차를 넘어선 포트 중 **허용 폭 대비** 가장 벗어난 것
    // (리밸런싱 화면 머리글의 「최대 편차」와 같은 기준)
    Portfolio? worst;
    int worstCount = 0;
    DriftCheck? worstCheck;
    bool worstHasGroupLine = false;
    for (final pf in portfolios) {
      final over = Rebalancer.needsAdjusting(pf);
      if (over.isEmpty) continue;
      final c = over.first;
      if (worstCheck == null || c.worseThan(worstCheck)) {
        worst = pf;
        worstCount = over.length;
        worstCheck = c;
        worstHasGroupLine = over.any((o) => o.scope == DriftScope.group);
      }
    }
    // 묶음 줄이 섞이면 「종목」으로 셀 수 없다
    final countText = worstHasGroupLine
        ? (isKo ? '$worstCount개' : '$worstCount item${worstCount == 1 ? '' : 's'}')
        : fmtHoldings(worstCount, isKo);
    final inner = worstCheck?.scope == DriftScope.inner;
    // 「채권 안」 · 「최대」와 숫자를 나눈다 — 그래도 자리가 모자라면 앞이 줄고
    // **숫자는 끝까지 보인다.** 한 줄로 두면 「1종목 · 채권 안 …」이 됐다.
    final whereText = worstCheck == null
        ? ''
        : inner
            ? (isKo
                ? '${worstCheck.group!.name} 안'
                : 'in ${worstCheck.group!.name}')
            : (isKo ? '최대' : 'max');
    final driftText = worstCheck == null
        ? ''
        : fmtPp(worstCheck.drift, isKo, digits: inner ? 1 : 2);

    // 시세가 없어 편차를 못 낸 포트 — "괜찮다"와 섞이면 안 된다
    final unknownCount =
        portfolios.where((p) => !Rebalancer.canComputeDrift(p)).length;

    // 카드에 적는 달과 눌렀을 때 열리는 달은 **같은 값에서 나와야 한다.**
    final lastMonthKey = SettlementService.shiftKey(
      SettlementPeriod.monthly,
      SettlementService.currentKey(SettlementPeriod.monthly),
      -1,
    );
    final lastMonth = lastMonthKey.sub;

    // ListView 안에서는 세로 제약이 무한이라 Row에 stretch를 쓸 수 없다.
    // IntrinsicHeight로 두 카드 높이를 먼저 맞춘 뒤 stretch한다.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: worst != null
                ? _actionCard(
                    context,
                    bg: context.warningBg,
                    fg: context.warningText,
                    icon: Icons.error_outline,
                    label: isKo ? '조정 필요' : 'Needs adjusting',
                    title: worst.name,
                    sub: '$countText · $whereText',
                    subValue: driftText,
                    titleFg: context.onWarningTitle,
                    bodyFg: context.onWarningBody,
                    onTap: () => widget.onNavigateToTab?.call(1),
                  )
                // 시세를 못 받으면 편차를 못 낸다. 그런데도 초록으로
                // `조정할 종목 없음`이라고 하면 **모르는 것을 괜찮다고
                // 말하는 것**이다. 사용자는 확인했다고 믿고 넘어간다.
                : unknownCount > 0
                    ? _actionCard(
                        context,
                        bg: context.warningBg,
                        fg: context.warningText,
                        icon: Icons.help_outline,
                        label: isKo ? '확인 불가' : "Can't check",
                        title: isKo ? '시세를 받지 못했습니다' : 'No current prices',
                        sub: isKo
                            ? '$unknownCount개 포트폴리오'
                            : '$unknownCount portfolio(s)',
                        titleFg: context.onWarningTitle,
                        bodyFg: context.onWarningBody,
                        onTap: () => widget.onNavigateToTab?.call(1),
                      )
                    : _actionCard(
                        context,
                        bg: context.brandTint,
                        fg: context.brand,
                        icon: Icons.check_circle_outline,
                        label: isKo ? '비중 유지' : 'On target',
                        title: isKo ? '조정할 종목 없음' : 'Nothing to adjust',
                        sub: isKo ? '모두 허용 편차 안' : 'All within tolerance',
                        titleFg: context.onTintTitle,
                        bodyFg: context.onTintBody,
                        onTap: () => widget.onNavigateToTab?.call(1),
                      ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: _actionCard(
              context,
              bg: context.brandTint,
              fg: context.brand,
              icon: Icons.insights_outlined,
              label: isKo ? '결산 준비' : 'Returns ready',
              title: isKo ? '$lastMonth월 월간' : 'Monthly · $lastMonth',
              sub: _lastMonthReturn == null
                  // 아직 계산 중 — 값 대신 길 안내를 둔다
                  ? (isKo ? '결산 탭에서 보기' : 'Open Returns tab')
                  : l10n.lastMonthReturn(
                      '${_lastMonthReturn! >= 0 ? '+' : '−'}'
                      '${_lastMonthReturn!.abs().toStringAsFixed(2)}%'),
              titleFg: context.onTintTitle,
              bodyFg: context.onTintBody,
              onTap: () {
                if (widget.onOpenSettlement != null) {
                  widget.onOpenSettlement!(
                      SettlementPeriod.monthly, lastMonthKey);
                } else {
                  widget.onNavigateToTab?.call(2);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 「새 기능」 띠를 누르면 — 평단가 계산기를 연다 (2026-12-08).
  /// 「새 기능」 띠 → 공지사항(그 판을 펼쳐서) → 카드의 버튼으로 기능.
  void _openWhatsNew() => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const NoticesScreen(openVersion: WhatsNew.version)));

  Widget _actionCard(
    BuildContext context, {
    required Color bg,
    required Color fg,
    required IconData icon,
    required String label,
    required String title,
    required String sub,
    String? subValue,
    required VoidCallback onTap,
    required Color titleFg,
    required Color bodyFg,
  }) {
    // 카드 안쪽 폭 — 두 카드가 화면을 반씩 나눈다 (가장자리 16×2 · 사이 9 · 안 12×2)
    final inner = (MediaQuery.sizeOf(context).width - 41) / 2 - 24;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(DS.tileRadius),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(DS.tileRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                          color: fg),
                      overflow: TextOverflow.ellipsis),
                ),
                Icon(Icons.chevron_right, size: 16, color: fg),
              ],
            ),
            const SizedBox(height: 8),
            Text(title,
                style: TextStyle(
                    fontSize: DS.sectionTitle,
                    fontWeight: FontWeight.w700,
                    color: titleFg),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            // 줄이 카드보다 조금 길면 자르지 않고 글자를 줄인다(0.8배까지) —
            // 360dp · 1.15배에서 「1종목 · 채권 …」로 잘렸다. 그보다 길면(긴
            // 묶음 이름) 앞을 「…」로 줄이고 숫자는 끝까지 둔다. 두 카드의 높이를
            // 맞추는 IntrinsicHeight 안이라 LayoutBuilder로는 폭을 못 잰다.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: inner / 0.8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text(sub,
                        style: TextStyle(
                            fontSize: DS.body,
                            fontWeight: FontWeight.w500,
                            color: bodyFg),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  if (subValue != null)
                    Text(' $subValue',
                        style: TextStyle(
                            fontSize: DS.body,
                            fontWeight: FontWeight.w500,
                            color: bodyFg)),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 포트폴리오 목록 ──

  /// 포트폴리오 전체가 하나의 카드다. 각 포트는 구분선으로 나뉜 행.
  Widget _buildPortfolioCard(BuildContext context, List<Portfolio> portfolios) {
    return Container(
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.cardRadius),
        border: Border.all(color: context.cardBorder),
      ),
      padding: const EdgeInsets.symmetric(horizontal: DS.cardPaddingH),
      child: Column(
        children: [
          for (var i = 0; i < portfolios.length; i++)
            _buildPortfolioRow(context, portfolios[i],
                isLast: i == portfolios.length - 1),
        ],
      ),
    );
  }

  /// 포트 한 줄 — **화면과 캡처가 같이 쓴다.**
  ///
  /// `tappable: false`면 캡처용이다. 그림에서는 못 누르니 화살표를 빼고
  /// 누르는 동작도 달지 않는다. 나머지는 한 글자도 다르지 않다 — 예전에는
  /// 캡처가 따로 그리느라 **전일대비(▲0.10%)가 빠지고**, 금액도 포트
  /// 통화가 아니라 표시 통화로 환산돼 있었다.
  Widget _buildPortfolioRow(BuildContext context, Portfolio pf,
      {required bool isLast, bool tappable = true}) {
    final pnlColors = context.watch<PnlColorNotifier>();
    final tv = pf.totalValue;

    final hasPnl = pf.hasPriceData && pf.hasAvgData;
    final hasDay = pf.hasPriceData && pf.hasDayData;
    final pnl = pf.unrealizedPnL;
    final day = pf.dayPnL;
    final pnlPct = (tv - pnl) != 0 ? pnl / (tv - pnl) * 100 : 0.0;
    final dayPct = (tv - day) != 0 ? day / (tv - day) * 100 : 0.0;
    final pnlColor =
        pnl >= 0 ? pnlColors.positiveColor : pnlColors.negativeColor;

    final row = Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: isLast
            ? null
            : BoxDecoration(
                border:
                    Border(bottom: BorderSide(color: context.dividerColor))),
        child: Row(
          children: [
            Expanded(
              child: Text(
                pf.name,
                style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: context.textPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  fmtMoney(tv, pf.currency),
                  style: TextStyle(
                      fontSize: DS.rowAmount,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: context.textPrimary),
                ),
                if (hasPnl || hasDay) ...[
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      // 전일대비는 방향만 — 무채색으로 두어 누적 수익률과 섞이지 않게
                      if (hasDay)
                        Text(
                          '${day >= 0 ? '▲' : '▼'}${dayPct.abs().toStringAsFixed(2)}%',
                          style: TextStyle(
                              fontSize: DS.body,
                              fontWeight: FontWeight.w600,
                              color: context.textSecondary),
                        ),
                      if (hasDay && hasPnl) const SizedBox(width: 8),
                      if (hasPnl)
                        Text(
                          '${pnl >= 0 ? '+' : '−'}${pnlPct.abs().toStringAsFixed(2)}%',
                          style: TextStyle(
                              fontSize: DS.returnPct,
                              fontWeight: FontWeight.w700,
                              color: pnlColor),
                        ),
                    ],
                  ),
                ],
              ],
            ),
            if (tappable) ...[
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, size: 20, color: context.textTertiary),
            ],
          ],
        ),
    );

    return tappable
        ? InkWell(onTap: () => _openDetail(context, pf.id), child: row)
        : row;
  }

  /// 첫 진입 안내 (시안 v17d).
  ///
  /// 시안은 `파일 올리기` / `직접 거래 기록` / `보유 현황만` 세 갈래인데,
  /// 뒤의 둘은 이 앱에서 **같은 화면으로 간다** — 종목을 넣을 때 매수 일자를
  /// 챙기느냐 마느냐의 차이일 뿐 별도 모드가 아니다. 버튼 두 개가 똑같이
  /// 동작하면 거짓말이므로, 갈림길 대신 **그 차이를 한 번 알려주는** 쪽으로 뒀다.
  /// 첫 진입 — 입력 방식을 먼저 고르게 한다 (시안 v17d).
  ///
  /// 예전에는 "이렇게 넣으면 이런 게 나옵니다"를 읽히기만 했다. 읽고 나서
  /// 무엇을 눌러야 할지는 여전히 알 수 없었다. 지금은 **세 갈래를 버튼으로**
  /// 두고, 각각 무엇을 얻고 무엇을 못 얻는지 그 자리에 적었다.
  ///
  /// 업로드를 맨 위에 둔 건 거래가 많은 사람에게 가장 크게 이득이기 때문이다.
  /// 다만 파일을 받으려면 PC가 필요하므로 그렇다고 먼저 밝힌다.
  Widget _buildFirstRun(BuildContext context) {
    final l10n = context.l10n;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _firstRunCalc(context),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
        child: Text(l10n.firstRunTitle,
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                height: 1.4,
                color: context.textPrimary)),
      ),
      const SizedBox(height: 5),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(l10n.firstRunSubtitle,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.textSecondary)),
      ),
      const SizedBox(height: 13),
      // 캡처가 맨 위다 — 폰에 이미 있는 화면을 찍기만 하면 돼서 가장 빨리
      // 끝난다.
      if (holdingsCaptureOffered(context)) ...[
        _firstRunOption(
          context,
          icon: Icons.document_scanner_outlined,
          title: l10n.firstRunCaptureTitle,
          badge: l10n.firstRunFastest,
          badgeStrong: true,
          desc: l10n.firstRunCaptureDesc,
          cta: l10n.firstRunCaptureCta,
          filled: true,
          onTap: () => _startFirstRun(context, next: AfterCreate.capture),
        ),
        const SizedBox(height: 10),
      ],
      // 예전에는 「직접 거래 기록하기」와 「보유 현황만 빠르게」 두 장이었다.
      // 둘 다 같은 검색 화면으로 갔고, 뒤쪽의 「결산에는 안 나온다」는 설명은
      // 수량을 넣으면 매수 거래가 만들어지게 된 뒤로 사실이 아니었다.
      _firstRunOption(
        context,
        icon: Icons.search,
        title: l10n.firstRunRecordTitle,
        desc: l10n.firstRunRecordDesc,
        cta: l10n.firstRunRecordCta,
        onTap: () => _startFirstRun(context),
      ),
      const SizedBox(height: 10),
      _firstRunOption(
        context,
        icon: Icons.upload_file,
        title: l10n.firstRunUploadTitle,
        badge: l10n.firstRunNeedsPc,
        badgeStrong: false,
        desc: l10n.firstRunUploadDesc,
        cta: l10n.firstRunUploadCta,
        onTap: () => _startFirstRun(context, next: AfterCreate.upload),
      ),
      const SizedBox(height: 14),
    ]);
  }

  /// 물타기 · 평단가 계산기 (2026-12-08).
  ///
  /// 「물타기 계산기」로 찾아 깐 사람은 종목을 넣으러 온 게 아니다 — 첫
  /// 화면 맨 위에서 바로 찾게 한다. 포트폴리오를 만들지 않아도 된다.
  Widget _firstRunCalc(BuildContext context) {
    final l10n = context.l10n;
    return ListCard(rows: [
      InkWell(
        onTap: () => _openCalculator(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Icon(Icons.calculate_outlined, size: 20, color: context.brand),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 좁은 폰 · 큰 글씨에서는 말줄임 대신 조금 작게
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(l10n.avgCalcTitle,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: context.brand)),
                  ),
                  const SizedBox(height: 2),
                  Text(l10n.avgCalcFirstRunDesc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: DS.body,
                          fontWeight: FontWeight.w500,
                          color: context.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 18, color: context.textTertiary),
          ]),
        ),
      ),
    ]);
  }

  void _openCalculator(BuildContext context) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AvgCostCalculatorScreen()),
      );

  /// 어느 갈래를 골라도 포트폴리오부터 만들어야 한다. 만든 뒤 갈 곳만 다르다.
  void _startFirstRun(BuildContext context,
          {AfterCreate next = AfterCreate.search}) =>
      _showCreateDialog(context, next: next);

  Widget _firstRunOption(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? badge,
    bool badgeStrong = false,
    required String desc,
    required String cta,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.cardRadius),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 19, color: context.brand),
          const SizedBox(width: 9),
          Flexible(
            child: Text(title,
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: context.textPrimary),
                overflow: TextOverflow.ellipsis),
          ),
          if (badge != null) ...[
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: badgeStrong ? context.pnlUpTint : context.subtleFill,
                borderRadius: BorderRadius.circular(DS.chipRadius),
              ),
              child: Text(badge,
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: badgeStrong
                          ? context.brandOnLight
                          : context.textTertiary)),
            ),
          ],
        ]),
        const SizedBox(height: 8),
        Text(desc,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.6,
                color: context.textSecondary)),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 42,
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              // 맨 위 갈래 하나만 채운다 — 넷이 똑같이 생기면 어디부터
              // 볼지 알 수 없다
              backgroundColor: filled ? context.brand : null,
              foregroundColor: filled ? Colors.white : context.brandOnLight,
              side: BorderSide(color: context.brand, width: 1.3),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(DS.buttonRadius)),
            ),
            child: Text(cta,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    );
  }

  Widget _buildAddCard(BuildContext context) {
    return DashedAddButton(
      label: context.l10n.portfolioAddBtn,
      onTap: () => _showCreateDialog(context),
    );
  }

  // ── 편집 모드 카드 ──
}
