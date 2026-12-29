import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/portfolio_detail_screen.dart';

/// 계좌 화면 맨 위의 **평가금액**.
///
/// 조정 계산의 결과에서 가져오고 있었다. 그 계산은 목표 비중의 합이 100%가
/// 아니면 결과가 없어서, 종목을 하나 지우면 가진 돈이 「—」로 나왔다.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'locale': 'ko'}));

  PortfolioItem stock(String id,
          {double target = 0, double shares = 10, double price = 10000}) =>
      PortfolioItem(
        id: id,
        ticker: id,
        name: '종목 $id',
        market: 'KR',
        targetWeight: target,
        shares: shares,
        currentPrice: price,
        previousClose: price,
        avgPrice: price,
      );

  PortfolioItem cash(double amount, {bool inWeight = true, double target = 0}) =>
      PortfolioItem(
        id: 'cash',
        ticker: 'CASH',
        name: '예수금',
        market: 'KR',
        isCash: true,
        targetWeight: target,
        shares: amount,
        inWeight: inWeight,
      );

  /// 펼친 머리글의 큰 금액. 접힌 머리글의 글자(18)는 따로다.
  Future<String> header(WidgetTester t, List<PortfolioItem> items,
      {double additional = 0}) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(390, 1200);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final pf = Portfolio(
        id: 'p',
        name: 'ISA 계좌',
        currency: 'KRW',
        items: items,
        additionalInvestment: additional);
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
        home: const PortfolioDetailScreen(portfolioId: 'p'),
      ),
    ));
    await t.pumpAndSettle();
    return t
        .widgetList<Text>(find.byType(Text))
        .singleWhere((w) => w.style?.fontSize == 30)
        .data!;
  }

  testWidgets('목표 합이 100%면 가진 돈을 보여 준다', (t) async {
    expect(await header(t, [stock('a', target: 60), stock('b', target: 40)]),
        '₩200,000');
  });

  testWidgets('종목을 지워 목표 합이 60%여도 평가금액이 나온다', (t) async {
    expect(await header(t, [stock('a', target: 60)]), '₩100,000');
  });

  testWidgets('목표를 아직 안 정했어도 평가금액이 나온다', (t) async {
    expect(await header(t, [stock('a'), stock('b')]), '₩200,000');
  });

  testWidgets('넣으려고 적어 둔 추가 입금은 세지 않는다', (t) async {
    expect(
        await header(t, [stock('a', target: 60), stock('b', target: 40)],
            additional: 3000000),
        '₩200,000');
  });

  testWidgets('비중에서 뺀 예수금도 내 돈이다 — 첫 화면의 금액과 같다', (t) async {
    final items = [
      stock('a', target: 60),
      stock('b', target: 40),
      cash(50000, inWeight: false),
    ];
    final total = Portfolio(id: 'x', name: 'x', currency: 'KRW', items: items)
        .totalValue;
    expect(total, 250000);
    expect(await header(t, items), '₩250,000');
  });

  testWidgets('한 종목만 시세가 없으면 아래 줄들을 더한 값이다', (t) async {
    expect(
        await header(t, [stock('a', target: 60), stock('b', target: 40, price: 0)]),
        '₩100,000');
  });

  testWidgets('시세를 하나도 못 받았으면 0원이라고 하지 않는다', (t) async {
    expect(
        await header(t, [
          stock('a', target: 60, price: 0),
          stock('b', target: 40, price: 0),
        ]),
        '—');
  });
}
