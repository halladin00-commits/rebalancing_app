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

  test('급한 작업에 필요한 포그라운드 서비스 권한을 빼지 않는다', () {
    // 시세 받기는 급한 작업이다(2026-12-11). workmanager 플러그인은 급한 작업을
    // 잡을 때 이 두 권한이 매니페스트에 없으면 예외를 던지고, 그 예외는 깨우기
    // 작업 안에서 조용히 삼켜진다 — 빌드 · 실행은 멀쩡한데 알림만 안 온다.
    // 예전 판은 Play 권한 목록을 줄이려고 이 둘을 뺐었다.
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final p in [
      'android.permission.FOREGROUND_SERVICE"',
      'android.permission.FOREGROUND_SERVICE_SHORT_SERVICE"',
    ]) {
      final at = manifest.indexOf(p);
      expect(at, isNot(-1), reason: '$p 가 매니페스트에 없다');
      final line = manifest.substring(at, manifest.indexOf('/>', at));
      expect(line, isNot(contains('tools:node="remove"')), reason: p);
    }
  });

  test('입구가 두 단계(깨우기 · 시세 받기)를 다 받는다', () {
    // 시세 받기를 입구가 모르면 깨우기만 돌고 알림은 안 온다
    expect(src, contains('task == BackgroundCheck.fetchTask'));
    expect(src, contains('BackgroundCheck.wake(market'));
  });
}
