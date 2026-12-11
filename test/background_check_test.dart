import 'package:flutter_test/flutter_test.dart';
import 'package:rebalancing_app/services/background_check.dart';
import 'package:rebalancing_app/services/market_close.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

/// 장 마감 알림이 **앱을 열어야만 오는** 일이 다시 생기지 않게 지킨다.
///
/// 2026-12-11 사용자 폰: 미국장 9시 알림이 안 오다가 앱을 열자 바로 떴다.
/// 작업에 「인터넷이 될 때」 조건이 걸려 있었는데, 안드로이드는 절전이나
/// 「드물게 쓰는 앱」일 때 앱의 인터넷을 막고 보통 작업은 그 막음을 못 넘는다.
/// 그래서 깨우기에는 인터넷 조건을 걸지 않고, 시세 받기는 막음을 넘는
/// 급한 작업으로 넘긴다. 어느 쪽이 틀려도 빌드 · 실행은 멀쩡하고 알림만 늦는다.
void main() {
  setUpAll(tz_data.initializeTimeZones);

  // 시간대 자료는 setUpAll에서 읽는다 — 여기서 바로 찾으면 아직 비어 있다
  tz.TZDateTime kst(int m, int d, int h, [int min = 0]) =>
      tz.TZDateTime(tz.getLocation('Asia/Seoul'), 2026, m, d, h, min);

  group('깨우기 — 인터넷 조건 없음', () {
    test('인터넷을 기다리지 않고, 급한 작업도 아니다', () {
      final j = BackgroundCheck.wakeJob(
          Market.us, '2026-12-10', const Duration(hours: 3));
      expect(j.needsNetwork, isFalse,
          reason: '걸면 절전 · 드물게 쓰는 앱일 때 앱을 열기 전까지 안 깬다');
      expect(j.expedited, isFalse, reason: '급한 작업은 미뤄 둘 수 없다');
      expect(j.task, BackgroundCheck.wakeTask);
      expect(j.delay, const Duration(hours: 3));
    });

    test('이름은 예전 그대로 — 예전 판이 잡은 작업을 갈아 끼울 수 있다', () {
      expect(BackgroundCheck.wakeJob(Market.kr, '2026-12-11', Duration.zero)
          .name, 'mc_kr_2026-12-11');
      expect(BackgroundCheck.wakeTask, 'market_close');
    });

    test('다시 깨울 때는 번호를 붙인다 — 같은 이름이면 새로 잡히지 않는다', () {
      final j = BackgroundCheck.wakeJob(
          Market.us, '2026-12-10', BackgroundCheck.retryAfter,
          retry: 2);
      expect(j.name, 'mc_us_2026-12-10_r2');
      expect(j.needsNetwork, isFalse);
      expect(j.delay, const Duration(minutes: 15));
    });

    test('지난 시각이면 바로', () {
      final j = BackgroundCheck.wakeJob(
          Market.us, '2026-12-10', const Duration(minutes: -5));
      expect(j.delay, Duration.zero);
    });
  });

  group('시세 받기 — 인터넷이 될 때, 안드로이드 12+는 급한 작업', () {
    test('급한 작업', () {
      final j = BackgroundCheck.fetchJob(Market.us, '2026-12-10',
          expedite: true);
      expect(j.needsNetwork, isTrue);
      expect(j.expedited, isTrue);
      expect(j.delay, Duration.zero, reason: '급한 작업은 미뤄 둘 수 없다');
      expect(j.task, BackgroundCheck.fetchTask);
      expect(j.name, 'mc_us_2026-12-10_fetch');
    });

    test('안드로이드 11 이하는 보통 작업', () {
      final j = BackgroundCheck.fetchJob(Market.kr, '2026-12-11',
          expedite: false);
      expect(j.needsNetwork, isTrue);
      expect(j.expedited, isFalse);
    });
  });

  group('안드로이드에 맡기는 값', () {
    late _FakeWorkmanager fake;
    setUp(() {
      // 플러그인이 처음 만들어질 때 진짜 구현을 고르므로 먼저 만든 뒤 바꿔 끼운다
      Workmanager();
      fake = _FakeWorkmanager();
      WorkmanagerPlatform.instance = fake;
    });

    test('깨우기: 인터넷 조건 없음 · 일찍 깨면 15분 뒤 · 이미 있으면 둔다', () async {
      await BackgroundCheck.enqueue(BackgroundCheck.wakeJob(
          Market.us, '2026-12-10', const Duration(hours: 1)));
      final c = fake.calls.single;
      expect(c.uniqueName, 'mc_us_2026-12-10');
      expect(c.taskName, 'market_close');
      expect(c.tag, 'mc_us');
      expect(c.inputData, {'market': 'us', 'session': '2026-12-10'});
      expect(c.constraints?.networkType, NetworkType.notRequired);
      expect(c.expedited, isFalse);
      expect(c.outOfQuotaPolicy, isNull);
      expect(c.backoffPolicy, BackoffPolicy.linear);
      expect(c.backoffPolicyDelay, const Duration(minutes: 15));
      expect(c.existingWorkPolicy, ExistingWorkPolicy.keep);
      expect(c.initialDelay, const Duration(hours: 1));
    });

    test('시세 받기: 인터넷 조건 · 급한 작업 · 몫이 없으면 보통 작업으로', () async {
      await BackgroundCheck.enqueue(
          BackgroundCheck.fetchJob(Market.us, '2026-12-10', expedite: true));
      final c = fake.calls.single;
      expect(c.taskName, 'market_close_fetch');
      expect(c.tag, 'mc_us', reason: '스위치를 끌 때 같은 꼬리표로 함께 거둔다');
      expect(c.constraints?.networkType, NetworkType.connected);
      expect(c.expedited, isTrue);
      expect(c.outOfQuotaPolicy, OutOfQuotaPolicy.runAsNonExpeditedWorkRequest);
      expect(c.initialDelay, Duration.zero);
      expect(c.existingWorkPolicy, ExistingWorkPolicy.keep,
          reason: '깨우기가 두 번 돌아도 시세 받기는 하나');
    });

    test('갈아 끼우기 — 예전 판이 잡은 같은 이름의 작업을 바꾼다', () async {
      await BackgroundCheck.enqueue(
          BackgroundCheck.wakeJob(Market.kr, '2026-12-11', Duration.zero),
          replace: true);
      expect(fake.calls.single.existingWorkPolicy, ExistingWorkPolicy.replace);
    });
  });

  group('깨어났을 때 할 일', () {
    Future<SharedPreferences> prefs(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues(values);
      return SharedPreferences.getInstance();
    }

    final usSession = DateTime(2026, 12, 10); // 목 → 한국 12/11(금) 9시에 알림

    test('알림 시각 전이면 일찍 깬 것 — 다시 깨운다', () async {
      final p = await prefs({'notif_market_close_us': true});
      expect(BackgroundCheck.planWake(Market.us, usSession, p, kst(12, 11, 8, 59)),
          isNull);
    });

    test('9시가 지났고 아직 안 봤으면 시세를 받고, 다음 장을 잡는다', () async {
      final p = await prefs({'notif_market_close_us': true});
      final plan = BackgroundCheck.planWake(
          Market.us, usSession, p, kst(12, 11, 9, 5))!;
      expect(plan.fetch?.session, usSession);
      // 다음은 금요일 장 → 토요일 9시
      expect(plan.next.session, DateTime(2026, 12, 11));
      expect(plan.next.at, kst(12, 12, 9));
    });

    test('이미 보낸 장은 시세를 다시 받지 않는다 — 사슬은 잇는다', () async {
      final p = await prefs({
        'notif_market_close_us': true,
        'mc_last_us': '2026-12-10',
      });
      final plan = BackgroundCheck.planWake(
          Market.us, usSession, p, kst(12, 11, 9, 5))!;
      expect(plan.fetch, isNull);
      expect(plan.next.session, DateTime(2026, 12, 11));
    });

    test('장 마감을 꺼도 허용 편차가 켜져 있으면 받는다', () async {
      final p = await prefs({
        'notif_market_close_us': false,
        'notif_drift': true,
        'mc_last_us': '2026-12-10',
      });
      final plan = BackgroundCheck.planWake(
          Market.us, usSession, p, kst(12, 11, 9, 5))!;
      expect(plan.fetch?.session, usSession);
    });

    test('밤까지 밀려 깼으면 보내지 않는다', () async {
      final p = await prefs({'notif_market_close_us': true});
      final plan = BackgroundCheck.planWake(
          Market.us, usSession, p, kst(12, 11, 22, 30))!;
      expect(plan.fetch, isNull);
      expect(plan.next.session, DateTime(2026, 12, 11));
    });

    test('국내장: 금요일 16시 → 다음은 월요일 장', () async {
      final p = await prefs({'notif_market_close_kr': true});
      final plan = BackgroundCheck.planWake(
          Market.kr, DateTime(2026, 12, 11), p, kst(12, 11, 16, 2))!;
      expect(plan.fetch?.session, DateTime(2026, 12, 11));
      expect(plan.next.session, DateTime(2026, 12, 14));
      expect(plan.next.at, kst(12, 14, 16));
    });
  });
}

class _Call {
  final String uniqueName;
  final String taskName;
  final Map<String, dynamic>? inputData;
  final Duration? initialDelay;
  final Constraints? constraints;
  final ExistingWorkPolicy? existingWorkPolicy;
  final BackoffPolicy? backoffPolicy;
  final Duration? backoffPolicyDelay;
  final String? tag;
  final OutOfQuotaPolicy? outOfQuotaPolicy;
  final bool expedited;

  _Call(
    this.uniqueName,
    this.taskName,
    this.inputData,
    this.initialDelay,
    this.constraints,
    this.existingWorkPolicy,
    this.backoffPolicy,
    this.backoffPolicyDelay,
    this.tag,
    this.outOfQuotaPolicy,
    this.expedited,
  );
}

class _FakeWorkmanager extends WorkmanagerPlatform {
  final calls = <_Call>[];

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
  }) async {
    calls.add(_Call(
      uniqueName,
      taskName,
      inputData,
      initialDelay,
      constraints,
      existingWorkPolicy,
      backoffPolicy,
      backoffPolicyDelay,
      tag,
      outOfQuotaPolicy,
      expedited,
    ));
  }
}
