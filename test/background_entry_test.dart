import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 장 마감 알림이 **릴리즈에서 조용히 죽지 않게** 지킨다.
///
/// 뒤에서 도는 작업의 입구(`backgroundDispatcher`)는 안드로이드가 이름으로
/// 찾아 부른다. 앱 코드에서는 아무도 부르지 않는 것처럼 보여서, 표시가
/// 없으면 릴리즈 빌드가 지워 버린다. 지워져도 빌드 · 실행 · 분석이 다 멀쩡하고
/// 알림만 하나도 안 온다 — 알림 아이콘이 같은 식으로 지워져 알림이 통째로
/// 죽은 적이 있다(`android_resources_test.dart`).
void main() {
  final src = File('lib/services/background_check.dart').readAsStringSync();

  test('입구에 @pragma(\'vm:entry-point\')가 붙어 있다', () {
    final lines = src.split('\n');
    final i = lines.indexWhere((l) => l.startsWith('void backgroundDispatcher('));
    expect(i, greaterThan(0), reason: '입구 함수를 못 찾았다 — 검사가 헛돈다');
    expect(lines[i - 1].trim(), "@pragma('vm:entry-point')",
        reason: '표시가 없으면 릴리즈 빌드가 입구를 지운다');
  });

  test('앱이 그 입구를 안드로이드에 알린다', () {
    expect(src, contains('Workmanager().initialize(backgroundDispatcher)'));
  });

  test('쓰지 않는 포그라운드 서비스 권한은 뺀다', () {
    // workmanager가 붙여 오는 권한. 긴 작업용이고 우리는 쓰지 않는다 —
    // 남겨 두면 Play 권한 목록만 늘어난다. 긴 작업을 쓰게 되면 되살릴 것.
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final p in [
      'android.permission.FOREGROUND_SERVICE"',
      'android.permission.FOREGROUND_SERVICE_SHORT_SERVICE"',
    ]) {
      final at = manifest.indexOf(p);
      expect(at, isNot(-1), reason: '$p 를 빼는 줄이 없다');
      final line = manifest.substring(at, manifest.indexOf('/>', at));
      expect(line, contains('tools:node="remove"'), reason: p);
    }
  });
}
