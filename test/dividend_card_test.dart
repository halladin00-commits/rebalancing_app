import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/services/dividend_service.dart';
import 'package:rebalancing_app/widgets/dividend_card.dart';

/// 결산 화면의 「배당(추정)」 카드.
void main() {
  Widget host(Widget child, {String lang = 'ko'}) => MaterialApp(
        locale: Locale(lang),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ko'), Locale('en')],
        home: Scaffold(body: SingleChildScrollView(child: child)),
      );

  /// 화면처럼 펼침 상태를 밖에서 들고 있는 카드
  Widget card(DividendEstimate? e, {bool byPortfolio = false}) {
    var open = false;
    return StatefulBuilder(
      builder: (_, set) => DividendCard(
        estimate: e,
        byPortfolio: byPortfolio,
        expanded: open,
        onToggle: () => set(() => open = !open),
      ),
    );
  }

  DividendLine line(String name, String market, double per, double shares,
          double amount, [int day = 29]) =>
      DividendLine(
          itemId: name,
          name: name,
          market: market,
          exDate: DateTime(2026, 10, day),
          perShare: per,
          shares: shares,
          amount: amount);

  testWidgets('배당이 없으면 아무것도 안 그린다', (t) async {
    await t.pumpWidget(host(card(const DividendEstimate(
        total: 0, lines: [], failed: 0, currency: 'KRW'))));
    expect(find.text('배당(추정)'), findsNothing);
    await t.pumpWidget(host(card(null)));
    expect(find.text('배당(추정)'), findsNothing);
  });

  testWidgets('처음엔 총액 한 줄, 누르면 한 건씩 펼쳐진다', (t) async {
    await t.pumpWidget(host(card(DividendEstimate(
        total: 6800 + 3500,
        lines: [
          line('KODEX 200', 'KR', 136, 50, 6800),
          line('SCHD', 'US', 0.25, 10, 3500, 23),
        ],
        failed: 0,
        currency: 'KRW'))));
    expect(find.text('배당(추정)'), findsOneWidget);
    expect(find.text('+₩10,300'), findsOneWidget);
    expect(find.text('KODEX 200'), findsNothing);
    await t.tap(find.text('+₩10,300'));
    await t.pumpAndSettle();
    expect(find.text('10.29 · ₩136 × 50주'), findsOneWidget);
    // 미국 1주당은 센트 아래도 보인다
    expect(find.text('10.23 · \$0.25 × 10주'), findsOneWidget);
    await t.tap(find.text('+₩10,300'));
    await t.pumpAndSettle();
    expect(find.text('KODEX 200'), findsNothing);
  });

  testWidgets('물음표는 펼치지 않고 설명만 연다', (t) async {
    await t.pumpWidget(host(card(DividendEstimate(
        total: 100,
        lines: [line('A', 'KR', 1, 100, 100)],
        failed: 0,
        currency: 'KRW'))));
    await t.tap(find.byTooltip('배당 추정 설명'));
    await t.pumpAndSettle();
    expect(find.textContaining('ETF 분배금도'), findsOneWidget);
    expect(find.textContaining('세금을 떼기 전'), findsOneWidget);
    await t.tap(find.text('확인'));
    await t.pumpAndSettle();
    expect(find.text('A'), findsNothing);
  });

  testWidgets('공유 그림용 한 줄에는 물음표·화살표가 없다', (t) async {
    await t.pumpWidget(host(DividendSummary(
        estimate: DividendEstimate(
            total: 100,
            lines: [line('A', 'KR', 1, 100, 100)],
            failed: 0,
            currency: 'KRW'))));
    expect(find.text('+₩100'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('공유 그림 세부: 많으면 큰 것만 남기고 나머지는 합계로', (t) async {
    await t.pumpWidget(host(DividendRows(
        maxRows: 2,
        estimate: DividendEstimate(
            total: 60,
            lines: [
              line('E1', 'KR', 1, 10, 10, 1),
              line('E2', 'KR', 1, 30, 30, 2),
              line('E3', 'KR', 1, 5, 5, 3),
              line('E4', 'KR', 1, 15, 15, 4),
            ],
            failed: 0,
            currency: 'KRW'))));
    expect(find.text('E2'), findsOneWidget);
    expect(find.text('E4'), findsOneWidget);
    expect(find.text('E1'), findsNothing);
    expect(find.text('그 외 2건 합계 +₩15'), findsOneWidget);
  });

  testWidgets('영어 · 받지 못한 종목 알림', (t) async {
    await t.pumpWidget(host(
        card(DividendEstimate(
            total: 4.67,
            lines: [line('SCHD', 'US', 0.267, 17.5, 4.67)],
            failed: 1,
            currency: 'USD')),
        lang: 'en'));
    expect(find.text('Dividends (est.)'), findsOneWidget);
    expect(find.text('+\$4.67'), findsOneWidget);
    // 빠진 종목은 접혀 있어도 알린다
    expect(find.text('1 holding left out — no dividend data'), findsOneWidget);
    await t.tap(find.text('+\$4.67'));
    await t.pumpAndSettle();
    expect(find.text('Oct 29 · \$0.267 × 17.5 shares'), findsOneWidget);
  });

  testWidgets('전체 결산: 포트가 둘 이상이면 포트별 합계', (t) async {
    await t.pumpWidget(host(card(
        byPortfolio: true,
        DividendEstimate(
            total: 300,
            lines: [line('A', 'KR', 1, 100, 100), line('B', 'KR', 1, 200, 200)],
            failed: 0,
            currency: 'KRW',
            byPortfolio: const [
              (id: '2', name: 'ISA', amount: 200),
              (id: '1', name: '연금저축', amount: 100),
            ]))));
    await t.tap(find.text('+₩300'));
    await t.pumpAndSettle();
    expect(find.text('ISA'), findsOneWidget);
    expect(find.text('연금저축'), findsOneWidget);
    expect(find.text('₩200'), findsOneWidget);
    expect(find.text('A'), findsNothing);
  });
}
