import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/screens/portfolio_settlement_screen.dart';
import 'package:rebalancing_app/services/settlement_service.dart';

import 'fixtures/pension.dart';

/// 포트 결산의 「○○ 진행 중 · N일 경과」에 기간 단위가 붙는지.
///
/// 막대 밑 글씨는 칸이 좁아 「12」처럼 단위를 뺀다. 그 글씨를 문장에 그대로
/// 넣어 「12 진행 중 · 23일 경과」가 떴다 (2026-12-23).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'locale': 'ko'}));

  Future<void> pump(WidgetTester t, SettlementPeriod period) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(411, 2600);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final provider = PortfolioProvider();
    await t.runAsync(() => provider.addPortfolio(pensionFixture()));
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: provider),
        ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
        ChangeNotifierProvider(create: (_) => MainCurrencyNotifier()),
      ],
      child: MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PortfolioSettlementScreen(
            portfolioId: 'p',
            period: period,
            initialKey: SettlementService.currentKey(period)),
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 50));
    }
    t.takeException(); // 시험용 글꼴은 실제보다 넓어 다른 줄이 넘친다
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }

  final now = DateTime.now();

  testWidgets('월간 — 「12월 진행 중」', (t) async {
    await pump(t, SettlementPeriod.monthly);
    expect(find.textContaining('${now.month}월 진행 중 · '), findsOneWidget);
    await unmount(t);
  });

  testWidgets('연간 — 「2026년 진행 중」', (t) async {
    await pump(t, SettlementPeriod.yearly);
    expect(find.textContaining('${now.year}년 진행 중 · '), findsOneWidget);
    await unmount(t);
  });
}
