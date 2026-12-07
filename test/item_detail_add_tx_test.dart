import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/item_detail_screen.dart';
import 'package:rebalancing_app/screens/transaction_form_screen.dart';
import 'package:rebalancing_app/widgets/dashed_border_box.dart';
import 'package:rebalancing_app/widgets/list_card.dart';

/// 종목 화면 — 거래 내역 맨 아래의 「+ 거래 추가」 (2026-12-07).
///
/// 포트 화면의 「+ 종목 추가」와 **같은 점선 버튼**이다. 전에는 ⋮ 메뉴
/// 안에만 있었다.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'locale': 'ko'}));

  StockTransaction tx(String id, int day, double qty, double price) =>
      StockTransaction(
          id: id, date: DateTime(2026, 11, day), quantity: qty, price: price);

  // 목표 비중은 0으로 둔다 — 비중 줄은 이 시험과 상관이 없고, 시험용
  // 글꼴은 숫자를 실제보다 훨씬 넓게 그려 그 줄이 넘친다고 나온다.
  PortfolioItem stock() => PortfolioItem(
        id: 'a',
        name: 'TIGER 미국배당다우존스',
        ticker: '458730',
        market: 'KR',
        shares: 850,
        avgPrice: 12739,
        currentPrice: 14840,
        previousClose: 14830,
        transactions: [
          tx('t1', 4, 998, 12712),
          tx('t2', 6, -161, 15145),
          tx('t3', 20, 13, 14505),
        ],
      );

  Future<void> open(WidgetTester tester, PortfolioItem item) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final provider = PortfolioProvider();
    await tester.runAsync(() => provider.addPortfolio(
        Portfolio(id: 'p', name: '연금저축', items: [item])));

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
          home: ItemDetailScreen(portfolioId: 'p', itemId: item.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('거래 내역 목록 바로 아래에 있다', (tester) async {
    await open(tester, stock());

    expect(find.byType(DashedAddButton), findsOneWidget);
    expect(find.text('거래 추가'), findsOneWidget);

    // 첫 ListCard는 요약(평단가·현재가), 마지막이 거래 내역이다
    final list = tester.getRect(find.byType(ListCard).last);
    final button = tester.getRect(find.byType(DashedAddButton));
    expect(button.top - list.bottom, 10,
        reason: '거래 목록 바로 아래, 「종목 추가」와 같은 간격이어야 한다');
    expect(button.width, list.width, reason: '목록과 폭이 같아야 한다');
  });

  testWidgets('누르면 이 종목의 새 거래 입력 화면이 열린다', (tester) async {
    await open(tester, stock());

    await tester.tap(find.byType(DashedAddButton));
    await tester.pumpAndSettle();

    final form =
        tester.widget<TransactionFormScreen>(find.byType(TransactionFormScreen));
    expect(form.item.id, 'a');
    expect(form.portfolio.id, 'p');
    expect(form.transaction, isNull, reason: '고치기가 아니라 새 거래여야 한다');
  });

  testWidgets('거래가 하나도 없어도 있다 — 그때가 제일 필요하다', (tester) async {
    // 수량이 있으면 앱이 「현재 보유」 거래를 하나 만들어 넣는다. 0주로
    // 막 담은 종목이 거래가 없는 상태다.
    await open(tester,
        PortfolioItem(id: 'b', name: 'B', market: 'KR', currentPrice: 1000));

    expect(find.text('거래 내역 없이 현재 보유만 입력한 종목입니다'), findsOneWidget);
    expect(find.byType(DashedAddButton), findsOneWidget);
  });

  testWidgets('예수금에는 없다 — 거래 내역을 쓰지 않는다', (tester) async {
    await open(tester,
        PortfolioItem(id: 'c', name: '예수금', isCash: true, shares: 500000));

    expect(find.byType(DashedAddButton), findsNothing);
  });

  // 폰 글자는 에뮬레이터보다 크다 — 320dp · 1.3배로 본다.
  //
  // 버튼만 따로 띄운다. 화면 전체를 띄우면 시험용 글꼴(숫자·영문을
  // 실제보다 훨씬 넓게 그린다)이 다른 줄을 넘친다고 해서 이 버튼을 못 본다.
  for (final lang in const ['ko', 'en']) {
    testWidgets('좁은 폰 · 큰 글씨에서도 글자가 안 잘린다 ($lang)', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(320, 200);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final label = lookupAppLocalizations(Locale(lang)).addTransaction;
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            // 종목 화면 목록과 같은 좌우 여백
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [DashedAddButton(label: label, onTap: () {})],
          ),
        ),
      ));

      expect(tester.takeException(), isNull);
      final p = tester.renderObject<RenderParagraph>(find.text(label));
      expect(p.didExceedMaxLines, isFalse, reason: '「$label」이 말줄임됐다');
    });
  }
}
