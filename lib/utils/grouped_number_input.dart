import 'package:flutter/services.dart';

/// 숫자 칸에 천 단위 쉼표를 **치는 동안** 넣는다 (평단가 계산기, 2026-12-08).
///
/// `1500000`보다 `1,500,000`이 한눈에 읽힌다. 쉼표가 들어가면 글자 수가
/// 바뀌므로 커서를 **숫자 개수 기준으로** 제자리에 돌려놓는다 — 안 그러면
/// 가운데 숫자를 고칠 때 커서가 끝으로 튄다.
///
/// 읽을 때는 [parseGrouped]로 쉼표를 떼고 읽는다.
class GroupedNumberFormatter extends TextInputFormatter {
  /// 소수점을 받는가. 원화 금액은 안 받는다.
  final bool decimal;

  /// 소수 몇 자리까지 받는가.
  final int maxDecimals;

  /// 정수부 자릿수 한도. 조 단위를 넘는 값은 오타다.
  static const int maxIntDigits = 13;

  const GroupedNumberFormatter({this.decimal = false, this.maxDecimals = 2});

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text;
    var caret = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, text.length)
        : text.length;

    // 쉼표 하나만 지웠으면 그 앞 숫자를 지운다. 쉼표는 곧바로 다시
    // 생기므로, 그냥 두면 백스페이스가 안 먹는 것처럼 보인다.
    final old = oldValue.text;
    if (old.length == text.length + 1 &&
        caret > 0 &&
        caret < old.length &&
        old[caret] == ',' &&
        old.replaceRange(caret, caret + 1, '') == text) {
      text = text.replaceRange(caret - 1, caret, '');
      caret -= 1;
    }

    bool keep(String ch) =>
        (ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39) ||
        (decimal && ch == '.');

    // 커서 앞에 남길 글자가 몇 개였나 — 고친 뒤 그 개수만큼 지나서 둔다
    var before = text.substring(0, caret).split('').where(keep).length;
    var raw = text.split('').where(keep).join();

    // 소수점은 하나만 — 두 번째부터는 버린다
    final dot = raw.indexOf('.');
    if (dot >= 0) {
      raw = raw.substring(0, dot + 1) +
          raw.substring(dot + 1).replaceAll('.', '');
    }

    var intPart = dot >= 0 ? raw.substring(0, dot) : raw;
    String? fracPart = dot >= 0 ? raw.substring(dot + 1) : null;

    // 앞자리 0 정리: `007` → `7`. `0` 하나와 `0.5`는 그대로 둔다.
    final trimmed = intPart.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    before -= (intPart.length - trimmed.length).clamp(0, before);
    intPart = trimmed;
    // `.5`로 시작하면 `0.5`로 — 앞에 0이 하나 생긴 만큼 커서도 민다
    if (intPart.isEmpty && fracPart != null) {
      intPart = '0';
      if (before > 0) before += 1;
    }
    if (intPart.length > maxIntDigits) return oldValue;
    if (fracPart != null && fracPart.length > maxDecimals) {
      fracPart = fracPart.substring(0, maxDecimals);
    }

    final out = groupDigits(intPart) + (fracPart != null ? '.$fracPart' : '');

    var k = 0, n = 0;
    while (k < out.length && n < before) {
      if (keep(out[k])) n++;
      k++;
    }
    return TextEditingValue(
      text: out,
      selection: TextSelection.collapsed(offset: k),
    );
  }
}

/// 정수 숫자열에 천 단위 쉼표. `1234567` → `1,234,567`.
String groupDigits(String digits) => digits.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// 쉼표를 떼고 읽는다. 비었거나 못 읽으면 0.
double parseGrouped(String s) =>
    double.tryParse(s.replaceAll(',', '').trim()) ?? 0;

/// 값을 칸에 넣을 글자로. 소수는 [decimals]자리까지, 끝의 0은 뗀다.
///
/// `21350` → `21,350` · `198.4` → `198.4` · `231.10` → `231.1`
String groupedText(double v, {int decimals = 0}) {
  if (v <= 0) return '';
  final s = v.toStringAsFixed(decimals);
  final dot = s.indexOf('.');
  final intPart = dot < 0 ? s : s.substring(0, dot);
  final frac =
      dot < 0 ? '' : s.substring(dot + 1).replaceFirst(RegExp(r'0+$'), '');
  return groupDigits(intPart) + (frac.isEmpty ? '' : '.$frac');
}
