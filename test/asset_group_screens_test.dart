import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/screens/organize_items_screen.dart';
import 'package:rebalancing_app/screens/portfolio_rebalance_screen.dart';
import 'package:rebalancing_app/screens/target_weights_screen.dart';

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
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final provider = PortfolioProvider();
    final pf = pensionFixture();
    await tester.runAsync(() => provider.addPortfolio(pf));
    final bondsId = pf.groups.firstWhere((g) => g.name == '채권').id;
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
        expect(find.text('TIGER 미국채10년선물이 채권 안 목표보다 많습니다'),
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

  group('목표 비중 화면', () {
    testWidgets('전체 — 묶음과 묶지 않은 종목, 합 100', (t) async {
      await pump(t, (_) => const TargetWeightsScreen(portfolioId: 'p'),
          size: const Size(320, 1400), scale: 1.3);
      expect(t.takeException(), isNull);
      expect(find.text('주식 · 2종목'), findsOneWidget);
      expect(find.text('채권 · 3종목'), findsOneWidget);
      expect(find.text('ACE KRX금현물'), findsOneWidget);
      expect(find.text('TIGER 미국채10년선물'), findsNothing,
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

      await t.tap(find.text('ACE KRX금현물'));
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
    });
  });
}
