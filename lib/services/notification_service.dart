import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import '../models/portfolio.dart';
import '../utils/date_label.dart';
import '../utils/local_time.dart';
import '../utils/rebalancer.dart';
import 'drift_alert.dart';
import 'market_close.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();

  // 리밸런싱 알림
  static const _channelId   = 'rebalancing_reminder';
  static const _keyEnabled   = 'notif_enabled';
  static const _keyFrequency = 'notif_frequency';
  static const _keyDay       = 'notif_day';
  static const _keyHour      = 'notif_hour';
  static const _keyMinute    = 'notif_minute';
  static const _notifId      = 1001;

  /// 「말일」을 고른 경우에 쓰는 자리들.
  ///
  /// 말일은 달마다 날짜가 달라서(28·29·30·31) 「매월 n일」 반복으로는 못
  /// 나타낸다. 그래서 앞으로 열두 달치를 **하나씩** 미리 잡아 둔다.
  /// 앱을 켤 때마다 `initialize`가 다시 채우므로, 쓰는 동안에는 늘 1년치가
  /// 앞서 잡혀 있다.
  static const _monthEndIds = [
    1010, 1011, 1012, 1013, 1014, 1015,
    1016, 1017, 1018, 1019, 1020, 1021,
  ];

  /// 「매월 말일」을 뜻하는 값. 1~28과 겹치지 않는 수면 된다.
  static const lastDayOfMonth = 99;

  // 결산 알림
  static const _settlementChannelId   = 'settlement_reminder';
  static const _keySettlementWeekly    = 'settlement_notif_weekly';
  static const _keySettlementMonthly   = 'settlement_notif_monthly';
  static const _keySettlementQuarterly = 'settlement_notif_quarterly';
  static const _keySettlementYearly    = 'settlement_notif_yearly';
  static const _settlementWeeklyId  = 2001;
  static const _settlementMonthlyId = 2002;
  static const _settlementYearlyId  = 2007;
  static const _quarterlyIds    = [2003, 2004, 2005, 2006];
  static const _quarterlyMonths = [1, 4, 7, 10];
  /// 결산 알림은 **13시 고정**이다.
  ///
  /// 예전에는 고를 수 있었는데, 다르게 쓸 이유가 없으면서 틀린 값을 고를
  /// 수는 있었다. 미국장 금요일 마감이 20~21시 UTC라 13시면 어느 시간대에서
  /// 보든 마감 뒤지만, 9시로 당기면 UTC+13 이상에서 마감 전에 걸린다.
  ///
  /// 예전 판에서 다른 시각을 골라 둔 사람이 있으므로, 켜져 있는 알림은
  /// [rescheduleSettlementsAtFixedHour]가 앱을 켤 때 13시로 다시 잡는다.
  static const settlementHour   = 13;
  static const settlementMinute = 0;

  /// 예전 판이 쓰던 키. 지금은 **읽지도 쓰지도 않는다.**
  /// 되돌릴 일이 있을까 봐 지우지는 않는다.
  static const _keySettlementHourLegacy = 'settlement_notif_hour';

  /// 첫 실행에 권한을 물어봤는가.
  ///
  /// 예전에는 기본값이 **켬**인데 권한은 안 물어봤다. 그래서 설정 화면은
  /// 켜져 있다고 하는데 알림은 한 번도 오지 않았고, **껐다 다시 켜야**
  /// 시스템이 권한을 물었다. 스위치가 사실과 다른 상태였다.
  static const _keyPermissionAsked = 'notif_permission_asked_v1';

  /// 시스템 알림 설정을 여는 통로. 권한을 두 번 거부하면 안드로이드가
  /// 더 이상 창을 띄우지 않아서, 직접 보내주는 수밖에 없다.
  static const _channel = MethodChannel('com.xaxavoo.rebalancing/settings');

  static const _settings = InitializationSettings(
    // 상태바 아이콘은 **알파만** 쓴다. 컬러 런처 아이콘을 그대로 넘기면
    // 안드로이드 5 이상에서 실루엣만 남아 **흰 덩어리**로 뭉갠다 —
    // 지금까지 알림에 정체 모를 흰 동그라미가 뜨던 이유다.
    android: AndroidInitializationSettings('@drawable/ic_stat_notify'),
  );

  /// 준비는 이 isolate에서 **한 번만.** 먼저 부른 쪽이 정한다.
  ///
  /// 앱에서는 [initialize]가 먼저 불려 눌렀을 때의 길까지 단다. 뒤에서 도는
  /// 작업은 앱과 같은 곳에서 돌 때도 있는데(앱이 떠 있으면), 그때
  /// [ensureReady]가 다시 준비하면 **눌렀을 때의 길이 지워진다** — 그래서
  /// 이미 시작한 준비를 기다리기만 한다.
  static Future<void>? _ready;

  static Future<void> initialize() => _ready ??= _initialize();

  /// 뒤에서 도는 작업이 알림을 띄우기 전에 부른다. 눌렀을 때의 길은 달지
  /// 않는다 — 누르면 앱이 열리고, 앱의 [initialize]가 받는다.
  static Future<void> ensureReady() => _ready ??= _initializeBare();

  static Future<void> _initializeBare() async {
    await LocalTime.ensure();
    await _plugin.initialize(_settings);
  }

  static Future<void> _initialize() async {
    await LocalTime.ensure();
    await _plugin.initialize(
      _settings,
      onDidReceiveNotificationResponse: (resp) {
        final route = _routeOf(resp);
        _pending = route;
        tapped.value = route;
      },
    );

    // 앱이 꺼져 있다가 알림으로 켜졌으면 위 콜백보다 화면이 늦게 뜬다.
    // 그때는 여기서 읽어 둬야 눌러서 들어온 사실이 사라지지 않는다.
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      final resp = launch!.notificationResponse;
      _pending = resp == null ? null : _routeOf(resp);
    }

    final prefs = await SharedPreferences.getInstance();

    // 폰 설정에 보이는 알림 종류 이름을 앱 언어로 (예전엔 영어 고정)
    await localizeChannels(prefs);

    // **켜 둔 것만** 되살린다. 예전에는 값이 없으면 켠 것으로 쳤는데,
    // 권한을 물어본 적이 없어 실제로는 아무것도 오지 않았다.
    if (prefs.getBool(_keyEnabled) == true) {
      await _schedule(prefs);
    }
    for (final type in settlementTypes) {
      if (prefs.getBool(_settlementKey(type)) == true) {
        await _scheduleSettlement(type, prefs);
      }
    }
  }

  static const settlementTypes = ['weekly', 'monthly', 'quarterly', 'yearly'];

  // ── 눌러서 들어온 길 ──
  //
  // 알림을 눌렀는데 그냥 앱이 열리기만 하면, 무엇을 보라고 부른 건지 사용자가
  // 다시 찾아 들어가야 한다. 어느 알림이었는지 payload에 싣고, 화면이 준비되면
  // 그 자리로 데려간다.

  /// 리밸런싱 점검 알림.
  static const payloadRebalance = 'rebalance';

  /// 결산 알림. `settlement:weekly` 처럼 종류를 붙인다.
  static const payloadSettlementPrefix = 'settlement:';

  /// 장 마감 알림. `market_close:kr` 처럼 시장을 붙인다.
  static const payloadMarketPrefix = 'market_close:';

  /// 「그만 받기」 버튼.
  ///
  /// 누르면 **앱이 열리고** 알림 설정 화면에서 그 스위치가 꺼진 것을 보여
  /// 준다(2026-12-09 사용자 결정). 조용히 끄면 잘못 눌렀을 때 어디서 다시
  /// 켜는지 모른다. 버튼을 두는 이유는 그 알림 하나 때문에 앱 알림을
  /// 통째로 꺼 버리는 것을 막기 위해서다.
  static const actionStop = 'stop';

  /// 「그만 받기」로 들어온 길. 뒤에 원래 알림의 payload가 붙는다 —
  /// `stop:market_close:kr`.
  static const payloadStopPrefix = 'stop:';

  static String? _pending;

  static DateTime? _stopTappedAt;

  /// 방금 「그만 받기」로 앱이 열렸는가. **이때는 앱 오프닝 광고를 띄우지
  /// 않는다** — 알림을 끄러 온 사람 앞에 전면 광고를 내밀지 않는다.
  static bool get stoppedRecently {
    final at = _stopTappedAt;
    return at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 1);
  }

  /// 눌린 것이 알림 본문인지 「그만 받기」인지 가려 셸이 갈 길로 바꾼다.
  static String? _routeOf(NotificationResponse resp) {
    final payload = resp.payload;
    if (resp.actionId == actionStop && payload != null) {
      _stopTappedAt = DateTime.now();
      return '$payloadStopPrefix$payload';
    }
    return payload;
  }

  /// `market_close:kr` → [Market.kr]. 장 마감 알림이 아니면 null.
  static Market? marketOfPayload(String payload) {
    if (!payload.startsWith(payloadMarketPrefix)) return null;
    final name = payload.substring(payloadMarketPrefix.length);
    for (final m in Market.values) {
      if (m.name == name) return m;
    }
    return null;
  }

  /// 앱이 떠 있을 때 누른 경우. 셸이 듣고 있다가 옮겨 간다.
  static final ValueNotifier<String?> tapped = ValueNotifier<String?>(null);

  /// 알림 설정을 저장할 때마다 값이 바뀐다. 더보기가 듣고 있다가 다시 읽는다.
  ///
  /// 더보기 탭은 앱을 켤 때 다른 탭과 함께 만들어진다(`IndexedStack`). 첫 실행
  /// 안내에서 알림을 허용하기 **전에** 값을 읽고 끝나서, 허용한 뒤에도 알림 줄이
  /// 모두 「꺼짐」이었다 — 알림 설정 화면에 들어갔다 나와야 바로잡혔다
  /// (2026-12-10 사용자 지적). 알림의 「그만 받기」도 이 화면 밖에서 값을 바꾼다.
  /// **알림 설정을 저장하는 곳은 저장한 뒤 이 값을 올린다.**
  static final settingsChanged = ValueNotifier<int>(0);

  /// 꺼져 있다가 알림으로 켜진 경우. **한 번만** 가져간다.
  static String? takePending() {
    final p = _pending;
    _pending = null;
    return p;
  }


  // ── 권한 ──

  /// 첫 실행에 한 번 묻고, 답에 따라 기본값을 정한다.
  ///
  /// 허용하면 켠 채로, 거부하면 끈 채로 시작한다. **스위치가 켜져 있는데
  /// 알림은 안 오는 상태**를 만들지 않는 것이 핵심이다. 거부한 사람이
  /// 나중에 스위치를 켜면 그때 시스템이 다시 묻는다.
  ///
  /// 이미 쓰던 사람의 선택은 건드리지 않는다 — 값이 없는 항목만 채운다.
  static Future<bool> setUpOnFirstRun() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_keyPermissionAsked) == true) return await isGranted();

    final granted = await requestPermission();
    await prefs.setBool(_keyPermissionAsked, true);

    if (!prefs.containsKey(_keyEnabled)) {
      await prefs.setBool(_keyEnabled, granted);
    }
    for (final t in settlementTypes) {
      final k = _settlementKey(t);
      if (!prefs.containsKey(k)) await prefs.setBool(k, granted);
    }
    // 장 마감 · 허용 편차도 같은 규칙 — 허용하면 켠 채로 시작한다
    // (2026-12-09 사용자 결정 「기본값 켬」). 예약은 부른 쪽이 맞춘다.
    for (final k in _newAlertKeys) {
      if (!prefs.containsKey(k)) await prefs.setBool(k, granted);
    }
    // 예약보다 먼저 — 예약이 실패해도 화면은 저장된 값을 보여야 한다
    settingsChanged.value++;

    if (prefs.getBool(_keyEnabled) == true) await _schedule(prefs);
    for (final t in settlementTypes) {
      if (prefs.getBool(_settlementKey(t)) == true) {
        await _scheduleSettlement(t, prefs);
      }
    }
    return granted;
  }

  /// 장 마감(국내 · 미국)과 허용 편차 — 1.5.0에 생긴 알림.
  static List<String> get _newAlertKeys =>
      [_marketKey(Market.kr), _marketKey(Market.us), _keyDrift];

  /// 새 알림의 기본값을 정했다는 표시. **한 번만** 정한다.
  static const _keyAlertDefaults = 'notif_alert_defaults_v1';

  /// 앱을 켤 때 부른다. 장 마감 · 허용 편차 알림의 기본값을 **한 번** 정한다
  /// (2026-12-09 사용자와 정함). 켰으면 참 — 부른 쪽이 예약을 맞춘다.
  ///
  /// - **업데이트한 사람**(온보딩을 마친 기기): 앱 알림(리밸런싱 점검 ·
  ///   결산 넷) 중 **하나라도 켜 둔 사람만** 켠다. 다 꺼 둔 사람은 알림을
  ///   원하지 않는다고 이미 말했다 — 끈 채로 적어 둔다. 켜진 사실은 공지사항과
  ///   「새 기능」 띠로 알린다(몰래 켜지 않는다).
  /// - **새로 설치**: 여기서는 켜지 않는다 — 첫 실행 알림 안내에서 허용하면
  ///   [setUpOnFirstRun]이 켠다. 리밸런싱 점검은 **매월**로 시작한다 — 문구만
  ///   있는 매주 알림은 허용 편차 알림이 생기면 쓸모가 가장 적다(사용자 「오케이」).
  ///   쓰던 사람의 주기는 건드리지 않는다.
  static Future<bool> applyAlertDefaults(SharedPreferences prefs,
      {required bool onboardingDone}) async {
    if (prefs.getBool(_keyAlertDefaults) == true) return false;
    await prefs.setBool(_keyAlertDefaults, true);
    if (!onboardingDone) {
      if (!prefs.containsKey(_keyFrequency)) {
        await prefs.setString(_keyFrequency, 'monthly');
      }
      settingsChanged.value++;
      return false;
    }
    final anyOn = prefs.getBool(_keyEnabled) == true ||
        settlementTypes.any((t) => prefs.getBool(_settlementKey(t)) == true);
    for (final k in _newAlertKeys) {
      if (!prefs.containsKey(k)) await prefs.setBool(k, anyOn);
    }
    settingsChanged.value++;
    return anyOn;
  }

  /// 시스템에서 이 앱의 알림이 켜져 있는가.
  ///
  /// 앱 안의 스위치와 별개다. 사용자가 휴대폰 설정에서 꺼 버리면 앱은
  /// 켜져 있다고 믿는 채로 아무것도 못 보낸다 — 화면에서 알려줘야 한다.
  static Future<bool> isGranted() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? true;
  }

  /// 이 앱의 시스템 알림 설정 화면을 연다.
  static Future<void> openSystemSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (_) {
      // 못 열어도 앱은 멀쩡하다 — 사용자가 직접 찾아가는 수밖에
    }
  }

  // ── 리밸런싱 알림 ──

  static Future<bool> isEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_keyEnabled) ?? false;

  static Future<String> getFrequency() async =>
      (await SharedPreferences.getInstance()).getString(_keyFrequency) ?? 'weekly';

  static Future<int> getDay() async =>
      (await SharedPreferences.getInstance()).getInt(_keyDay) ?? DateTime.monday;

  static Future<int> getHour() async =>
      (await SharedPreferences.getInstance()).getInt(_keyHour) ?? 9;

  static Future<int> getMinute() async =>
      (await SharedPreferences.getInstance()).getInt(_keyMinute) ?? 0;

  static Future<bool> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// 안 넘긴 값은 **그대로 둔다.**
  ///
  /// 예전에는 기본값으로 덮어써서, 주기만 바꿔도 사용자가 고른 요일·시간이
  /// 월요일 9시로 되돌아갔다.
  static Future<void> enable(
    String frequency, {
    int? day,
    int? hour,
    int? minute,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, true);
    await prefs.setString(_keyFrequency, frequency);
    if (day != null) await prefs.setInt(_keyDay, day);
    if (hour != null) await prefs.setInt(_keyHour, hour);
    if (minute != null) await prefs.setInt(_keyMinute, minute);
    settingsChanged.value++;
    await _schedule(prefs);
  }

  static Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, false);
    settingsChanged.value++;
    await _cancelRebalance();
  }

  /// 리밸런싱 알림 자리를 모두 비운다.
  ///
  /// 말일은 열두 자리를 쓴다. 하나만 지우면 나머지 열한 개가 살아남아,
  /// 껐는데도 계속 울린다.
  static Future<void> _cancelRebalance() async {
    await _plugin.cancel(_notifId);
    for (final id in _monthEndIds) {
      await _plugin.cancel(id);
    }
  }

  static Future<void> _schedule(SharedPreferences prefs) async {
    final frequency = prefs.getString(_keyFrequency) ?? 'weekly';
    final day    = prefs.getInt(_keyDay) ?? DateTime.monday;
    final hour   = prefs.getInt(_keyHour) ?? 9;
    final minute = prefs.getInt(_keyMinute) ?? 0;
    final isKo   = NotificationService.isKo(prefs);

    await _cancelRebalance();

    final title = isKo
        ? '리밸런싱 점검 시간이에요! 📊'
        : 'Time to check your portfolio! 📊';
    final body = isKo
        ? '지금 바로 포트폴리오를 확인해보세요.'
        : 'Run a quick rebalancing check today.';

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId, _channelNameOf(_channelId, isKo),
        channelDescription: _channelDescriptionOf(_channelId, isKo),
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
    );

    final now = tz.TZDateTime.now(tz.local);

    if (frequency == 'weekly') {
      await _plugin.zonedSchedule(
        _notifId, title, body,
        nextWeekday(now, day, hour, minute),
        details,
        payload: payloadRebalance,
        androidScheduleMode: AndroidScheduleMode.inexact,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } else if (day == lastDayOfMonth) {
      // 말일은 달마다 날짜가 달라 「매월 n일」 반복으로 못 잡는다.
      // 열두 달치를 하나씩 놓는다.
      var at = nextDayOfMonth(now, day, hour, minute);
      for (final id in _monthEndIds) {
        await _plugin.zonedSchedule(
          id, title, body, at, details,
          payload: payloadRebalance,
          androidScheduleMode: AndroidScheduleMode.inexact,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        at = nextDayOfMonth(at, day, hour, minute);
      }
    } else {
      await _plugin.zonedSchedule(
        _notifId, title, body,
        nextDayOfMonth(now, day, hour, minute),
        details,
        payload: payloadRebalance,
        androidScheduleMode: AndroidScheduleMode.inexact,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
      );
    }
  }

  // ── 결산 알림 ──

  static String _settlementKey(String type) {
    switch (type) {
      case 'weekly':    return _keySettlementWeekly;
      case 'monthly':   return _keySettlementMonthly;
      case 'quarterly': return _keySettlementQuarterly;
      case 'yearly':    return _keySettlementYearly;
      default:          return _keySettlementWeekly;
    }
  }

  /// 예전 판에서 13시가 아닌 시각을 골라 둔 사람의 알림을 다시 잡는다.
  ///
  /// 시각을 고정해도 **이미 예약된 알림은 예전 시각 그대로 뜬다.** 앱을
  /// 켤 때 한 번 훑어서 옮긴다. 옮기고 나면 예전 키를 지워 다시 안 돈다.
  static Future<void> rescheduleSettlementsAtFixedHour() async {
    final prefs = await SharedPreferences.getInstance();
    final old = prefs.getInt(_keySettlementHourLegacy);
    if (old == null) return;
    for (final t in settlementTypes) {
      if (prefs.getBool(_settlementKey(t)) == true) {
        await _scheduleSettlement(t, prefs);
      }
    }
    await prefs.remove(_keySettlementHourLegacy);
    await prefs.remove('settlement_notif_minute');
  }

  static Future<bool> isSettlementEnabled(String type) async =>
      (await SharedPreferences.getInstance()).getBool(_settlementKey(type)) ?? false;

  static Future<void> enableSettlement(String type) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_settlementKey(type), true);
    settingsChanged.value++;
    await _scheduleSettlement(type, prefs);
  }

  static Future<void> disableAllSettlements() async {
    for (final t in settlementTypes) {
      await disableSettlement(t);
    }
  }

  static Future<void> disableSettlement(String type) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_settlementKey(type), false);
    settingsChanged.value++;
    switch (type) {
      case 'weekly':
        await _plugin.cancel(_settlementWeeklyId);
      case 'monthly':
        await _plugin.cancel(_settlementMonthlyId);
      case 'quarterly':
        for (final id in _quarterlyIds) {
          await _plugin.cancel(id);
        }
      case 'yearly':
        await _plugin.cancel(_settlementYearlyId);
    }
  }

  static Future<void> _scheduleSettlement(
      String type, SharedPreferences prefs) async {
    final isKo = NotificationService.isKo(prefs);
    const h = settlementHour;
    const m = settlementMinute;

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _settlementChannelId, _channelNameOf(_settlementChannelId, isKo),
        channelDescription: _channelDescriptionOf(_settlementChannelId, isKo),
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
    );

    final now = tz.TZDateTime.now(tz.local);

    switch (type) {
      case 'weekly':
        final title = isKo ? '주간 결산이 나왔어요 📊' : 'Your week is in 📊';
        final body  = isKo ? '결산 탭에서 확인해 보세요.' : 'Open the Returns tab to see it.';
        await _plugin.cancel(_settlementWeeklyId);
        await _plugin.zonedSchedule(
          _settlementWeeklyId, title, body,
          // 달력으로는 일요일에 끝나지만, **숫자는 금요일 마감에 이미 굳는다.**
          // 주말에는 국내장도 미국장도 열리지 않아 토요일에 봐도 값이 같다.
          // 주말을 맞으며 지난 주를 돌아보는 자리가 더 맞다.
          //
          // 기본 13시면 어느 시간대에서 보든 미국 금요일 마감(20~21시 UTC)
          // 뒤다. 9시로 당기면 UTC+13 이상에서만 마감 전에 걸린다.
          nextWeekday(now, DateTime.saturday, h, m),
          details,
          payload: '$payloadSettlementPrefix$type',
          androidScheduleMode: AndroidScheduleMode.inexact,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );

      case 'monthly':
        final title = isKo ? '지난달 결산이 나왔어요 📊' : 'Last month is in 📊';
        final body  = isKo ? '결산 탭에서 확인해 보세요.' : 'Open the Returns tab to see it.';
        await _plugin.cancel(_settlementMonthlyId);
        await _plugin.zonedSchedule(
          _settlementMonthlyId, title, body,
          nextDayOfMonth(now, 1, h, m),
          details,
          payload: '$payloadSettlementPrefix$type',
          androidScheduleMode: AndroidScheduleMode.inexact,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
        );

      case 'quarterly':
        final title = isKo ? '지난 분기 결산이 나왔어요 📊' : 'Last quarter is in 📊';
        final body  = isKo ? '결산 탭에서 확인해 보세요.' : 'Open the Returns tab to see it.';
        for (var i = 0; i < _quarterlyIds.length; i++) {
          await _plugin.cancel(_quarterlyIds[i]);
          await _plugin.zonedSchedule(
            _quarterlyIds[i], title, body,
            nextSpecificDate(_quarterlyMonths[i], 1, h, m),
            details,
            payload: '$payloadSettlementPrefix$type',
            androidScheduleMode: AndroidScheduleMode.inexact,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            matchDateTimeComponents: DateTimeComponents.dateAndTime,
          );
        }

      case 'yearly':
        final title = isKo ? '작년 결산이 나왔어요 📊' : 'Last year is in 📊';
        final body  = isKo ? '결산 탭에서 확인해 보세요.' : 'Open the Returns tab to see it.';
        await _plugin.cancel(_settlementYearlyId);
        await _plugin.zonedSchedule(
          _settlementYearlyId, title, body,
          nextSpecificDate(1, 1, h, m),
          details,
          payload: '$payloadSettlementPrefix$type',
          androidScheduleMode: AndroidScheduleMode.inexact,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dateAndTime,
        );
    }
  }

  // ── 장 마감 알림 (2026-12-09 사용자와 정함) ──
  //
  // 예약해 두는 알림이 아니다. 장이 끝난 뒤 뒤에서 도는 작업
  // (`BackgroundCheck`)이 시세를 받아 숫자를 넣어 **그 자리에서** 띄운다.

  static const _marketChannelId = 'market_close';

  static String _marketKey(Market m) => 'notif_market_close_${m.name}';

  /// 시장마다 한 자리 — 새 알림이 어제 것을 덮는다. 알림창에 날마다 쌓이지 않는다.
  static int _marketNotifId(Market m) => m == Market.kr ? 3001 : 3002;

  static bool marketCloseOn(SharedPreferences prefs, Market m) =>
      prefs.getBool(_marketKey(m)) ?? false;

  static Future<bool> isMarketCloseEnabled(Market m) async =>
      marketCloseOn(await SharedPreferences.getInstance(), m);

  /// 켜고 끄기만 한다. 뒤에서 도는 작업의 예약은 `BackgroundCheck.sync`가
  /// 맞춘다 — 그 시장 종목이 있는지까지 봐야 해서다.
  static Future<void> setMarketClose(Market m, bool on) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_marketKey(m), on);
    settingsChanged.value++;
    if (!on) await _plugin.cancel(_marketNotifId(m));
  }

  /// 장 마감 알림을 띄운다. 금액은 넣지 않는다 — 잠금화면은 남도 본다.
  ///
  /// 본문에 **장 날짜**를 넣는다. 한국에서 미국장은 다음 날 아침에 오므로
  /// 「오늘」이라고 쓰면 틀린다.
  static Future<void> showMarketClose(Market m, MarketDay day,
      {required bool isKo}) async {
    await ensureReady();
    final pct = MarketClose.pctText(day.pct);
    final kr = m == Market.kr;
    final date = marketDateText(day.session, isKo: isKo);
    final title = isKo
        ? '${kr ? '국내장' : '미국장'} 마감 $pct'
        : '${kr ? 'Korea' : 'US'} close $pct';
    final body = isKo
        ? '$date · 내 ${kr ? '국내' : '미국'} 종목 전체'
        : '$date · all your ${kr ? 'Korean' : 'US'} stocks';
    await _plugin.show(
      _marketNotifId(m),
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _marketChannelId,
          _channelNameOf(_marketChannelId, isKo),
          channelDescription: _channelDescriptionOf(_marketChannelId, isKo),
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          actions: [
            AndroidNotificationAction(
              actionStop,
              isKo ? '그만 받기' : 'Stop these',
              showsUserInterface: true,
            ),
          ],
        ),
      ),
      payload: '$payloadMarketPrefix${m.name}',
    );
  }

  // ── 허용 편차 알림 (2026-12-09 사용자와 정함) ──
  //
  // 장 마감 작업이 같이 본다. 장 마감 알림과 따로 켜고 끈다 — 묶으면 매일
  // 오는 알림을 끈 사람이 가장 값진 알림까지 잃는다.

  static const _driftChannelId = 'drift_alert';
  static const _keyDrift = 'notif_drift';

  /// 허용 편차 알림. `drift:<포트 id>` — 누르면 그 포트의 리밸런싱 화면.
  static const payloadDriftPrefix = 'drift:';

  static bool driftOn(SharedPreferences prefs) =>
      prefs.getBool(_keyDrift) ?? false;

  static Future<bool> isDriftEnabled() async =>
      driftOn(await SharedPreferences.getInstance());

  static Future<void> setDrift(bool on) async {
    await (await SharedPreferences.getInstance()).setBool(_keyDrift, on);
    settingsChanged.value++;
  }

  /// `drift:abc` → `abc`. 허용 편차 알림이 아니면 null.
  static String? portfolioOfDriftPayload(String payload) =>
      payload.startsWith(payloadDriftPrefix)
          ? payload.substring(payloadDriftPrefix.length)
          : null;

  /// 포트마다 한 자리 — 같은 포트의 새 알림이 옛 것을 덮는다.
  ///
  /// 자리가 **넓어야** 한다. 1,000자리였을 때는 포트 열 개면 둘이 같은 자리에
  /// 걸릴 확률이 4%쯤이었고, 걸리면 같은 날 두 포트의 알림 중 하나가 소리 없이
  /// 덮였다(그 포트는 「알렸다」로 기억돼 다시 안 온다). 다른 알림(1001~3002)과
  /// 겹치지 않는 100000부터 90만 자리.
  @visibleForTesting
  static int driftNotifId(String portfolioId) {
    var h = 0;
    for (final c in portfolioId.codeUnits) {
      h = (h * 31 + c) & 0x3fffffff;
    }
    return 100000 + h % 900000;
  }

  /// 허용 편차 알림을 띄운다. [fresh]는 새로 벗어난 종목, 편차 큰 순.
  static Future<void> showDrift(Portfolio pf, List<ItemDrift> fresh,
      {required bool isKo}) async {
    if (fresh.isEmpty) return;
    await ensureReady();
    final top = fresh.first;
    final name = top.item.isCash ? (isKo ? '예수금' : 'Cash') : top.item.name;
    final String body;
    if (fresh.length == 1) {
      final target = DriftAlert.weightText(top.item.targetWeight);
      final now = DriftAlert.weightText(top.currentWeight);
      body = isKo
          ? '${pf.name} · $name 목표 $target → 지금 $now'
          : '${pf.name} · $name target $target → now $now';
    } else {
      final more = fresh.length - 1;
      body = isKo
          ? '${pf.name} · $name 외 $more종목'
          : '${pf.name} · $name and $more more';
    }
    await _plugin.show(
      driftNotifId(pf.id),
      isKo ? '허용 범위를 벗어났어요' : 'Out of tolerance',
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _driftChannelId,
          _channelNameOf(_driftChannelId, isKo),
          channelDescription: _channelDescriptionOf(_driftChannelId, isKo),
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          // 본문이 한 줄을 넘는다 — 「노후 포트 · ACE 미국30년국채액티브(H) 목표
          // 40% → 지금 46%」. 그냥 두면 펼쳐도 한 줄로 잘려 정작 숫자가 안
          // 보인다. 펼치면 전부 보이게 한다.
          styleInformation: BigTextStyleInformation(body),
          actions: [
            AndroidNotificationAction(
              actionStop,
              isKo ? '그만 받기' : 'Stop these',
              showsUserInterface: true,
            ),
          ],
        ),
      ),
      payload: '$payloadDriftPrefix${pf.id}',
    );
  }

  /// `12.09(화)` / `Dec 9 (Tue)` — 앱의 날짜 표기(`fmtMonthDay`)에 요일을 붙인다.
  static String marketDateText(DateTime d, {required bool isKo}) {
    const ko = ['월', '화', '수', '목', '금', '토', '일'];
    const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final md = fmtMonthDay(d, isKo ? 'ko' : 'en');
    return isKo ? '$md(${ko[d.weekday - 1]})' : '$md (${en[d.weekday - 1]})';
  }

  // ── 알림 종류 이름 (폰 설정 → 애플리케이션 → 이 앱 → 알림) ──

  static const _channelIds = [
    _marketChannelId,
    _driftChannelId,
    _channelId,
    _settlementChannelId,
  ];

  /// 알림 종류 이름 — **더보기 줄 이름과 같은 말**이고 앱 언어를 따른다.
  ///
  /// 예전에는 영어 고정(「Market Close」 · 「Rebalancing Reminder」)이라
  /// 한국어 폰의 알림 설정에도 영어가 보였다(2026-12-10 사용자 결정으로 바꿈).
  static String _channelNameOf(String id, bool isKo) => switch (id) {
        _marketChannelId => isKo ? '장 마감 알림' : 'Market close alerts',
        _driftChannelId => isKo ? '허용 편차 알림' : 'Tolerance alerts',
        _channelId => isKo ? '리밸런싱 알림' : 'Rebalancing reminders',
        _settlementChannelId => isKo ? '결산 알림' : 'Returns reminders',
        _ => id,
      };

  static String _channelDescriptionOf(String id, bool isKo) => switch (id) {
        _marketChannelId =>
          isKo ? '장이 끝나면 그날 수익률' : 'Daily return after the close',
        _driftChannelId => isKo
            ? '종목이 허용 범위를 새로 벗어나면'
            : 'When a holding leaves its tolerance band',
        _channelId =>
          isKo ? '정기 리밸런싱 알림' : 'Periodic rebalancing reminders',
        _settlementChannelId =>
          isKo ? '정기 결산 알림' : 'Periodic settlement reminders',
        _ => '',
      };

  /// 알림 종류 넷을 앱 언어 이름으로 만들거나 이름을 고친다 — 앱을 켤 때 ·
  /// 언어를 바꿀 때.
  ///
  /// 알림을 보낼 때 넘기는 이름은 그 종류가 **없을 때만** 쓰인다 — 이미 있는
  /// 종류의 이름은 안 바뀐다. 그래서 따로 부른다. 이미 있으면 안드로이드가
  /// 이름과 설명만 바꾸고, 사용자가 폰에서 바꾼 소리 · 중요도는 그대로 둔다.
  /// 못 바꿔도 알림은 그대로 온다 — 조용히 넘어간다.
  static Future<void> localizeChannels(SharedPreferences prefs) async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return;
      final ko = isKo(prefs);
      for (final id in _channelIds) {
        await android.createNotificationChannel(AndroidNotificationChannel(
          id,
          _channelNameOf(id, ko),
          description: _channelDescriptionOf(id, ko),
          importance: Importance.defaultImportance,
        ));
      }
    } catch (_) {}
  }

  /// 알림을 어느 말로 쓸지 — **앱 화면과 같은 규칙**(`LocaleProvider`).
  ///
  /// 고른 언어가 있으면 그것, 없으면 폰 언어. 예전에는 「없으면 한국어」라서
  /// 언어를 바꾼 적 없는 영어 폰 사용자가 한국어 알림을 받았다.
  static bool isKo(SharedPreferences prefs, {String? systemLocale}) {
    final saved = prefs.getString('locale');
    if (saved != null) return saved == 'ko';
    return (systemLocale ?? Platform.localeName)
        .toLowerCase()
        .startsWith('ko');
  }

  // ── 헬퍼 ──

  /// [from] **뒤**의 가장 가까운 [weekday] 요일 [hour]:[minute].
  ///
  /// 같은 요일이라도 시각이 이미 지났으면 다음 주로 넘긴다.
  static tz.TZDateTime nextWeekday(
      tz.TZDateTime from, int weekday, int hour, int minute) {
    var dt = tz.TZDateTime(tz.local, from.year, from.month, from.day, hour, minute);
    while (dt.weekday != weekday || !dt.isAfter(from)) {
      dt = dt.add(const Duration(days: 1));
    }
    return dt;
  }

  /// 그 달의 마지막 날짜 (28·29·30·31).
  ///
  /// 「다음 달 0일」은 이번 달 마지막 날이다 — 윤년까지 달력이 알아서 센다.
  static int daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  /// [from] 뒤의 가장 가까운 매월 [day]일 [hour]:[minute].
  ///
  /// [day]가 [lastDayOfMonth]면 그 달의 **마지막 날**로 잡는다.
  ///
  /// **없는 날짜를 넘기지 말 것.** 31일을 달라고 하면 Dart가 조용히 다음 달로
  /// 넘겨 버려서(2월 31일 → 3월 3일), 사용자가 고른 날과 다른 날에 울린다.
  /// 그래서 화면에서는 1~28일과 「말일」만 고르게 한다.
  static tz.TZDateTime nextDayOfMonth(
      tz.TZDateTime from, int day, int hour, int minute) {
    int dayIn(int year, int month) =>
        day == lastDayOfMonth ? daysInMonth(year, month) : day;
    try {
      var dt = tz.TZDateTime(tz.local, from.year, from.month,
          dayIn(from.year, from.month), hour, minute);
      if (!dt.isAfter(from)) {
        final y = from.month < 12 ? from.year : from.year + 1;
        final m = from.month < 12 ? from.month + 1 : 1;
        dt = tz.TZDateTime(tz.local, y, m, dayIn(y, m), hour, minute);
      }
      return dt;
    } catch (_) {
      final next = from.month < 12
          ? DateTime(from.year, from.month + 1, 1, hour, minute)
          : DateTime(from.year + 1, 1, 1, hour, minute);
      return tz.TZDateTime(
          tz.local, next.year, next.month, next.day, next.hour, next.minute);
    }
  }

  static tz.TZDateTime nextSpecificDate(
      int month, int day, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var dt = tz.TZDateTime(tz.local, now.year, month, day, hour, minute);
    if (!dt.isAfter(now)) {
      dt = tz.TZDateTime(tz.local, now.year + 1, month, day, hour, minute);
    }
    return dt;
  }
}
