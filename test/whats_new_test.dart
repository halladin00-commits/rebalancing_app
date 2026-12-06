import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/services/settlement_service.dart';
import 'package:rebalancing_app/widgets/whats_new_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 업데이트 뒤 자산 화면에 한 번 뜨는 「새 기능」 띠.
void main() {
  Widget host(Widget child) => MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ko'), Locale('en')],
        home: Scaffold(body: child),
      );

  const title = '결산에서 배당 보기';

  group('누구에게 띄우나', () {
    test('새로 깐 기기(온보딩 전)는 본 것으로 친다', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await WhatsNew.markIfFreshInstall(prefs, onboardingDone: false);
      expect(await WhatsNew.due(), isFalse);
    });

    test('전부터 쓰던 사람(온보딩 마침)이 업데이트하면 띄운다', () async {
      SharedPreferences.setMockInitialValues({'onboarding_done': true});
      final prefs = await SharedPreferences.getInstance();
      await WhatsNew.markIfFreshInstall(prefs, onboardingDone: true);
      expect(await WhatsNew.due(), isTrue);
    });

    test('예전 알림을 본 사람도 새 알림은 본다', () async {
      SharedPreferences.setMockInitialValues(
          {'whats_new_seen_v1': 'something_older'});
      expect(await WhatsNew.due(), isTrue);
    });
  });

  test('보러 가기는 연간 결산 — 1월에는 지난해', () {
    expect(WhatsNew.yearToShow(DateTime(2026, 12, 15)),
        const PeriodKey(2026, 0));
    expect(WhatsNew.yearToShow(DateTime(2027, 1, 3)),
        const PeriodKey(2026, 0));
    expect(WhatsNew.yearToShow(DateTime(2027, 2, 1)),
        const PeriodKey(2027, 0));
  });

  testWidgets('띄울 때는 백업 알림 대신 띠, ✕로 닫으면 다시 안 나온다', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(host(WhatsNewCard(
        onOpen: () {}, fallback: const Text('백업 알림 자리'))));
    await t.pumpAndSettle();
    expect(find.text(title), findsOneWidget);
    expect(find.text('새 기능'), findsOneWidget);
    expect(find.text('백업 알림 자리'), findsNothing);

    await t.tap(find.byTooltip('닫기'));
    await t.pumpAndSettle();
    expect(find.text(title), findsNothing);
    expect(find.text('백업 알림 자리'), findsOneWidget);
    expect(await WhatsNew.due(), isFalse);

    // 앱을 다시 켠 것처럼 새로 그려도 안 나온다
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(host(WhatsNewCard(
        onOpen: () {}, fallback: const Text('백업 알림 자리'))));
    await t.pumpAndSettle();
    expect(find.text(title), findsNothing);
  });

  testWidgets('띠를 누르면 결산으로 보내고 다시 안 나온다', (t) async {
    SharedPreferences.setMockInitialValues({});
    var opened = 0;
    await t.pumpWidget(host(WhatsNewCard(
        onOpen: () => opened++, fallback: const SizedBox())));
    await t.pumpAndSettle();
    await t.tap(find.text(title));
    await t.pumpAndSettle();
    expect(opened, 1);
    expect(find.text(title), findsNothing);
    expect(await WhatsNew.due(), isFalse);
  });

  testWidgets('좁은 폰 · 큰 글자에서도 한 줄 (넘치거나 줄바꿈 없이)', (t) async {
    SharedPreferences.setMockInitialValues({});
    for (final lang in ['ko', 'en']) {
      await t.pumpWidget(MaterialApp(
        locale: Locale(lang),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('ko'), Locale('en')],
        home: MediaQuery(
          data: const MediaQueryData(
              size: Size(320, 640), textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320 - 32, // 자산 화면 좌우 여백 16씩
                child: WhatsNewCard(onOpen: () {}, fallback: const SizedBox()),
              ),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      final label = find.text(lang == 'ko' ? title : 'See dividends in Returns');
      expect(label, findsOneWidget);
      final p = t.renderObject<RenderParagraph>(label);
      expect(p.didExceedMaxLines, isFalse, reason: '$lang: 글이 잘렸다');
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('이미 봤으면 백업 알림 자리를 그대로 둔다', (t) async {
    SharedPreferences.setMockInitialValues(
        {'whats_new_seen_v1': WhatsNew.current});
    await t.pumpWidget(host(WhatsNewCard(
        onOpen: () {}, fallback: const Text('백업 알림 자리'))));
    await t.pumpAndSettle();
    expect(find.text(title), findsNothing);
    expect(find.text('백업 알림 자리'), findsOneWidget);
  });
}
