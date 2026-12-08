import 'package:flutter/material.dart';

import '../app_info.dart';
import '../main.dart';
import '../services/release_notes.dart';
import '../theme/design_system.dart';
import '../utils/date_label.dart';
import '../widgets/brand_header.dart';
import '../widgets/list_card.dart';

/// 공지사항 — 판마다 무엇이 바뀌었나 (2026-12-08 사용자 요청).
///
/// 사용자는 이 메뉴를 원래 패치노트를 넣으려고 만들었다. 그동안은 투자 유의
/// 문구만 열렸다 — 그 문구는 더보기에 「서비스 이용 안내 및 면책고지」로 따로
/// 한 줄을 두었다.
///
/// - 맨 위(가장 새 판)만 펼쳐 둔다. 나머지는 제목만 — 누르면 펼친다.
/// - 내용은 `assets/release_notes.json`. Play 출시 노트와 같은 원고다.
/// - 업데이트를 알리는 「새 기능」 띠와는 다르다. 띠는 큰 기능에 한 번,
///   여기는 판마다 쌓이는 기록이다.
class NoticesScreen extends StatefulWidget {
  /// 시험이 원고를 바꿔 넣을 때만 쓴다.
  final Future<List<ReleaseNote>>? notes;

  const NoticesScreen({super.key, this.notes});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  late final Future<List<ReleaseNote>> _notes =
      widget.notes ?? loadReleaseNotes();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: context.scaffoldBg,
      body: Column(children: [
        BrandHeader(
          title: l10n.notice,
          titleSize: 17,
          titleWeight: FontWeight.w700,
          leading: IconButton(
            tooltip: l10n.a11yBack,
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<ReleaseNote>>(
            future: _notes,
            builder: (context, snap) {
              final notes = snap.data;
              if (notes == null) return const SizedBox.shrink();
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: [
                  for (var i = 0; i < notes.length; i++) ...[
                    if (i > 0) const SizedBox(height: DS.cardGap),
                    _ReleaseCard(note: notes[i], initiallyOpen: i == 0),
                  ],
                ],
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// 한 판. 머리(판 · 달 · 제목)를 누르면 펼치고 접는다.
class _ReleaseCard extends StatefulWidget {
  final ReleaseNote note;
  final bool initiallyOpen;

  const _ReleaseCard({required this.note, required this.initiallyOpen});

  @override
  State<_ReleaseCard> createState() => _ReleaseCardState();
}

class _ReleaseCardState extends State<_ReleaseCard> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lang = dateLang(context);
    final note = widget.note;
    final text = note.textFor(lang);
    final hasBody = text.sections.any((s) => s.items.isNotEmpty);
    final current = note.version == appVersion;

    final head = InkWell(
      onTap: hasBody ? () => setState(() => _open = !_open) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('v${note.version}',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: context.brand)),
                    Text(fmtYearMonth(note.month, lang),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.textTertiary)),
                    // 지금 깔린 판 — 어디까지가 내 앱에 들어 있는지
                    if (current)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: context.brandTint,
                          borderRadius: BorderRadius.circular(DS.chipRadius),
                        ),
                        child: Text(l10n.noticesCurrent,
                            style: TextStyle(
                                fontSize: DS.caption,
                                fontWeight: FontWeight.w800,
                                color: context.brand)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(text.title,
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: context.textPrimary)),
              ],
            ),
          ),
          if (hasBody) ...[
            const SizedBox(width: 8),
            Icon(_open ? Icons.expand_less : Icons.expand_more,
                size: 22, color: context.textTertiary),
          ],
        ]),
      ),
    );

    return ListCard(rows: [
      head,
      if (_open && hasBody)
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in text.sections)
                if (s.items.isNotEmpty) ...[
                  Text(s.name,
                      style: TextStyle(
                          fontSize: DS.groupLabel,
                          fontWeight: FontWeight.w800,
                          color: context.sectionLabel)),
                  const SizedBox(height: 6),
                  for (final item in s.items) _bullet(context, item),
                  const SizedBox(height: 8),
                ],
            ],
          ),
        ),
    ]);
  }

  Widget _bullet(BuildContext context, String item) {
    final style = TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.55,
        color: context.textPrimary);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•', style: style.copyWith(color: context.textTertiary)),
          const SizedBox(width: 7),
          Expanded(child: Text(item, style: style)),
        ],
      ),
    );
  }
}
