import 'package:flutter/widgets.dart';

/// 낱말 가운데서 줄을 바꾸지 않는 글 — 안내글 · 두 줄까지 쓰는 종목 이름.
///
/// 한글은 아무 글자에서나 줄이 바뀐다. 그래서 폭과 글자 크기에 따라
/// 「…맞지 않습니 / 다.」처럼 한 글자만 다음 줄로 떨어진다. 문장을 줄이거나
/// `\n`을 박아서는 못 막는다 — 기기마다 폭이 다르다. 그래서 그릴 때 폭을 재서
/// **띄어쓰기 자리에 줄바꿈을 넣는다.**
///
/// 2026-12-27 전에는 글자 사이에 폭 0짜리 이음 문자(U+2060)를 넣었다. 자간이
/// 있으면 엔진이 그 문자에도 자간을 매겨 **줄 폭이 글자보다 좁게** 나왔고,
/// 종목 이름의 끝 글자 오른쪽이 이음 문자 수만큼 잘렸다. 다시 넣지 말 것.
///
/// [maxLines]를 주면 넘칠 때 「…」로 줄인다. 다만 띄어쓰기에서만 바꿔서
/// 넘치는 글은 아무 글자에서나 바꾼다 — 「TIGER / 미국채10년…」보다
/// 「TIGER 미국채 / 10년선물」이 낫다. 다 보이는 것이 먼저다. 글자를 크게 쓰는
/// 폰(1.25배부터)에서는 한 줄을 더 쓴다 — 360dp · 1.3배에서 묶음 안 이름이
/// 두 줄로도 「TIGER 미국S&…」로 잘렸다.
///
/// 폭을 재느라 [LayoutBuilder]를 쓴다 — `IntrinsicHeight` 안에는 못 넣는다.
/// 시험에서는 `WordText`의 [text]로 찾는다(그린 글에는 줄바꿈이 들어 있을 수 있다).
class WordText extends StatelessWidget {
  const WordText(this.text, {super.key, this.style, this.maxLines});

  final String text;
  final TextStyle? style;
  final int? maxLines;

  static final _hangul = RegExp('[가-힣]');

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final lines = maxLines == null
        ? null
        : maxLines! + (scaler.scale(10) >= 12.5 ? 1 : 0);
    Text draw(String s) => Text(s,
        semanticsLabel: text,
        style: style,
        maxLines: lines,
        overflow: lines == null ? null : TextOverflow.ellipsis);

    // 영어는 원래 띄어쓰기에서 바뀐다
    if (!_hangul.hasMatch(text)) return draw(text);

    // 재는 글씨가 그리는 글씨([Text])와 똑같아야 한다
    var measured = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      measured = measured.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    return LayoutBuilder(builder: (context, c) {
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: scaler,
        locale: Localizations.maybeLocaleOf(context),
      );
      double widthOf(String s) {
        painter
          ..text = TextSpan(text: s, style: measured)
          ..layout();
        return painter.width;
      }

      var broken = breakAtSpaces(text, c.maxWidth, widthOf);
      if (lines != null && broken != text) {
        painter
          ..text = TextSpan(text: broken, style: measured)
          ..maxLines = lines
          ..layout(maxWidth: c.maxWidth);
        if (painter.didExceedMaxLines) broken = text;
      }
      painter.dispose();
      return draw(broken);
    });
  }

  /// [text]가 [width]를 넘는 자리의 띄어쓰기를 줄바꿈으로 바꾼다.
  ///
  /// 한 낱말이 [width]보다 길면 그대로 둔다 — 그 낱말만 글자에서 바뀐다.
  @visibleForTesting
  static String breakAtSpaces(
      String text, double width, double Function(String) widthOf) {
    // 딱 맞는 폭은 셈의 끝자리에서 갈린다. 조금 남겨야 재서 한 줄이던 글이
    // 그릴 때 두 줄이 되지 않는다.
    bool fits(String s) => widthOf(s) <= width - 0.05;
    if (!text.contains('\n') && fits(text)) return text;

    final out = <String>[];
    for (final paragraph in text.split('\n')) {
      final words = paragraph.split(' ');
      var line = words.first;
      for (final word in words.skip(1)) {
        final longer = '$line $word';
        if (fits(longer)) {
          line = longer;
        } else {
          out.add(line);
          line = word;
        }
      }
      out.add(line);
    }
    return out.join('\n');
  }
}
