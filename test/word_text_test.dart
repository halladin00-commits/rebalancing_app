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
