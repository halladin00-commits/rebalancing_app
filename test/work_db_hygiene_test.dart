import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 장 마감 알림 작업이 **시작하자마자 작업 관리 부품에게 취소되지 않게** 하는 장치를
/// 지킨다(2026-12-12 사용자 폰, `RebalancingApplication.kt`).
///
/// 부품(WorkManager)은 프로세스가 뜰 때 자기 기록과 안드로이드 예약표가 어긋나 보이면
/// 예약을 전부 다시 걸고, 그 프로세스를 띄운 작업까지 끊는다. 장치는 부품보다 먼저 그
/// 기록을 정리한다. 빠지거나 부품이 바뀌어 헛돌면 빌드 · 실행은 멀쩡한데 알림이 다시
/// 「앱을 열어야」 온다.
void main() {
  const kt = 'android/app/src/main/kotlin/com/xaxavoo/rebalancing/'
      'RebalancingApplication.kt';
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final src = File(kt).readAsStringSync();

  test('앱이 정리 장치를 단 Application으로 뜬다', () {
    final app = RegExp(r'<application[^>]*>').firstMatch(manifest)?.group(0);
    expect(app, isNotNull, reason: '<application> 태그를 못 찾았다 — 검사가 헛돈다');
    expect(app, contains('android:name=".RebalancingApplication"'),
        reason: '지정하지 않으면 정리가 안 돈다');
  });

  test('부품이 켜지기 전에 정리한다', () {
    // 부품은 ContentProvider 단계에서 켜진다 — attachBaseContext는 그보다 앞,
    // onCreate는 뒤다. onCreate로 옮기면 정리가 부품의 맞춰 보기보다 늦는다.
    final at = src.indexOf('override fun attachBaseContext');
    expect(at, isNot(-1), reason: 'attachBaseContext에서 돌아야 한다');
    expect(src.indexOf('WorkDbHygiene.run(', at), greaterThan(at));
  });

  test('정리하는 기록 두 가지가 그대로다', () {
    expect(src, contains('"androidx.work.workdb"'));
    expect(src, contains('noBackupFilesDir'));
    // 1. 끝난 작업(2 · 3 · 5)의 예약 번호 줄
    expect(src, contains('DELETE FROM SystemIdInfo WHERE work_spec_id IN'));
    expect(src, contains('SELECT id FROM WorkSpec WHERE state IN (2, 3, 5)'));
    // 2. 밀어 닫기를 강제 종료로 읽지 않게
    expect(src, contains("'last_force_stop_ms'"));
  });

  test('WorkManager가 장치를 맞춘 버전(2.11.2)이다', () {
    // 플러그인을 올리면 WorkManager도 올라갈 수 있다. 새 버전에서 SystemIdInfo ·
    // WorkSpec.state 번호 · Preference(last_force_stop_ms)와 ForceStopRunnable의
    // 맞춰 보기가 그대로인지 확인한 뒤 이 숫자를 고친다(docs/DECISIONS.md 2026-12-12).
    final config = jsonDecode(
        File('.dart_tool/package_config.json').readAsStringSync()) as Map;
    final pkg = (config['packages'] as List)
        .cast<Map>()
        .firstWhere((p) => p['name'] == 'workmanager_android');
    final base = Directory('.dart_tool').absolute.uri;
    final root = base.resolve('${pkg['rootUri']}/');
    final gradle =
        File.fromUri(root.resolve('android/build.gradle')).readAsStringSync();
    expect(gradle, contains('def work_version = "2.11.2"'),
        reason: 'WorkManager 버전이 바뀌었다 — 위 주석대로 확인할 것');
  });
}
