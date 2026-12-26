import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../theme/design_system.dart';

/// 업데이트로 생긴 **큰 기능**을 첫 화면에서 한 번 알린다
/// (2026-12-06 사용자 결정).
///
/// 업데이트는 대부분 와이파이에서 저절로 깔린다. 사용자는 업데이트된 줄도
/// 모르고, 스토어의 출시 노트는 거의 아무도 읽지 않는다 — 새 기능이 생겨도
/// 그 화면을 열어 보기 전에는 모른다. 그렇다고 업데이트마다 창을 띄우면
/// 앱을 연 목적(잔고 확인)을 막는다. 그래서:
///
/// - 창이 아니라 자산 화면 위의 **한 줄 띠**다. 앱 쓰는 것을 막지 않는다.
///   띠를 누르면 공지사항(그 판을 펼쳐서)으로 가고 — 거기 버튼으로 기능까지 —
///   ✕를 누르면 닫힌다. 어느 쪽이든 한 번이면
///   다시 안 나온다. (처음엔 설명 문장과 버튼 둘을 둔 카드였는데, 폰에서
///   본문이 넘쳐 끝 글자가 혼자 남고 자리만 크게 차지했다 — 사용자 지적.)
/// - **새로 깐 기기에는 안 띄운다.** 처음 쓰는 사람에게는 전부 새 기능이다.
/// - 버그만 고친 업데이트에서는 [current]를 그대로 둔다 — 그러면 안 뜬다.
class WhatsNew {
  /// 지금 알리는 것. **새 기능을 알릴 때만** 바꾸고, 띠 문구도 같이 바꾼다.
  ///
  /// 2026-12-08: 배당(1.3.0)에서 평단가 계산기로 바꿨다. 한 번에 하나만
  /// 알린다 — 1.3.0을 열어 보지 않고 다음 판으로 건너뛴 사람은 배당 띠
  /// 대신 이것을 본다. 배당은 결산 화면에 늘 보이고, 계산기는 들어가는
  /// 곳(종목 화면 · 더보기)을 알려 줘야 찾는다.
  ///
  /// 2026-12-15: 1.5.0 장 마감 · 허용 편차 알림으로 바꿨다. 알림은 가 볼
  /// 화면이 없고 기본으로 켜진다 — 「켜져 있다 · 끄려면 여기」를 공지사항의
  /// 「알림 설정 보기」 버튼이 알린다.
  ///
  /// 2026-12-27: 1.6.0 자산군 묶기로 바꿨다. 묶는 곳이 포트폴리오 메뉴(⋮) 안이라
  /// 알려 줘야 찾는다 — 공지사항의 「종목 묶으러 가기」가 그 화면까지 연다.
  static const current = 'asset_groups_2026_12';

  /// 띠가 알리는 판. 띠를 누르면 **공지사항이 이 판을 펼친 채** 열리고, 그
  /// 판 카드의 버튼으로 기능까지 간다(2026-12-09 사용자 제안). 띠에는 설명
  /// 자리가 없어서, 바로 기능으로 보내면 그 판의 「바뀐 것」을 아무도 못 본다
  /// (1.4.0의 평단가 이동평균법이 그랬다). [current]와 같이 바꾼다.
  static const version = '1.6.0';

  static const _seenKey = 'whats_new_seen_v1';

  /// 앱을 켤 때 부른다. 온보딩을 아직 안 마쳤으면 새로 깐 기기다 —
  /// 지금 알릴 것을 이미 본 것으로 적어 둔다.
  ///
  /// 온보딩을 마친 기기에 이 값이 없으면, 이 기능이 생기기 전부터 쓰던
  /// 사람이 업데이트한 것이다. 그 사람에게는 띄운다.
  static Future<void> markIfFreshInstall(SharedPreferences prefs,
      {required bool onboardingDone}) async {
    if (onboardingDone) return;
    await prefs.setString(_seenKey, current);
  }

  static Future<bool> due() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_seenKey) != current;
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_seenKey, current);
  }
}

/// 첫 화면의 「새 기능」 띠. 알릴 것이 없으면 [fallback]을 그린다.
///
/// 백업 알림과 **한 번에 하나만** 보인다. 둘이 겹치면 맨 위가 두 장으로
/// 무거워진다. 새 기능 띠는 한 번 누르면 끝이라 먼저 보이고, 그다음부터는
/// 백업 알림이 평소대로 나온다.
class WhatsNewCard extends StatefulWidget {
  final VoidCallback onOpen;
  final Widget fallback;

  const WhatsNewCard({super.key, required this.onOpen, required this.fallback});

  @override
  State<WhatsNewCard> createState() => _WhatsNewCardState();
}

class _WhatsNewCardState extends State<WhatsNewCard> {
  bool? _due;

  @override
  void initState() {
    super.initState();
    WhatsNew.due().then((d) {
      if (mounted) setState(() => _due = d);
    });
  }

  Future<void> _close({required bool open}) async {
    setState(() => _due = false);
    if (open) widget.onOpen();
    await WhatsNew.markSeen();
  }

  @override
  Widget build(BuildContext context) {
    final due = _due;
    if (due == null) return const SizedBox.shrink();
    if (!due) return widget.fallback;

    final l10n = context.l10n;
    final fg = context.brand;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: context.brandTint,
        borderRadius: BorderRadius.circular(DS.listCardRadius),
        clipBehavior: Clip.antiAlias,
        // 띠 전체가 「보러 가기」다. 설명 문장을 두지 않는다 — 한 줄을
        // 넘기면 끝 글자 하나가 다음 줄에 혼자 남는다(폰 글자 크기가 크면).
        child: InkWell(
          onTap: () => _close(open: true),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 2, 4),
              child: Row(children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: fg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(l10n.whatsNewLabel,
                      style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                ),
                const SizedBox(width: 10),
                // 좁은 폰 · 큰 글자에서는 줄을 넘기거나 「…」로 자르지 않고
                // 글자를 조금 줄인다. 보통 폰(360dp 이상)에서는 그대로다.
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l10n.whatsNewAssetGroups,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: context.onTintTitle)),
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 20, color: fg),
                IconButton(
                  tooltip: l10n.whatsNewDismiss,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _close(open: false),
                  icon: Icon(Icons.close, size: 18, color: context.onTintBody),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
