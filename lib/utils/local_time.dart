import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// 폰 시간대를 `tz.local`에 **한 번만** 맞춘다.
///
/// 알림 예약도, 뒤에서 도는 장 마감 작업도 이 시간대로 계산한다. 앱을 켤 때
/// 알림 서비스가 부르고, 앱이 꺼져 있을 때 깨어난 작업이 또 부른다 — 작업은
/// 앱과 다른 곳(새 isolate)에서 돌 수 있어 거기서도 맞춰야 한다.
class LocalTime {
  LocalTime._();

  static Future<void>? _ready;

  static Future<void> ensure() => _ready ??= _init();

  static Future<void> _init() async {
    try {
      tz_data.initializeTimeZones();
      final local = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(local.identifier));
    } catch (e) {
      // 실패를 붙잡아 두지 않는다 — 다음에 부르면 다시 해 본다
      _ready = null;
      rethrow;
    }
  }
}
