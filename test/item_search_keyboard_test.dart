import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/item_search_screen.dart';

/// 종목 검색 — **첫 글자를 쳐도 글자판이 닫히지 않는다.**
///
/// 캡처 카드는 글자를 치기 시작하면 사라진다. 그때 입력칸까지 새로 만들어져
/// 글자판이 닫혔고, 「삼」을 치려던 사람은 「ㅅ」에서 끊긴 채
/// 「검색 결과가 없습니다」를 봤다(1.2.0 ~ 1.6.0).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'locale': 'ko'}));

  Future<AppLocalizations> pump(WidgetTester t) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(360, 780);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PortfolioProvider()),
        ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
      ],
      child: MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ItemSearchScreen(
          portfolio: Portfolio(id: 'p', name: 'ISA 계좌', currency: 'KRW'),
        ),
      ),
    ));
    await t.pump();
    return AppLocalizations.of(t.element(find.byType(ItemSearchScreen)))!;
  }

  bool focused(WidgetTester t) => t
      .state<EditableTextState>(find.byType(EditableText))
      .widget
      .focusNode
      .hasFocus;

  testWidgets('첫 글자를 치면 캡처 카드만 사라지고 글자판은 그대로다', (t) async {
    final l10n = await pump(t);
    expect(find.text(l10n.captureCardTitle), findsOneWidget);

    await t.tap(find.byType(TextField));
    await t.pump();
    final before = t.state(find.byType(EditableText));
    expect(t.testTextInput.isVisible, isTrue);

    // 한글은 낱자가 이어지며 글자가 된다 — 「ㅅ」을 친 순간
    t.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'ㅅ',
      selection: TextSelection.collapsed(offset: 1),
      composing: TextRange(start: 0, end: 1),
    ));
    await t.pump();

    expect(find.text(l10n.captureCardTitle), findsNothing);
    expect(t.testTextInput.isVisible, isTrue, reason: '글자판이 닫혔다');
    expect(focused(t), isTrue, reason: '입력칸이 커서를 잃었다');
    expect(t.state(find.byType(EditableText)), same(before),
        reason: '입력칸이 새로 만들어졌다');
    // 치던 낱자가 끊기지 않아야 다음에 「사」 · 「삼」이 된다
    expect(
        t
            .widget<EditableText>(find.byType(EditableText))
            .controller
            .value
            .composing,
        const TextRange(start: 0, end: 1));
  });

  testWidgets('✕로 지우면 카드가 돌아오고 글자판은 그대로다', (t) async {
    final l10n = await pump(t);
    await t.enterText(find.byType(TextField), '삼성');
    await t.pump();
    expect(find.text(l10n.captureCardTitle), findsNothing);

    await t.tap(find.byTooltip(l10n.a11yClearInput));
    await t.pump();
    expect(find.text(l10n.captureCardTitle), findsOneWidget);
    expect(t.testTextInput.isVisible, isTrue, reason: '글자판이 닫혔다');
    expect(focused(t), isTrue, reason: '입력칸이 커서를 잃었다');
  });
}
