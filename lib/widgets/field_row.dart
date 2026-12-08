import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';

/// 카드 안 숫자 입력 한 줄 — 왼쪽 이름, 오른쪽 칸. `₩ [ 17,080 ]` · `[ 60 ] 주`
///
/// 거래 추가 화면과 평단가 계산기가 **같이 쓴다.** 두 화면에 따로 그리면
/// 칸 폭·글자 크기가 하나씩 어긋나 다른 앱처럼 보인다.
class FieldRow extends StatelessWidget {
  final String label;
  final TextEditingController controller;

  /// 칸 앞 통화 기호 (`₩` · `$`).
  final String? prefix;

  /// 칸 뒤 단위 (`주`).
  final String? suffix;

  /// 소수점 자판을 띄우는가.
  final bool decimal;

  final List<TextInputFormatter>? inputFormatters;

  const FieldRow({
    super.key,
    required this.label,
    required this.controller,
    this.prefix,
    this.suffix,
    this.decimal = true,
    this.inputFormatters,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Text(label,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
        ),
        if (prefix != null)
          Text(prefix!,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary)),
        SizedBox(
          width: 130,
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.numberWithOptions(decimal: decimal),
            inputFormatters: inputFormatters,
            textAlign: TextAlign.right,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              // 입력 중인 칸도 **같은 둥근 상자**로, 테두리만 브랜드색.
              // 테마에 `focusedBorder`가 없어 위의 `border`(없음)로 떨어지면,
              // 누르는 순간 칸이 테두리 없는 네모로 바뀌었다.
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: context.brand, width: 1.4),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              hintText: '0',
            ),
          ),
        ),
        if (suffix != null) ...[
          const SizedBox(width: 3),
          Text(suffix!,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary)),
        ],
      ]),
    );
  }
}
