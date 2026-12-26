import 'dart:convert';

import 'package:flutter/services.dart';

/// 판마다 무엇이 바뀌었나 — 더보기 「공지사항」이 보여 준다 (2026-12-08).
///
/// 원고는 `assets/release_notes.json` **하나**다. Play 출시 노트도 같은
/// 원고에서 만든다(`tools/release_notes.py`). 앱 안과 스토어에 따로 쓰면
/// 반드시 어긋난다. 새 판을 낼 때는 이 파일 맨 위에 한 판을 더한다 —
/// `test/notices_test.dart`가 맨 위 판이 앱 판 번호와 같은지 본다.
class ReleaseNote {
  /// `1.4.0`
  final String version;

  /// 출시한 달. 판 안에서도 몇 번 고쳐 올린 적이 있어(1.1.0) 날짜보다 달이 맞다.
  final DateTime month;

  /// 그 판의 기능으로 가는 버튼이 하는 일 — [ReleaseAction]. 없으면 버튼 없음.
  ///
  /// 「새 기능」 띠를 누르면 공지사항이 그 판을 펼친 채 열리고, 이 버튼으로
  /// 기능까지 간다(2026-12-09 사용자 제안). 띠에는 설명 자리가 없어서다.
  final String? action;

  final Map<String, ReleaseText> _text;

  const ReleaseNote(this.version, this.month, this._text, {this.action});

  /// 그 언어 원고. 없으면 영어.
  ReleaseText textFor(String lang) => _text[lang] ?? _text['en']!;

  factory ReleaseNote.fromJson(Map<String, dynamic> j) {
    final ym = (j['date'] as String).split('-');
    return ReleaseNote(
      j['version'] as String,
      DateTime(int.parse(ym[0]), int.parse(ym[1])),
      {
        for (final lang in const ['ko', 'en'])
          if (j[lang] != null)
            lang: ReleaseText.fromJson(j[lang] as Map<String, dynamic>),
      },
      action: j['action'] as String?,
    );
  }
}

/// 공지사항 버튼이 가는 곳. 원고(`action`)에 이 이름으로 적는다.
abstract final class ReleaseAction {
  /// 알림 설정 화면.
  static const notifSettings = 'notif_settings';

  /// 물타기 · 평단가 계산기.
  static const avgCalc = 'avg_calc';

  /// 결산 탭.
  static const settlement = 'settlement';

  /// 종목 정리 — 종목을 자산군으로 묶는 화면.
  static const groupItems = 'group_items';

  static const all = [notifSettings, avgCalc, settlement, groupItems];
}

/// 한 언어로 쓴 한 판의 내용 — 제목 한 줄과 묶음(새로워진 것 · 바뀐 것 …).
class ReleaseText {
  final String title;
  final List<ReleaseSection> sections;

  /// 기능으로 가는 버튼 글자(「계산기 열기」). **Play 출시 노트에는 안 나간다**
  /// — 스토어에는 누를 곳이 없다. `tools/release_notes.py`는 이 칸을 읽지 않는다.
  final String? button;

  const ReleaseText(this.title, this.sections, {this.button});

  factory ReleaseText.fromJson(Map<String, dynamic> j) => ReleaseText(
        j['title'] as String,
        [
          for (final s in j['sections'] as List)
            ReleaseSection.fromJson(s as Map<String, dynamic>),
        ],
        button: j['button'] as String?,
      );
}

class ReleaseSection {
  /// Play 원고의 머리 기호(✨ 🔧 🔔). 앱 화면에서는 쓰지 않는다.
  final String emoji;
  final String name;
  final List<String> items;

  const ReleaseSection(this.emoji, this.name, this.items);

  factory ReleaseSection.fromJson(Map<String, dynamic> j) => ReleaseSection(
        j['emoji'] as String,
        j['name'] as String,
        [for (final i in j['items'] as List) i as String],
      );
}

/// 원고를 읽는다. 맨 위가 가장 새 판이다.
Future<List<ReleaseNote>> loadReleaseNotes([AssetBundle? bundle]) async {
  final s =
      await (bundle ?? rootBundle).loadString('assets/release_notes.json');
  return [
    for (final e in jsonDecode(s) as List)
      ReleaseNote.fromJson(e as Map<String, dynamic>),
  ];
}
