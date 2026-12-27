import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rebalancing_app/models/portfolio.dart';
import 'package:rebalancing_app/services/background_check.dart';
import 'package:rebalancing_app/services/market_close.dart';
import 'package:rebalancing_app/services/notification_service.dart';
import 'package:rebalancing_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

/// 알림이 **절전 모드에서 안 오는** 일이 다시 생기지 않게 지킨다 (2026-12-27).
///
/// 절전 모드에서는 안드로이드가 닫힌 앱의 보통 작업과 보통 알람을 모두 세워 둔다. 장 마감
/// 깨우기(보통 작업)도, 점검일 · 결산 알림(보통 알람)도 절전 모드를 끄거나 앱을 열어야 왔다.
/// 그래서 깨우기를 잡을 때마다 「대기 중에도 허용」 알람을 같이 맞추고, 정기 알림도 그 방식으로
/// 예약한다. 하나라도 빠지면 빌드 · 실행은 멀쩡하고 절전 모드에서만 조용히 안 온다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tz.TZDateTime kst(int m, int d, int h, [int min = 0]) =>
      tz.TZDateTime(tz.getLocation('Asia/Seoul'), 2026, m, d, h, min);

  /// 플러그인에 보낸 정기 알림 예약들.
  final scheduled = <Map<Object?, Object?>>[];

  setUpAll(() {
    tz_data.initializeTimeZones();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_timezone'),
        (_) async => {'identifier': 'Asia/Seoul'});
    messenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
      if (call.method == 'zonedSchedule') {
        scheduled.add(call.arguments as Map<Object?, Object?>);
        return null;
      }
      return switch (call.method) {
        'initialize' || 'areNotificationsEnabled' => true,
        _ => null,
      };
    });
  });

  group('깨우기를 잡으면 알람도 같은 때에', () {
    late _FakeWorkmanager work;
    late SharedPreferences prefs;

    String? alarm(Market m) => prefs.getString(BackgroundCheck.alarmKey(m));
    String at(tz.TZDateTime wake, String session) =>
        '${wake.add(BackgroundCheck.alarmLag).millisecondsSinceEpoch}|$session';

    setUp(() async {
      Workmanager();
      work = _FakeWorkmanager();
      WorkmanagerPlatform.instance = work;
      SharedPreferences.setMockInitialValues({
        'notif_market_close_kr': true,
        'notif_market_close_us': true,
      });
      prefs = await SharedPreferences.getInstance();
      await StorageService.savePortfolios([
        Portfolio(id: 'p', name: 'p', items: [
          PortfolioItem(
              id: 'k', name: 'k', ticker: '005930', market: 'KR', shares: 1),
          PortfolioItem(
              id: 'u', name: 'u', ticker: 'SPY', market: 'US', shares: 1),
        ]),
      ]);
    });
    tearDown(() => BackgroundCheck.clock =
        () => tz.TZDateTime.now(tz.getLocation('Asia/Seoul')));

    test('앱을 켤 때 맞추면 다음 장의 알람까지, 끄면 알람도 지운다', () async {
      BackgroundCheck.clock = () => kst(12, 24, 11); // 목
      await BackgroundCheck.sync();
      expect(work.names, containsAll(['mc_kr_2026-12-24', 'mc_us_2026-12-24']));
      expect(alarm(Market.kr), at(kst(12, 24, 16), '2026-12-24'));
      expect(alarm(Market.us), at(kst(12, 25, 9), '2026-12-24'));

      // 국내장 스위치만 끈다 — 허용 편차는 처음부터 꺼져 있다
      await prefs.setBool('notif_market_close_kr', false);
      await BackgroundCheck.sync();
      expect(work.cancelled, ['mc_kr']);
      expect(alarm(Market.kr), isNull,
          reason: '남으면 끈 뒤에도 날마다 폰을 깨운다');
      expect(alarm(Market.us), isNotNull);
    });

    test('깨우기가 돌면 시세 받기를 넘기고 알람은 다음 장으로 옮긴다', () async {
      BackgroundCheck.clock = () => kst(12, 24, 16, 1);
      final ok = await BackgroundCheck.wake(Market.kr,
          session: DateTime(2026, 12, 24));
      expect(ok, isTrue);
      expect(work.names, ['mc_kr_2026-12-24_fetch', 'mc_kr_2026-12-25']);
      expect(alarm(Market.kr), at(kst(12, 25, 16), '2026-12-25'),
          reason: '보통 때는 알람이 울리기 전에 옮겨져 폰을 두 번 깨우지 않는다');
    });

    test('절전 모드라 알람이 띄운 깨우기도 똑같이 일한다', () async {
      BackgroundCheck.clock = () => kst(12, 25, 9, 40); // 금요일 아침, 늦게 울림
      final ok = await BackgroundCheck.wake(Market.us,
          session: DateTime(2026, 12, 24), byAlarm: true);
      expect(ok, isTrue);
      expect(work.names, ['mc_us_2026-12-24_fetch', 'mc_us_2026-12-25']);
      expect(alarm(Market.us), at(kst(12, 26, 9), '2026-12-25'));
    });

    test('이미 알린 장이면 시세를 다시 받지 않고 다음 장만 잡는다', () async {
      await prefs.setString('mc_last_kr', '2026-12-24');
      BackgroundCheck.clock = () => kst(12, 24, 16, 30);
      await BackgroundCheck.wake(Market.kr,
          session: DateTime(2026, 12, 24), byAlarm: true);
      expect(work.names, ['mc_kr_2026-12-25'],
          reason: '작업과 알람이 둘 다 울려도 알림은 하나');
      expect(alarm(Market.kr), at(kst(12, 25, 16), '2026-12-25'));
    });

    test('일찍 울리면(시계 · 시간대가 바뀜) 그 장의 시각에 다시 맞춘다', () async {
      BackgroundCheck.clock = () => kst(12, 24, 15);
      expect(
          await BackgroundCheck.wake(Market.kr,
              session: DateTime(2026, 12, 24), byAlarm: true),
          isTrue,
          reason: '거짓이면 부품이 30초 뒤부터 거듭 다시 돌린다');
      expect(work.names, isEmpty);
      expect(alarm(Market.kr), at(kst(12, 24, 16), '2026-12-24'));

      expect(
          await BackgroundCheck.wake(Market.kr, session: DateTime(2026, 12, 24)),
          isFalse,
          reason: '작업으로 깬 것은 예전처럼 15분 뒤 다시 깨운다');
    });

    test('그 시장 종목을 다 지웠으면 알람을 지우고 끝낸다', () async {
      await prefs.setString(BackgroundCheck.alarmKey(Market.kr), '1|x');
      await StorageService.savePortfolios([]);
      BackgroundCheck.clock = () => kst(12, 24, 16, 1);
      expect(
          await BackgroundCheck.wake(Market.kr,
              session: DateTime(2026, 12, 24), byAlarm: true),
          isTrue);
      expect(work.names, isEmpty);
      expect(alarm(Market.kr), isNull);
    });

    test('연결 문제로 다시 할 때는 알람도 15분 뒤로 당긴다', () async {
      // 시험에서는 모든 인터넷 요청이 실패한다(HTTP 400)
      BackgroundCheck.clock = () => kst(12, 24, 16, 1);
      await BackgroundCheck.wake(Market.kr, session: DateTime(2026, 12, 24));
      work.names.clear();
      await BackgroundCheck.fetch(Market.kr);
      expect(work.names, ['mc_kr_2026-12-24_r1']);
      expect(alarm(Market.kr), at(kst(12, 24, 16, 16), '2026-12-24'),
          reason: '절전 모드에서는 다시 깨우기(보통 작업)도 막혀 있다');
      expect(prefs.getString('mc_last_kr'), isNull,
          reason: '아직 못 알렸다 — 알린 것으로 적으면 다시 해도 건너뛴다');
    });
  });

  group('정기 알림(리밸런싱 점검 · 결산)도 절전 모드에서 울리는 방식', () {
    test('매주 · 매월 · 말일, 결산 넷 — 하나도 빠짐없이', () async {
      SharedPreferences.setMockInitialValues({});
      await NotificationService.ensureReady();
      scheduled.clear();
      await NotificationService.enable('weekly');
      await NotificationService.enable('monthly', day: 1);
      await NotificationService.enable('monthly',
          day: NotificationService.lastDayOfMonth);
      for (final t in NotificationService.settlementTypes) {
        await NotificationService.enableSettlement(t);
      }
      // 1 + 1 + 말일 12 + 주 1 · 월 1 · 분기 4 · 연 1
      expect(scheduled, hasLength(21));
      final modes = {
        for (final s in scheduled)
          (s['platformSpecifics'] as Map)['scheduleMode'],
      };
      expect(modes, {'inexactAllowWhileIdle'},
          reason: 'inexact는 절전 모드에서 1년 뒤로 밀리고, '
              'exact는 알람 권한이 있어야 한다');
    });
  });

  group('안드로이드 쪽(MarketCloseAlarm.kt)과 이름이 맞다', () {
    const dir = 'android/app/src/main/kotlin/com/xaxavoo/rebalancing';
    final kt = File('$dir/MarketCloseAlarm.kt').readAsStringSync();
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    test('적어 둔 시각을 같은 자리에서 읽는다', () {
      // shared_preferences는 이 파일에 `flutter.`을 앞에 붙여 적는다
      expect(kt, contains('PREFS = "FlutterSharedPreferences"'));
      for (final m in Market.values) {
        expect(BackgroundCheck.alarmKey(m), 'mc_alarm_${m.name}');
      }
      expect(kt, contains('KEY = "flutter.mc_alarm_"'));
      final names = Market.values.map((m) => '"${m.name}"').join(', ');
      expect(kt, contains('MARKETS = listOf($names)'));
    });

    test('울리면 같은 깨우기를 급한 작업으로 돌린다', () {
      expect(kt, contains('WAKE_TASK = "${BackgroundCheck.wakeTask}"'));
      expect(kt, contains('setAndAllowWhileIdle('),
          reason: '다른 알람은 절전 모드에서 안 울린다');
      expect(kt, contains('setExpedited('),
          reason: '보통 작업으로 돌리면 절전 모드에서 다시 막힌다');
      expect(kt, contains('.addTag("mc_\$market")'),
          reason: '스위치를 끌 때 이 꼬리표로 거둔다');
      // 입구가 알람이 띄운 것을 가린다
      final dart =
          File('lib/services/background_check.dart').readAsStringSync();
      expect(kt, contains('"alarm" to true'));
      expect(dart, contains("byAlarm: input?['alarm'] == true"));
    });

    test('앱이 뜰 때마다 다시 건다 — 재부팅하면 알람이 지워진다', () {
      final app = File('$dir/RebalancingApplication.kt').readAsStringSync();
      final on = app.indexOf('override fun onCreate');
      expect(on, isNot(-1));
      expect(app.indexOf('MarketCloseAlarm.watch(this)', on), greaterThan(on));

      final at = manifest.indexOf('android:name=".MarketCloseAlarmReceiver"');
      expect(at, isNot(-1), reason: '없으면 알람이 울려도 받을 곳이 없다');
      final receiver = manifest.substring(at, manifest.indexOf('</receiver>', at));
      expect(receiver, contains('android.intent.action.BOOT_COMPLETED'));
      expect(receiver, contains('android.intent.action.MY_PACKAGE_REPLACED'));
    });

    test('저장소를 듣는 자리를 R8이 지우지 못한다', () {
      expect(File('android/app/proguard-rules.pro').readAsStringSync(),
          contains('-keep class com.xaxavoo.rebalancing.MarketCloseAlarm { *; }'));
    });

    test('WorkManager 버전이 플러그인과 같다', () {
      final config = jsonDecode(
          File('.dart_tool/package_config.json').readAsStringSync()) as Map;
      final pkg = (config['packages'] as List)
          .cast<Map>()
          .firstWhere((p) => p['name'] == 'workmanager_android');
      final root =
          Directory('.dart_tool').absolute.uri.resolve('${pkg['rootUri']}/');
      final plugin =
          File.fromUri(root.resolve('android/build.gradle')).readAsStringSync();
      final v = RegExp(r'def work_version = "([^"]+)"').firstMatch(plugin)!;
      expect(File('android/app/build.gradle.kts').readAsStringSync(),
          contains('"androidx.work:work-runtime:${v.group(1)}"'));
    });
  });
}

class _FakeWorkmanager extends WorkmanagerPlatform {
  final names = <String>[];
  final cancelled = <String>[];

  @override
  Future<void> initialize(Function callbackDispatcher,
      {bool isInDebugMode = false}) async {}

  @override
  Future<void> cancelByTag(String tag) async => cancelled.add(tag);

  @override
  Future<void> registerOneOffTask(
    String uniqueName,
    String taskName, {
    Map<String, dynamic>? inputData,
    Duration? initialDelay,
    Constraints? constraints,
    ExistingWorkPolicy? existingWorkPolicy,
    BackoffPolicy? backoffPolicy,
    Duration? backoffPolicyDelay,
    String? tag,
    OutOfQuotaPolicy? outOfQuotaPolicy,
    ForegroundServiceConfig? foregroundServiceConfig,
    bool expedited = false,
  }) async =>
      names.add(uniqueName);
}
