import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/rebalance_proposal_screen.dart';
import 'package:rebalancing_app/utils/money_format.dart';
import 'package:rebalancing_app/utils/rebalancer.dart';
import 'package:rebalancing_app/widgets/money_line.dart';

/// 조정 제안 예수금 칸 — 가진 돈으로 사는 주문에 「더 필요」가 뜨지 않는다.
///
/// 1.5.0까지는 매도 − 매수만 더해서, 300만 원을 넣고 296만 원어치를 사는데
/// 빨간 「더 필요 ₩2,966,205」가 나왔다. 수량은 맞았고 이 칸만 틀렸다.
/// 예수금 종목에 든 돈으로 살 때도 똑같이 틀렸다(입금 쪽만 고쳤다가 다시 찾음).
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

  // 달러 종목의 매수 대금은 환율을 곱해 원화로 센다 — 1주 $600 × 1,400원.
  testWidgets('달러 종목이 섞이면 — 매수 대금 · 남는 돈이 환율을 곱한 원화다', (t) async {
    final pf = Portfolio(
      id: 'p',
      name: '해외',
      exchangeRate: 1400,
      exchangeAuto: false,
      rebalancingThreshold: 5,
      additionalInvestment: 5000000,
      items: [
        PortfolioItem(id: 'spy', name: 'SPY', ticker: 'SPY', market: 'US',
            targetWeight: 60, shares: 10, currentPrice: 600, avgPrice: 600),
        PortfolioItem(id: 'k200', name: 'KODEX 200', ticker: '069500',
            market: 'KR', targetWeight: 40, shares: 100, currentPrice: 46150,
            avgPrice: 46150),
      ],
    );
    final rb = Rebalancer.calculate(pf)!;
    expect({for (final r in rb.results) r.id: r.delta}, {'spy': 2, 'k200': 57});
    await pump(t, pf);
    expect(t.takeException(), isNull);
    // 2 × 600 × 1,400 + 57 × 46,150 = 1,680,000 + 2,630,550
    expect(find.text('+₩5,000,000'), findsOneWidget);
    expect(find.text('매수 대금 2건'), findsOneWidget);
    expect(find.text('−₩4,310,550'), findsOneWidget);
    expect(find.text('남는 돈'), findsOneWidget);
    expect(find.text('₩689,450'), findsOneWidget);
    expect(find.text('더 필요'), findsNothing);
  });

  // ── 예수금 종목에 든 돈으로 살 때 ──

  /// 주식 50 · 국고채 30 · 금 10 · 예수금 10. 예수금은 [cash]원.
  Portfolio withCash(double cash, {double deposit = 0, double cashTarget = 10}) {
    final pf = demo(deposit);
    pf.items.firstWhere((i) => i.id == 'spx').targetWeight = 40 - cashTarget;
    pf.items.add(PortfolioItem(
        id: 'cash',
        name: '예수금',
        isCash: true,
        targetWeight: cashTarget,
        shares: cash));
    return pf;
  }

  /// 예수금 칸의 줄들 — 「이름 금액」.
  List<String> ledger(WidgetTester t) => [
        for (final l in t.widgetList<MoneyLine>(find.byType(MoneyLine)))
          '${l.label} ${l.value}',
      ];

  testWidgets('보유 안에서 — 넘친 예수금으로 사면 「예수금에서 나갈 돈」', (t) async {
    // 예수금 1,200만(목표 10%) — 살 돈이 이미 예수금에 있고, 팔 것은 없다
    await pump(t, withCash(12000000));
    expect(t.takeException(), isNull);

    final rows = ledger(t);
    expect(rows.any((r) => r.startsWith('더 필요')), isFalse, reason: '$rows');
    final bought = rows.firstWhere((r) => r.startsWith('매수 대금'));
    final sold = rows.where((r) => r.startsWith('매도 대금'));
    expect(sold, isEmpty, reason: '$rows');
    // 매수 대금 그대로가 예수금에서 나간다
    expect(rows.last,
        '예수금에서 나갈 돈 ${bought.split(' ').last.replaceFirst('−', '')}');
  });

  testWidgets('추가 입금 + 예수금 — 입금액을 쓰고 모자란 만큼만 예수금에서', (t) async {
    final pf = withCash(8000000, deposit: 500000);
    final rb = Rebalancer.calculate(pf)!;
    await pump(t, pf);

    final rows = ledger(t);
    expect(rows.first, '추가 입금 +₩500,000');
    expect(rows.any((r) => r.startsWith('더 필요')), isFalse, reason: '$rows');
    var net = 500000.0;
    for (final r in rb.results.where((r) => !r.isCash)) {
      net -= r.delta * pf.items.firstWhere((i) => i.id == r.id).currentPrice;
    }
    expect(net, lessThan(0), reason: '입금만으로 모자라야 이 시험이 뜻이 있다');
    expect(rows.last, '예수금에서 나갈 돈 ${fmtMoney(-net, 'KRW')}');
  });

  testWidgets('예수금이 목표보다 적으면 남는 돈 — 예수금을 채운다', (t) async {
    await pump(t, withCash(100000, deposit: 3000000));
    final rows = ledger(t);
    expect(rows.last, startsWith('남는 돈'), reason: '$rows');
    expect(rows.any((r) => r.startsWith('예수금에서')), isFalse);
  });

  testWidgets('예수금 몫으로도 모자라면 그때만 「더 필요」', (t) async {
    // 넘친 S&P를 빼고 「예수금에 남김」을 고르면 나머지가 제 목표를 그대로
    // 향해, 없는 돈까지 쓰려는 계획이 된다.
    final pf = withCash(3000000);
    pf.items.firstWhere((i) => i.id == 'spx').shares = 900;
    await pump(t, pf);
    await t.tap(find.byIcon(Icons.check_circle).first);
    await t.pumpAndSettle();
    await t.tap(find.text('예수금에 남김'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    final rows = ledger(t);
    expect(rows.last, startsWith('더 필요'), reason: '$rows');
  });

  testWidgets('비중에서 뺀 예수금은 안 쓴다 — 모자라도 끌어오지 않는다', (t) async {
    final pf = demo(3000000);
    pf.items.add(PortfolioItem(
        id: 'cash', name: '예수금', isCash: true, inWeight: false, shares: 5000000));
    await pump(t, pf);
    final rows = ledger(t);
    expect(rows.last, '남는 돈 ₩33,795', reason: '$rows');
  });

  testWidgets('예수금에서 나갈 돈 — 320dp · 글자 1.3배에서 넘치지 않는다', (t) async {
    await pump(t, withCash(80000000, deposit: 5000000),
        size: const Size(320, 3000), scale: 1.3);
    expect(t.takeException(), isNull);
    expect(find.text('예수금에서 나갈 돈'), findsOneWidget);
  });

  testWidgets('320dp · 글자 1.3배에서 넘치지 않는다', (t) async {
    await pump(t, demo(3000000), size: const Size(320, 2400), scale: 1.3);
    expect(t.takeException(), isNull);
    expect(find.text('추가 입금'), findsOneWidget);
  });
}
