import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/models/portfolio.dart';

/// 알림을 눌러 들어오면 시세부터 새로 받는다 (2026-12-10 검토).
///
/// 자산 탭의 자동 새로고침은 앱을 새로 켤 때만 돌았다. 뒤에 떠 있던 앱으로
/// 알림을 눌러 돌아오면 몇 시간 전 시세 그대로라, 알림의 수익률 · 허용 편차와
/// 화면이 어긋났다. 셸(알림 누름)과 자산 탭(앱 켤 때)이 같은 규칙을 부른다 —
/// [PortfolioProvider.needsRefresh]. 여기서는 그 규칙을 본다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PortfolioProvider provider;
  final now = DateTime(2026, 12, 10, 16, 1);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    provider = PortfolioProvider();
    // 생성자가 비동기로 읽는다 — 끝날 때까지 한 틱 기다린다
    await Future<void>.delayed(Duration.zero);
  });

  // 환율 자동을 끈다 — 새로고침이 시세 서버에 가지 않게
  Portfolio pf(String id, DateTime? updated) => Portfolio(
      id: id,
      name: id,
      exchangeAuto: false,
      lastUpdated: updated?.millisecondsSinceEpoch);

  test('포트가 없으면 받을 것이 없다', () {
    expect(provider.needsRefresh(now), isFalse);
  });

  test('한 번도 안 받은 포트가 있으면 받는다', () async {
    await provider.addPortfolio(pf('a', null));
    expect(provider.needsRefresh(now), isTrue);
  });

  test('5분 안이면 그대로, 몇 시간 지난 포트가 하나라도 있으면 받는다', () async {
    await provider
        .addPortfolio(pf('a', now.subtract(const Duration(minutes: 4))));
    expect(provider.needsRefresh(now), isFalse);
    await provider.addPortfolio(pf('b', now.subtract(const Duration(hours: 3))));
    expect(provider.needsRefresh(now), isTrue);
  });

  // 앱으로 돌아오면 시세를 받는다(2026-12-10). 백업을 복원할 때는 파일을 고르고
  // 돌아오는 순간 그 새로고침이 먼저 시작되고, 복원은 확인을 누른 뒤에 들어온다.
  // 받는 중이라 그냥 넘어가면 복원한 포트는 백업할 때의 가격으로 남고, 결산은
  // 그 가격을 진행 중인 기간의 끝값으로 쓴다.
  test('받는 중에 복원하면 끝난 뒤 복원한 포트로 한 번 더 받는다', () async {
    // 시세 서버가 늦게 답한다 — 폰에서처럼 첫 새로고침이 받는 동안 복원이 끝난다
    final slow = MockClient((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return http.Response('', 404);
    });
    await http.runWithClient(() async {
      await provider.addPortfolio(Portfolio(
        id: 'old',
        name: 'old',
        exchangeAuto: false,
        items: [
          PortfolioItem(
              id: 'i', name: 'SPY', ticker: 'SPY', market: 'US', shares: 1),
        ],
      ));
      final first = provider.refreshAll(); // 앱으로 돌아온 순간 시작된 새로고침
      await provider.replaceAll([pf('restored', null)]); // 그 사이 복원
      expect(provider.refreshing, isTrue,
          reason: '복원이 끝났을 때 첫 새로고침은 아직 받는 중이어야 이 시험이 뜻이 있다');
      await first;
      while (provider.refreshing) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }, () => slow);
    // 안 받았으면 복원한 포트는 백업할 때의 가격 그대로다
    expect(provider.getPortfolio('restored')!.lastUpdated, isNotNull);
  });

  test('받는 중이면 또 받지 않는다 — 알림으로 켜면 셸과 자산 탭이 둘 다 부른다',
      () async {
    await provider.addPortfolio(pf('a', null));
    final run = provider.refreshAll();
    expect(provider.refreshing, isTrue);
    // 둘째가 또 받으려 들면 자산 탭이 「0종목 업데이트」를 하나 더 띄운다
    expect(provider.needsRefresh(now), isFalse);
    await run;
  });
}
