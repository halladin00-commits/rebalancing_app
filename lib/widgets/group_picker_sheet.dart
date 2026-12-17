import 'package:flutter/material.dart';

import '../main.dart';
import '../models/portfolio.dart';

/// 「어느 묶음에 넣을까요?」 시트가 돌려주는 값.
/// 그 밖의 문자열은 고른 묶음의 id다. 닫으면 null.
const groupPickNone = '';
const groupPickCreate = '\u0000new';

/// 「어느 묶음에 넣을까요?」 — 묶지 않음 · 있는 묶음 · (있으면) 새 묶음 만들기.
///
/// 종목 추가 폼과 잔고 캡처 불러오기가 같이 쓴다. [createLabel]이 null이면
/// 「새 묶음 만들기」 줄이 없다(불러오기 — 새 묶음은 종목 정리에서 만든다).
Future<String?> showGroupPickerSheet(
  BuildContext context, {
  required List<ItemGroup> groups,
  required Map<String, int> sizes,
  required String current,
  String? createLabel,
}) {
  final isKo = Localizations.localeOf(context).languageCode == 'ko';
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: context.cardBg,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) {
      Widget option(String value, Widget label, {IconData? icon}) {
        final on = value == current;
        return InkWell(
          onTap: () => Navigator.pop(ctx, value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(children: [
              Expanded(child: label),
              const SizedBox(width: 10),
              Icon(
                  icon ??
                      (on ? Icons.check_circle : Icons.radio_button_unchecked),
                  size: 21,
                  color:
                      icon != null || on ? context.brand : context.textDisabled),
            ]),
          ),
        );
      }

      TextStyle strong(Color c) =>
          TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: c);
      return SafeArea(
        child: Padding(
          // 시트도 아래 네비바에 가린다
          padding:
              EdgeInsets.only(bottom: 8 + MediaQuery.paddingOf(ctx).bottom),
          child: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                    child: Text(
                        isKo ? '어느 묶음에 넣을까요?' : 'Add to which group?',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: context.textPrimary)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text(
                        isKo
                            ? '나중에 「종목 정리」에서 바꿀 수 있습니다'
                            : 'You can change it later in Organize',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: context.textSecondary)),
                  ),
                  option(
                      groupPickNone,
                      Text(isKo ? '묶지 않음' : 'None',
                          style: strong(context.textPrimary))),
                  for (final g in groups)
                    option(
                        g.id,
                        Text.rich(TextSpan(children: [
                          TextSpan(
                              text: g.name, style: strong(context.textPrimary)),
                          TextSpan(
                              text: isKo
                                  ? ' · ${sizes[g.id] ?? 0}종목'
                                  : ' · ${sizes[g.id] ?? 0}',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: context.textSecondary)),
                        ]))),
                  if (createLabel != null)
                    option(groupPickCreate,
                        Text(createLabel, style: strong(context.brandOnLight)),
                        icon: current == groupPickCreate
                            ? Icons.check_circle
                            : Icons.add_circle_outline),
                ]),
          ),
        ),
      );
    },
  );
}
