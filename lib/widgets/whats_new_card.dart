import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../services/settlement_service.dart';
import '../theme/design_system.dart';

/// 업데이트로 생긴 **큰 기능**을 첫 화면에서 한 번 알린다
/// (2026-12-06 사용자 결정).
///
/// 업데이트는 대부분 와이파이에서 저절로 깔린다. 사용자는 업데이트된 줄도
/// 모르고, 스토어의 출시 노트는 거의 아무도 읽지 않는다 — 새 기능이 생겨도
/// 그 화면을 열어 보기 전에는 모른다. 그렇다고 업데이트마다 창을 띄우면
/// 앱을 연 목적(잔고 확인)을 막는다. 그래서:
///
/// - 창이 아니라 자산 화면 위의 **카드**다. 앱 쓰는 것을 막지 않는다.
/// - 「닫기」든 「보러 가기」든 한 번 누르면 다시 안 나온다.
/// - **새로 깐 기기에는 안 띄운다.** 처음 쓰는 사람에게는 전부 새 기능이다.
/// - 버그만 고친 업데이트에서는 [current]를 그대로 둔다 — 그러면 안 뜬다.
class WhatsNew {
  /// 지금 알리는 것. **새 기능을 알릴 때만** 바꾸고, 카드 문구도 같이 바꾼다.
  static const current = 'dividends_2026_12';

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

  /// 「보러 가기」가 여는 연간 결산. 1월에는 지난해를 연다 — 새해 첫 주의
  /// 연간 결산에는 배당이 아직 없거나 한두 건뿐이다.
  static PeriodKey yearToShow(DateTime now) =>
      PeriodKey(now.month == 1 ? now.year - 1 : now.year, 0);
}

/// 첫 화면의 「새 기능」 카드. 알릴 것이 없으면 [fallback]을 그린다.
///
/// 백업 알림과 **한 번에 하나만** 보인다. 둘이 겹치면 맨 위가 카드 두 장으로
/// 무거워진다. 새 기능 카드는 한 번 누르면 끝이라 먼저 보이고, 그다음부터는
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
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        decoration: BoxDecoration(
          color: context.brandTint,
          borderRadius: BorderRadius.circular(DS.listCardRadius),
        ),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.auto_awesome_outlined, size: 17, color: fg),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.whatsNewDividendTitle,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: context.onTintTitle)),
                    const SizedBox(height: 3),
                    Text(l10n.whatsNewDividendBody,
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                            color: context.onTintBody)),
                  ]),
            ),
            const SizedBox(width: 6),
          ]),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(
              onPressed: () => _close(open: false),
              style: TextButton.styleFrom(
                  foregroundColor: fg, minimumSize: const Size(48, 40)),
              child: Text(l10n.whatsNewDismiss,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            TextButton(
              onPressed: () => _close(open: true),
              style: TextButton.styleFrom(
                  foregroundColor: fg, minimumSize: const Size(48, 40)),
              child: Text(l10n.whatsNewOpen,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.underline)),
            ),
          ]),
        ]),
      ),
    );
  }
}
