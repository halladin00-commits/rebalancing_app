import 'package:flutter_test/flutter_test.dart';
import 'package:rebalancing_app/services/market_close.dart';
import 'package:rebalancing_app/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 장 마감 · 허용 편차 알림의 **기본값** (2026-12-09 사용자와 정함).
///
/// 「켬」이 기본이지만 조건이 있다 — 앱 알림을 다 꺼 둔 사람은 켜지 않고,
/// 쓰던 사람의 리밸런싱 점검 주기는 건드리지 않는다. 어기면 원하지 않는 사람
/// 에게 날마다 알림이 가거나, 고른 적 없는 주기로 바뀐다.
void main() {
  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  bool allNew(SharedPreferences p) =>
      NotificationService.marketCloseOn(p, Market.kr) &&
      NotificationService.marketCloseOn(p, Market.us) &&
      NotificationService.driftOn(p);

  bool anyNew(SharedPreferences p) =>
      NotificationService.marketCloseOn(p, Market.kr) ||
      NotificationService.marketCloseOn(p, Market.us) ||
      NotificationService.driftOn(p);

  group('업데이트한 사람', () {
    test('앱 알림을 하나라도 켜 뒀으면 장 마감 둘 · 허용 편차를 켠다', () async {
      final p = await prefsWith(
          {'notif_enabled': false, 'settlement_notif_monthly': true});
      expect(
          await NotificationService.applyAlertDefaults(p, onboardingDone: true),
          isTrue,
          reason: '켰으면 참 — 부른 쪽이 작업을 잡는다');
      expect(allNew(p), isTrue);
    });

    test('다 꺼 뒀으면 켜지 않는다', () async {
      final p = await prefsWith({
        'notif_enabled': false,
        for (final t in NotificationService.settlementTypes)
          'settlement_notif_$t': false,
      });
      expect(
          await NotificationService.applyAlertDefaults(p, onboardingDone: true),
          isFalse);
      expect(anyNew(p), isFalse);
    });

    test('알림 안내에 답한 적 없는 사람(값 없음)도 켜지 않는다', () async {
      final p = await prefsWith({});
      await NotificationService.applyAlertDefaults(p, onboardingDone: true);
      expect(anyNew(p), isFalse);
    });

    test('한 번만 — 그 뒤에 다시 부르면 아무것도 안 한다', () async {
      final p = await prefsWith({'notif_enabled': true});
      await NotificationService.applyAlertDefaults(p, onboardingDone: true);
      await p.setBool('notif_market_close_us', false); // 사용자가 끔
      expect(
          await NotificationService.applyAlertDefaults(p, onboardingDone: true),
          isFalse);
      expect(NotificationService.marketCloseOn(p, Market.us), isFalse,
          reason: '끈 것을 다시 켜면 안 된다');
    });

    test('이미 정한 값은 건드리지 않는다', () async {
      final p = await prefsWith(
          {'notif_enabled': true, 'notif_market_close_us': false});
      await NotificationService.applyAlertDefaults(p, onboardingDone: true);
      expect(NotificationService.marketCloseOn(p, Market.kr), isTrue);
      expect(NotificationService.marketCloseOn(p, Market.us), isFalse);
    });

    test('리밸런싱 점검 주기는 그대로 — 매주로 쓰던 사람은 매주', () async {
      final p = await prefsWith({'notif_enabled': true});
      await NotificationService.applyAlertDefaults(p, onboardingDone: true);
      expect(await NotificationService.getFrequency(), 'weekly');
    });
  });

  group('새로 설치', () {
    test('여기서는 켜지 않는다 — 첫 실행 알림 안내에서 허용해야 켠다', () async {
      final p = await prefsWith({});
      expect(
          await NotificationService.applyAlertDefaults(p,
              onboardingDone: false),
          isFalse);
      expect(anyNew(p), isFalse);
    });

    test('리밸런싱 점검은 매월로 시작한다', () async {
      final p = await prefsWith({});
      await NotificationService.applyAlertDefaults(p, onboardingDone: false);
      expect(await NotificationService.getFrequency(), 'monthly');
    });

    test('온보딩을 마친 다음 실행에서 「업데이트」로 다시 정하지 않는다', () async {
      final p = await prefsWith({});
      await NotificationService.applyAlertDefaults(p, onboardingDone: false);
      // 알림 안내에서 「나중에」 — 앱 알림이 하나도 안 켜졌다. 다음 실행:
      await p.setBool('notif_enabled', true); // (나중에 직접 켠 경우라도)
      expect(
          await NotificationService.applyAlertDefaults(p, onboardingDone: true),
          isFalse);
      expect(anyNew(p), isFalse);
    });
  });
}
