import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/services/notification_service.dart';

/// 폰 설정 → 애플리케이션 → 이 앱 → 알림에 보이는 **알림 종류 이름.**
///
/// 예전에는 영어 고정(「Market Close」 · 「Rebalancing Reminder」)이라 한국어
/// 폰에도 영어가 보였다(2026-12-10 사용자 결정으로 바꿈). 앱 언어를 따르고,
/// 더보기의 알림 줄 이름과 같은 말이어야 찾을 수 있다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final created = <String, String>{};

  setUp(() {
    created.clear();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        if (call.method == 'createNotificationChannel') {
          final a = call.arguments as Map;
          created['${a['id']}'] = '${a['name']}';
        }
        return null;
      },
    );
  });

  Future<void> localize(String lang) async {
    SharedPreferences.setMockInitialValues({'locale': lang});
    await NotificationService.localizeChannels(
        await SharedPreferences.getInstance());
  }

  /// 더보기 줄 이름 — 알림 종류 이름은 이것과 같은 말이다.
  Map<String, String> rowsOf(String lang) {
    final l = lookupAppLocalizations(Locale(lang));
    return {
      'market_close': l.notifMarketRow,
      'drift_alert': l.notifDriftRow,
      'rebalancing_reminder': l.notifReminder,
      'settlement_reminder': l.settlementNotifHeader,
    };
  }

  test('한국어면 한국어 — 넷 다, 더보기 줄 이름 그대로', () async {
    await localize('ko');
    expect(created, {
      'market_close': '장 마감 알림',
      'drift_alert': '허용 편차 알림',
      'rebalancing_reminder': '리밸런싱 알림',
      'settlement_reminder': '결산 알림',
    });
    expect(created, rowsOf('ko'));
  });

  test('영어면 영어 — 더보기 줄 이름 그대로', () async {
    await localize('en');
    expect(created, rowsOf('en'));
  });

  test('알림 꾸러미를 못 쓰는 곳에서도 앱을 멈추지 않는다', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => throw PlatformException(code: 'boom'),
    );
    await localize('ko'); // 던지지 않는다
  });
}
