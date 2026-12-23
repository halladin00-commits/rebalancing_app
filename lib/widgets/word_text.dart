import 'package:flutter/widgets.dart';

/// 낱말 가운데서 줄을 바꾸지 않는 안내글.
///
/// 한글은 아무 글자에서나 줄이 바뀐다. 그래서 폭과 글자 크기에 따라
/// 「…맞지 않습니 / 다.」처럼 한 글자만 다음 줄로 떨어진다. 글자 사이에
/// 이음 문자(U+2060, 폭 0)를 넣어 **띄어쓰기에서만** 바뀌게 한다.
///
/// 문장을 줄이거나 `\n`을 박아서는 못 막는다 — 기기마다 폭이 다르다.
/// 화면을 읽어 주는 기능에는 이음 문자가 없는 원래 글을 넘긴다.
class WordText extends StatelessWidget {
  const WordText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  static final _inWord = RegExp(r'(\S)(?=\S)', unicode: true);
  static final _hangul = RegExp('[가-힣]');

  /// 낱말 안의 글자를 잇는다. 한글이 없으면 그대로다 — 영어는 원래 띄어쓰기에서
  /// 바뀐다.
  static String join(String s) => _hangul.hasMatch(s)
      ? s.replaceAllMapped(_inWord, (m) => '${m[1]}\u2060')
      : s;

  @override
  Widget build(BuildContext context) =>
      Text(join(text), semanticsLabel: text, style: style);
}
