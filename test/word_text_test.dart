import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rebalancing_app/widgets/word_text.dart';

/// 안내글이 낱말 가운데서 줄이 바뀌지 않는지.
///
/// 「…맞지 않습니 / 다.」는 폭과 글자 크기가 만나는 데 따라 생겼다 없어졌다
/// 한다. 한 폭에서만 보면 놓친다 — 여러 폭을 훑는다.
void main() {
  const note = '매수가 같은 예수금을 나눠 씁니다 — 따로 계산하면 맞지 않습니다. '
      '채권 전체의 허용 편차는 「목표 비중 · 허용 편차 바꾸기」에서 정합니다.';

  /// 낱말 가운데서 줄이 바뀐 자리의 수.
  int broken(RenderParagraph p) {
    final s = p.text.toPlainText();
    var n = 0;
    double? y;
    var prev = ' ';
    for (var i = 0; i < s.length; i++) {
      if (s[i] == '\u2060') continue;
      final box = p.getBoxesForSelection(
          TextSelection(baseOffset: i, extentOffset: i + 1));
      if (box.isEmpty) continue;
      final top = box.first.top;
      if (y != null && (top - y).abs() > 4 && prev != ' ' && s[i] != ' ') n++;
      y = top;
      prev = s[i];
    }
    return n;
  }

  Future<RenderParagraph> pump(WidgetTester t, Widget text, double width) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: width, child: text)))));
    return t.renderObject<RenderParagraph>(find.descendant(
        of: find.byType(Scaffold), matching: find.byType(RichText)));
  }

  testWidgets('어느 폭에서도 띄어쓰기에서만 줄이 바뀐다', (t) async {
    const style = TextStyle(fontSize: 11);
    var plain = 0;
    for (var w = 180.0; w <= 420; w += 7) {
      expect(broken(await pump(t, const WordText(note, style: style), w)), 0,
          reason: '폭 $w');
      plain += broken(await pump(t, const Text(note, style: style), w));
    }
    // 보통 글이면 끊긴다 — 재는 방법이 틀려서 0이 나온 게 아니라는 확인
    expect(plain, greaterThan(0));
  });

  testWidgets('폭보다 긴 낱말은 넘치지 않고 끊긴다', (t) async {
    final p = await pump(
        t, const WordText('국내외장기채권묶음형국내외장기채권묶음형', style: TextStyle(fontSize: 14)), 120);
    expect(t.takeException(), isNull);
    expect(p.size.width, lessThanOrEqualTo(120));
    expect(p.size.height, greaterThan(20), reason: '한 줄로 남아 잘렸다');
  });

  // 종목 이름 — 묶음 안이라 들여 쓴 줄에서 「TIGER 미…」로 잘려 어느 ETF인지
  // 알 수 없었다 (2026-12-24). 시험용 글꼴은 글자마다 폭이 글자 크기와 같다.
  group('두 줄까지 쓰는 이름', () {
    const style = TextStyle(fontSize: 10);
    Future<RenderParagraph> name(WidgetTester t, String s, double width) =>
        pump(t, WordText(s, style: style, maxLines: 2), width);

    testWidgets('들어가면 한 줄, 안 들어가면 띄어쓰기에서 두 줄', (t) async {
      final one = await name(t, 'TIGER 미국S&P500', 200);
      final h = one.size.height;
      expect(broken(one), 0);
      final two = await name(t, 'TIGER 미국S&P500', 100);
      expect(two.size.height, h * 2);
      expect(two.didExceedMaxLines, isFalse);
      expect(broken(two), 0, reason: '「TIGER / 미국S&P500」이어야 한다');
    });

    testWidgets('띄어쓰기에서만 바꿔서 넘치면 아무 글자에서나 바꿔 다 보인다', (t) async {
      // 「미국채10년선물」(8자)이 한 줄(7자)에 안 들어간다
      final p = await name(t, 'TIGER 미국채10년선물', 75);
      expect(p.didExceedMaxLines, isFalse, reason: '이름이 「…」로 잘렸다');
    });

    testWidgets('글자를 크게 쓰면(1.25배부터) 한 줄을 더 쓴다', (t) async {
      // 360dp · 1.3배에서 묶음 안 이름이 두 줄로도 「TIGER 미국S&…」로 잘렸다
      Future<RenderParagraph> at(double scale) => pump(
          t,
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const WordText('TIGER 미국S&P500',
                style: style, maxLines: 2),
          ),
          62 * scale);
      expect((await at(1.15)).didExceedMaxLines, isTrue);
      expect((await at(1.3)).didExceedMaxLines, isFalse);
    });

    testWidgets('그래도 안 들어가면 두 줄에서 「…」', (t) async {
      final p = await name(t, 'TIGER 미국배당다우존스타겟커버드콜2호', 80);
      expect(p.didExceedMaxLines, isTrue);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('읽어 주는 기능에는 원래 글이 간다', (t) async {
    final handle = t.ensureSemantics();
    await pump(t, const WordText(note), 300);
    expect(find.bySemanticsLabel(note), findsOneWidget);
    handle.dispose();
  });

  test('영어는 그대로 — 원래 띄어쓰기에서 바뀐다', () {
    expect(WordText.join('Place the orders.'), 'Place the orders.');
  });
}
