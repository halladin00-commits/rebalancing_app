import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../utils/widget_capture.dart';
import 'package:provider/provider.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import '../main.dart';
import '../utils/contribution_lines.dart';
import '../utils/money_format.dart';
import '../models/portfolio.dart';
import '../services/asset_backfill_service.dart';
import '../services/dividend_service.dart';
import '../services/review_service.dart';
import '../services/settlement_service.dart';
import '../theme/design_system.dart';
import '../services/ad_service.dart';
import '../widgets/app_menu.dart';
import '../widgets/bottom_banner_ad.dart';
import '../widgets/collapsing_header.dart';
import '../widgets/period_jump_sheet.dart';
import '../widgets/contribution_row.dart';
import '../widgets/settlement_chart.dart';
import '../widgets/settlement_capture_card.dart';
import '../widgets/settlement_header.dart';
import '../widgets/excluded_banner.dart';
import '../widgets/dividend_card.dart';
import '../utils/date_label.dart';

/// 포트폴리오 하나의 결산 (v22b).
///
/// 전체 결산과 **기간을 각자 기억한다** — 전체가 월간이어도 이 포트는 분기를
/// 볼 수 있다. 그래서 기간 상태를 전역이 아니라 이 화면이 들고 있다.
class PortfolioSettlementScreen extends StatefulWidget {
  final String portfolioId;

  /// 넘어오기 전에 보던 기간. **보던 화면을 이어서 보여준다.**
  ///
  /// 전체 결산에서 「37주」를 보다가 포트를 눌렀는데 이번 달이 뜨면, 방금
  /// 본 숫자를 다시 찾아 들어가야 한다. 눌러서 들어간 곳은 **누른 것의
  /// 안쪽**이어야지 딴 데면 안 된다.
  final SettlementPeriod? period;
  final PeriodKey? initialKey;

  const PortfolioSettlementScreen({
    super.key,
    required this.portfolioId,
    this.period,
    this.initialKey,
  });

  @override
  State<PortfolioSettlementScreen> createState() =>
      _PortfolioSettlementScreenState();
}

class _PortfolioSettlementScreenState extends State<PortfolioSettlementScreen> {
  /// 차트 칸 수. 월간만 12칸 — 1년을 한눈에 보려면 열두 달이 있어야 한다.
  SettlementPeriod _period = SettlementPeriod.monthly;
  /// 계산해 둔 결과. 차트에 깔린 기간 전부가 아니라 **본 것만** 들어 있다.
  final Map<PeriodKey, SettlementResult> _results = {};
  final Set<PeriodKey> _busy = {};

  /// 기간 단위나 환율이 바뀔 때마다 오른다. 그 전에 떠난 계산은 결과를 버린다 —
  /// 월간을 받는 중에 주간으로 바꾸면 12월 금액이 12주 칸에 들어간다
  /// (`PeriodKey`는 단위를 모른다).
  int _gen = 0;

  /// 배당 추정 — 고른 기간만 받는다. 수익률과 따로 논다.
  final Map<PeriodKey, DividendEstimate> _dividends = {};
  final Map<PeriodKey, Future<void>> _dividendBusy = {};

  /// 배당 카드를 펼쳤나. 펼친 채 내보내면 그림에도 세부가 들어간다.
  bool _dividendOpen = false;

  /// 배당 세부에서 날짜별로 펼친 종목. 기간을 옮겨도 그대로 둔다.
  final Set<String> _dividendOpenItems = {};

  void _toggleDividendItem(String id) => setState(() {
        if (!_dividendOpenItems.remove(id)) _dividendOpenItems.add(id);
      });

  /// 차트 가로 스크롤. 멈춘 자리를 읽어 그 구간만 계산한다.
  final ScrollController _chartScroll = ScrollController();

  /// 화면 세로 스크롤. 헤더가 끝까지 접히는지 재는 데 쓴다.
  final ScrollController _pageScroll = ScrollController();

  /// 헤더가 끝까지 접히도록 모자란 스크롤 거리를 채운다.
  late PeriodKey _selected;

  bool _loading = false;
  bool _sharing = false;
  bool _saving = false;

  /// 헤더 본문 높이. 글자 크기·내용에 따라 달라져 재서 쓴다.
  final HeaderBody _body = HeaderBody();

  /// 계산에 쓴 시세 기준 시각.
  ///
  /// 진행 중인 기간의 끝값은 현재가다. 앱을 켠 직후엔 아직 갱신 전 가격이라
  /// 그 값으로 낸 손익이 화면에 굳는다 — 시세가 들어오면 다시 계산한다.
  int _loadedStamp = 0;

  /// 계산에 쓴 환율. 환산할 종목이 없는 포트면 0.
  ///
  /// 지난 기간도 지금 환율로 환산한다. 환율이 바뀌면 지난 칸도 다시 내야
  /// 이번 시작과 지난 마감이 맞는다.
  double _loadedRate = 0;

  double get _rate {
    final pf = _pf;
    return pf != null && pf.usesExchangeRate ? pf.exchangeRate : 0;
  }

  PortfolioProvider? _provider;

  @override
  void initState() {
    super.initState();
    if (widget.period != null) _period = widget.period!;
    _selected = widget.initialKey ?? SettlementService.currentKey(_period);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadedStamp = _pf?.lastUpdated ?? 0;
      _loadedRate = _rate;
      _provider = context.read<PortfolioProvider>()..addListener(_onPrices);
      _loadVisible();
    });
  }

  @override
  void dispose() {
    _provider?.removeListener(_onPrices);
    _chartScroll.dispose();
    _pageScroll.dispose();
    super.dispose();
  }

  // ── 차트에 깔 기간 ──

  /// 첫 거래가 든 기간부터 지금까지. **데이터가 있는 만큼** 연다.
  List<PeriodKey> get _allKeys {
    final pf = _pf;
    final now = SettlementService.currentKey(_period);
    final first =
        pf == null ? null : AssetBackfillService.firstTransactionDay([pf]);
    final minBars = _period == SettlementPeriod.yearly ? 5 : 12;
    final cap = switch (_period) {
      SettlementPeriod.weekly => 520,
      SettlementPeriod.monthly => 240,
      SettlementPeriod.quarterly => 80,
      SettlementPeriod.yearly => 30,
    };
    final out = <PeriodKey>[];
    var k = now;
    for (var i = 0; i < cap; i++) {
      out.add(k);
      final r = SettlementService.periodRange(_period, k);
      if (first != null && !r.start.isAfter(first) && out.length >= minBars) {
        break;
      }
      if (first == null && out.length >= minBars) break;
      k = SettlementService.shiftKey(_period, k, -1);
    }
    return out.reversed.toList();
  }

  /// 환율이 바뀌었을 때 들고 있던 칸을 모두 새 환율로 다시 낸다.
  void _refreshAllShown() {
    // 계산 중이던 칸도 옛 환율로 떠난 것이라 함께 다시 낸다
    final keys = {..._busy, ..._results.keys}.toList();
    _gen++;
    _busy.clear();
    _loading = false;
    _compute(keys);
  }

  void _onPrices() {
    if (!mounted) return;
    // 새로고침이 환율과 시세를 차례로 바꾼다 — 다 끝난 뒤 한 번만
    if (_rate != _loadedRate && !_provider!.refreshing) {
      _loadedRate = _rate;
      _refreshAllShown();
    }
    final s = _pf?.lastUpdated ?? 0;
    if (s == _loadedStamp) return;
    _loadedStamp = s;
    final now = SettlementService.currentKey(_period);
    _results.remove(now);
    _loadVisible();
  }

  bool get _isKo => Localizations.localeOf(context).languageCode == 'ko';

  Portfolio? get _pf {
    final list = context.read<PortfolioProvider>().portfolios;
    for (final p in list) {
      if (p.id == widget.portfolioId) return p;
    }
    return null;
  }

  SettlementResult? get _current => _results[_selected];

  // ── 데이터 ──

  /// 지금 화면에 보이는 칸들.
  List<PeriodKey> _visibleKeys() {
    final keys = _allKeys;
    if (keys.isEmpty) return const [];
    const pitch = SettlementChart.barPitch;
    double offset = 0;
    double viewport = 360;
    if (_chartScroll.hasClients) {
      offset = _chartScroll.offset.clamp(0.0, double.infinity);
      viewport = _chartScroll.position.viewportDimension;
    }
    final fromEnd = (offset / pitch).floor();
    final count = (viewport / pitch).ceil() + 2;
    final last = (keys.length - fromEnd).clamp(0, keys.length);
    final first = (last - count).clamp(0, keys.length);
    return keys.sublist(first, last);
  }

  /// 보이는 칸 중 아직 계산 안 한 것만 계산한다 — 최신 칸부터.
  Future<void> _loadVisible({PeriodKey? around}) async {
    final pf = _pf;
    if (pf == null) return;
    final keys = <PeriodKey>[..._visibleKeys()];
    if (around != null && !keys.contains(around)) {
      final all = _allKeys;
      final i = all.indexOf(around);
      if (i != -1) {
        keys.addAll(all.sublist(
            (i - 6).clamp(0, all.length), (i + 7).clamp(0, all.length)));
      }
    }
    final todo = [
      for (final k in keys.reversed)
        if (!_results.containsKey(k) &&
            !_busy.contains(k) &&
            !SettlementService.isFuture(_period, k))
          k
    ];
    if (todo.isEmpty) return;

    await _compute(todo);
  }

  /// [keys]를 차례로 계산해 채운다. 그사이 기간 단위나 환율이 바뀌면([_gen])
  /// 멈춘다 — 새 계산이 이어받는다.
  Future<void> _compute(List<PeriodKey> keys) async {
    final pf = _pf;
    if (pf == null) return;
    final gen = _gen, period = _period;
    _busy.addAll(keys);
    final loaderTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted && gen == _gen) setState(() => _loading = true);
    });

    for (final k in keys) {
      final r = await SettlementService.calculateCached(pf, period, k);
      if (!mounted || gen != _gen) {
        loaderTimer.cancel();
        return;
      }
      setState(() {
        if (r != null) _results[k] = r;
        _busy.remove(k);
      });
    }

    loaderTimer.cancel();
    // 옆으로 밀어 떠난 계산이 아직 남았으면 그쪽이 끈다
    if (_busy.isEmpty) setState(() => _loading = false);
  }

  /// 고른 기간이 화면 가운데에 오도록 차트를 옮긴다.
  void _scrollToSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chartScroll.hasClients) return;
      final keys = _allKeys;
      final i = keys.indexOf(_selected);
      if (i == -1) return;
      const pitch = SettlementChart.barPitch;
      final fromEnd = keys.length - 1 - i;
      final viewport = _chartScroll.position.viewportDimension;
      final target = (fromEnd * pitch - viewport / 2 + pitch / 2)
          .clamp(0.0, _chartScroll.position.maxScrollExtent);
      _chartScroll.animateTo(target,
          duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    });
  }

  void _changePeriod(SettlementPeriod p) {
    if (_period == p) return;
    setState(() {
      _period = p;
      _gen++;
      _loading = false;
      _results.clear();
      _busy.clear();
      _dividends.clear();
      _dividendBusy.clear();
      _selected = SettlementService.currentKey(p);
    });
    if (_chartScroll.hasClients) _chartScroll.jumpTo(0);
    _loadVisible();
  }

  Future<void> _openJumpSheet() async {
    final pf = _pf;
    if (pf == null) return;

    final picked = await PeriodJumpSheet.show(
      context,
      period: _period,
      selected: _selected,
      earliestYear: SettlementService.earliestYear(pf),
      // 차트가 첫 거래부터 시작하니 시트도 거기까지만 연다
      earliestDay: AssetBackfillService.firstTransactionDay([pf]),
      // 이 시트가 어느 범위를 다루는지 밝힌다
      scopeName: pf.name,
      amountOf: (k) => _results[k]?.absoluteReturn,
      currency: pf.currency,
    );
    if (picked == null || !mounted) return;

    // 이미 차트에 있는 기간이면 다시 받을 게 없다 — 누르자마자 바뀐다
    // 고른 기간이 화면 밖이면 **차트도 그리로 옮긴다**
    setState(() => _selected = picked);
    _loadVisible(around: picked);
    _scrollToSelected();
  }

  // ── 화면 ──

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _body.flush(_pageScroll)) setState(() {});
    });
    return Consumer<PortfolioProvider>(
      builder: (context, provider, _) {
        Portfolio? pf;
        for (final p in provider.portfolios) {
          if (p.id == widget.portfolioId) pf = p;
        }
        if (pf == null) {
          return Scaffold(
              body: Center(child: Text(context.l10n.portfolioNotFound)));
        }

        return Scaffold(
          backgroundColor: context.scaffoldBg,
          // **`bottomNavigationBar`에 둔다.** 본문 안에 붙이면 Scaffold가
          // 배너의 존재를 몰라서, 새로고침 알림(스낵바)이 광고를 그대로
          // 덮는다. 광고를 가리는 건 구글 정책 위반이고, 가려진 노출은
          // 무효 트래픽으로 잡힐 수 있다.
          bottomNavigationBar: const SafeArea(
              top: false, child: BottomBannerAd(slot: AdSlot.settlement)),
          body: Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  controller: _pageScroll,
                  slivers: [
                    SliverPersistentHeader(
                      pinned: true,
                      // 멈추면 끝까지 접거나 끝까지 편다
                      delegate: CollapsingHeaderDelegate(
                        background: context.appBarBg,
                        topInset: MediaQuery.paddingOf(context).top,
                        titleHeight: 48 *
                            MediaQuery.textScalerOf(context)
                                .scale(1)
                                .clamp(1.0, 1.6),
                        bodyHeight: _body.value,
                        leading: IconButton(
                          tooltip: context.l10n.a11yBack,
                          icon: const Icon(Icons.arrow_back,
                              color: Colors.white),
                          onPressed: () => Navigator.pop(context),
                        ),
                        expandedTitle: Text(
                          pf.name,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.3),
                          overflow: TextOverflow.ellipsis,
                        ),
                        collapsedTitle: _buildCompactHeader(context, pf),
                        actions: [
                          if (_current != null)
                            CaptureMenu(
                              busy: _sharing || _saving,
                              onSave: _saveImage,
                              onShare: _shareImage,
                            ),
                        ],
                        body: MeasureSize(
                          onHeight: (h) {
                        if (mounted && _body.update(h, _pageScroll)) {
                          setState(() {});
                        }
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(0, 2, 0, 16),
                            child: _buildHeaderBody(context, pf),
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      // 아래는 배너가 자리를 잡는다 (배너가 SafeArea를 쓴다).
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          _buildExcluded(context, pf),
                          if (SettlementService.onlyTradeDayIn(
                              pf, _period, _selected))
                            const Padding(
                              padding: EdgeInsets.only(bottom: 10),
                              child: HistoryHintBanner(),
                            ),
                          _buildChartCard(context, pf),
                          const SizedBox(height: 14),
                          _buildDividends(pf),
                          _buildItemContributions(context, pf),
                        ]),
                      ),
                    ),
                    CollapseTailSliver(collapseRange: _body.value),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 헤더가 접혔을 때 제목 자리에 남는 한 줄.
  Widget _buildCompactHeader(BuildContext context, Portfolio pf) {
    final r = _current;
    final pnl = context.watch<PnlColorNotifier>();
    if (r == null) {
      return Text(pf.name,
          style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Colors.white),
          overflow: TextOverflow.ellipsis);
    }
    final up = r.absoluteReturn >= 0;
    final color = up ? pnl.onBrandPositive : pnl.onBrandNegative;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(settlementPeriodLabel(context, _period, _selected),
            style: TextStyle(
                fontSize: DS.body,
                fontWeight: FontWeight.w700,
                color: context.onBrandSecondary)),
        const SizedBox(width: 7),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${up ? '+' : '−'}${fmtMoney(r.absoluteReturn.abs(), pf.currency)}',
              maxLines: 1,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: color),
            ),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          r.rateAvailable
              ? '${r.returnRate >= 0 ? '+' : '−'}${r.returnRate.abs().toStringAsFixed(2)}%'
              : '—',
          style: TextStyle(
              fontSize: DS.caption, fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }

  Widget _buildHeaderBody(BuildContext context, Portfolio pf) {
    final l10n = context.l10n;
    final r = _current;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final p in SettlementPeriod.values)
              Expanded(child: _unitTab(context, p, l10n)),
          ],
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SettlementHeaderBody(
                periodLabel:
                    settlementPeriodLabel(context, _period, _selected),
                rangeLabel: settlementRangeLabel(
                    SettlementService.periodRange(_period, _selected).start,
                    SettlementService.periodRange(_period, _selected).end),
                absoluteReturn: r?.absoluteReturn,
                returnRate: r?.returnRate ?? 0,
                rateAvailable: r?.rateAvailable ?? false,
                startValue: r?.startValue ?? 0,
                endValue: r?.endValue ?? 0,
                netCashFlow: r?.netCashFlow ?? 0,
                partial: r?.isPartial ?? false,
                inProgress: r?.isCurrentPeriod ?? false,
                currency: pf.currency,
              ),
              if (r != null && r.isPartial) ...[
                const SizedBox(height: 7),
                Row(children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                        strokeWidth: 1.6, color: context.onBrandSecondary),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                        context.l10n.partialSettlement(r.missingPriceCount),
                        style: TextStyle(
                            fontSize: DS.body,
                            fontWeight: FontWeight.w600,
                            color: context.onBrandSecondary),
                        overflow: TextOverflow.ellipsis),
                  ),
                ]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _unitTab(BuildContext context, SettlementPeriod p, dynamic l10n) {
    final active = _period == p;
    return GestureDetector(
      onTap: () => _changePeriod(p),
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Text(
              _unitName(p, l10n),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w800 : FontWeight.w700,
                color: active ? Colors.white : context.onBrandSecondary,
              ),
            ),
          ),
          Container(
            height: 2.5,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: active ? Colors.white : Colors.transparent,
          ),
        ],
      ),
    );
  }

  // ── 차트 ──

  /// 이 포트에서 결산에 안 잡히는 종목.
  Widget _buildExcluded(BuildContext context, Portfolio pf) {
    final excluded = SettlementService.excludedItems(pf, _period, _selected);
    if (excluded.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ExcludedBanner(
        items: excluded,
        amountText: fmtMoney(SettlementService.excludedValue(pf, excluded), pf.currency),
        onFix: () => showExcludedSheet(context, items: excluded),
      ),
    );
  }

  Widget _buildChartCard(BuildContext context, Portfolio pf) {
    final r = _current;
    final range = SettlementService.periodRange(_period, _selected);
    final inProgress = r?.isCurrentPeriod ?? !range.end.isBefore(DateTime.now());
    final elapsed = DateTime.now().difference(range.start).inDays + 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.cardRadius),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _chartRangeLabel(range, inProgress),
                      style: TextStyle(
                          fontSize: DS.returnPct,
                          fontWeight: FontWeight.w700,
                          color: context.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      // 창을 옮기는 동안에도 보던 기간을 그대로 두므로,
                      // 말해주지 않으면 눌러도 아무 일이 없는 것처럼 보인다
                      _loading
                          ? (_isKo
                              ? '다른 기간을 불러오는 중…'
                              : 'Loading another period…')
                      // 진행 중이면 경과 일수까지 — 아직 안 끝난 값임을 못박는다
                      : inProgress
                          // 어느 기간이 진행 중인지 이름까지 밝힌다 (시안 v22b)
                          ? (_isKo
                              ? '${_nameInText(_selected)} 진행 중 · $elapsed일 경과'
                              : '${_nameInText(_selected)} in progress · day $elapsed')
                          : (_isKo ? '마감 · 막대를 눌러 기간 선택' : 'Closed · tap a bar to pick'),
                      style: TextStyle(
                        fontSize: DS.caption,
                        fontWeight: FontWeight.w600,
                        color: inProgress
                            ? context.warningText
                            : context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _openJumpSheet,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: context.trackBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.calendar_month,
                      size: 18, color: context.brand),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_loading && _results.isEmpty)
            const SizedBox(
                height: 100, child: Center(child: CircularProgressIndicator()))
          else
            SettlementChart(
              bars: _buildBars(),
              selected: _selected,
              onSelect: (k) {
                setState(() => _selected = k);
                _loadVisible(around: k);
              },
              controller: _chartScroll,
              // 손을 떼고 멈추면 그때 보이는 칸만 계산한다
              onSettled: _loadVisible,
              // 해가 바뀌는 자리를 표시해야 작년 3월과 올해 3월이 안 섞인다
              showYearBoundary: _period != SettlementPeriod.yearly,
            ),
        ],
      ),
    );
  }

  List<SettlementBar> _buildBars() {
    final today = DateTime.now();
    // 과거 → 최신 순. 차트가 `reverse: true`라 맨 뒤(최신)가 먼저 보인다.
    return [
      for (final k in _allKeys)
        () {
          final found = _results[k];
          final range = SettlementService.periodRange(_period, k);
          final isFuture = range.start.isAfter(today);
          return SettlementBar(
            key: k,
            label: _subLabel(k),
            amount: isFuture ? null : found?.absoluteReturn,
            inProgress: found?.isCurrentPeriod ?? false,
          );
        }(),
    ];
  }

  // ── 배당 (추정) ──

  /// 고른 기간의 배당 추정. 없으면 받으러 가고, 받는 동안은 아무것도 안 그린다.
  Widget _buildDividends(Portfolio pf) {
    final key = _selected;
    final have = _dividends[key];
    if (have == null &&
        !_dividendBusy.containsKey(key) &&
        !SettlementService.isFuture(_period, key)) {
      final period = _period;
      final range = SettlementService.periodRange(period, key);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final end = range.end.isBefore(today) ? range.end : today;
      _dividendBusy[key] =
          DividendService.estimate(pf, range.start, end).then((e) {
        if (!mounted || period != _period) return;
        setState(() {
          _dividends[key] = e;
          _dividendBusy.remove(key);
        });
      });
    }
    return DividendCard(
      estimate: have,
      expanded: _dividendOpen,
      onToggle: () => setState(() => _dividendOpen = !_dividendOpen),
      openItems: _dividendOpenItems,
      onToggleItem: _toggleDividendItem,
    );
  }

  // ── 종목별 기여 ──

  Widget _buildItemContributions(BuildContext context, Portfolio pf) {
    final r = _current;
    if (r == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Text(
            _loading
                ? (_isKo ? '계산 중…' : 'Calculating…')
                : context.l10n.settlementNoHoldings,
            style: TextStyle(fontSize: DS.rowName, color: context.textHint),
          ),
        ),
      );
    }

    final lines = _contributionLines(pf, r);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child: Row(
            children: [
              Text(
                _rowsTitle(pf, r),
                style: TextStyle(
                    fontSize: DS.sectionTitle,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: context.textPrimary),
              ),
              const Spacer(),
              Text(
                _isKo ? '수수료 전 값' : 'before fees',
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
              for (var i = 0; i < lines.length; i++)
                _itemRow(context, pf, lines[i],
                    isLast: i == lines.length - 1),
            ],
          ),
        ),
      ],
    );
  }

  /// 「종목별 기여」 — 묶음이 있으면 「묶음별 기여」.
  String _rowsTitle(Portfolio? pf, SettlementResult? r) {
    final grouped =
        pf != null && r != null && hasGroupContributions(pf, r);
    return grouped
        ? (_isKo ? '묶음별 기여' : 'Contribution by group')
        : (_isKo ? '종목별 기여' : 'Contribution by holding');
  }

  /// 펼친 묶음 (결산 「묶음별 기여」).
  final Set<String> _openGroups = {};

  /// 기여 줄 — **화면과 그림이 같이 쓴다** (`lib/utils/contribution_lines.dart`).
  List<ContributionLine> _contributionLines(Portfolio pf, SettlementResult r,
          {bool collapseAll = false}) =>
      contributionLines(pf, r,
          open: _openGroups, collapseAll: collapseAll);

  /// 화면과 캡처가 **같은 위젯**을 쓴다 — `lib/widgets/contribution_row.dart`.
  Widget _itemRow(BuildContext context, Portfolio pf,
      ContributionLine l,
      {required bool isLast}) {
    final pnlColors = context.watch<PnlColorNotifier>();
    final c = l.line;
    final gid = l.groupId;
    return ContributionRow(
      name: c.name,
      absoluteReturn: c.absoluteReturn,
      returnRate: c.returnRate,
      rateAvailable: c.rateAvailable,
      startValue: c.startValue,
      endValue: c.endValue,
      share: c.share,
      contribution: c.contribution,
      currency: pf.currency,
      isKo: _isKo,
      positiveColor: pnlColors.positiveColor,
      negativeColor: pnlColors.negativeColor,
      isLast: isLast,
      expanded: c.expanded,
      member: c.member,
      onTap: gid == null
          ? null
          : () => setState(() {
                if (!_openGroups.remove(gid)) _openGroups.add(gid);
              }),
    );
  }

  // ── 라벨 ──

  String _unitName(SettlementPeriod p, dynamic l10n) {
    switch (p) {
      case SettlementPeriod.weekly:
        return l10n.settlementWeekly;
      case SettlementPeriod.monthly:
        return l10n.settlementMonthly;
      case SettlementPeriod.quarterly:
        return l10n.settlementQuarterly;
      case SettlementPeriod.yearly:
        return l10n.settlementYearly;
    }
  }


  /// 막대 밑에 적는 짧은 라벨 — `36주`, `9`, `3분기`, `2026`.
  String _subLabel(PeriodKey key) {
    switch (_period) {
      case SettlementPeriod.weekly:
        return _isKo ? '${key.sub}주' : 'W${key.sub}';
      case SettlementPeriod.monthly:
        // 칸이 좁아 `12월`은 잘린다. 해가 바뀌는 자리에 연도가 찍히므로
        // 숫자만으로도 읽힌다.
        return _isKo ? '${key.sub}' : _monthAbbr(key.sub);
      case SettlementPeriod.quarterly:
        return _isKo ? '${key.sub}분기' : 'Q${key.sub}';
      case SettlementPeriod.yearly:
        return '${key.year}';
    }
  }

  /// 문장 속에 쓰는 기간 이름. 막대 밑 글씨([_subLabel])는 칸이 좁아 월 ·
  /// 연도의 단위를 뺐는데, 그대로 문장에 넣으면 「12 진행 중」이 된다.
  String _nameInText(PeriodKey key) => switch (_period) {
        SettlementPeriod.monthly when _isKo => '${key.sub}월',
        SettlementPeriod.yearly when _isKo => '${key.year}년',
        _ => _subLabel(key),
      };

  static String _monthAbbr(int m) => const [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ][m - 1];

  /// 차트 카드의 기간 글씨 — **화면과 캡처가 같이 쓴다.**
  ///
  /// 이 화면은 **진행 중이면 오늘까지** 끊는다. 바로 아래에 「N일 경과」를
  /// 같이 적으므로, 기간 끝까지로 쓰면 아직 안 온 날까지 센 값처럼 보인다.
  /// 전체 결산은 규칙이 다르다 — 거기선 기간 끝까지를 쓴다.
  String _chartRangeLabel(
          ({DateTime start, DateTime end}) r, bool inProgress) =>
      _fullRangeLabel(r.start, inProgress ? DateTime.now() : r.end);

  String _fullRangeLabel(DateTime a, DateTime b) =>
      fmtRange(a, b, dateLang(context), withYear: true);


  // ── 공유 ──
  /// 배당을 받는 중이면 기다렸다가 그림을 만든다 — 화면에 곧 뜰 줄이
  /// 그림에만 빠지지 않게. 망이 느리면 배당 없이 만든다.
  Future<void> _waitDividend() async {
    await _dividendBusy[_selected]
        ?.timeout(const Duration(seconds: 8), onTimeout: () {});
  }

  Future<void> _saveImage() async {
    if (_saving) return;
    final l10n = context.l10n;
    setState(() => _saving = true);
    try {
      await _waitDividend();
      if (!mounted) return;
      final bytes = await captureWidget(context, _buildCapture());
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
      final r = await ImageGallerySaverPlus.saveImage(bytes,
          quality: 100,
          name: 'settlement_${DateTime.now().millisecondsSinceEpoch}');
      if (!mounted) return;
      final ok = r is Map && (r['isSuccess'] == true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? l10n.savedToGallery : l10n.saveFailed),
        duration: const Duration(seconds: 2),
      ));
      if (ok) _askReview();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(l10n.saveFailedError(e.toString())),
          duration: const Duration(seconds: 2),
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _shareImage() async {
    if (_sharing) return;
    final l10n = context.l10n;
    setState(() => _sharing = true);
    try {
      await _waitDividend();
      if (!mounted) return;
      final bytes = await captureWidget(context, _buildCapture());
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
          '${dir.path}/settlement_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes);
      final shared = await Share.shareXFiles([XFile(file.path)]);
      // 공유 창을 그냥 닫았으면 묻지 않는다
      if (mounted && shared.status == ShareResultStatus.success) _askReview();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(l10n.saveFailedError(e.toString())),
          duration: const Duration(seconds: 2),
        ));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// 결산 이미지를 저장·공유한 직후 — 별점 창을 물어도 되는지는
  /// [ReviewService]가 정한다(손실 난 기간은 안 묻는다).
  void _askReview() {
    final r = _current;
    if (r == null) return;
    ReviewService.onSettlementExported(
      returnRate: r.returnRate,
      firstTransaction: AssetBackfillService.firstTransactionDay(
          context.read<PortfolioProvider>().portfolios),
    );
  }

  Widget _buildCapture() {
    final pf = _pf;
    final r = _current;
    final range = SettlementService.periodRange(_period, _selected);
    final inProgress = r?.isCurrentPeriod ?? !range.end.isBefore(DateTime.now());
    final cur = pf?.currency ?? 'KRW';
    // 결산에서 빠진 종목 — 화면과 같은 식으로 구한다
    final excluded = pf == null
        ? const <PortfolioItem>[]
        : SettlementService.excludedItems(pf, _period, _selected);

    return SettlementCaptureCard(
      title: pf?.name ?? '',
      periodLabel: settlementPeriodLabel(context, _period, _selected),
      rangeLabel: settlementRangeLabel(range.start, range.end),
      absoluteReturn: r?.absoluteReturn,
      returnRate: r?.returnRate ?? 0,
      rateAvailable: r?.rateAvailable ?? false,
      startValue: r?.startValue ?? 0,
      endValue: r?.endValue ?? 0,
      netCashFlow: r?.netCashFlow ?? 0,
      inProgress: inProgress,
      currency: cur,
      // 화면의 절반을 차지하는 요소다. 빠지면 「이번 달 얼마」만 남고
      // 「지난 달들과 견주면 어떤가」가 사라진다.
      bars: _buildBars(),
      selectedBar: _selected,
      showYearBoundary: _period != SettlementPeriod.yearly,
      chartRangeLabel: _chartRangeLabel(range, inProgress),
      rowsTitle: _rowsTitle(pf, r),
      // 화면 제목 오른쪽에 붙는 말. 빠지면 수수료가 반영된 값으로 읽힌다.
      rowsNote: _isKo ? '수수료 전 값' : 'before fees',
      // 결산에서 빠진 종목은 **그림에도** 밝힌다. 화면에만 띠가 있으면
      // 그림을 받아 본 사람은 틀린 숫자를 맞는 줄 알고 본다.
      excludedItems: excluded,
      excludedAmount: pf == null
          ? ''
          : fmtMoney(
              SettlementService.excludedValue(pf, excluded), pf.currency),
      dividend: _dividends[_selected],
      dividendDetails: _dividendOpen,
      dividendOpenItems: Set.of(_dividendOpenItems),
      isKo: _isKo,
      positiveColor: context.read<PnlColorNotifier>().positiveColor,
      negativeColor: context.read<PnlColorNotifier>().negativeColor,
      // 머리글은 딥그린 위라 다른 색을 쓴다.
      pnlColors: context.read<PnlColorNotifier>(),
      // 막대 길이는 **화면과 같은 분모**로 낸다.
      // 줄은 **전부** 넘긴다 — 넘치면 카드가 고르고 뺀 합계를 적는다.
      // 여기서 앞의 몇 줄만 남기면 손실이 큰 종목부터 사라진다.
      //
      // 묶음이 있으면 화면처럼 묶음 줄 — 펼친 묶음은 종목까지. 다 싣기에
      // 너무 길면 묶음 단위로만 싣는다: 넘쳐서 줄을 고르면 머리줄과 그 안
      // 종목이 따로 빠져 「나머지 합계」가 같은 돈을 두 번 센다.
      rows: _captureRows(pf, r),
    );
  }

  List<CaptureRow> _captureRows(Portfolio? pf, SettlementResult? r) {
    if (pf == null || r == null) return const [];
    var lines = _contributionLines(pf, r);
    if (lines.length > captureMaxRows && hasGroupContributions(pf, r)) {
      lines = _contributionLines(pf, r, collapseAll: true);
    }
    return [for (final l in lines) l.line];
  }
}
