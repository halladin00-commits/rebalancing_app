/// 글이 잘리거나 낱말 가운데서 끊기는 곳을 **모든 화면에서** 찾는다 — 시험이 아니라 재는 도구.
///
///     flutter test tools/text_fit_probe_test.dart | grep -E "^(×|■)"
///
/// `×` 는 「…」로 잘린 글, `■` 는 낱말 가운데서 줄이 바뀐 글(`앞|뒤`)이다.
/// 기기나 빌드 없이 1분 안에 돈다. 시험용 글꼴은 숫자 · 영문 폭이 실제의 두 배라
/// 쓸모가 없어서, PC에 있는 실제 글꼴(Roboto · Noto Sans KR)을 불러와 그린다.
/// 폰의 글꼴과 똑같지는 않으니 아슬아슬한 자리는 에뮬레이터로 한 번 더 본다.
///
/// 사용자 폰은 360dp · 글자 1.15배쯤이다. 새 화면을 만들면 [screens]에 더한다.
library;

// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/all_settlement_screen.dart';
import 'package:rebalancing_app/screens/avg_cost_calculator_screen.dart';
import 'package:rebalancing_app/screens/bulk_transaction_screen.dart';
import 'package:rebalancing_app/screens/holdings_import_screen.dart';
import 'package:rebalancing_app/screens/item_detail_screen.dart';
import 'package:rebalancing_app/screens/item_form_screen.dart';
import 'package:rebalancing_app/screens/item_search_screen.dart';
import 'package:rebalancing_app/screens/more_screen.dart';
import 'package:rebalancing_app/screens/notices_screen.dart';
import 'package:rebalancing_app/screens/notification_settings_screen.dart';
import 'package:rebalancing_app/screens/onboarding_screen.dart';
import 'package:rebalancing_app/screens/organize_items_screen.dart';
import 'package:rebalancing_app/screens/portfolio_detail_screen.dart';
import 'package:rebalancing_app/screens/portfolio_form_screen.dart';
import 'package:rebalancing_app/screens/portfolio_graph_screen.dart';
import 'package:rebalancing_app/screens/portfolio_list_screen.dart';
import 'package:rebalancing_app/screens/portfolio_rebalance_screen.dart';
import 'package:rebalancing_app/screens/portfolio_reorder_screen.dart';
import 'package:rebalancing_app/screens/portfolio_settings_screen.dart';
import 'package:rebalancing_app/screens/portfolio_settlement_screen.dart';
import 'package:rebalancing_app/screens/rebalance_proposal_screen.dart';
import 'package:rebalancing_app/screens/rebalance_tab_screen.dart';
import 'package:rebalancing_app/screens/target_weights_screen.dart';
import 'package:rebalancing_app/screens/transaction_form_screen.dart';
import 'package:rebalancing_app/screens/transaction_history_screen.dart';
import 'package:rebalancing_app/screens/transaction_import_screen.dart';
import 'package:rebalancing_app/services/settlement_service.dart';
import 'package:rebalancing_app/utils/rebalancer.dart';
import 'package:rebalancing_app/widgets/word_text.dart';

import '../test/fixtures/pension.dart';

Future<void> load(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final b = File(f).readAsBytesSync();
    l.addFont(Future.value(ByteData.view(Uint8List.fromList(b).buffer)));
  }
  await l.load();
}

/// 단어 중간에서 줄이 바뀐 글 → 「…앞|뒤…」
List<String> brokenWords(WidgetTester t) {
  final out = <String>{};
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.hasSize) {
      final s = o.text.toPlainText();
      double? y;
      var prev = '';
      for (var i = 0; i < s.length; i++) {
        if (s[i] == '\u2060') continue;
        final box = o.getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: i + 1));
        if (box.isEmpty) continue;
        final top = (box.first.top + box.first.bottom) / 2;
        if (y != null && (top - y).abs() > 6 && i > 0) {
          final a = prev, b = s[i];
          if (a != ' ' && a != '\n' && b != ' ' && b != '\n' &&
              RegExp('[가-힣]').hasMatch('$a$b') && a != '·') {
            final from = (i - 14).clamp(0, s.length);
            out.add(('${s.substring(from, i)}|'
                    '${s.substring(i, (i + 6).clamp(0, s.length))}')
                .replaceAll('\u2060', ''));
          }
        }
        y = top;
        prev = s[i];
      }
    }
    o.visitChildren(visit);
  }

  visit(t.binding.rootElement!.renderObject!);
  return out.toList();
}

/// 「…」으로 줄어든 글
List<String> cutTexts(WidgetTester t) {
  final out = <String>{};
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.hasSize && o.didExceedMaxLines) {
      out.add(o.text.toPlainText().replaceAll('\u2060', ''));
    }
    o.visitChildren(visit);
  }
  visit(t.binding.rootElement!.renderObject!);
  return out.toList();
}

void main() {
  setUpAll(() async {
    const d = 'C:/flutter/bin/cache/artifacts/material_fonts';
    await load('Roboto', [
      '$d/roboto-regular.ttf',
      '$d/roboto-medium.ttf',
      '$d/roboto-bold.ttf',
      '$d/roboto-black.ttf'
    ]);
    await load('NotoKR', ['C:/Windows/Fonts/NotoSansKR-VF.ttf']);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({'locale': 'ko'});
    // 알림 설정 화면이 플러그인을 부른다
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('dexterous.com/flutter/local_notifications'),
            (call) async => null);
  });

  final screens = <String, Widget Function(Portfolio)>{
    '자산 탭': (_) => const Scaffold(body: PortfolioListScreen()),
    '리밸런싱 탭': (_) => const Scaffold(body: RebalanceTabScreen()),
    '포트 화면': (_) => const PortfolioDetailScreen(portfolioId: 'p'),
    '리밸런싱 화면': (_) => const PortfolioRebalanceScreen(portfolioId: 'p'),
    '조정 제안': (_) => const RebalanceProposalScreen(portfolioId: 'p'),
    '종목 정리': (_) => OrganizeItemsScreen(
        portfolioId: 'p', onEdit: (_, __) {}, onDelete: (_, __) {}),
    '목표 비중': (_) => const TargetWeightsScreen(portfolioId: 'p'),
    '묶음 안 비중': (pf) =>
        TargetWeightsScreen(portfolioId: 'p', groupId: pf.groups[1].id),
    '그래프': (_) => const PortfolioGraphScreen(portfolioId: 'p'),
    '종목 편집': (pf) => ItemFormScreen(item: pf.items[2], onSave: (_) {}),
    '전체 결산': (pf) => AllSettlementScreen(portfolios: [pf]),
    '포트 결산': (_) => PortfolioSettlementScreen(
        portfolioId: 'p',
        period: SettlementPeriod.monthly,
        initialKey: SettlementService.currentKey(SettlementPeriod.monthly)),
    '더보기': (_) => const Scaffold(body: MoreScreen()),
    '알림 설정': (_) => const NotificationSettingsScreen(),
    '공지사항': (_) => const NoticesScreen(),
    '종목 상세': (pf) => ItemDetailScreen(portfolioId: 'p', itemId: pf.items[2].id),
    '거래 입력': (pf) => TransactionFormScreen(portfolio: pf, item: pf.items[2]),
    '포트 만들기': (_) => PortfolioFormScreen(onSave: (_) {}),
    '잔고 캡처': (_) => const HoldingsImportScreen(portfolioId: 'p'),
    '평단 계산기': (_) => const AvgCostCalculatorScreen(),
    '일괄 거래': (pf) => BulkTransactionScreen(pf: pf, rb: Rebalancer.calculate(pf)!),
    '처음 안내': (_) => OnboardingScreen(onComplete: () {}),
    '종목 검색': (pf) => ItemSearchScreen(portfolio: pf),
    '포트 설정': (pf) => PortfolioSettingsScreen(portfolio: pf, onSave: (_) {}),
    '거래 내역': (_) => const TransactionHistoryScreen(portfolioId: 'p'),
    '엑셀 불러오기': (_) => const TransactionImportScreen(portfolioId: 'p'),
    '포트 순서': (_) => const PortfolioReorderScreen(),
  };

  for (final (w, scale) in [
    (411.0, 1.0),
    (360.0, 1.0),
    (360.0, 1.15),
    (360.0, 1.3),
    (320.0, 1.3),
  ]) {
    for (final e in screens.entries) {
      testWidgets('${e.key} · ${w.toInt()} × $scale', (t) async {
        t.view.devicePixelRatio = 1.0;
        t.view.physicalSize = Size(w, 3000);
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final pf = pensionFixture();
        pf.lastUpdated = DateTime.now().millisecondsSinceEpoch;
        final provider = PortfolioProvider();
        await t.runAsync(() => provider.addPortfolio(pf));
        await t.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
            ChangeNotifierProvider(create: (_) => MainCurrencyNotifier()),
            ChangeNotifierProvider(create: (_) => PortfolioSortNotifier()),
            ChangeNotifierProvider(create: (_) => LocaleProvider()),
          ],
          child: MaterialApp(
            theme: ThemeData(
                platform: TargetPlatform.android,
                fontFamily: 'Roboto',
                fontFamilyFallback: const ['NotoKR']),
            locale: const Locale('ko'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: e.value(pf),
          ),
        ));
        for (var i = 0; i < 8; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 15)));
          await t.pump(const Duration(milliseconds: 200));
        }
        // 접힌 묶음을 펼친다
        if (e.key == '포트 화면' || e.key == '포트 결산' || e.key == '리밸런싱 화면') {
          for (final x in ['채권', '주식']) {
            for (final f in [find.text(WordText.join(x)), find.text(x)]) {
              if (f.evaluate().isNotEmpty && e.key != '리밸런싱 화면') {
                await t.tap(f.first, warnIfMissed: false);
                await t.pump(const Duration(milliseconds: 400));
                await t.pump(const Duration(milliseconds: 400));
                break;
              }
            }
          }
        }
        t.takeException();
        for (final b in cutTexts(t)) {
          // ignore: avoid_print
          print('× ${e.key} · ${w.toInt()} × $scale: ${b.replaceAll('\n', '⏎')}');
        }
        for (final b in brokenWords(t)) {
          // ignore: avoid_print
          print('■ ${e.key} · ${w.toInt()} × $scale: ${b.replaceAll('\n', '⏎')}');
        }
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      });
    }
  }
}
