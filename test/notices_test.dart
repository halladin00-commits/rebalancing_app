import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/app_info.dart';
import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/screens/notices_screen.dart';
import 'package:rebalancing_app/services/release_notes.dart';
import 'package:rebalancing_app/widgets/list_card.dart';
import 'package:rebalancing_app/widgets/whats_new_card.dart';

/// 더보기 「공지사항」 — 판마다 바뀐 것 (2026-12-08 사용자 요청).
///
/// 원고는 `assets/release_notes.json` 하나이고 Play 출시 노트도 거기서
/// 만든다(`tools/release_notes.py`). 여기서는 **판을 올리고 원고를 잊는 일**과
/// **Play 500자 · 한 줄 제목**을 막는다.
void main() {
  List<Map<String, dynamic>> raw() =>
      (jsonDecode(File('assets/release_notes.json').readAsStringSync())
              as List)
          .cast<Map<String, dynamic>>();

  List<ReleaseNote> notes() => raw().map(ReleaseNote.fromJson).toList();

  /// Play에 들어가는 한 언어 본문 — `tools/release_notes.py`의 `body()`와 같은 모양.
  String playBody(Map<String, dynamic> e, String lang) {
    final t = e[lang] as Map<String, dynamic>;
    final lines = ['v${e['version']} — ${t['title']}'];
    for (final s in (t['sections'] as List).cast<Map<String, dynamic>>()) {
      lines
        ..add('')
        ..add('${s['emoji']} ${s['name']}')
        ..addAll((s['items'] as List).map((i) => '• $i'));
    }
    return lines.join('\n');
  }

  List<int> ver(String v) => v.split('.').map(int.parse).toList();

  group('기능 버튼', () {
    test('버튼은 아는 곳으로만, 두 언어 다 글자가 있다', () {
      for (final e in raw()) {
        final action = e['action'];
        for (final lang in const ['ko', 'en']) {
          final button = (e[lang] as Map<String, dynamic>)['button'];
          if (action == null) {
            expect(button, isNull,
                reason: '${e['version']}: 갈 곳 없는 버튼 글자 ($lang)');
          } else {
            expect(ReleaseAction.all, contains(action),
                reason: '${e['version']}: 모르는 곳 $action');
            expect((button as String?)?.trim(), isNotEmpty,
                reason: '${e['version']} $lang 버튼 글자가 없다');
          }
        }
      }
    });

    test('「새 기능」 띠가 알리는 판이 원고에 있고 버튼이 달려 있다', () {
      final n = notes().where((n) => n.version == WhatsNew.version);
      expect(n, hasLength(1), reason: '띠를 눌러도 펼칠 판이 없다');
      expect(n.first.action, isNotNull, reason: '띠에서 왔는데 기능으로 갈 버튼이 없다');
    });

    test('버튼 글자는 Play 출시 노트에 안 나간다', () {
      for (final e in raw()) {
        for (final lang in const ['ko', 'en']) {
          final button = (e[lang] as Map<String, dynamic>)['button'];
          if (button == null) continue;
          expect(playBody(e, lang).contains(button as String), isFalse);
        }
      }
    });
  });

  group('원고', () {
    test('맨 위 판이 앱 판 번호와 같다 — 판을 올리면 공지도 쓴다', () {
      expect(notes().first.version, appVersion,
          reason: 'assets/release_notes.json 맨 위에 $appVersion 판을 더하라');
    });

    test('새 판이 위로, 판 번호가 겹치지 않는다', () {
      final vs = notes().map((n) => ver(n.version)).toList();
      for (var i = 1; i < vs.length; i++) {
        final a = vs[i - 1], b = vs[i];
        final newer = a[0] != b[0]
            ? a[0] > b[0]
            : a[1] != b[1]
                ? a[1] > b[1]
                : a[2] > b[2];
        expect(newer, isTrue, reason: '${vs[i - 1]} 다음에 ${vs[i]}');
      }
    });

    test('판마다 한국어 · 영어가 다 있다', () {
      for (final e in raw()) {
        for (final lang in const ['ko', 'en']) {
          expect(e[lang], isNotNull, reason: '${e['version']} $lang');
          expect((e[lang]['title'] as String).trim(), isNotEmpty);
        }
      }
    });

    test('한국어 제목은 17자 이내 — 좁은 폰에서 문장 중간이 접히지 않게', () {
      for (final n in notes()) {
        final t = n.textFor('ko').title;
        expect(t.length, lessThanOrEqualTo(17), reason: '${n.version}: $t');
      }
    });

    test('Play 출시 노트는 언어마다 500자 이내', () {
      for (final e in raw()) {
        for (final lang in const ['ko', 'en']) {
          final n = playBody(e, lang).length;
          expect(n, lessThanOrEqualTo(500),
              reason: '${e['version']} $lang: $n자');
        }
      }
    });
  });

  group('화면', () {
    setUp(() => SharedPreferences.setMockInitialValues({'locale': 'ko'}));

    Future<void> pump(WidgetTester t,
        {String lang = 'ko',
        Size size = const Size(390, 1200),
        double scale = 1.0,
        String? openVersion}) async {
      t.view.devicePixelRatio = 1.0;
      t.view.physicalSize = size;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
        ],
        child: MaterialApp(
          locale: Locale(lang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: NoticesScreen(
              notes: Future.value(notes()), openVersion: openVersion),
        ),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('가장 새 판만 펼쳐져 있고, 지난 판은 누르면 펼친다', (t) async {
      await pump(t);
      final all = notes();
      final latest = all.first.textFor('ko');
      final prev = all[1].textFor('ko');

      expect(find.text('v${all.first.version}'), findsOneWidget);
      expect(find.text('지금 쓰는 판'), findsOneWidget);
      expect(find.text(latest.sections.first.items.first), findsOneWidget);
      expect(find.text(prev.title), findsOneWidget);
      expect(find.text(prev.sections.first.items.first), findsNothing,
          reason: '지난 판은 제목만');

      await t.tap(find.text(prev.title));
      await t.pumpAndSettle();
      expect(find.text(prev.sections.first.items.first), findsOneWidget);

      await t.tap(find.text(latest.title));
      await t.pumpAndSettle();
      expect(find.text(latest.sections.first.items.first), findsNothing,
          reason: '펼친 것은 다시 누르면 접힌다');
    });

    testWidgets('「새 기능」 띠가 알리는 판을 펼쳐서 연다 — 맨 위가 아니어도', (t) async {
      final all = notes();
      final target = all[1];
      await pump(t, openVersion: target.version);
      expect(find.text(target.textFor('ko').sections.first.items.first),
          findsOneWidget);
      expect(find.text(all.first.textFor('ko').sections.first.items.first),
          findsNothing,
          reason: '띠가 가리킨 판만 펼친다');
    });

    testWidgets('원고에 없는 판을 가리키면 맨 위 판을 펼친다', (t) async {
      await pump(t, openVersion: '0.0.1');
      expect(find.text(notes().first.textFor('ko').sections.first.items.first),
          findsOneWidget);
    });

    testWidgets('기능 버튼은 펼친 카드의 맨 위에 — 띠에서 온 사람이 스크롤 없이 본다',
        (t) async {
      final withButton = notes().firstWhere((n) => n.action != null);
      await pump(t, openVersion: withButton.version);
      final label = withButton.textFor('ko').button!;
      expect(find.text(label), findsOneWidget);
      final firstItem =
          find.text(withButton.textFor('ko').sections.first.items.first);
      expect(t.getTopLeft(find.text(label)).dy,
          lessThan(t.getTopLeft(firstItem).dy),
          reason: '버튼이 내용보다 위');
    });

    testWidgets('끝까지 올리면 마지막 판이 폰의 아래 버튼 줄(네비바) 위에서 끝난다',
        (t) async {
      // 안드로이드 15부터 앱이 화면 끝까지 그린다 — 아래 버튼 줄이 목록 위에
      // 뜬다. 여백에 그 높이를 안 넣어서 마지막 판이 가렸다(2026-12-10 사용자 지적).
      const navBar = 48.0, height = 700.0;
      t.view.padding = const FakeViewPadding(bottom: navBar);
      addTearDown(t.view.resetPadding);
      await pump(t, size: const Size(390, height));
      await t.drag(find.byType(ListView), const Offset(0, -10000));
      await t.pumpAndSettle();
      final last = find.ancestor(
          of: find.text('v${notes().last.version}'),
          matching: find.byType(ListCard));
      expect(t.getBottomLeft(last).dy, lessThanOrEqualTo(height - navBar));
    });

    testWidgets('첫 출시처럼 내용이 없는 판은 펼치는 표시가 없다', (t) async {
      await pump(t);
      final first = notes().last;
      expect(first.textFor('ko').sections, isEmpty);
      await t.scrollUntilVisible(find.text('v${first.version}'), 300);
      expect(find.text(first.textFor('ko').title), findsOneWidget);
      // 펼쳐진 맨 위 판의 「접기」 하나, 접힌 지난 판들의 「펼치기」 —
      // 내용 없는 첫 출시는 어느 쪽도 없다
      expect(find.byIcon(Icons.expand_more),
          findsNWidgets(notes().length - 2));
    });

    for (final lang in const ['ko', 'en']) {
      testWidgets('좁은 폰 · 큰 글씨에서도 넘치지 않는다 ($lang)', (t) async {
        await pump(t, lang: lang, size: const Size(320, 1400), scale: 1.3);
        expect(t.takeException(), isNull);
        // 시험용 글꼴은 글자를 넓게 그려 맨 위 판이 화면을 넘게 길어진다
        final prev = find.text(notes()[1].textFor(lang).title);
        await t.scrollUntilVisible(prev, 300);
        await t.tap(prev);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  });

  test('더보기 — 공지사항은 판별 내역, 투자 유의 문구는 따로 한 줄', () {
    final s = File('lib/screens/more_screen.dart').readAsStringSync();
    final notice = s.substring(s.indexOf('label: l10n.notice,'));
    expect(notice.substring(0, 300).contains('NoticesScreen()'), isTrue);
    expect(s.contains('label: l10n.disclaimerTitle,'), isTrue);
    expect(s.contains('DisclaimerDialog.showAlways(context)'), isTrue);
  });
}
