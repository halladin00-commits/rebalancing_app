import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rebalancing_app/utils/grouped_number_input.dart';
import 'package:rebalancing_app/utils/share_format.dart';

/// 계산기 숫자 칸 — 치는 동안 천 단위 쉼표, 커서는 제자리 (2026-12-08).
void main() {
  TextEditingValue v(String text, [int? caret]) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: caret ?? text.length));

  const krw = GroupedNumberFormatter();
  const usd = GroupedNumberFormatter(decimal: true, maxDecimals: 2);

  test('치면 쉼표가 들어가고 커서는 끝', () {
    final r = krw.formatEditUpdate(v('123456'), v('1234567'));
    expect(r.text, '1,234,567');
    expect(r.selection.baseOffset, r.text.length);
  });

  test('가운데를 고쳐도 커서가 끝으로 튀지 않는다', () {
    // 1,234 의 1 뒤에 9를 넣었다 → 19,234, 커서는 9 뒤
    final r = krw.formatEditUpdate(v('1,234', 1), v('19,234', 2));
    expect(r.text, '19,234');
    expect(r.selection.baseOffset, 2);

    // 1,234,567 에서 4 를 지웠다 → 123,567, 커서는 3 뒤
    final d = krw.formatEditUpdate(v('1,234,567', 5), v('1,23,567', 4));
    expect(d.text, '123,567');
    expect(d.selection.baseOffset, 3);
  });

  test('쉼표만 지우면 그 앞 숫자를 지운다 — 백스페이스가 먹힌다', () {
    // 1,234 에서 커서가 쉼표 뒤(2)일 때 백스페이스
    final r = krw.formatEditUpdate(v('1,234', 2), v('1234', 1));
    expect(r.text, '234');
    expect(r.selection.baseOffset, 0);
  });

  test('원화 칸은 소수점을 안 받는다', () {
    expect(krw.formatEditUpdate(v('17'), v('17.')).text, '17');
  });

  test('달러 칸은 소수점 하나, 둘째 자리까지', () {
    expect(usd.formatEditUpdate(v('198'), v('198.')).text, '198.');
    expect(usd.formatEditUpdate(v('198.4'), v('198.45')).text, '198.45');
    expect(usd.formatEditUpdate(v('198.45'), v('198.456')).text, '198.45');
    expect(usd.formatEditUpdate(v('1.5'), v('1.5.')).text, '1.5');
    expect(usd.formatEditUpdate(v('1234'), v('1234.5')).text, '1,234.5');
  });

  test('앞자리 0 정리 · 점으로 시작하면 0.', () {
    expect(krw.formatEditUpdate(v('0'), v('07')).text, '7');
    expect(krw.formatEditUpdate(v(''), v('0')).text, '0');
    final r = usd.formatEditUpdate(v(''), v('.'));
    expect(r.text, '0.');
    expect(r.selection.baseOffset, 2, reason: '0 이 생긴 만큼 커서도 민다');
  });

  test('숫자가 아닌 글자는 버린다', () {
    expect(krw.formatEditUpdate(v(''), v('1a2-3 4')).text, '1,234');
  });

  test('터무니없이 긴 값은 받지 않는다', () {
    final old = v('1,234,567,890,123');
    expect(krw.formatEditUpdate(old, v('12345678901234')).text, old.text);
  });

  test('읽기 · 채우기', () {
    expect(parseGrouped('1,234.5'), 1234.5);
    expect(parseGrouped(''), 0);
    expect(parseGrouped('abc'), 0);
    expect(groupedText(21350), '21,350');
    expect(groupedText(21350.4), '21,350', reason: '원화는 정수로');
    expect(groupedText(198.4, decimals: 2), '198.4');
    expect(groupedText(231.10, decimals: 2), '231.1');
    expect(groupedText(1234.5, decimals: 2), '1,234.5');
    expect(groupedText(0), '');
    expect(formatSharesGrouped(1200), '1,200');
    expect(formatSharesGrouped(3.4521), '3.4521');
    expect(formatSharesGrouped(12345.25), '12,345.25');
  });
}
