import 'package:flutter/material.dart';

import '../main.dart';
import '../models/portfolio.dart';

/// 묶음 이름을 묻는다. 비었거나 이미 있는 이름이면 다시 묻는다.
///
/// 종목 정리(묶기 · 이름 바꾸기)와 종목 추가(새 묶음 만들기)가 같이 쓴다.
/// [except]는 이름을 바꾸는 그 묶음 — 제 이름과 겹치는 건 괜찮다.
Future<String?> askGroupName(
  BuildContext context, {
  required Iterable<ItemGroup> groups,
  String initial = '',
  String? except,
}) async {
  final isKo = Localizations.localeOf(context).languageCode == 'ko';
  final ctl = TextEditingController(text: initial);
  String? error;
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
      void submit() {
        final v = ctl.text.trim();
        if (v.isEmpty) {
          setLocal(() => error = isKo ? '이름을 넣어 주세요' : 'Enter a name');
          return;
        }
        if (groups.any((g) => g.id != except && g.name == v)) {
          setLocal(
              () => error = isKo ? '같은 이름의 묶음이 있어요' : 'That name is taken');
          return;
        }
        Navigator.pop(ctx, v);
      }

      return AlertDialog(
        title: Text(isKo ? '묶음 이름' : 'Group name'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          maxLength: ItemGroup.maxNameLength,
          decoration: InputDecoration(
            hintText: isKo ? '예: 채권' : 'e.g. Bonds',
            errorText: error,
          ),
          onSubmitted: (_) => submit(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.l10n.cancel)),
          TextButton(onPressed: submit, child: Text(context.l10n.save)),
        ],
      );
    }),
  );
  // 여기서 dispose하지 않는다 — 대화상자가 닫히는 애니메이션 동안 칸이
  // 아직 이 컨트롤러를 쓴다(쓰고 나서 버린 것을 건드려 오류가 난다).
  return name;
}
