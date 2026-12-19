import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/rebalance_proposal_screen.dart';

/// 조정 제안 예수금 칸 — 「추가 입금으로」에 넣은 돈을 센다.
///
/// 1.5.0까지는 매도 − 매수만 더해서, 300만 원을 넣고 296만 원어치를 사는데
/// 빨간 「더 필요 ₩2,966,205」가 나왔다. 수량은 맞았고 이 칸만 틀렸다.
///
/// 숫자는 블로그 06 화면과 같다 — 연금저축 ₩19,956,690, 2026-12-18 종가.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'locale': 'ko'}));

  Portfolio demo(double deposit) {
    PortfolioItem kr(String id, String name, double target, double shares,
            double price) =>
        PortfolioItem(
            id: id,
            name: name,
            ticker: id,
            market: 'KR',
            targetWeight: target,
            shares: shares,
            currentPrice: price,
            avgPrice: price,
            previousClose: price);
    return Portfolio(
      id: 'p',
      name: '연금저축',
      rebalancingThreshold: 5,
      additionalInvestment: deposit,
      items: [
        kr('spx', 'TIGER 미국S&P500', 40, 383, 23790),
        kr('k200', 'KODEX 200', 20, 56, 80075),
        kr('ktb', 'KIWOOM 국고채10년', 30, 43, 110840),
        kr('gold', 'ACE KRX금현물', 10, 72, 22150),
      ],
    );
  }

  Future<void> pump(WidgetTester t, Portfolio pf,
      {Size size = const Size(390, 2000), double scale = 1.0}) async {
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
        home: const RebalanceProposalScreen(portfolioId: 'p'),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('300만 원 입금 — 넣은 돈을 더해 남는 돈 ₩33,795', (t) async {
    await pump(t, demo(3000000));
    expect(t.takeException(), isNull);

    // 수량: +3 · +1 · +19 · +32 = 71,370 + 80,075 + 2,105,960 + 708,800
    expect(find.text('추가 입금'), findsOneWidget);
    expect(find.text('+₩3,000,000'), findsOneWidget);
    expect(find.text('매수 대금 4건'), findsOneWidget);
    expect(find.text('−₩2,966,205'), findsOneWidget);
    expect(find.text('남는 돈'), findsOneWidget);
    expect(find.text('₩33,795'), findsOneWidget);
    expect(find.text('더 필요'), findsNothing);
  });

  testWidgets('뺄 돈(−50만) — 빼는 돈 줄을 두고 모자라지 않는다', (t) async {
    await pump(t, demo(-500000));
    expect(t.takeException(), isNull);

    expect(find.text('빼는 돈'), findsOneWidget);
    expect(find.text('−₩500,000'), findsOneWidget);
    expect(find.text('매도 대금'), findsOneWidget);
    // 매도 대금 − 매수 대금 − 50만이 내림에서 남는 돈과 같다 → 모자랄 수 없다
    expect(find.text('남는 돈'), findsOneWidget);
    expect(find.text('더 필요'), findsNothing);
  });

  testWidgets('보유 안에서 — 입금 줄이 없다 (예전 그대로)', (t) async {
    // 주식 쪽을 늘려 허용 편차를 넘긴다
    final pf = demo(0);
    pf.items.firstWhere((i) => i.id == 'spx').shares = 500;
    await pump(t, pf);
    expect(t.takeException(), isNull);

    expect(find.text('매도 대금'), findsOneWidget);
    expect(find.text('추가 입금'), findsNothing);
    expect(find.text('빼는 돈'), findsNothing);
  });

  testWidgets('320dp · 글자 1.3배에서 넘치지 않는다', (t) async {
    await pump(t, demo(3000000), size: const Size(320, 2400), scale: 1.3);
    expect(t.takeException(), isNull);
    expect(find.text('추가 입금'), findsOneWidget);
  });
}
