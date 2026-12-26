import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/all_settlement_screen.dart';
import 'package:rebalancing_app/screens/portfolio_list_screen.dart';
import 'package:rebalancing_app/screens/portfolio_settlement_screen.dart';
import 'package:rebalancing_app/services/settlement_service.dart';
import 'package:rebalancing_app/widgets/period_jump_sheet.dart';
import 'package:rebalancing_app/widgets/settlement_chart.dart';

import 'settlement_start_price_test.dart' show fakeYahoo;

/// 결산 화면이 **옛 거래로 낸 숫자를 들고 있지 않은지.**
///
/// 결산 탭은 앱을 켤 때 만들어져 계속 살아 있다. 그 뒤에 거래를 적으면 이번
/// 기간은 다음 새로고침까지, 지난 기간은 앱을 다시 켤 때까지 옛 숫자였다
/// (2026-12-27).
void main() {
  /// 날마다 1원씩 오르는 시장 — 한 주는 7원, 10월은 31원 오른다.
  double close(DateTime d) =>
      1000.0 +
      DateTime.utc(d.year, d.month, d.day)
          .difference(DateTime.utc(2026))
          .inDays;
  final closes = {
    for (var i = -40; i < 340; i++)
      DateTime(2026, 1, 1 + i): close(DateTime(2026, 1, 1 + i)),
  };

  const month = SettlementPeriod.monthly, week = SettlementPeriod.weekly;
  const oct = PeriodKey(2026, 10), nov = PeriodKey(2026, 11);
  final friday = DateTime(2026, 11, 27, 14);

  late _Server server;
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'locale': 'ko', 'main_currency': 'KRW'});
    SettlementService.resetForTest();
    SettlementService.debugNow = friday;
    server = _Server(fakeYahoo({'000001.KS': closes, '000002.KS': closes}));
  });
  tearDown(SettlementService.resetForTest);

  /// 2월 2일에 10주를 사서 그대로 든 포트.
  Portfolio pf(String id) => Portfolio(
        id: id,
        name: id,
        lastUpdated: DateTime.now().millisecondsSinceEpoch,
        items: [
          PortfolioItem(
            id: 'i$id',
            name: '종목 $id',
            ticker: id,
            market: 'KR',
            shares: 10,
            currentPrice: close(friday),
            createdAt: '2026-02-02',
            transactions: [
              StockTransaction(
                  id: 't$id',
                  date: DateTime(2026, 2, 2, 10),
                  quantity: 10,
                  price: 1000)
            ],
          )
        ],
      );

  /// 10월 15일에 5주를 900원에 — 10월 손익이 5 × (10/31 종가 − 900)만큼 는다.
  final buy = StockTransaction(
      id: 'buy', date: DateTime(2026, 10, 15, 10), quantity: 5, price: 900);
  final octAfter = 310 + 5 * (close(DateTime(2026, 10, 31)) - 900);

  Future<void> wait(WidgetTester t, [int ms = 2000]) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Map<PeriodKey, double?> bars(WidgetTester t) => {
        for (final b in t
            .widget<SettlementChart>(find.byType(SettlementChart).first)
            .bars)
          b.key: b.amount
      };

  Future<PortfolioProvider> open(
    WidgetTester t,
    List<Portfolio> pfs,
    Widget Function(BuildContext, PortfolioProvider) home,
  ) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(411, 2600);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final provider = PortfolioProvider();
    for (final p in pfs) {
      await t.runAsync(() => provider.addPortfolio(p));
    }
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: provider),
        ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
        ChangeNotifierProvider(create: (_) => MainCurrencyNotifier()),
        ChangeNotifierProvider(create: (_) => PortfolioSortNotifier()),
      ],
      child: MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer<PortfolioProvider>(builder: (c, pv, __) => home(c, pv)),
      ),
    ));
    return provider;
  }

  /// 결산 탭. [active]로 다른 탭에 가 있는 것을 흉내 낸다.
  final active = ValueNotifier(true);
  Future<PortfolioProvider> openTab(WidgetTester t, List<Portfolio> pfs,
      {SettlementJump? jump}) {
    active.value = true;
    return open(
        t,
        pfs,
        (_, pv) => ValueListenableBuilder(
            valueListenable: active,
            builder: (_, on, __) => AllSettlementScreen(
                portfolios: pv.portfolios, jump: jump, active: on)));
  }

  /// 저장 예약(1초)까지 흘려보낸다.
  Future<void> close_(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  void both(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name,
          (t) => http.runWithClient(() async {
                await body(t);
                await close_(t);
              }, () => server));

  group('결산 탭 — 거래를 적은 뒤', () {
    both('탭을 열면 지난달도 이번 달도 새 숫자다', (t) async {
      final pv = await openTab(t, [pf('000001')]);
      await wait(t);
      expect(bars(t)[oct], 310);
      expect(bars(t)[nov], closeTo(270, 1e-6));
      final asked = server.prices;

      active.value = false;
      await wait(t, 200);
      pv.upsertTransaction('000001', 'i000001', buy);
      await wait(t);
      expect(bars(t)[oct], 310, reason: '숨어 있는 동안에는 계산하지 않는다');

      active.value = true;
      await wait(t);
      expect(bars(t)[oct], octAfter);
      expect(bars(t)[nov], closeTo(15 * 27, 1e-6));
      expect(bars(t)[const PeriodKey(2026, 9)], 300, reason: '그 앞 달은 그대로');
      expect(server.prices, asked, reason: '지난 종가를 다시 받으러 갔다');
    });

    both('거래를 지워 비게 된 기간은 숫자도 없어진다', (t) async {
      final pv = await openTab(t, [pf('000001')]);
      await wait(t);
      expect(bars(t)[oct], 310);
      pv.deleteTransaction('000001', 'i000001', 't000001');
      await wait(t);
      expect(bars(t).values.whereType<double>(), isEmpty);
    });

    both('「결산 준비」를 눌러 건너와도 새 숫자다', (t) async {
      final jump = ValueNotifier<SettlementJump?>(null);
      final pv = await open(
          t,
          [pf('000001')],
          (_, pv) => ValueListenableBuilder(
              valueListenable: jump,
              builder: (_, j, __) => AllSettlementScreen(
                  portfolios: pv.portfolios, jump: j, active: j != null)));
      await wait(t);
      pv.upsertTransaction('000001', 'i000001', buy);
      await wait(t);
      jump.value =
          const SettlementJump(period: month, key: oct, nonce: 1);
      await wait(t);
      expect(bars(t)[oct], octAfter);
    });

    both('목표 비중이나 추가 입금만 고치면 다시 계산하지 않는다', (t) async {
      final p = pf('000001');
      final before = SettlementService.inputsOf([p]);
      p.additionalInvestment = 3000000;
      p.items.first.targetWeight = 40;
      p.items.first.currentPrice = 9999;
      expect(SettlementService.inputsOf([p]), before);
      p.items.first.transactions.first = buy;
      expect(SettlementService.inputsOf([p]), isNot(before));
    });
  });

  group('계산하는 사이 재료가 바뀌면', () {
    // 첫 포트는 바로 계산되고 둘째를 기다리는 동안 첫 포트의 거래를 적는다
    both('옛 거래로 낸 합계를 남기지 않는다', (t) async {
      server.slow['000002'] = const Duration(milliseconds: 400);
      final pv = await openTab(t, [pf('000001'), pf('000002')]);
      await wait(t, 600); // 11월은 끝나고 10월을 받는 중
      expect(bars(t)[nov], isNotNull);
      expect(bars(t)[oct], isNull);

      active.value = false;
      pv.upsertTransaction('000001', 'i000001', buy);
      await wait(t, 20000);
      active.value = true;
      await wait(t, 20000);
      expect(bars(t)[oct], octAfter + 310);
      expect(bars(t)[nov], closeTo(15 * 27 + 270, 1e-6));
    });

    for (final (name, home) in [
      (
        '전체 결산',
        (BuildContext _, PortfolioProvider pv) =>
            AllSettlementScreen(portfolios: pv.portfolios) as Widget
      ),
      (
        '포트 결산',
        (BuildContext _, PortfolioProvider pv) =>
            const PortfolioSettlementScreen(portfolioId: '000001') as Widget
      ),
    ]) {
      both('$name — 월간을 받는 중에 주간으로 바꿔도 월 숫자가 안 섞인다', (t) async {
        server.slow['000001'] = const Duration(milliseconds: 300);
        await open(t, [pf('000001')], home);
        await wait(t, 150); // 11월을 받는 중
        await t.tap(find.text('주간').first);
        await wait(t, 15000);

        final got = bars(t);
        // 11주(3월)에 11월 금액이 들어가 있었다. 아직 안 본 칸은 비어 있다
        expect(got.containsKey(const PeriodKey(2026, 11)), isTrue);
        expect(got[const PeriodKey(2026, 11)], isNull);
        final now = SettlementService.currentKey(week);
        final past = {...got}..remove(now);
        expect(past.values.whereType<double>().toSet(), {70.0});
        expect(got[now], closeTo(50, 1e-6));
      });
    }
  });

  both('켜 둔 채 주가 넘어가면 지난주가 마지막 종가로 바뀐다', (t) async {
    final p = pf('000001');
    p.items.first.currentPrice = 1400; // 금요일 낮에 튄 가격
    final pv = await openTab(t, [p],
        jump: const SettlementJump(
            period: week, key: PeriodKey(2026, 48), nonce: 1));
    await wait(t);
    const w48 = PeriodKey(2026, 48), w49 = PeriodKey(2026, 49);
    expect(bars(t)[w48], (1400 - close(DateTime(2026, 11, 22))) * 10);

    // 월요일에 앱으로 돌아와 시세를 새로 받았다
    SettlementService.debugNow = DateTime(2026, 11, 30, 10);
    // 앱은 저장한 것을 다시 읽어 들고 있다 — [p]가 아니라 그쪽을 고친다
    final live = pv.portfolios.first;
    live.items.first.currentPrice = close(DateTime(2026, 11, 30));
    live.lastUpdated = live.lastUpdated! + 1;
    pv.refresh();
    await wait(t);
    expect(bars(t)[w48], 70);
    expect(bars(t)[w49], closeTo(10, 1e-6));
  });

  group('자산 첫 화면의 「전월」', () {
    String card(WidgetTester t) => t
        .widgetList<Text>(find.textContaining('전월'))
        .map((w) => w.data)
        .join();

    both('지난달 거래를 고치면 같이 바뀐다', (t) async {
      final pv =
          await open(t, [pf('000001')], (_, __) => const PortfolioListScreen());
      await wait(t);
      // 9/30 종가 1,272원 → 10/31 1,303원
      expect(card(t), contains('+2.44%'));

      pv.upsertTransaction('000001', 'i000001', buy);
      await wait(t);
      final r = await SettlementService.calculate(pv.portfolios.first, month, oct);
      expect(r!.returnRate, greaterThan(10));
      expect(card(t), contains('+${r.returnRate.toStringAsFixed(2)}%'));
    });

    both('켜 둔 채 달이 바뀌면 달 이름과 숫자가 함께 넘어간다', (t) async {
      final pv =
          await open(t, [pf('000001')], (_, __) => const PortfolioListScreen());
      await wait(t);
      expect(find.text('10월 월간'), findsOneWidget);
      SettlementService.debugNow = DateTime(2026, 12, 1, 10);
      pv.refresh();
      await wait(t);
      expect(find.text('11월 월간'), findsOneWidget);
      // 10/31 1,303원 → 11/30 1,333원
      expect(card(t), contains('+2.30%'));
    });
  });

  group('기간 고르기 — 해가 바뀌는 주', () {
    Future<void> sheet(WidgetTester t, DateTime now, PeriodKey selected,
        {DateTime? first}) async {
      SettlementService.debugNow = now;
      await open(
          t,
          const [],
          (_, __) => Scaffold(
              body: PeriodJumpSheet(
                  period: week,
                  selected: selected,
                  earliestYear: (first ?? DateTime(2025, 3)).year,
                  earliestDay: first ?? DateTime(2025, 3),
                  scopeName: '전체')));
      await t.pump();
    }

    testWidgets('1월 2일에는 2026년 53주가 이번 주다', (t) async {
      await sheet(t, DateTime(2027, 1, 2, 11), const PeriodKey(2026, 53));
      expect(find.text('2026년 53주차 보기'), findsOneWidget);
      // 2027년을 고르면 고를 수 있는 주가 없다 — 아예 안 보인다
      expect(find.text('2027'), findsNothing);
      expect(find.text('2026'), findsOneWidget);
      // 달로 보면 이번 달은 2027년 1월이다
      await t.tap(find.text('월간'));
      await t.pump();
      expect(find.text('2027'), findsOneWidget);
      // 다시 주간으로, 작년으로 — 예외 없이
      await t.tap(find.text('주간'));
      await t.pump();
      await t.tap(find.text('2025'));
      await t.pump();
      await t.tap(find.text('2026'));
      await t.pump();
      expect(t.takeException(), isNull);
    });

    testWidgets('12월 30일이 새해 1주면 새해가 보인다', (t) async {
      await sheet(t, DateTime(2025, 12, 30, 11), const PeriodKey(2026, 1));
      expect(find.text('2026년 1주차 보기'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
    });

    testWidgets('1월 1일에 시작한 사람도 그 주를 고를 수 있다', (t) async {
      await sheet(t, DateTime(2027, 1, 2, 11), const PeriodKey(2026, 53),
          first: DateTime(2027, 1, 1, 10));
      expect(find.text('2026'), findsOneWidget);
    });
  });
}

/// 시세 요청 수를 세고, 종목마다 늦춘다 — 겹침은 서버가 느려야 생긴다.
class _Server extends http.BaseClient {
  _Server(this.inner);
  final http.Client inner;
  final slow = <String, Duration>{};
  int prices = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    if (!r.url.queryParameters.containsKey('events')) prices++;
    final wait = slow[r.url.pathSegments.last.split('.').first];
    if (wait != null) await Future<void>.delayed(wait);
    return inner.send(r);
  }
}
