import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/avg_cost_calculator_screen.dart';
import 'package:rebalancing_app/screens/item_detail_screen.dart';
import 'package:rebalancing_app/screens/transaction_form_screen.dart';

/// 물타기 · 평단가 계산기 화면 (2026-12-08).
///
/// 숫자는 시안에서 사용자에게 보여 준 예 그대로다 — KODEX 2차전지산업
/// 120주 @ ₩21,350, 현재가 ₩17,080.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'locale': 'ko'}));

  PortfolioItem kodex() => PortfolioItem(
        id: 'k',
        name: 'KODEX 2차전지산업',
        ticker: '305720',
        market: 'KR',
        shares: 120,
        avgPrice: 21350,
        currentPrice: 17080,
        previousClose: 17000,
        transactions: [
          StockTransaction(
              id: 't1', date: DateTime(2026, 3, 2), quantity: 120, price: 21350),
        ],
      );

  PortfolioItem cash() =>
      PortfolioItem(id: 'c', name: '예수금', isCash: true, shares: 500000);

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    List<PortfolioItem>? items,
    Size size = const Size(390, 900),
    double scale = 1.0,
    String lang = 'ko',
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final provider = PortfolioProvider();
    if (items != null) {
      await tester.runAsync(() => provider
          .addPortfolio(Portfolio(id: 'p', name: '위탁', items: items)));
    }
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: provider),
          ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
        ],
        child: MaterialApp(
          locale: Locale(lang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(int i) => find.byType(TextField).at(i);
  String text(WidgetTester t, int i) =>
      t.widget<TextField>(field(i)).controller!.text;

  const fromItem = AvgCostCalculatorScreen(portfolioId: 'p', itemId: 'k');

  testWidgets('종목 없이 열면 — 넣는 대로 계산하고, 기록 버튼은 없다', (t) async {
    await pump(t, const AvgCostCalculatorScreen());

    expect(find.text('값을 넣으면 바로 계산됩니다'), findsOneWidget);
    expect(find.text('내 종목에서 불러오기'), findsNothing,
        reason: '불러올 종목이 없다 (처음 깐 사람)');

    await t.enterText(field(0), '21350');
    await t.enterText(field(1), '120');
    await t.enterText(field(2), '17080');
    await t.enterText(field(3), '60');
    await t.pump();

    expect(text(t, 0), '21,350', reason: '치는 동안 쉼표');
    expect(find.text('₩19,927'), findsOneWidget);
    expect(find.text('−₩1,423 (−6.67%)'), findsOneWidget);
    expect(find.text('₩1,024,800'), findsNWidgets(2),
        reason: '머리의 추가 매수금액과 매수 칸의 금액');
    expect(find.text('−14.29%'), findsOneWidget);
    expect(find.text('지금 −20.00%'), findsOneWidget);
    expect(find.text('+16.67%'), findsOneWidget, reason: '본전까지');
    expect(find.text('₩3,586,800 ÷ 180주 = ₩19,927'), findsOneWidget);
    expect(find.text('이대로 거래 기록'), findsNothing,
        reason: '어느 종목에 기록할지 모른다');
  });

  testWidgets('종목 화면에서 열면 그 종목 숫자로 채워져 있고, 기록하면 거래 추가가 그 값으로',
      (t) async {
    await pump(t, fromItem, items: [kodex()]);

    expect(find.text('KODEX 2차전지산업'), findsOneWidget);
    expect(text(t, 0), '21,350');
    expect(text(t, 1), '120');
    expect(text(t, 2), '17,080', reason: '매수가는 현재가로');
    expect(text(t, 3), '');
    expect(find.byIcon(Icons.swap_horiz), findsNothing,
        reason: '종목이 있으면 통화를 못 바꾼다');
    expect(find.text('이대로 거래 기록'), findsNothing, reason: '수량이 아직 없다');

    await t.enterText(field(3), '60');
    await t.pump();
    expect(find.text('₩19,927'), findsOneWidget);

    await t.tap(find.text('이대로 거래 기록'));
    await t.pumpAndSettle();
    final form =
        t.widget<TransactionFormScreen>(find.byType(TransactionFormScreen));
    expect(form.item.id, 'k');
    expect(form.transaction, isNull);
    expect(form.initialPrice, 17080);
    expect(form.initialQuantity, 60);
    expect(find.widgetWithText(TextField, '60'), findsOneWidget);
    expect(find.widgetWithText(TextField, '17080'), findsOneWidget);
  });

  testWidgets('매수 칸이 둘이면 기록 버튼이 없다 — 어느 것을 기록할지 모른다', (t) async {
    await pump(t, fromItem, items: [kodex()]);
    await t.enterText(field(3), '60');
    await t.pump();
    expect(find.text('이대로 거래 기록'), findsOneWidget);

    await t.tap(find.text('매수 한 번 더'));
    await t.pumpAndSettle();
    expect(find.text('2차 매수'), findsOneWidget);
    expect(find.text('이대로 거래 기록'), findsNothing);

    await t.tap(find.byTooltip('2차 매수 빼기'));
    await t.pumpAndSettle();
    expect(find.text('2차 매수'), findsNothing);
    expect(find.text('이대로 거래 기록'), findsOneWidget);
  });

  testWidgets('목표 평단가 — 19,500까지 내리려면 92주 (올림)', (t) async {
    await pump(t, fromItem, items: [kodex()]);

    await t.tap(find.text('목표 평단가'));
    await t.pumpAndSettle();
    expect(text(t, 2), '17,080', reason: '매수가는 현재가로');
    await t.enterText(field(3), '19500');
    await t.pump();

    expect(find.text('₩17,080에 사면'), findsOneWidget);
    expect(find.text('92주'), findsOneWidget);
    expect(find.text('₩1,571,360'), findsOneWidget);
    expect(find.text('₩19,497'), findsOneWidget);
    expect(find.text('91.74주'), findsOneWidget);
    expect(find.text('올려서 92주'), findsOneWidget);

    await t.tap(find.text('이대로 거래 기록'));
    await t.pumpAndSettle();
    final form =
        t.widget<TransactionFormScreen>(find.byType(TransactionFormScreen));
    expect(form.initialQuantity, 92);
    expect(form.initialPrice, 17080);
  });

  testWidgets('잘못 넣으면 무엇을 고칠지 말한다', (t) async {
    await pump(t, const AvgCostCalculatorScreen());
    await t.enterText(field(0), '21350');
    await t.pump();
    expect(find.text('평단가·수량을 함께 넣어 주세요'), findsOneWidget);

    await t.enterText(field(0), '');
    await t.tap(find.text('목표 평단가'));
    await t.pumpAndSettle();
    expect(find.text('지금 보유를 먼저 넣어 주세요'), findsOneWidget);

    await t.enterText(field(0), '21350');
    await t.enterText(field(1), '120');
    await t.enterText(field(2), '17080');
    await t.enterText(field(3), '22000');
    await t.pump();
    expect(find.text('목표는 평단가보다 낮아야 합니다'), findsOneWidget);

    await t.enterText(field(3), '16000');
    await t.pump();
    expect(find.text('매수가가 목표보다 낮아야 합니다'), findsOneWidget);
  });

  group('종목 없이 열면 — 내 종목 목록부터 (2026-12-08 사용자 지적)', () {
    testWidgets('종목이 있으면 목록이 먼저, 빈 칸은 아직 없다', (t) async {
      await pump(t, const AvgCostCalculatorScreen(), items: [kodex(), cash()]);

      expect(find.text('어느 종목을 계산할까요?'), findsOneWidget);
      expect(find.text('KODEX 2차전지산업'), findsOneWidget);
      expect(find.text('120주 · ₩21,350'), findsOneWidget,
          reason: '채워질 두 숫자(수량 · 평단가)를 보인다');
      expect(find.text('예수금'), findsNothing);
      expect(find.byType(TextField), findsNothing,
          reason: '고르기 전에는 손으로 칠 칸을 보이지 않는다');
    });

    testWidgets('고르면 그 종목으로 채운 계산기가 열리고, 「바꾸기」는 목록으로', (t) async {
      await pump(t, const AvgCostCalculatorScreen(), items: [kodex()]);

      await t.tap(find.text('KODEX 2차전지산업'));
      await t.pumpAndSettle();
      expect(text(t, 0), '21,350');
      expect(text(t, 1), '120');
      expect(text(t, 2), '17,080', reason: '매수가는 현재가로');
      expect(find.byIcon(Icons.swap_horiz), findsNothing,
          reason: '종목 통화로 묶인다');

      await t.enterText(field(3), '60');
      await t.pump();
      expect(find.text('₩19,927'), findsOneWidget);
      expect(find.text('이대로 거래 기록'), findsOneWidget);

      await t.tap(find.text('바꾸기'));
      await t.pumpAndSettle();
      expect(find.text('어느 종목을 계산할까요?'), findsOneWidget);
    });

    testWidgets('목록에 없는 종목은 「직접 입력」 — 빈 계산기', (t) async {
      await pump(t, const AvgCostCalculatorScreen(), items: [kodex()]);

      // 「목록에 없는 종목은  직접 입력」 한 문장 안에 있다
      await t.tap(find.textContaining('직접 입력'));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(4));
      expect(text(t, 0), '');
      expect(find.text('값을 넣으면 바로 계산됩니다'), findsOneWidget);
      expect(find.byIcon(Icons.swap_horiz), findsOneWidget,
          reason: '종목이 없으면 통화를 고른다');
      expect(find.text('바꾸기'), findsNothing);
    });

    testWidgets('종목 화면에서 열면 목록을 거치지 않고 「바꾸기」도 없다', (t) async {
      await pump(t, fromItem, items: [kodex()]);
      expect(find.text('어느 종목을 계산할까요?'), findsNothing);
      expect(find.text('바꾸기'), findsNothing);
      expect(text(t, 0), '21,350');
    });
  });

  testWidgets('달러로 바꾸면 소수점을 받는다', (t) async {
    await pump(t, const AvgCostCalculatorScreen());
    await t.tap(find.text('KRW'));
    await t.pump();
    expect(find.text('USD'), findsOneWidget);

    await t.enterText(field(0), '198.4');
    await t.enterText(field(1), '12');
    await t.enterText(field(2), '231.1');
    await t.enterText(field(3), '3');
    await t.pump();
    // (12 × 198.4 + 3 × 231.1) / 15 = 204.94
    expect(find.text('\$204.94'), findsOneWidget);
  });

  // 폰 글자는 에뮬레이터보다 크다 — 320dp · 1.3배로 본다.
  // 보는 것은 **폭**이다. 높이를 넉넉히 줘야 아래 칸까지 한 번에 그려진다
  // (목록은 화면 밖 칸을 안 만든다).
  for (final lang in const ['ko', 'en']) {
    testWidgets('좁은 폰 · 큰 글씨에서도 넘치지 않는다 ($lang)', (t) async {
      await pump(t, fromItem,
          items: [kodex()],
          size: const Size(320, 1400),
          scale: 1.3,
          lang: lang);
      await t.enterText(field(3), '60');
      await t.pump();
      expect(t.takeException(), isNull);

      final l10n = lookupAppLocalizations(Locale(lang));
      await t.tap(find.text(l10n.avgCalcModeTarget).first);
      await t.pumpAndSettle();
      await t.enterText(field(3), '19500');
      await t.pump();
      expect(t.takeException(), isNull);
    });

    testWidgets('좁은 폰 · 큰 글씨 — 종목 목록 ($lang)', (t) async {
      await pump(t, const AvgCostCalculatorScreen(),
          items: [kodex()],
          size: const Size(320, 640),
          scale: 1.3,
          lang: lang);
      expect(t.takeException(), isNull);
      final l10n = lookupAppLocalizations(Locale(lang));
      expect(find.text(l10n.avgCalcPickTitle), findsOneWidget);
    });
  }

  group('들어가는 곳', () {
    testWidgets('종목 화면 요약 카드 맨 아래 — 누르면 그 종목으로 연다', (t) async {
      await pump(t, const ItemDetailScreen(portfolioId: 'p', itemId: 'k'),
          items: [kodex()]);
      expect(find.text('더 사면 평단가는?'), findsOneWidget);

      await t.tap(find.text('더 사면 평단가는?'));
      await t.pumpAndSettle();
      final calc = t.widget<AvgCostCalculatorScreen>(
          find.byType(AvgCostCalculatorScreen));
      expect(calc.portfolioId, 'p');
      expect(calc.itemId, 'k');
    });

    testWidgets('예수금 화면에는 없다', (t) async {
      await pump(t, const ItemDetailScreen(portfolioId: 'p', itemId: 'c'),
          items: [cash()]);
      expect(find.text('더 사면 평단가는?'), findsNothing);
    });

    test('저장·공유 그림에는 안 넣는다 — 그림에서는 못 누른다', () {
      final s = File('lib/screens/item_detail_screen.dart').readAsStringSync();
      final capture = s.substring(s.indexOf('Widget _buildCapture('),
          s.indexOf('// ── 헤더 ──'));
      expect(capture.contains('forCapture: true'), isTrue);
    });

    test('더보기 「도구」 · 포트폴리오가 없을 때의 첫 화면', () {
      final more = File('lib/screens/more_screen.dart').readAsStringSync();
      expect(more.contains("'도구'"), isTrue);
      expect(more.contains('AvgCostCalculatorScreen()'), isTrue);

      final list =
          File('lib/screens/portfolio_list_screen.dart').readAsStringSync();
      final firstRun = list.substring(list.indexOf('Widget _buildFirstRun('));
      expect(firstRun.indexOf('_firstRunCalc(context)'),
          lessThan(firstRun.indexOf('l10n.firstRunTitle')),
          reason: '계산기 줄이 첫 화면 맨 위에 있어야 한다');
    });
  });
}
