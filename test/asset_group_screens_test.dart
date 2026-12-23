import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/holdings_import_screen.dart';
import 'package:rebalancing_app/screens/item_form_screen.dart';
import 'package:rebalancing_app/services/holdings_scan.dart';
import 'package:rebalancing_app/services/stock_search_service.dart';
import 'package:rebalancing_app/screens/organize_items_screen.dart';
import 'package:rebalancing_app/screens/portfolio_detail_screen.dart';
import 'package:rebalancing_app/screens/portfolio_graph_screen.dart';
import 'package:rebalancing_app/screens/portfolio_list_screen.dart';
import 'package:rebalancing_app/screens/portfolio_rebalance_screen.dart';
import 'package:rebalancing_app/screens/rebalance_proposal_screen.dart';
import 'package:rebalancing_app/screens/rebalance_tab_screen.dart';
import 'package:rebalancing_app/screens/target_weights_screen.dart';
import 'package:rebalancing_app/widgets/word_text.dart';

import 'fixtures/pension.dart';

/// 자산군 묶기 화면 — 시안 예시(연금저축)로 그린다.
///
/// 좁은 폰(320dp) · 큰 글자(1.3배)에서도 넘치지 않는지 함께 본다 — 사용자의
/// 폰 글자는 에뮬레이터보다 크다.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'locale': 'ko'}));

  Future<PortfolioProvider> pump(
    WidgetTester tester,
    Widget Function(String groupId) home, {
    Size size = const Size(390, 900),
    double scale = 1.0,
    bool grouped = true,
    double threshold = 5,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final provider = PortfolioProvider();
    final pf = pensionFixture(grouped: grouped, threshold: threshold);
    await tester.runAsync(() => provider.addPortfolio(pf));
    final bondsId = grouped
        ? pf.groups.firstWhere((g) => g.name == '채권').id
        : '';
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: provider),
          ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
        ],
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home(bondsId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return provider;
  }

  /// 아무 포트나 그린다 — [pump]은 시안 예시(연금저축)만 그린다.
  Future<PortfolioProvider> pumpPf(WidgetTester t, Portfolio pf, Widget home,
      {Size size = const Size(390, 1600), double scale = 1.0}) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = size;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final provider = PortfolioProvider();
    await t.runAsync(() => provider.addPortfolio(pf));
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: provider),
        ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
      ],
      child: MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    ));
    await t.pumpAndSettle();
    return provider;
  }

  /// 두 줄까지 쓰는 종목 이름 — 글자 사이에 이음 문자가 들어가서 `find.text`로는
  /// 못 찾는다.
  Finder named(String name) => find
      .byWidgetPredicate((w) => w is WordText && w.text == name, description: name);

  PortfolioItem even(String id, double target) => PortfolioItem(
      id: id,
      name: '종목$id',
      ticker: id,
      market: 'KR',
      targetWeight: target,
      shares: 10,
      currentPrice: 10000,
      avgPrice: 10000,
      previousClose: 10000);

  /// 목표가 10%씩 똑같은 10종목 중 [n]개를 묶고, 그 묶음 안 비중을 연다.
  Future<PortfolioProvider> pumpEven(WidgetTester t, int n) {
    final pf = Portfolio(
        id: 'p', name: 'ISA', items: [for (var i = 0; i < 10; i++) even('$i', 10)]);
    final g = pf.createGroup('주식', [for (var i = 0; i < n; i++) '$i']);
    return pumpPf(t, pf, TargetWeightsScreen(portfolioId: 'p', groupId: g.id));
  }

  group('리밸런싱 화면 트리', () {
    for (final (size, scale) in [
      (const Size(390, 1600), 1.0),
      (const Size(320, 1600), 1.3),
    ]) {
      testWidgets('${size.width.toInt()}dp × $scale — 넘치지 않는다', (t) async {
        await pump(t, (_) => const PortfolioRebalanceScreen(portfolioId: 'p'),
            size: size, scale: scale);
        expect(t.takeException(), isNull);

        // 머리글 — 허용 폭 대비 가장 벗어난 줄
        expect(find.text('조정 필요'), findsOneWidget);
        expect(find.text('+11.9%p'), findsWidgets);
        expect(find.text('채권 안 최대 편차'), findsOneWidget);
        expect(
            find.text(
                WordText.join('TIGER 미국채10년선물이 채권 안 목표보다 많습니다')),
            findsOneWidget);

        // 묶음별 비중 — 채권은 안에서 벗어나 저절로 펼쳐져 있다
        expect(find.text('묶음별 비중'), findsOneWidget);
        expect(find.text('안에서 벗어남'), findsWidgets);
        expect(find.text('채권 안 비중'), findsOneWidget);
        expect(find.text('주식 안 비중'), findsNothing, reason: '주식은 접혀 있다');
      });
    }

    testWidgets('묶음 줄을 누르면 펼치고 접는다', (t) async {
      await pump(t, (_) => const PortfolioRebalanceScreen(portfolioId: 'p'),
          size: const Size(390, 1400));
      await t.tap(find.text('주식 · 2종목'));
      await t.pumpAndSettle();
      expect(find.text('주식 안 비중'), findsOneWidget);
      expect(find.text('63.1%'), findsOneWidget, reason: 'S&P 주식 안 비중');

      await t.tap(find.text('채권 · 3종목'));
      await t.pumpAndSettle();
      expect(find.text('채권 안 비중'), findsNothing);
    });
  });

  // 「채권 안 +11.9%p」 옆에 포트의 ±5%p를 적었더니, +6%p인데 「유지」로 나오는
  // 까닭을 알 수 없었다 — 그 숫자를 판정한 것은 채권의 ±10%p다 (2026-12-24)
  group('편차 옆에는 그 편차를 판정한 허용 폭', () {
    testWidgets('리밸런싱 화면 — 누르면 그 묶음 안 비중이 열린다', (t) async {
      await pump(t, (_) => const PortfolioRebalanceScreen(portfolioId: 'p'),
          size: const Size(390, 1600));
      expect(find.text('채권 안 최대 편차'), findsOneWidget);
      expect(find.text('허용 ±5%p'), findsNothing);
      await t.tap(find.text('허용 ±10%p').first); // 머리글이 먼저, 채권 안 표가 뒤
      await t.pumpAndSettle();
      final opened =
          t.widget<TargetWeightsScreen>(find.byType(TargetWeightsScreen));
      expect(opened.groupId, isNotNull);
      expect(find.text('채권 안 비중'), findsOneWidget);
    });

    testWidgets('리밸런싱 화면 — 묶지 않았으면 포트의 허용 폭 · 전체 목표', (t) async {
      await pump(t, (_) => const PortfolioRebalanceScreen(portfolioId: 'p'),
          size: const Size(390, 1600), grouped: false);
      await t.tap(find.text('허용 ±5%p'));
      await t.pumpAndSettle();
      expect(
          t
              .widget<TargetWeightsScreen>(find.byType(TargetWeightsScreen))
              .groupId,
          isNull);
    });

    testWidgets('리밸런싱 탭 카드', (t) async {
      await pumpPf(t, pensionFixture(), const Scaffold(body: RebalanceTabScreen()));
      expect(find.text('채권 안 +11.9%p'), findsOneWidget);
      expect(find.text('허용 ±10%p'), findsOneWidget);
      expect(find.text('허용 ±5%p'), findsNothing);
    });

    testWidgets('리밸런싱 탭 카드 — 묶지 않았으면 포트의 허용 폭', (t) async {
      await pumpPf(t, pensionFixture(grouped: false),
          const Scaffold(body: RebalanceTabScreen()));
      expect(find.text('허용 ±5%p'), findsOneWidget);
    });
  });

  // 묶음 이름은 10자까지다. 좁은 폰 · 큰 글자에서 편차가 카드를 넘치거나
  // 「…」 뒤로 사라졌다 — 이 카드들은 그 숫자를 보려고 있다.
  group('묶음 이름이 가장 길어도 편차가 보인다', () {
    Future<void> pumpTab(WidgetTester t, Portfolio pf, Widget home,
        double width, double scale) async {
      t.view.devicePixelRatio = 1.0;
      t.view.physicalSize = Size(width, 1800);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      pf.lastUpdated = DateTime.now().millisecondsSinceEpoch;
      final provider = PortfolioProvider();
      await t.runAsync(() => provider.addPortfolio(pf));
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: home),
        ),
      ));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
    }

    /// 화면에서 찾은 글이 모두 「…」 없이 다 보이는지.
    void expectWhole(WidgetTester t, Finder f, String reason) {
      expect(f, findsWidgets);
      for (final e in f.evaluate()) {
        final p = find
            .descendant(
                of: find.byWidget(e.widget), matching: find.byType(RichText))
            .evaluate()
            .first
            .renderObject! as RenderParagraph;
        expect(p.didExceedMaxLines, isFalse, reason: reason);
        expect(p.size.width, greaterThan(0));
      }
    }

    // 시험용 글꼴은 숫자 · 영문 폭이 실제의 두 배 가까이다. 첫 화면은 폭을 더
    // 줄이면 이 카드와 상관없는 로고 · 금액 줄부터 넘쳐서 390dp로 본다.
    for (final (name, home, width, scale) in [
      ('자산 첫 화면', const PortfolioListScreen() as Widget, 390.0, 1.0),
      ('리밸런싱 탭', const RebalanceTabScreen() as Widget, 320.0, 1.3),
    ]) {
      testWidgets('$name · ${width.toInt()}dp × $scale', (t) async {
        final pf = pensionFixture();
        for (final g in pf.groups) {
          g.name = g.name == '채권' ? '국내외장기채권묶음형' : '해외주식성장테마주식';
          expect(g.name.length, ItemGroup.maxNameLength);
        }
        await pumpTab(t, pf, home, width, scale);

        expect(t.takeException(), isNull, reason: '카드를 넘쳤다');
        expectWhole(
            t, find.textContaining('+11.9%p'), '편차가 「…」로 잘렸다');
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      });
    }

    // 360dp · 1.15배 폰에서 「1종목 · 채권 …  +11.9%p」로 앞이 잘렸다 — 조금
    // 모자란 것은 글자를 줄여서 다 보인다 (2026-12-24)
    testWidgets('보통 이름이면 앞의 「1종목 · 채권 안」도 다 보인다', (t) async {
      await pumpTab(
          t, pensionFixture(), const PortfolioListScreen(), 430, 1.0);
      expect(t.takeException(), isNull);
      expectWhole(t, find.text('1종목 · 채권 안'), '앞이 「…」로 잘렸다');
      expectWhole(t, find.textContaining('+11.9%p'), '편차가 잘렸다');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  });

  // 들여 쓴 줄은 이름 칸이 좁아 「TIGER 미…」가 됐다 — TIGER가 여럿이면 어느
  // ETF인지 알 수 없다 (2026-12-24)
  testWidgets('포트 화면 — 묶음 안 종목 이름이 잘리지 않는다', (t) async {
    await pumpPf(t, pensionFixture(),
        const PortfolioDetailScreen(portfolioId: 'p'),
        // 시험용 글꼴은 금액 폭이 실제의 두 배 가까이라, 실제 360dp 폰의
        // 이름 칸만큼 남는 폭이다 — 한 줄로는 안 들어가고 두 줄이면 들어간다
        size: const Size(480, 1800));
    t.takeException();
    await t.tap(find.text('채권'));
    await t.pumpAndSettle();
    t.takeException();
    for (final name in ['TIGER 미국채10년선물', 'KOSEF 국고채10년', 'ACE KRX금현물']) {
      final p = t.renderObject<RenderParagraph>(find.descendant(
          of: named(name), matching: find.byType(RichText)));
      expect(p.didExceedMaxLines, isFalse, reason: name);
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  group('목표 비중 화면', () {
    testWidgets('전체 — 묶음과 묶지 않은 종목, 합 100', (t) async {
      await pump(t, (_) => const TargetWeightsScreen(portfolioId: 'p'),
          size: const Size(320, 1400), scale: 1.3);
      expect(t.takeException(), isNull);
      expect(find.text('주식 · 2종목'), findsOneWidget);
      expect(find.text('채권 · 3종목'), findsOneWidget);
      expect(named('ACE KRX금현물'), findsOneWidget);
      expect(named('TIGER 미국채10년선물'), findsNothing,
          reason: '묶음 안 종목은 묶음 화면에서 고친다');
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('묶음 안 — 고치면 전체 목표가 따라 바뀌고, 저장하면 종목 목표가 난다',
        (t) async {
      final provider = await pump(
          t, (id) => TargetWeightsScreen(portfolioId: 'p', groupId: id),
          size: const Size(320, 1400), scale: 1.3);
      expect(t.takeException(), isNull);
      expect(find.text('채권 안 비중'), findsOneWidget);
      expect(find.textContaining('전체 목표 16.0%'), findsNWidgets(2));

      // 미국채 40 → 30, 국채 40 → 50
      await t.enterText(find.byType(TextField).at(0), '30');
      await t.enterText(find.byType(TextField).at(1), '50');
      await t.pump();
      expect(find.textContaining('전체 목표 12.0%'), findsOneWidget);
      expect(find.textContaining('전체 목표 20.0%'), findsOneWidget);

      await t.tap(find.text('저장'));
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pumpAndSettle();
      final pf = provider.getPortfolio('p')!;
      double target(String id) =>
          pf.items.firstWhere((i) => i.id == id).targetWeight;
      expect(target('ust'), closeTo(12, 1e-9));
      expect(target('ktb'), closeTo(20, 1e-9));
      expect(pf.weightSum, closeTo(100, 1e-9));
    });

    // 비중이 같은 종목 셋을 묶으면 묶음 안 비중이 33.3333…%라 칸에는 33.33이
    // 셋 적힌다. 적힌 숫자를 더하면 99.99% — 아무것도 안 고쳤는데 저장이 막혔다.
    for (final n in [3, 6, 7, 9]) {
      testWidgets('묶음 안 — 똑같은 비중 $n종목도 손대지 않은 채 저장된다', (t) async {
        final provider = await pumpEven(t, n);
        expect(find.text('100%'), findsOneWidget, reason: '합계');
        expect(t.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
            isNotNull,
            reason: '저장이 눌려야 한다');

        // 허용 편차만 고쳐 저장 — 비중은 한 톨도 안 바뀐다
        final before = [
          for (final i in provider.getPortfolio('p')!.items) i.targetWeight
        ];
        await t.enterText(find.byType(TextField).last, '7');
        await t.pump();
        await t.tap(find.text('저장'));
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pumpAndSettle();
        final pf = provider.getPortfolio('p')!;
        expect(pf.groups.single.threshold, 7);
        for (final (i, item) in pf.items.indexed) {
          expect(item.targetWeight, closeTo(before[i], 1e-9));
        }
      });
    }

    testWidgets('묶음 안 — 하나라도 고치면 보이는 숫자의 합으로 센다', (t) async {
      await pumpEven(t, 3);
      // 33.33 · 33.33 · 33.33 → 첫 칸을 33.3으로: 합 99.96 (원래 값이 아니라)
      await t.enterText(find.byType(TextField).at(0), '33.3');
      await t.pump();
      expect(find.text('99.96%'), findsOneWidget);
      expect(t.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNull);

      // 34로 고치면 100.66, 33.34로 고치면 100 — 저장된다
      await t.enterText(find.byType(TextField).at(0), '33.34');
      await t.pump();
      expect(find.text('100%'), findsOneWidget);
      expect(t.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNotNull);
    });
  });

  group('종목 정리', () {
    testWidgets('묶음 · 묶지 않음 구역, 고르면 아래에 묶기 버튼', (t) async {
      final provider = await pump(
          t,
          (_) => OrganizeItemsScreen(
              portfolioId: 'p', onEdit: (_, __) {}, onDelete: (_, __) {}),
          size: const Size(320, 1600),
          scale: 1.3);
      expect(t.takeException(), isNull);
      expect(find.text('묶지 않음 · 1종목'), findsOneWidget);
      expect(find.text('새 묶음 만들기'), findsNothing);

      await t.tap(named('ACE KRX금현물'));
      await t.pumpAndSettle();
      expect(find.text('1종목 선택'), findsOneWidget);
      expect(find.text('새 묶음 만들기'), findsOneWidget);
      expect(find.text('묶음으로 옮기기'), findsOneWidget);
      expect(t.takeException(), isNull);

      // 채권으로 옮긴다 — 종목 목표는 그대로
      await t.tap(find.text('묶음으로 옮기기'));
      await t.pumpAndSettle();
      await t.tap(find.text('채권').last);
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pumpAndSettle();
      final pf = provider.getPortfolio('p')!;
      final gold = pf.items.firstWhere((i) => i.id == 'gold');
      expect(pf.groupOf(gold)?.name, '채권');
      expect(gold.targetWeight, closeTo(10, 1e-9));
      expect(pf.groupOf(gold)!.targetWeight, closeTo(50, 1e-9));

      expect(find.text('「채권」으로 옮겼어요 · 목표 비중은 그대로예요'),
          findsOneWidget,
          reason: '받침이 있으면 「으로」');
    });

    testWidgets('이름이 길면 두 줄로 다 보인다', (t) async {
      await pump(
          t,
          (_) => OrganizeItemsScreen(
              portfolioId: 'p', onEdit: (_, __) {}, onDelete: (_, __) {}),
          size: const Size(360, 1600));
      expect(t.takeException(), isNull);
      final p = t.renderObject<RenderParagraph>(find.descendant(
          of: named('TIGER 미국채10년선물'), matching: find.byType(RichText)));
      expect(p.didExceedMaxLines, isFalse);
      expect(p.size.height, greaterThan(20), reason: '한 줄에 다 들어가면 시험이 못 잡는다');
    });

    // 시트는 원래 화면의 9/16까지만 자란다 — 묶음이 여럿이면 아래가 잘려
    // 마지막 묶음을 누를 수 없었다.
    for (final (size, scale) in [
      (const Size(411, 914), 1.0),
      (const Size(360, 640), 1.0),
      (const Size(320, 640), 1.3),
    ]) {
      testWidgets(
          '${size.width.toInt()}×${size.height.toInt()} × $scale — '
          '묶음이 12개여도 마지막 묶음으로 옮길 수 있다', (t) async {
        const n = 12;
        final pf = Portfolio(id: 'p', name: 'ISA', items: [
          for (var i = 0; i <= n; i++) even('$i', 100 / (n + 1)),
        ]);
        for (var i = 0; i < n; i++) {
          pf.createGroup('묶음$i', ['$i']);
        }
        final provider = await pumpPf(
            t,
            pf,
            OrganizeItemsScreen(
                portfolioId: 'p', onEdit: (_, __) {}, onDelete: (_, __) {}),
            size: size,
            scale: scale);
        await t.dragUntilVisible(named('종목$n'),
            find.byType(CustomScrollView), const Offset(0, -150));
        await t.pumpAndSettle();
        await t.tap(named('종목$n'));
        await t.pumpAndSettle();
        await t.tap(find.text('묶음으로 옮기기'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        final last = find.descendant(
            of: find.byType(BottomSheet), matching: find.text('묶음${n - 1}'));
        await t.ensureVisible(last);
        await t.pumpAndSettle();
        await t.tap(last);
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pumpAndSettle();
        final after = provider.getPortfolio('p')!;
        expect(after.groupOf(after.items.firstWhere((i) => i.id == '$n'))?.name,
            '묶음${n - 1}');
      });
    }
  });

  group('조정 제안', () {
    for (final (size, scale) in [
      (const Size(390, 2000), 1.0),
      (const Size(320, 2400), 1.3),
    ]) {
      testWidgets('${size.width.toInt()}dp × $scale — 묶음 머리줄 · 두 줄 결론',
          (t) async {
        await pump(t, (_) => const RebalanceProposalScreen(portfolioId: 'p'),
            size: size, scale: scale);
        expect(t.takeException(), isNull);

        // 결론 — 묶음 줄과 채권 안 줄 (시안 숫자)
        expect(find.text('조정 후 최대 편차'), findsOneWidget);
        expect(find.text('모두 허용 안'), findsOneWidget);
        expect(find.text('묶음'), findsOneWidget);
        expect(find.text('+2.46%p  →  −0.03%p'), findsOneWidget);
        expect(find.text('채권 안'), findsOneWidget);
        expect(find.text('+11.9%p  →  −0.2%p'), findsOneWidget);
        expect(find.text('허용 ±5%p'), findsOneWidget);
        expect(find.text('허용 ±10%p'), findsOneWidget);
        expect(find.text('6건을 모두 주문했을 때'), findsOneWidget);

        // 묶음 머리줄 · 묶음 안 종목은 묶음 안 비중
        expect(find.text('주식 · 2건 · 52.46% → 49.97%'), findsOneWidget);
        expect(find.text('채권 · 3건 · 37.84% → 40.01%'), findsOneWidget);
        expect(find.text('63.1% → 60.1%'), findsOneWidget);
        expect(find.text('36.9% → 39.9%'), findsOneWidget);
        expect(find.text('51.9% → 40.0%'), findsOneWidget);
        expect(find.text('32.0% → 40.1%'), findsOneWidget);
        expect(find.text('16.1% → 19.8%'), findsOneWidget);
        // 묶지 않은 금은 전체 비중
        expect(find.text('9.70% → 10.00%'), findsOneWidget);
        expect(find.text('묶음 체크를 끄면 그 묶음이 통째로 빠집니다.'),
            findsOneWidget);

        // 순서 — 묶음(주식 · 채권) 다음 묶지 않은 금
        final y = [
          find.text('주식 · 2건 · 52.46% → 49.97%'),
          named('TIGER 미국S&P500'),
          find.text('채권 · 3건 · 37.84% → 40.01%'),
          named('TIGER 미국채10년선물'),
          named('ACE KRX금현물'),
        ].map((f) => t.getTopLeft(f).dy).toList();
        for (var i = 1; i < y.length; i++) {
          expect(y[i], greaterThan(y[i - 1]), reason: '$i번째 줄 순서');
        }
      });
    }

    // 시험 글꼴은 글자마다 1em이라 실제보다 넓다 — 한 줄에 다 들어가는 폭에서
    // 본다(실기기 411dp는 한 줄로 들어간다).
    testWidgets('결론 두 줄의 허용 폭은 오른쪽 끝에 맞춘다', (t) async {
      const width = 640.0;
      await pump(t, (_) => const RebalanceProposalScreen(portfolioId: 'p'),
          size: const Size(width, 2000));
      // 한 줄에 들어갔는지 — 숫자와 허용 폭이 같은 높이
      final num5 = t.getCenter(find.text('+2.46%p  →  −0.03%p')).dy;
      final tol5 = t.getCenter(find.text('허용 ±5%p')).dy;
      expect(tol5, closeTo(num5, 4));
      // 두 줄의 허용 폭 끝이 같고, 카드 오른쪽 끝에 붙는다. 예전에는
      // Column 안의 Wrap이 제 내용 폭으로 줄어 숫자 바로 옆에 붙었다.
      final right5 = t.getTopRight(find.text('허용 ±5%p')).dx;
      final right10 = t.getTopRight(find.text('허용 ±10%p')).dx;
      expect(right5, closeTo(right10, 0.5));
      expect(right5, greaterThan(width - 60));
    });

    testWidgets('주식 · 금을 끄면 채권 안에서만 맞춘다', (t) async {
      await pump(t, (_) => const RebalanceProposalScreen(portfolioId: 'p'),
          size: const Size(390, 2000));

      await t.tap(find.bySemanticsLabel('주식 묶음 전체'));
      await t.pumpAndSettle();
      final goldRow = find
          .ancestor(of: named('ACE KRX금현물'), matching: find.byType(Container))
          .first;
      await t.tap(find.descendant(
          of: goldRow, matching: find.byIcon(Icons.check_circle)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      // 주식 · 금은 그대로, 채권만 거래
      expect(find.text('함께 실행할 3건'), findsOneWidget);
      expect(find.textContaining('주식 · 0건'), findsOneWidget);
      expect(find.text('63.1% 그대로 · +3.1%p'), findsOneWidget);
      expect(find.text('9.70% 그대로 · −0.30%p'), findsOneWidget);
      // 채권 안은 목표(40 · 40 · 20) 가까이로
      expect(find.textContaining('+11.9%p  →  '), findsOneWidget);
      expect(find.text('모두 허용 안'), findsOneWidget);
    });

    testWidgets('묶음이 없으면 예전 그대로 — 한 줄 결론 · 머리줄 없음', (t) async {
      await pump(t, (_) => const RebalanceProposalScreen(portfolioId: 'p'),
          size: const Size(390, 2000), grouped: false, threshold: 3);
      expect(t.takeException(), isNull);

      expect(find.text('조정 후 최대 편차'), findsOneWidget);
      expect(find.text('허용 ±3%p'), findsOneWidget);
      expect(find.text('허용 안'), findsOneWidget);
      expect(find.text('−3.91%p'), findsOneWidget);
      expect(find.text('묶음'), findsNothing);
      expect(find.textContaining('묶음 체크'), findsNothing);
      expect(find.textContaining(' · 2건 · '), findsNothing);
      // 종목 줄은 전체 비중(두 자리)
      expect(find.text('9.70% → 10.00%'), findsOneWidget);

      // 하나 빼도 「뺀 몫」 고르기가 묶음 판정으로 돈다
      final goldRow = find
          .ancestor(of: named('ACE KRX금현물'), matching: find.byType(Container))
          .first;
      await t.tap(find.descendant(
          of: goldRow, matching: find.byIcon(Icons.check_circle)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('9.70% 그대로 · −0.30%p'), findsOneWidget);
    });

    testWidgets('묶음이 없어도 320dp × 1.3에서 넘치지 않는다', (t) async {
      await pump(t, (_) => const RebalanceProposalScreen(portfolioId: 'p'),
          size: const Size(320, 2400), scale: 1.3,
          grouped: false, threshold: 3);
      expect(t.takeException(), isNull);
      expect(find.text('−3.91%p'), findsOneWidget);
    });
  });

  group('종목 추가', () {
    test('묶음에 넣으면 종목 목표는 그대로, 묶음 목표가 늘어난다', () async {
      final provider = PortfolioProvider();
      await provider.addPortfolio(pensionFixture());
      final pf = provider.getPortfolio('p')!;
      final bonds = pf.groups.firstWhere((g) => g.name == '채권');

      await provider.addItem(
          'p', PortfolioItem(id: 'tlt', name: '미국장기채', targetWeight: 5),
          groupId: bonds.id);
      final tlt = pf.items.firstWhere((i) => i.id == 'tlt');
      expect(tlt.targetWeight, closeTo(5, 1e-9));
      expect(pf.groupOf(tlt)!.id, bonds.id);
      expect(bonds.targetWeight, closeTo(45, 1e-9));
      // 다른 채권 종목의 실제 목표도 그대로
      expect(pf.items.firstWhere((i) => i.id == 'ust').targetWeight,
          closeTo(16, 1e-9));

      await provider.addItem(
          'p', PortfolioItem(id: 'reit', name: '리츠', targetWeight: 0),
          newGroupName: '대체');
      final reit = pf.items.firstWhere((i) => i.id == 'reit');
      expect(pf.groupOf(reit)!.name, '대체');
      expect(reit.targetWeight, 0);
    });

    Future<List<Object>> form(WidgetTester t, {required bool withGroups}) async {
      final calls = <Object>[];
      final pf = pensionFixture();
      t.view.devicePixelRatio = 1.0;
      t.view.physicalSize = const Size(320, 900);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ItemFormScreen(
                              preset: PortfolioItem(
                                  id: 'n',
                                  name: 'KODEX 미국나스닥100',
                                  ticker: '379810',
                                  currentPrice: 18250),
                              groups: withGroups ? pf.groups : const [],
                              groupSizes: {
                                for (final g in pf.groups)
                                  g.id: pf.membersOf(g.id).length
                              },
                              onSave: calls.add,
                              onSaveToGroup: (item, pick) =>
                                  calls.add(pick),
                            ))),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('열기'));
      await t.pumpAndSettle();
      return calls;
    }

    testWidgets('묶음을 쓰면 「묶음」 줄 → 시트에서 고른 묶음으로 저장', (t) async {
      final calls = await form(t, withGroups: true);
      expect(t.takeException(), isNull);
      expect(find.text('묶지 않음'), findsOneWidget);

      await t.tap(find.text('묶지 않음'));
      await t.pumpAndSettle();
      expect(find.text('어느 묶음에 넣을까요?'), findsOneWidget);
      expect(find.text('나중에 「종목 정리」에서 바꿀 수 있습니다'), findsOneWidget);
      expect(find.text('채권 · 3종목'), findsOneWidget);
      expect(find.text('새 묶음 만들기'), findsOneWidget);
      expect(t.takeException(), isNull);

      await t.tap(find.text('채권 · 3종목'));
      await t.pumpAndSettle();
      expect(find.text('채권'), findsOneWidget);

      await t.tap(find.text('추가'));
      await t.pumpAndSettle();
      expect(calls, hasLength(1));
      final pick = calls.single as GroupPick;
      expect(pick.groupId, isNotNull);
      expect(pick.newName, isNull);
    });

    testWidgets('묶음을 안 쓰면 폼은 예전 그대로', (t) async {
      final calls = await form(t, withGroups: false);
      expect(find.text('묶지 않음'), findsNothing);
      await t.tap(find.text('추가'));
      await t.pumpAndSettle();
      expect(calls.single, isA<PortfolioItem>());
    });

    // 잔고 캡처 불러오기 — 글자 읽기는 기기에서만 돌아서 읽힌 줄을 바로 준다
    HoldingRow scanned(String name, String ticker) => HoldingRow(
          ScannedHolding(
              name: name,
              qty: 10,
              avgPrice: 9000,
              currentPrice: 10000,
              value: 100000),
          StockLookup(NameMatch.exact,
              stock: StockSearchResult(ticker: ticker, name: name, market: 'KR')),
          null,
          live: {ticker: 10000},
        );

    for (final (size, scale) in [
      (const Size(390, 900), 1.0),
      (const Size(320, 900), 1.3),
    ]) {
      testWidgets(
          '캡처 불러오기 ${size.width.toInt()}dp × $scale — 새 종목마다 묶음을 고른다',
          (t) async {
        int? added;
        final provider = await pump(
          t,
          (_) => Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    added = await Navigator.push<int>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => HoldingsImportScreen(
                                  portfolioId: 'p',
                                  debugRows: [
                                    scanned('ACE 미국30년국채', '476760'),
                                    scanned('KODEX 코스닥150', '229200'),
                                  ],
                                )));
                  },
                  child: const Text('열기'),
                ),
              ),
            ),
          ),
          size: size,
          scale: scale,
        );
        await t.tap(find.text('열기'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.text('묶음: 묶지 않음 ›'), findsNWidgets(2));

        // 첫 줄만 채권에 넣는다
        await t.tap(find.text('묶음: 묶지 않음 ›').first);
        await t.pumpAndSettle();
        expect(find.text('어느 묶음에 넣을까요?'), findsOneWidget);
        // 캡처에서는 새 묶음을 만들지 않는다 — 종목 정리에서
        expect(find.text('새 묶음 만들기'), findsNothing);
        await t.tap(find.text('채권 · 3종목'));
        await t.pumpAndSettle();
        expect(find.text('묶음: 채권 ›'), findsOneWidget);
        expect(find.text('묶음: 묶지 않음 ›'), findsOneWidget);
        expect(t.takeException(), isNull);

        await t.runAsync(() async {
          await t.tap(find.text('2개 종목 추가'));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await t.pumpAndSettle();
        expect(added, 2);

        final pf = provider.getPortfolio('p')!;
        final tlt = pf.items.firstWhere((i) => i.name == 'ACE 미국30년국채');
        final kosdaq = pf.items.firstWhere((i) => i.name == 'KODEX 코스닥150');
        expect(pf.groupOf(tlt)?.name, '채권');
        expect(pf.groupOf(kosdaq), isNull);
        // 목표 0%로 들어가므로 묶음 목표는 그대로
        expect(pf.groups.firstWhere((g) => g.name == '채권').targetWeight,
            closeTo(40, 1e-9));
      });
    }
  });

  group('도넛', () {
    testWidgets('묶음이 있으면 묶음 조각 · 범례에 종목을 들여 쓴다', (t) async {
      await pump(t, (_) => const PortfolioGraphScreen(portfolioId: 'p'),
          size: const Size(390, 1400));
      expect(t.takeException(), isNull);

      // 범례 — 묶음 50 · 40, 묶지 않은 금 10, 묶음 아래 종목(전체 대비)
      expect(find.text('주식'), findsOneWidget);
      expect(find.text('50.0%'), findsOneWidget);
      expect(find.text('채권'), findsOneWidget);
      expect(find.text('40.0%'), findsOneWidget);
      expect(find.text('ACE KRX금현물'), findsOneWidget);
      expect(find.text('TIGER 미국S&P500'), findsOneWidget);
      expect(find.text('30.0%'), findsOneWidget);
      // 그림이 읽히는 문장도 묶음 단위
      expect(
          find.bySemanticsLabel(RegExp('주식 50.0%, 채권 40.0%, ACE KRX금현물 10.0%')),
          findsOneWidget);
    });

    testWidgets('묶음이 없으면 예전처럼 종목 조각', (t) async {
      await pump(t, (_) => const PortfolioGraphScreen(portfolioId: 'p'),
          size: const Size(390, 1400), grouped: false);
      expect(t.takeException(), isNull);
      expect(find.text('주식'), findsNothing);
      expect(find.text('TIGER 미국S&P500'), findsOneWidget);
      expect(find.text('30.0%'), findsOneWidget);
    });
  });
}
