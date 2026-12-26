import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/all_settlement_screen.dart';
import 'package:rebalancing_app/screens/portfolio_settlement_screen.dart';
import 'package:rebalancing_app/services/settlement_service.dart';

import 'settlement_start_price_test.dart' show fakeYahoo;

/// 환율이 바뀌면 **화면이 들고 있던 지난 기간도** 새 환율로 바뀌는지.
///
/// 결산 탭은 앱을 켤 때 만들어져 계속 살아 있다. 새로고침이 환율을 바꾸면
/// 진행 중인 달만 새 환율이 되고 지난달은 옛 환율로 남아, 이번 달 시작과
/// 지난달 마감이 어긋났다 (2026-12-26).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'locale': 'ko', 'main_currency': 'KRW'});
    SettlementService.resetForTest();
  });

  final now = DateTime.now();
  final lastMonth = SettlementService.shiftKey(SettlementPeriod.monthly,
      SettlementService.currentKey(SettlementPeriod.monthly), -1);

  // 달러 100짜리가 날마다 그대로인 시장 — 금액이 환율만 따라간다
  final flat = {
    'U': {
      for (var i = 0; i < 900; i++)
        DateTime(now.year, now.month, now.day - i): 100.0
    }
  };

  Portfolio pf(String currency) => Portfolio(
        id: 'p',
        name: 'p',
        currency: currency,
        exchangeRate: 1300,
        exchangeAuto: false,
        items: [
          PortfolioItem(
            id: 'u',
            name: 'U',
            ticker: 'U',
            market: 'US',
            shares: 10,
            currentPrice: 100,
            createdAt: '2020-01-01',
            transactions: [
              StockTransaction(
                  id: 't',
                  date: DateTime(now.year, now.month - 6, 3),
                  quantity: 10,
                  price: 100)
            ],
          )
        ],
      );

  Future<void> check(WidgetTester t, Portfolio p,
      Widget Function(PortfolioProvider) home) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(411, 2000);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final provider = PortfolioProvider();
    await t.runAsync(() => provider.addPortfolio(p));

    await http.runWithClient(() async {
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
          home: Consumer<PortfolioProvider>(builder: (_, pv, __) => home(pv)),
        ),
      ));
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('마감 평가금액'), findsOneWidget);
      expect(find.text('₩1,300,000'), findsWidgets);

      await provider.updateSettings('p', exchangeRate: 1400);
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('₩1,300,000'), findsNothing);
      // 시작과 마감 두 칸 모두 새 환율
      expect(find.text('₩1,400,000'), findsAtLeastNWidgets(2));
    }, () => fakeYahoo(flat));
    // 남은 쓰기 예약(1초)을 흘려보낸다
    await t.pump(const Duration(seconds: 20));
  }

  testWidgets('전체 결산 — 원화로 보는 달러 계좌', (t) async {
    await check(
        t,
        pf('USD'),
        (pv) => AllSettlementScreen(
            portfolios: pv.portfolios,
            jump: SettlementJump(
                period: SettlementPeriod.monthly, key: lastMonth, nonce: 1)));
  });

  testWidgets('포트 결산 — 미국 종목이 든 원화 계좌', (t) async {
    await check(
        t,
        pf('KRW'),
        (_) => PortfolioSettlementScreen(
            portfolioId: 'p',
            period: SettlementPeriod.monthly,
            initialKey: lastMonth));
  });
}
