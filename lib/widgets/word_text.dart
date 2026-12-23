import 'package:flutter/widgets.dart';

/// 낱말 가운데서 줄을 바꾸지 않는 글 — 안내글 · 두 줄까지 쓰는 종목 이름.
///
/// 한글은 아무 글자에서나 줄이 바뀐다. 그래서 폭과 글자 크기에 따라
/// 「…맞지 않습니 / 다.」처럼 한 글자만 다음 줄로 떨어진다. 글자 사이에
/// 이음 문자(U+2060, 폭 0)를 넣어 **띄어쓰기에서만** 바뀌게 한다.
///
/// 문장을 줄이거나 `\n`을 박아서는 못 막는다 — 기기마다 폭이 다르다.
/// 화면을 읽어 주는 기능에는 이음 문자가 없는 원래 글을 넘긴다.
///
/// [maxLines]를 주면 넘칠 때 「…」로 줄인다. 다만 띄어쓰기에서만 바꿔서
/// 넘치는 글은 아무 글자에서나 바꾼다 — 「TIGER / 미국채10년…」보다
/// 「TIGER 미국채 / 10년선물」이 낫다. 다 보이는 것이 먼저다. 글자를 크게 쓰는
/// 폰(1.25배부터)에서는 한 줄을 더 쓴다 — 360dp · 1.3배에서 묶음 안 이름이
/// 두 줄로도 「TIGER 미국S&…」로 잘렸다.
///
/// 시험에서 찾을 때는 `find.text(WordText.join('…'))`.
class WordText extends StatelessWidget {
  const WordText(this.text, {super.key, this.style, this.maxLines});

  final String text;
  final TextStyle? style;
  final int? maxLines;

  static final _inWord = RegExp(r'(\S)(?=\S)', unicode: true);
  static final _hangul = RegExp('[가-힣]');

  /// 낱말 안의 글자를 잇는다. 한글이 없으면 그대로다 — 영어는 원래 띄어쓰기에서
  /// 바뀐다.
  static String join(String s) => _hangul.hasMatch(s)
      ? s.replaceAllMapped(_inWord, (m) => '${m[1]}\u2060')
      : s;

  @override
  Widget build(BuildContext context) {
    final joined = join(text);
    if (maxLines == null) {
      return Text(joined, semanticsLabel: text, style: style);
    }
    final scaler = MediaQuery.textScalerOf(context);
    final lines = maxLines! + (scaler.scale(10) >= 12.5 ? 1 : 0);
    return LayoutBuilder(builder: (context, c) {
      final painter = TextPainter(
        text: TextSpan(
            text: joined, style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: lines,
      )..layout(maxWidth: c.maxWidth);
      final fits = !painter.didExceedMaxLines;
      painter.dispose();
      return Text(fits ? joined : text,
          semanticsLabel: text,
          style: style,
          maxLines: lines,
          overflow: TextOverflow.ellipsis);
    });
  }
}
