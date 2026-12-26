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
      if (s[i] == '\n') {
        prev = ' '; // 넣은 줄바꿈은 띄어쓰기 자리다
        continue;
      }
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

  // 2026-12-27 사용자가 찾았다 — 「SOL 미국양자컴퓨팅TOP10」의 0, 「TIGER 미국배당
  // 다우존스」의 스가 오른쪽 몇 픽셀씩 잘렸다. 글자 사이에 넣던 이음 문자(폭 0)에도
  // 자간이 매겨져, 줄 폭이 글자가 놓인 자리보다 좁게 나왔다. 엔진은 줄 폭에서
  // 글자를 자른다 — 넘침 표시도 예외도 없이.
  group('끝 글자가 잘리지 않는다', () {
    const names = [
      'TIGER 미국배당다우존스',
      'SOL 미국양자컴퓨팅TOP10',
      'TIME 글로벌AI인공지능액티브',
      'ACE 글로벌반도체TOP4 Plus',
      '삼성전자',
      'KODEX 200',
      'Vanguard S&P 500',
    ];

    /// 어느 줄에서든 글자가 그 줄의 폭을 넘은 만큼 (가장 큰 값).
    double spill(RenderParagraph p) {
      final painter = TextPainter(
          text: p.text,
          textDirection: TextDirection.ltr,
          textScaler: p.textScaler,
          maxLines: p.maxLines)
        ..layout(maxWidth: p.constraints.maxWidth);
      final lines = painter.computeLineMetrics();
      final s = p.text.toPlainText();
      var worst = -double.infinity;
      for (var i = 0; i < s.length; i++) {
        if (s[i] == '\n' || s[i] == ' ') continue;
        for (final b in painter.getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: i + 1))) {
          final line = lines.lastWhere((l) => b.top >= l.baseline - l.ascent - 1);
          final over = b.right - (line.left + line.width);
          if (over > worst) worst = over;
        }
      }
      painter.dispose();
      return worst;
    }

    for (final spacing in [-0.5, -0.2, 0.0, 0.25]) {
      testWidgets('자간 $spacing — 한 줄이든 두 줄이든', (t) async {
        for (final name in names) {
          for (final maxLines in [null, 2]) {
            for (var w = 90.0; w <= 300; w += 15) {
              final p = await pump(
                  t,
                  WordText(name,
                      maxLines: maxLines,
                      style: TextStyle(fontSize: 14, letterSpacing: spacing)),
                  w);
              // 음수 자간은 줄 끝 글자에도 매겨져 그만큼은 원래 겹친다
              expect(spill(p), lessThanOrEqualTo(spacing < 0 ? -spacing : 0.01),
                  reason: '$name · 폭 $w · $maxLines줄');
            }
          }
        }
      });
    }

    testWidgets('이름은 보통 글과 똑같은 폭으로 그려진다', (t) async {
      const style = TextStyle(fontSize: 14, letterSpacing: -0.2);
      for (final name in names) {
        final a = await pump(t, WordText(name, style: style, maxLines: 2), 400);
        final width = a.getMaxIntrinsicWidth(double.infinity);
        final b = await pump(t, Text(name, style: style), 400);
        expect(width, b.getMaxIntrinsicWidth(double.infinity), reason: name);
      }
    });
  });

  group('breakAtSpaces', () {
    double widthOf(String s) => s.length * 10;
    String at(double w, String s) => WordText.breakAtSpaces(s, w, widthOf);

    test('들어가면 그대로, 넘치면 띄어쓰기에서', () {
      expect(at(200, 'TIGER 미국배당다우존스'), 'TIGER 미국배당다우존스');
      expect(at(100, 'TIGER 미국배당다우존스'), 'TIGER\n미국배당다우존스');
      expect(at(71, '가나 다라 마바 사아'), '가나 다라\n마바 사아');
    });

    test('줄보다 긴 낱말은 그대로 두고, 원래 줄바꿈은 지킨다', () {
      expect(at(50, '가나다라마바사 아자'), '가나다라마바사\n아자');
      expect(at(200, '첫 줄\n둘째 줄'), '첫 줄\n둘째 줄');
    });

    test('폭이 정해지지 않은 자리에서는 한 줄이다', () {
      expect(at(double.infinity, '가나 다라 마바'), '가나 다라 마바');
    });
  });

  testWidgets('영어는 손대지 않는다 — 원래 띄어쓰기에서 바뀐다', (t) async {
    final p = await pump(t, const WordText('Place the orders.'), 60);
    expect(p.text.toPlainText(), 'Place the orders.');
  });
}
