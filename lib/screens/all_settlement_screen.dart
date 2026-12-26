import 'dart:async';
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
import '../services/asset_backfill_service.dart';
import '../services/dividend_service.dart';
import '../services/review_service.dart';
import '../services/settlement_service.dart';
import '../theme/design_system.dart';
import '../widgets/app_menu.dart';
import '../widgets/portfolio_actions.dart';
import '../widgets/brand_header.dart';
import '../widgets/collapsing_header.dart';
import '../widgets/period_jump_sheet.dart';
import '../widgets/contribution_row.dart';
import '../widgets/settlement_chart.dart';
import '../widgets/settlement_capture_card.dart';
import '../widgets/settlement_header.dart';
import '../widgets/excluded_banner.dart';
import '../widgets/dividend_card.dart';
import 'portfolio_settlement_screen.dart';
import '../utils/date_label.dart';

/// 결산 탭 — 전체 포트폴리오 합산 (v22a).
///
/// 기간 칩과 주차 드롭다운 대신 **차트가 기간 선택 컨트롤**이다.
/// 어떤 기간을 왜 골랐는지가 이웃 기간과 함께 화면에 남는다.
/// 다른 탭에서 "이 기간을 열어달라"고 넘기는 요청.
///
/// 자산 탭의 `결산 준비` 카드는 **지난달** 수익률을 적어 둔다. 눌렀는데
/// 이번 달이 열리면 카드가 말한 숫자가 화면 어디에도 없다.
class SettlementJump {
  final SettlementPeriod period;
  final PeriodKey key;

  /// 같은 카드를 다시 눌러도 반영되도록 누를 때마다 새 값을 넣는다.
  final int nonce;

  const SettlementJump({
    required this.period,
    required this.key,
    required this.nonce,
  });
}

class AllSettlementScreen extends StatefulWidget {
  final List<Portfolio> portfolios;

  /// 다른 탭이 지정한 기간. 없으면 현재 기간으로 연다.
  final SettlementJump? jump;

  /// 이 탭이 지금 보이는가. 셸은 탭을 숨겨 둘 뿐 없애지 않는다 — 다른 탭에서
  /// 거래를 적는 동안에는 가만히 있다가, 보일 때 한 번에 다시 계산한다.
  final bool active;

  const AllSettlementScreen({
    super.key,
    required this.portfolios,
    this.jump,
    this.active = true,
  });

  @override
  State<AllSettlementScreen> createState() => _AllSettlementScreenState();
}

class _AllSettlementScreenState extends State<AllSettlementScreen> {
  SettlementPeriod _period = SettlementPeriod.monthly;

  /// 선택된 기간
  late PeriodKey _selected;

  /// 계산해 둔 결과. 차트에 깔린 기간 전부가 아니라 **본 것만** 들어 있다.
  final Map<PeriodKey, CombinedSettlement> _results = {};

  /// 지금 계산 중인 기간. 같은 칸을 두 번 부르지 않는다.
  final Set<PeriodKey> _busy = {};

  /// [_results] 중 **마지막 장이 끝나기 전에** 낸 칸. 진행 중인 기간과, 새벽에
  /// 뉴욕장이 열린 채 본 지난달이 그렇다. 시세가 새로 들어오면 다시 낸다 —
  /// 금요일 낮에 낸 이번 주를 월요일까지 들고 있으면 지난주 마감이 금요일 낮
  /// 가격으로 남아 이번 주 시작과 어긋난다.
  final Set<PeriodKey> _unsettled = {};

  /// 계산의 재료(거래 · 환율 · 통화 · 기간 단위)가 바뀔 때마다 오른다. 그 전에
  /// 떠난 계산은 결과를 버린다.
  ///
  /// 안 버리면 옛 거래로 낸 값이 새 값을 덮거나, 월간을 받는 중에 주간으로 바꿨을
  /// 때 12월 금액이 12주 칸에 들어간다(`PeriodKey`는 단위를 모른다).
  int _gen = 0;

  bool _loading = false;

  /// 차트 가로 스크롤. 멈춘 자리를 읽어 그 구간만 계산한다.
  final ScrollController _chartScroll = ScrollController();

  /// 화면 세로 스크롤. 헤더가 끝까지 접히는지 재는 데 쓴다.
  final ScrollController _pageScroll = ScrollController();

  /// 헤더가 끝까지 접히도록 모자란 스크롤 거리를 채운다.

  /// 헤더 본문 높이. 글자 크기·내용에 따라 달라져 재서 쓴다.
  final HeaderBody _body = HeaderBody();

  bool _saving = false;
  bool _sharing = false;

  /// 마지막으로 계산에 쓴 시세 기준 시각.
  ///
  /// 진행 중인 기간의 끝값은 **현재가**다. 앱을 켠 직후나 복원 직후엔
  /// 아직 갱신 전 가격이 들어 있고, 그 값으로 계산한 손익이 화면에 남는다.
  /// 시세가 들어와도 포트폴리오 목록 자체는 같은 객체라 `didUpdateWidget`의
  /// 리스트 비교로는 안 걸린다 — 기준 시각을 따로 본다.
  int _loadedStamp = 0;

  int get _priceStamp {
    var m = 0;
    for (final p in widget.portfolios) {
      final t = p.lastUpdated;
      if (t != null && t > m) m = t;
    }
    return m;
  }

  /// 마지막으로 계산에 쓴 환율 ([SettlementService.ratesOf]).
  String _loadedRates = '';

  String get _rates => SettlementService.ratesOf(widget.portfolios, _cur);

  /// 마지막으로 계산에 쓴 거래 기록 ([SettlementService.inputsOf]).
  int _loadedInputs = 0;

  /// 이미 반영한 이동 요청. 같은 요청을 두 번 처리하지 않는다.
  int? _appliedJump;

  /// 금액을 적는 통화 — 더보기의 「합계 표시 통화」를 따른다.
  ///
  /// 예전에는 원화로 박혀 있어, 달러 계좌만 있는 사람도 결산 탭에서만
  /// ₩로 봤다. 홈 합계·포트별 결산은 달러인데 이 탭만 원화였다.
  String _cur = 'KRW';
  bool _curReady = false;

  /// 배당 추정 — 고른 기간만 받는다. 수익률과 따로 논다.
  ///
  /// 통화·기간 단위·포트 목록이 바뀌면 [_resetDividends]로 비운다. 그 전에
  /// 떠난 요청은 세대 번호가 달라 결과를 버린다.
  final Map<PeriodKey, DividendEstimate> _dividends = {};
  final Map<PeriodKey, Future<void>> _dividendBusy = {};

  /// 배당 카드를 펼쳤나. 펼친 채 내보내면 그림에도 세부가 들어간다.
  bool _dividendOpen = false;

  /// 배당 세부에서 날짜별로 펼친 종목. 기간을 옮겨도 그대로 둔다.
  final Set<String> _dividendOpenItems = {};

  void _toggleDividendItem(String id) => setState(() {
        if (!_dividendOpenItems.remove(id)) _dividendOpenItems.add(id);
      });
  int _dividendGen = 0;

  void _resetDividends() {
    _dividends.clear();
    _dividendBusy.clear();
    _dividendGen++;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cur = Provider.of<MainCurrencyNotifier>(context).currency;
    if (!_curReady) {
      _curReady = true;
      _cur = cur;
      _loadedRates = _rates;
      return;
    }
    if (cur == _cur) return;
    // 통화가 바뀌면 이미 낸 값은 전부 다른 통화다 — 비우고 다시 낸다.
    // 계산 중이던 칸도 옛 통화라 버린다 (`_loadVisible`이 확인한다).
    _cur = cur;
    _loadedRates = _rates;
    _startOver();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadVisible(around: _selected);
    });
  }

  /// 들고 있던 값을 모두 버린다. 부른 쪽이 이어서 [_loadVisible]을 부른다.
  void _startOver() {
    _gen++;
    _results.clear();
    _unsettled.clear();
    _busy.clear();
    _loading = false;
    _resetDividends();
  }

  @override
  void initState() {
    super.initState();
    final j = widget.jump;
    if (j != null) _period = j.period;
    _selected = j?.key ?? SettlementService.currentKey(_period);
    _loadedStamp = _priceStamp;
    _loadedInputs = SettlementService.inputsOf(widget.portfolios);
    if (j != null) _appliedJump = j.nonce;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadVisible();
      if (j != null) _scrollToSelected();
    });
  }

  @override
  void dispose() {
    _chartScroll.dispose();
    _pageScroll.dispose();
    super.dispose();
  }

  // ── 차트에 깔 기간 ──

  /// 첫 거래가 든 기간부터 지금까지. **데이터가 있는 만큼** 연다.
  ///
  /// 예전에는 칸 수를 박아 두고(월간 36칸) 그만큼만 그렸다. 계산량이 걱정돼
  /// 막아 둔 것인데, 보이지도 않는 칸까지 미리 계산하던 게 원인이었다.
  /// 화면에 들어온 칸만 계산하면 범위를 제한할 이유가 없다.
  List<PeriodKey> get _allKeys {
    final now = SettlementService.currentKey(_period);
    final first = AssetBackfillService.firstTransactionDay(widget.portfolios);
    // 기록이 짧아도 차트가 허전하지 않게 최소 칸은 둔다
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
    return out.reversed.toList(); // 과거 → 최신
  }

  /// 요청한 기간을 고른 채로 연다.
  void _jumpTo(SettlementJump j) {
    setState(() => _switchPeriod(j.period, j.key));
    _loadVisible(around: j.key);
    _scrollToSelected();
  }

  @override
  void didUpdateWidget(AllSettlementScreen old) {
    super.didUpdateWidget(old);

    // ── 무엇이 바뀌었나 ──
    final listChanged = old.portfolios != widget.portfolios;
    // 거래는 다른 탭에서 여러 건을 잇달아 적는다 — 이 탭이 보일 때 한 번만 본다
    final inputs = listChanged || widget.active
        ? SettlementService.inputsOf(widget.portfolios)
        : _loadedInputs;
    // 새로고침은 포트마다 환율을 하나씩 바꾼다 — 다 끝난 뒤 한 번만
    final ratesChanged = _rates != _loadedRates &&
        !context.read<PortfolioProvider>().refreshing;
    final changed = inputs != _loadedInputs || ratesChanged;
    final pricesChanged = _priceStamp != _loadedStamp;
    _loadedInputs = inputs;
    _loadedStamp = _priceStamp;
    if (listChanged || ratesChanged) _loadedRates = _rates;

    // ── 그만큼만 다시 낸다 ──
    final j = widget.jump;
    final jumped = j != null && j.nonce != _appliedJump;
    if (listChanged || (jumped && changed)) _startOver();
    if (jumped) {
      _appliedJump = j.nonce;
      _jumpTo(j);
    } else if (listChanged) {
      _loadVisible();
    } else if (changed) {
      _refreshAllShown();
      return;
    }
    if (pricesChanged && !listChanged) _refreshLive();
  }

  /// 거래나 환율이 바뀌었을 때 **들고 있던 칸을 모두** 다시 낸다.
  ///
  /// 비우지 않고 나오는 대로 바꾼다 — 비우면 차트가 통째로 사라졌다 찬다.
  /// 지난 기간의 시세는 이미 받아 둔 것을 쓰므로 금방 끝난다.
  void _refreshAllShown() {
    // 고른 칸부터. 계산 중이던 칸도 옛 재료로 떠난 것이라 함께 다시 낸다
    final keys = {
      if (_results.containsKey(_selected)) _selected,
      ..._busy,
      ..._results.keys,
    }.toList();
    _gen++;
    _busy.clear();
    _loading = false;
    _resetDividends();
    _compute(keys);
  }

  /// 시세가 갱신됐을 때 **아직 굳지 않은 칸만** 다시 계산한다.
  ///
  /// 전체를 다시 부르면 지난 기간까지 지웠다 그리느라 차트가 깜빡인다.
  /// 현재가에 영향받는 칸은 진행 중인 하나뿐이고, 장이 안 끝났을 때 낸 칸이
  /// 가끔 하나 더 있다([_unsettled]).
  Future<void> _refreshLive() async {
    final gen = _gen;
    for (final k in {SettlementService.currentKey(_period), ..._unsettled}) {
      final r = await SettlementService.calculateCombined(
          widget.portfolios, _period, k,
          useCache: false, currency: _cur);
      if (!mounted || gen != _gen) return;
      if (r != null) setState(() => _store(k, r));
    }
  }

  void _store(PeriodKey k, CombinedSettlement? r) {
    if (r == null) {
      _results.remove(k);
      _unsettled.remove(k);
      return;
    }
    _results[k] = r;
    final end = SettlementService.periodRange(_period, k).end;
    if (SettlementService.sessionsClosed(end, SettlementService.now())) {
      _unsettled.remove(k);
    } else {
      _unsettled.add(k);
    }
  }

  bool get _isKo => Localizations.localeOf(context).languageCode == 'ko';

  CombinedSettlement? get _current => _results[_selected];

  // ── 데이터 ──

  /// 지금 화면에 보이는 칸들. 차트가 아직 안 그려졌으면 최신 쪽 몇 칸.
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
    // `reverse: true`라 offset 0이 **최신**이다. 끝에서부터 센다.
    final fromEnd = (offset / pitch).floor();
    final count = (viewport / pitch).ceil() + 2;
    final last = (keys.length - fromEnd).clamp(0, keys.length);
    final first = (last - count).clamp(0, keys.length);
    return keys.sublist(first, last);
  }

  /// 보이는 칸 중 아직 계산 안 한 것만 계산한다.
  ///
  /// 차트에 깔린 기간을 전부 미리 계산하면, 스크롤을 열어 준 만큼 계산량이
  /// 늘어난다. **화면에 들어온 것만** 한다 — 최신 칸부터.
  Future<void> _loadVisible({PeriodKey? around}) async {
    if (widget.portfolios.isEmpty) return;
    final keys = <PeriodKey>[..._visibleKeys()];
    if (around != null && !keys.contains(around)) {
      // 고른 기간이 아직 화면 밖이면 그 언저리를 먼저 채운다
      final all = _allKeys;
      final i = all.indexOf(around);
      if (i != -1) {
        keys.addAll(all.sublist(
            (i - 6).clamp(0, all.length), (i + 7).clamp(0, all.length)));
      }
    }

    final todo = [
      for (final k in keys.reversed) // 최신부터
        if (!_results.containsKey(k) &&
            !_busy.contains(k) &&
            !SettlementService.isFuture(_period, k))
          k
    ];
    if (todo.isEmpty) return;

    await _compute(todo);
  }

  /// [keys]를 차례로 계산해 채운다. 그사이 재료가 바뀌면([_gen]) 멈춘다 —
  /// 새 계산이 그 칸들을 이어받는다.
  Future<void> _compute(List<PeriodKey> keys) async {
    final gen = _gen, period = _period, cur = _cur;
    _busy.addAll(keys);
    final loaderTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted && gen == _gen) setState(() => _loading = true);
    });

    for (final k in keys) {
      final r = await SettlementService.calculateCombined(
          widget.portfolios, period, k,
          currency: cur);
      if (!mounted || gen != _gen) {
        loaderTimer.cancel();
        return;
      }
      setState(() {
        _store(k, r);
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
    setState(() => _switchPeriod(p, SettlementService.currentKey(p)));
    if (_chartScroll.hasClients) _chartScroll.jumpTo(0);
    _loadVisible();
  }

  /// 기간 단위와 고른 칸을 바꾼다. 탭으로 바꿀 때도, 다른 화면에서
  /// 건너올 때도([_jumpTo]) **이 길 하나만** 쓴다.
  ///
  /// `PeriodKey`는 기간 단위를 식별에 넣지 않는다 — 월간 3월과 분기 3분기가
  /// 둘 다 (2026, 3)이다. 옛 결과를 남겨 두면 단위를 바꾼 직후 **3월 숫자가
  /// 3분기 라벨 밑에 뜬다.** 지어낸 숫자보다 빈 화면이 낫다. 예전에는
  /// 건너올 때 이걸 안 거쳐서, 분기를 보다가 자산 화면의 「결산 준비」로
  /// 넘어오면 분기 숫자가 월 라벨 밑에 뜰 수 있었다.
  void _switchPeriod(SettlementPeriod p, PeriodKey key) {
    if (_period != p) {
      _period = p;
      _startOver();
    }
    _selected = key;
  }

  void _selectKey(PeriodKey key) {
    setState(() => _selected = key);
    _loadVisible(around: key);
  }

  Future<void> _openJumpSheet() async {
    final earliest = widget.portfolios.isEmpty
        ? SettlementService.now().year
        : widget.portfolios
            .map(SettlementService.earliestYear)
            .reduce((a, b) => a < b ? a : b);

    final picked = await PeriodJumpSheet.show(
      context,
      period: _period,
      selected: _selected,
      earliestYear: earliest,
      scopeName: _isKo ? '전체' : 'all portfolios',
      // 차트가 첫 거래부터 시작하니 시트도 거기까지만 연다
      earliestDay: AssetBackfillService.firstTransactionDay(widget.portfolios),
      amountOf: (k) => _results[k]?.absoluteReturn,
      currency: _cur,
    );
    if (picked == null || !mounted) return;
    // 고른 기간이 화면 밖이면 **차트도 그리로 옮긴다** — 골라 놓고 어디 있는지
    // 못 찾으면 고른 게 아니다.
    setState(() => _selected = picked);
    _loadVisible(around: picked);
    _scrollToSelected();
  }

  // ── 화면 ──

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _body.flush(_pageScroll)) setState(() {});
    });

    return Scaffold(
      backgroundColor: context.scaffoldBg,
      body: widget.portfolios.isEmpty
          ? Column(children: [
              BrandHeader(
                title: l10n.tabSettlement,
                childPadding: const EdgeInsets.fromLTRB(0, 2, 0, 16),
                child: _buildHeaderBody(context, l10n),
              ),
              Expanded(child: _buildEmpty(context)),
            ])
          : CustomScrollView(
              controller: _pageScroll,
              slivers: [
                SliverPersistentHeader(
                  pinned: true,
                  delegate: CollapsingHeaderDelegate(
                    background: context.appBarBg,
                    topInset: MediaQuery.paddingOf(context).top,
                    titleHeight: 48 *
                        MediaQuery.textScalerOf(context)
                            .scale(1)
                            .clamp(1.0, 1.6),
                    bodyHeight: _body.value,
                    expandedTitle: Text(
                      l10n.tabSettlement,
                      style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.3),
                    ),
                    collapsedTitle: _buildCompactHeader(context),
                    actions: [
                      // 어느 화면이든 같은 자리 · 같은 순서 —
                      // [새로고침] [캡처] [메뉴]. 없는 것은 뺀다.
                      IconButton(
                        tooltip: context.l10n.a11yRefresh,
                        icon: context.watch<PortfolioProvider>().refreshing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.refresh, color: Colors.white),
                        onPressed: context.watch<PortfolioProvider>().refreshing ? null : context.watch<PortfolioProvider>().refreshAll,
                      ),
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
                        child: _buildHeaderBody(context, l10n),
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      _buildHistoryHint(),
                      _buildChartCard(context, l10n),
                      const SizedBox(height: 14),
                      _buildDividends(),
                      _buildContributions(context),
                    ]),
                  ),
                ),
                CollapseTailSliver(collapseRange: _body.value),
              ],
            ),
    );
  }

  /// 고른 기간에 그동안의 손익이 한꺼번에 잡힌 포트가 있으면 알린다.
  Widget _buildHistoryHint() {
    final lumped = [
      for (final p in widget.portfolios)
        if (SettlementService.onlyTradeDayIn(p, _period, _selected)) p.name
    ];
    if (lumped.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: HistoryHintBanner(
          names: lumped.length < widget.portfolios.length ? lumped : const []),
    );
  }

  /// 헤더가 접혔을 때 제목 자리에 남는 한 줄.
  ///
  /// 종목이 많으면 기여 목록을 보려고 계속 밀게 되는데, 그때도 **지금 어느
  /// 기간의 얼마를 보는 중인지**는 남아 있어야 한다.
  Widget _buildCompactHeader(BuildContext context) {
    final r = _current;
    final pnl = context.watch<PnlColorNotifier>();
    if (r == null) {
      return Text(
        context.l10n.tabSettlement,
        style: const TextStyle(
            fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white),
      );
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
              '${up ? '+' : '−'}${fmtMoney(r.absoluteReturn.abs(), _cur)}',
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

  Widget _buildHeaderBody(BuildContext context, dynamic l10n) {
    final r = _current;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 기간 단위 얇은 탭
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
                currency: _cur,
                fallback: (r == null && !_loading)
                    ? _buildCannotCompute(context, l10n)
                    : null,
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
                    child: Text(l10n.partialSettlement(r.missingPriceCount),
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

  /// 결산을 계산하지 못했을 때. 왜 비었는지 밝히고 다시 시도할 길을 준다.
  ///
  /// 결산은 기간 시작·끝의 과거 주가를 받아야 나온다. 네트워크가 없거나
  /// 시세 조회가 실패하면 아무 값도 못 만든다 — 그 사실을 말해주지 않으면
  /// 사용자는 앱이 고장 났다고 생각한다.
  Widget _buildCannotCompute(BuildContext context, dynamic l10n) {
    // 보유 종목이 아예 없으면 계산할 게 없는 것이지 실패가 아니다
    final hasHoldings = widget.portfolios
        .any((pf) => pf.items.any((i) => !i.isCash && i.shares > 0));

    return Row(children: [
      Flexible(
        child: Text(
          hasHoldings
              ? l10n.settlementCannotCompute
              : l10n.settlementNoHoldings,
          style: TextStyle(
              fontSize: DS.body,
              fontWeight: FontWeight.w600,
              height: 1.45,
              color: context.onBrandSecondary),
        ),
      ),
      if (hasHoldings) ...[
        const SizedBox(width: 10),
        GestureDetector(
          onTap: _loading ? null : () => _loadVisible(),
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(DS.chipRadius),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.refresh, size: 14, color: Colors.white),
              const SizedBox(width: 5),
              Text(l10n.refreshRetry,
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ]),
          ),
        ),
      ],
    ]);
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

  // ── 차트 카드 (기간 선택 컨트롤) ──

  Widget _buildChartCard(BuildContext context, dynamic l10n) {
    final r = _current;
    final range = SettlementService.periodRange(_period, _selected);
    final inProgress =
        r?.isCurrentPeriod ?? !range.end.isBefore(DateTime.now());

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
                      _chartRangeLabel(range),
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
                          ? (_isKo ? '불러오는 중…' : 'Loading…')
                          : inProgress
                              ? (_isKo
                                  ? '진행 중 · 막대를 눌러 기간 선택'
                                  : 'In progress · tap a bar to pick')
                              : (_isKo
                                  ? '마감 · 막대를 눌러 기간 선택'
                                  : 'Closed · tap a bar to pick'),
                      style: TextStyle(
                          fontSize: DS.caption,
                          fontWeight: FontWeight.w600,
                          color: context.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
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
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            )
          else
            SettlementChart(
              bars: _buildBars(l10n),
              selected: _selected,
              onSelect: _selectKey,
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

  List<SettlementBar> _buildBars(dynamic l10n) {
    final today = SettlementService.now();
    // 과거 → 최신 순. 차트가 `reverse: true`라 맨 뒤(최신)가 먼저 보인다.
    return [
      for (final k in _allKeys)
        () {
          final found = _results[k];
          final range = SettlementService.periodRange(_period, k);
          final isFuture = range.start.isAfter(today);
          return SettlementBar(
            key: k,
            label: _subLabel(k, l10n),
            amount: isFuture ? null : found?.absoluteReturn,
            inProgress: found?.isCurrentPeriod ?? false,
          );
        }(),
    ];
  }

  // ── 포트별 기여 ──

  /// 고른 기간의 배당 추정 (합계 표시 통화). 없으면 받으러 간다.
  Widget _buildDividends() {
    final key = _selected;
    final have = _dividends[key];
    if (have == null &&
        !_dividendBusy.containsKey(key) &&
        widget.portfolios.isNotEmpty &&
        !SettlementService.isFuture(_period, key)) {
      final gen = _dividendGen;
      final range = SettlementService.periodRange(_period, key);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final end = range.end.isBefore(today) ? range.end : today;
      _dividendBusy[key] = DividendService.estimateCombined(
              widget.portfolios, _cur, range.start, end)
          .then((e) {
        if (!mounted || gen != _dividendGen) return;
        setState(() {
          _dividends[key] = e;
          _dividendBusy.remove(key);
        });
      });
    }
    return DividendCard(
      estimate: have,
      byPortfolio: true,
      expanded: _dividendOpen,
      onToggle: () => setState(() => _dividendOpen = !_dividendOpen),
      openItems: _dividendOpenItems,
      onToggleItem: _toggleDividendItem,
    );
  }

  Widget _buildContributions(BuildContext context) {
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

    final sumAbs = _sumAbs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child: Text(
            _isKo ? '포트별 기여' : 'Contribution by portfolio',
            style: TextStyle(
                fontSize: DS.sectionTitle,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: context.textPrimary),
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
              for (var i = 0; i < r.contributions.length; i++)
                _contributionRow(context, r.contributions[i], sumAbs,
                    isLast: i == r.contributions.length - 1),
            ],
          ),
        ),
      ],
    );
  }


  /// 화면과 캡처가 **같은 위젯**을 쓴다 — `lib/widgets/contribution_row.dart`.
  Widget _contributionRow(
      BuildContext context, PortfolioContribution c, double sumAbs,
      {required bool isLast}) {
    final pnlColors = context.watch<PnlColorNotifier>();
    return ContributionRow(
      name: c.name,
      absoluteReturn: c.absoluteReturn,
      returnRate: c.returnRate,
      rateAvailable: c.rateAvailable,
      startValue: c.startValue,
      endValue: c.endValue,
      share: sumAbs > 0 ? c.absoluteReturn.abs() / sumAbs : 0.0,
      contribution: c.contribution,
      currency: _cur,
      isKo: _isKo,
      positiveColor: pnlColors.positiveColor,
      negativeColor: pnlColors.negativeColor,
      isLast: isLast,
      // 포트별 결산은 **보던 기간을 그대로 넘긴다.** 여기서 37주를 보다가
      // 눌렀는데 이번 달이 뜨면, 방금 본 숫자를 다시 찾아 들어가야 한다.
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PortfolioSettlementScreen(
            portfolioId: c.portfolioId,
            period: _period,
            initialKey: _selected,
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            _isKo
                ? '포트폴리오를 만들고 거래를 기록하면\n기간별 손익을 계산해 드립니다'
                : 'Create a portfolio and log trades\nto see period returns',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: DS.rowName,
                fontWeight: FontWeight.w500,
                height: 1.5,
                color: context.textHint),
          ),
          const SizedBox(height: 18),
          // 회색 글자만 두면 무엇을 눌러야 할지 알 수 없다
          OutlinedButton.icon(
            onPressed: () => createPortfolioThenAddItems(context),
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.l10n.createPortfolioCta,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w800)),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.brandOnLight,
              side: BorderSide(color: context.brand, width: 1.3),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(DS.buttonRadius)),
            ),
          ),
        ]),
      ),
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

  String _subLabel(PeriodKey key, dynamic l10n) {
    switch (_period) {
      case SettlementPeriod.weekly:
        return _isKo ? '${key.sub}주' : 'W${key.sub}';
      case SettlementPeriod.monthly:
        // 열두 칸이면 한 칸이 29px 남짓이라 '12월'이 잘린다.
        // 해가 바뀌는 자리에 연도가 찍히므로 숫자만으로 읽힌다.
        return _isKo ? '${key.sub}' : _monthAbbr(key.sub);
      case SettlementPeriod.quarterly:
        return _isKo ? '${key.sub}분기' : 'Q${key.sub}';
      case SettlementPeriod.yearly:
        return '${key.year}';
    }
  }

  static String _monthAbbr(int m) => const [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ][m - 1];

  /// 차트 카드의 기간 글씨 — **화면과 캡처가 같이 쓴다.**
  ///
  /// 이 화면은 **기간 끝까지**를 적는다. 아래 줄이 「막대를 눌러 기간 선택」
  /// 이라 지금까지가 아니라 어느 기간인지를 말하는 자리다. 포트 결산은
  /// 「N일 경과」를 같이 적으므로 오늘까지로 끊는다 — 규칙이 다르다.
  ///
  /// 한 함수로 묶어 둔다. 한쪽만 고치면 그림과 화면이 갈라진다 —
  /// 실제로 캡처만 오늘까지로 바꿨다가 화면 10.31 / 그림 10.20이 됐다.
  String _chartRangeLabel(({DateTime start, DateTime end}) r) =>
      _fullRangeLabel(r.start, r.end);

  String _fullRangeLabel(DateTime a, DateTime b) =>
      fmtRange(a, b, dateLang(context), withYear: true);

  // ── 이미지 저장 · 공유 ──
  /// 배당을 받는 중이면 기다렸다가 그림을 만든다 — 화면에 곧 뜰 줄이
  /// 그림에만 빠지지 않게. 망이 느리면 배당 없이 만든다.
  Future<void> _waitDividend() async {
    await _dividendBusy[_selected]
        ?.timeout(const Duration(seconds: 8), onTimeout: () {});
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
      final r = await ImageGallerySaverPlus.saveImage(
        bytes,
        name: 'settlement_all_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (!mounted) return;
      final ok = r['isSuccess'] == true || r['filePath'] != null;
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
          '${dir.path}/settlement_all_${DateTime.now().millisecondsSinceEpoch}.png');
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

  /// 기여 막대의 분모. **화면과 캡처가 같은 값을 써야 한다.**
  double get _sumAbs => (_current?.contributions ?? const [])
      .fold(0.0, (s, c) => s + c.absoluteReturn.abs());

  Widget _buildCapture() {
    final l10n = context.l10n;
    final r = _current;
    final range = SettlementService.periodRange(_period, _selected);
    final inProgress = r?.isCurrentPeriod ?? !range.end.isBefore(DateTime.now());

    return SettlementCaptureCard(
      title: _isKo ? '전체 결산' : 'All portfolios',
      periodLabel: settlementPeriodLabel(context, _period, _selected),
      rangeLabel: settlementRangeLabel(range.start, range.end),
      absoluteReturn: r?.absoluteReturn,
      returnRate: r?.returnRate ?? 0,
      rateAvailable: r?.rateAvailable ?? false,
      startValue: r?.startValue ?? 0,
      endValue: r?.endValue ?? 0,
      netCashFlow: r?.netCashFlow ?? 0,
      inProgress: inProgress,
      currency: _cur,
      // 화면의 절반을 차지하는 요소다. 빠지면 「이번 달 얼마」만 남고
      // 「지난 달들과 견주면 어떤가」가 사라진다.
      bars: _buildBars(l10n),
      selectedBar: _selected,
      showYearBoundary: _period != SettlementPeriod.yearly,
      chartRangeLabel: _chartRangeLabel(range),
      rowsTitle: _isKo ? '포트별 기여' : 'Contribution by portfolio',
      dividend: _dividends[_selected],
      dividendDetails: _dividendOpen,
      dividendOpenItems: Set.of(_dividendOpenItems),
      dividendByPortfolio: true,
      isKo: _isKo,
      positiveColor: context.read<PnlColorNotifier>().positiveColor,
      negativeColor: context.read<PnlColorNotifier>().negativeColor,
      // 머리글은 딥그린 위라 다른 색을 쓴다.
      pnlColors: context.read<PnlColorNotifier>(),
      // 막대 길이는 **화면과 같은 분모**로 낸다.
      // 줄은 **전부** 넘긴다 — 넘치면 카드가 고르고 뺀 합계를 적는다.
      rows: [
        for (final c in r?.contributions ?? const [])
          CaptureRow(
            name: c.name,
            absoluteReturn: c.absoluteReturn,
            returnRate: c.returnRate,
            rateAvailable: c.rateAvailable,
            startValue: c.startValue,
            endValue: c.endValue,
            share: _sumAbs > 0 ? c.absoluteReturn.abs() / _sumAbs : 0.0,
            contribution: c.contribution,
          ),
      ],
    );
  }
}
