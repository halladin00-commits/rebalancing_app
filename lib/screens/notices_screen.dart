import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_info.dart';
import '../main.dart';
import '../models/portfolio.dart';
import '../services/release_notes.dart';
import '../theme/design_system.dart';
import '../utils/date_label.dart';
import '../widgets/brand_header.dart';
import '../widgets/list_card.dart';
import '../widgets/word_text.dart';
import 'avg_cost_calculator_screen.dart';
import 'main_shell.dart';
import 'notification_settings_screen.dart';
import 'portfolio_detail_screen.dart';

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

  /// 펼쳐서 열 판. 「새 기능」 띠가 알리는 판이다 — 기능 판을 건너뛰고 고침
  /// 판으로 바로 온 사람은 맨 위가 고침 판이라, 그냥 열면 기능 판이 접혀
  /// 있다. 없으면(또는 원고에 없는 판이면) 맨 위 판.
  final String? openVersion;

  const NoticesScreen({super.key, this.notes, this.openVersion});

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
              if (notes == null || notes.isEmpty) {
                return const SizedBox.shrink();
              }
              final want = widget.openVersion;
              final open = notes.any((n) => n.version == want)
                  ? want
                  : notes.first.version;
              // 아래 버튼 줄(네비바)이 목록 위에 떠 있다 — 그 높이만큼 더 비운다.
              // 안 비우면 끝까지 올려도 마지막 판이 가린다(2026-12-10 사용자 지적).
              return ListView(
                padding: EdgeInsets.fromLTRB(
                    16, 14, 16, 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  for (var i = 0; i < notes.length; i++) ...[
                    if (i > 0) const SizedBox(height: DS.cardGap),
                    _ReleaseCard(
                        note: notes[i],
                        initiallyOpen: notes[i].version == open),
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

    // 기능으로 가는 버튼 — 펼친 카드의 **맨 위**에 둔다. 띠에서 한 단계를
    // 더 거쳐 오는 만큼, 스크롤 없이 보여야 기능까지 가는 사람이 덜 준다.
    final action = note.action;
    final button = text.button;
    final hasButton = action != null &&
        button != null &&
        ReleaseAction.all.contains(action);

    return ListCard(rows: [
      head,
      if (_open && hasBody)
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasButton) ...[
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: TextButton(
                    onPressed: () => _run(context, action),
                    style: TextButton.styleFrom(
                      backgroundColor: context.brandTint,
                      foregroundColor: context.brand,
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(DS.buttonRadius)),
                    ),
                    child: Text(button,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 14),
              ],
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

  /// 버튼이 가는 곳 — [ReleaseAction].
  void _run(BuildContext context, String action) {
    final nav = Navigator.of(context);
    switch (action) {
      case ReleaseAction.notifSettings:
        nav.push(MaterialPageRoute(
            builder: (_) => const NotificationSettingsScreen()));
      case ReleaseAction.avgCalc:
        nav.push(MaterialPageRoute(
            builder: (_) => const AvgCostCalculatorScreen()));
      case ReleaseAction.settlement:
        // 결산은 탭이다 — 공지사항을 닫고 셸에서 그 탭으로 옮긴다
        nav.popUntil((r) => r.isFirst);
        MainShell.tabRequest.value = MainShell.settlementTab;
      case ReleaseAction.groupItems:
        _openGrouping(context);
    }
  }

  /// 「종목 묶으러 가기」 — 묶는 화면(종목 정리)까지 바로 간다.
  ///
  /// 묶기는 포트폴리오마다 한다. 하나면 묻지 않고 열고, 여럿이면 고르게 한다.
  /// 묶을 종목이 아직 없으면 자산 탭으로 — 종목부터 넣어야 한다.
  Future<void> _openGrouping(BuildContext context) async {
    final nav = Navigator.of(context);
    final pfs = [
      for (final p in context.read<PortfolioProvider>().portfolios)
        if (p.items.any((i) => !i.isCash)) p
    ];
    var id = pfs.isEmpty ? null : pfs.first.id;
    if (pfs.length > 1) {
      id = await _pickPortfolio(context, pfs);
      if (id == null) return; // 고르지 않고 닫았다
    }
    final portfolioId = id;
    nav.popUntil((r) => r.isFirst);
    MainShell.tabRequest.value = MainShell.assetsTab;
    if (portfolioId == null) return;
    nav.push(MaterialPageRoute(
        builder: (_) =>
            PortfolioDetailScreen(portfolioId: portfolioId, organize: true)));
  }

  Future<String?> _pickPortfolio(BuildContext context, List<Portfolio> pfs) {
    final isKo = Localizations.localeOf(context).languageCode == 'ko';
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.cardBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(isKo ? '어느 포트폴리오를 묶을까요?' : 'Which portfolio?',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary)),
              ),
              for (final p in pfs)
                InkWell(
                  onTap: () => Navigator.pop(ctx, p.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 13),
                    child: Row(children: [
                      Expanded(
                        child: Text(p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: context.textPrimary)),
                      ),
                      const SizedBox(width: 10),
                      Icon(Icons.chevron_right,
                          size: 20, color: context.textTertiary),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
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
          Expanded(child: WordText(item, style: style)),
        ],
      ),
    );
  }
}
