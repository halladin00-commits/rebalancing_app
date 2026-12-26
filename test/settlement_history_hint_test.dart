import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/screens/all_settlement_screen.dart';
import 'package:rebalancing_app/screens/portfolio_settlement_screen.dart';
import 'package:rebalancing_app/services/settlement_service.dart';
import 'package:rebalancing_app/widgets/excluded_banner.dart';
import 'package:rebalancing_app/widgets/settlement_chart.dart';
import 'package:rebalancing_app/widgets/word_text.dart';

import 'settlement_start_price_test.dart' show fakeYahoo;

/// 잔고만 넣고 시작한 포트는 그동안의 평가손익이 **넣은 날이 든 기간**에 몰린다.
/// 결산 화면이 그 기간에서만 「거래 내역이 하루치뿐」이라고 알리는지 본다.
void main() {
  PortfolioItem item(String id, List<DateTime> buys,
          {bool cash = false, String ticker = ''}) =>
      PortfolioItem(
        id: id,
        name: id,
        ticker: ticker,
        market: 'KR',
        isCash: cash,
        shares: cash ? 1000 : 0,
        currentPrice: 1330,
        createdAt: '2026-01-02',
        transactions: [
          for (var i = 0; i < buys.length; i++)
            StockTransaction(
                id: '$id$i', date: buys[i], quantity: 1, price: 100),
        ],
      )..syncFromTransactions();

  Portfolio pf(List<PortfolioItem> items, {String name = 'p'}) => Portfolio(
      id: name,
      name: name,
      lastUpdated: DateTime.now().millisecondsSinceEpoch,
      items: items);

  const week = SettlementPeriod.weekly, month = SettlementPeriod.monthly;
  const quarter = SettlementPeriod.quarterly, year = SettlementPeriod.yearly;

  // 10월 15일 목요일 — 42주(10/12~10/18), 4분기
  final day = DateTime(2026, 10, 15, 9, 30);
  final sameDay = DateTime(2026, 10, 15, 15);

  group('그 하루가 든 기간인가', () {
    test('주 · 달 · 분기 · 해 모두 그 기간에서만 참이다', () {
      final p = pf([
        item('a', [day]),
        item('b', [sameDay]),
        item('cash', [], cash: true),
      ]);
      for (final (period, hit, misses) in const [
        (week, PeriodKey(2026, 42), [PeriodKey(2026, 41), PeriodKey(2026, 43)]),
        (month, PeriodKey(2026, 10), [PeriodKey(2026, 9), PeriodKey(2026, 11)]),
        (quarter, PeriodKey(2026, 4), [PeriodKey(2026, 3), PeriodKey(2027, 1)]),
        (year, PeriodKey(2026, 0), [PeriodKey(2025, 0), PeriodKey(2027, 0)]),
      ]) {
        expect(SettlementService.onlyTradeDayIn(p, period, hit), isTrue,
            reason: '$period');
        for (final k in misses) {
          expect(SettlementService.onlyTradeDayIn(p, period, k), isFalse,
              reason: '$period ${k.year}-${k.sub}');
        }
      }
    });

    test('기간의 첫날 0시도 마지막 날 밤도 그 기간이다', () {
      for (final (d, key) in [
        (DateTime(2026, 10, 12), const PeriodKey(2026, 42)),
        (DateTime(2026, 10, 18, 23, 59), const PeriodKey(2026, 42)),
        (DateTime(2026, 10, 19), const PeriodKey(2026, 43)),
        (DateTime(2027, 1, 2, 10), const PeriodKey(2026, 53)),
      ]) {
        final p = pf([item('a', [d])]);
        expect(
            [
              for (final k in const [
                PeriodKey(2026, 41),
                PeriodKey(2026, 42),
                PeriodKey(2026, 43),
                PeriodKey(2026, 53),
                PeriodKey(2027, 1),
              ])
                if (SettlementService.onlyTradeDayIn(p, week, k)) k
            ],
            [key],
            reason: '$d');
      }
    });

    test('다른 날 거래가 하나라도 있으면 어느 기간에서도 아니다', () {
      final other = DateTime(2026, 10, 16);
      for (final p in [
        pf([item('a', [day]), item('b', [other])]),
        pf([item('a', [day, other])]),
      ]) {
        expect(
            SettlementService.onlyTradeDayIn(
                p, month, const PeriodKey(2026, 10)),
            isFalse);
      }
    });

    test('종목이 없거나 예수금뿐이면 알릴 것이 없다', () {
      for (final p in [
        pf([]),
        pf([item('cash', [], cash: true)]),
      ]) {
        expect(
            SettlementService.onlyTradeDayIn(p, year, const PeriodKey(2026, 0)),
            isFalse);
      }
    });
  });

  group('결산 화면', () {
    final closes = {
      for (var i = 0; i < 340; i++) DateTime(2026, 1, 1 + i): 1000.0 + i,
    };

    setUp(() {
      SharedPreferences.setMockInitialValues(
          {'locale': 'ko', 'main_currency': 'KRW'});
      SettlementService.resetForTest();
      SettlementService.debugNow = DateTime(2026, 11, 27, 14); // 48주 금요일
    });
    tearDown(SettlementService.resetForTest);

    /// 10월 15일 하루에 다 산 포트. [before]를 주면 그 앞의 거래도 있다.
    Portfolio account(String name, String ticker, {DateTime? before}) => pf([
          item('$name 종목', [if (before != null) before, day], ticker: ticker),
        ], name: name);

    Future<void> wait(WidgetTester t) async {
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    /// [id]의 결산을 연다. 없으면 전체 결산.
    void screen(String name, List<Portfolio> Function() pfs, String? id,
            Future<void> Function(WidgetTester) body) =>
        testWidgets(
            name,
            (t) => http.runWithClient(() async {
                  t.view.devicePixelRatio = 1.0;
                  t.view.physicalSize = const Size(411, 2600);
                  addTearDown(t.view.reset);
                  final provider = PortfolioProvider();
                  for (final p in pfs()) {
                    await t.runAsync(() => provider.addPortfolio(p));
                  }
                  await t.pumpWidget(MultiProvider(
                    providers: [
                      ChangeNotifierProvider.value(value: provider),
                      ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
                      ChangeNotifierProvider(
                          create: (_) => MainCurrencyNotifier()),
                    ],
                    child: MaterialApp(
                      locale: const Locale('ko'),
                      localizationsDelegates:
                          AppLocalizations.localizationsDelegates,
                      supportedLocales: AppLocalizations.supportedLocales,
                      home: id == null
                          ? AllSettlementScreen(portfolios: provider.portfolios)
                          : PortfolioSettlementScreen(portfolioId: id),
                    ),
                  ));
                  await wait(t);
                  await body(t);
                  // 저장 예약까지 흘려보낸다
                  await t.pumpWidget(const SizedBox());
                  await t.pump(const Duration(seconds: 20));
                },
                () => fakeYahoo({'000001.KS': closes, '000002.KS': closes})));

    /// 차트에서 [key]를 고른다 — 금액이 있어 누를 수 있는 칸이어야 한다.
    Future<void> pick(WidgetTester t, PeriodKey key) async {
      final chart =
          t.widget<SettlementChart>(find.byType(SettlementChart).first);
      expect(chart.bars.where((b) => b.key == key), isNotEmpty);
      chart.onSelect(key);
      await wait(t);
    }

    /// 지금 떠 있는 안내의 제목. 안 떠 있으면 null.
    String? hint(WidgetTester t) {
      final texts = find.descendant(
          of: find.byType(HistoryHintBanner), matching: find.byType(WordText));
      if (texts.evaluate().isEmpty) return null;
      return t.widgetList<WordText>(texts).first.text;
    }

    const title = '거래 내역이 하루치뿐입니다';

    for (final (name, id) in [('전체 결산', null), ('포트별 결산', 'ISA')]) {
      screen('$name — 그 하루가 든 기간에서만 알린다', () => [account('ISA', '000001')],
          id, (t) async {
        expect(hint(t), isNull, reason: '11월');
        await pick(t, const PeriodKey(2026, 10));
        expect(hint(t), title, reason: '10월');

        await t.tap(find.text('주간').first);
        await wait(t);
        expect(hint(t), isNull, reason: '48주');
        await pick(t, const PeriodKey(2026, 42));
        expect(hint(t), title, reason: '42주');
        await pick(t, const PeriodKey(2026, 43));
        expect(hint(t), isNull, reason: '43주');

        await t.tap(find.text('분기').first);
        await wait(t);
        expect(hint(t), title, reason: '4분기');
        await t.tap(find.text('연간').first);
        await wait(t);
        expect(hint(t), title, reason: '2026년');
      });
    }

    screen(
        '전체 결산 — 거래를 다 넣은 포트가 섞여 있으면 어느 포트인지 밝힌다',
        () => [
              account('메인', '000002', before: DateTime(2026, 2, 2)),
              account('ISA', '000001'),
            ],
        null, (t) async {
      expect(hint(t), isNull, reason: '11월');
      await pick(t, const PeriodKey(2026, 10));
      expect(hint(t), 'ISA · $title', reason: '10월');
      // 메인만 있던 달
      await pick(t, const PeriodKey(2026, 9));
      expect(hint(t), isNull, reason: '9월');
    });

    screen(
        '전체 결산 — 모두 하루치면 이름을 늘어놓지 않는다',
        () => [account('메인', '000002'), account('ISA', '000001')],
        null, (t) async {
      await pick(t, const PeriodKey(2026, 10));
      expect(hint(t), title);
    });

    screen(
        '포트별 결산 — 거래가 이틀 이상이면 알리지 않는다',
        () => [account('메인', '000002', before: DateTime(2026, 2, 2))],
        '메인', (t) async {
      await pick(t, const PeriodKey(2026, 10));
      expect(hint(t), isNull);
    });
  });
}
