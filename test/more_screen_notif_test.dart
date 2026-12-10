import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:rebalancing_app/l10n/app_localizations.dart';
import 'package:rebalancing_app/main.dart';
import 'package:rebalancing_app/screens/more_screen.dart';
import 'package:rebalancing_app/services/market_close.dart';
import 'package:rebalancing_app/services/notification_service.dart';

/// 더보기의 알림 줄은 **이 화면 밖에서** 바뀐 값도 따라간다 (2026-12-10 사용자 지적).
///
/// 더보기 탭은 앱을 켤 때 다른 탭과 함께 만들어진다(`IndexedStack`). 첫 실행
/// 안내에서 알림을 허용하기 **전에** 값을 읽고 끝나서, 허용한 뒤에도 알림 줄이
/// 모두 「꺼짐」이었다 — 알림 설정 화면에 들어갔다 나와야 바로잡혔다.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'locale': 'ko'});
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
    // 알림 권한을 물으면 「허용」, 예약 · 취소는 받기만 한다
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => switch (call.method) {
        'requestNotificationsPermission' || 'areNotificationsEnabled' => true,
        _ => null,
      },
    );
  });

  Future<void> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1.0;
    t.view.physicalSize = const Size(390, 1600);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PortfolioProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
        ChangeNotifierProvider(create: (_) => MainCurrencyNotifier()),
      ],
      child: const MaterialApp(
        locale: Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MoreScreen(),
      ),
    ));
    await t.pumpAndSettle();
  }

  /// [label] 줄의 오른쪽에 [value]가 적혀 있다
  Finder row(String label, String value) => find.descendant(
      of: find
          .ancestor(of: find.text(label), matching: find.byType(InkWell))
          .first,
      matching: find.text(value));

  testWidgets('첫 실행 안내에서 허용하면 — 먼저 만들어진 더보기에도 바로 보인다',
      (t) async {
    await open(t);
    for (final label in const ['장 마감 알림', '허용 편차 알림', '리밸런싱 알림', '결산 알림']) {
      expect(row(label, '꺼짐'), findsOneWidget, reason: '$label — 허용 전');
    }

    // 앱을 켤 때 정하는 새 설치 기본값(매월) → 첫 실행 알림 안내에서 「허용」
    final prefs = await SharedPreferences.getInstance();
    await NotificationService.applyAlertDefaults(prefs, onboardingDone: false);
    expect(await NotificationService.setUpOnFirstRun(), isTrue);
    await t.pumpAndSettle();

    expect(row('장 마감 알림', '국내 · 미국'), findsOneWidget);
    expect(row('허용 편차 알림', '켜짐'), findsOneWidget);
    expect(row('리밸런싱 알림', '매월 1일 · 오전 9:00'), findsOneWidget);
    expect(row('결산 알림', '전체'), findsOneWidget);
  });

  testWidgets('알림의 「그만 받기」로 끈 것도 더보기에 바로 보인다', (t) async {
    SharedPreferences.setMockInitialValues({
      'locale': 'ko',
      'notif_market_close_kr': true,
      'notif_market_close_us': true,
      'notif_drift': true,
    });
    await open(t);
    expect(row('장 마감 알림', '국내 · 미국'), findsOneWidget);

    await NotificationService.setMarketClose(Market.kr, false);
    await NotificationService.setDrift(false);
    await t.pumpAndSettle();

    expect(row('장 마감 알림', '미국'), findsOneWidget);
    expect(row('허용 편차 알림', '꺼짐'), findsOneWidget);
  });
}
