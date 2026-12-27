import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../theme/design_system.dart';

/// 시스템 알림 권한 창을 띄우기 **전에** 무엇을 보낼지 먼저 말한다.
///
/// 왜 필요한가
///   안드로이드는 알림 권한 창을 **사실상 한 번만** 띄워 준다. 두 번
///   거부당하면 그 뒤로는 요청해도 아무것도 안 뜬다. 그런데 앱을 처음 켠
///   사람은 그 창이 무엇에 대한 것인지 모르는 채로 받게 되고, 많은 사람이
///   반사적으로 「허용 안 함」을 누른다.
///
///   그 한 번을 **거부할 사람에게 쓰지 않는 것**이 요점이다. 여기서 먼저
///   물어보면, 관심 없는 사람은 「나중에」로 지나가고 시스템 창은 아껴
///   둔다. 나중에 마음이 바뀌어 더보기에서 켤 때 그 창이 제대로 뜬다.
///
/// 무엇을 적는가
///   **실제로 보내는 것만 적는다.** 부풀리면 켠 사람이 곧 끄고, 그때는
///   시스템 설정에서 꺼 버려서 되돌리기가 더 어렵다.
///   2026-12-27까지 매달 점검 알림에 「비중이 얼마나 벌어졌는지」, 결산 알림에
///   「그 기간 수익률이 얼마인지」라고 적었는데, 두 알림에는 숫자가 없다.
///
///   「광고는 보내지 않는다」를 적는 이유는, 반사적으로 거부하는 가장 큰
///   이유가 그것이기 때문이다. 이 앱의 알림은 전부 기기 안에서 만들어져
///   서버를 거치지 않으므로 **사실이다.**
class NotificationPrimer extends StatelessWidget {
  const NotificationPrimer({super.key});

  /// 한 번 물어봤다는 표시. 매번 물으면 그 자체가 성가신 알림이 된다.
  static const _keyAsked = 'notif_primer_asked';

  /// 필요하면 띄우고, **시스템 창을 띄워도 되는지** 답한다.
  ///
  /// 거짓이면 권한을 요청하지 않는다 — 요청하지 않았으므로 시스템의
  /// 「한 번」은 그대로 남는다.
  static Future<bool> askFirst(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_keyAsked) == true) return false;
    await prefs.setBool(_keyAsked, true);

    if (!context.mounted) return false;
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const NotificationPrimer(),
    );
    return yes == true;
  }

  @override
  Widget build(BuildContext context) {
    final isKo = Localizations.localeOf(context).languageCode == 'ko';

    // **[AlertDialog]를 쓰지 않는다.** 머티리얼 기본값이 그대로 나와서 이
    // 앱이 아니라 안드로이드 대화상자처럼 보인다 — 모서리도, 버튼도, 글자
    // 크기도 다른 화면과 따로 논다. 앱이 이미 쓰는 [Dialog] 모양을 따른다
    // (종료 확인 창과 같은 구성).
    return Dialog(
      backgroundColor: context.cardBg,
      // 기본값(40)보다 넓게 쓴다 — 좁을수록 한글이 더 자주 넘어간다.
      insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      // 작은 폰에 글자를 크게 해 둔 사람은 창이 화면보다 길어진다 — 넘치면
      // 버튼이 가려지므로 밀어 볼 수 있게 한다.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 마크를 딥그린 원판에 얹는다 — 앱 아이콘과 같은 자리 느낌을 준다.
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: context.appBarBg, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: const Icon(Icons.notifications_none_rounded,
                  size: 21, color: Colors.white),
            ),
            const SizedBox(height: 14),
            Text(
              isKo ? '알림을 받으시겠어요?' : 'Get reminders?',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: context.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              isKo ? '이럴 때만 보냅니다.' : 'Only at these moments.',
              style: TextStyle(
                  fontSize: 13, height: 1.5, color: context.textSecondary),
            ),
            const SizedBox(height: 14),
            // 세 가지를 카드로 묶는다 — 다른 화면의 목록과 같은 결이 된다.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
              decoration: BoxDecoration(
                color: context.rowBg,
                borderRadius: BorderRadius.circular(DS.tileRadius),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // **언제**를 작은 줄로 위에 올리고 **무엇**을 아래에 둔다.
                  // 한 줄에 다 넣으면 좁은 폭에서 마지막 글자만 다음 줄로
                  // 넘어가 보기 싫다. 두 줄로 나누면 각 줄이 짧아진다.
                  //
                  // **허용하면 켜지는 네 가지를 빠짐없이 적는다**(몰래 켜지
                  // 않는다). 알림 설정 화면의 네 칸과 짝이 맞는다.
                  //
                  // 「무엇」은 모두 명사로 끝낸다 — 앞의 「이럴 때만 보냅니다」가
                  // 받는 말이다. 숫자를 주는 것(장 마감 · 허용 편차)과 볼 때가
                  // 됐다고만 하는 것(점검 · 결산)이 글에서도 갈린다.
                  _point(
                    context,
                    when: isKo ? '장이 끝나면' : 'When the market closes',
                    what: isKo
                        ? '내 종목의 그날 수익률'
                        : "your holdings' return for the day",
                  ),
                  const SizedBox(height: 12),
                  _point(
                    context,
                    when: isKo ? '허용 범위를 벗어나면' : 'When out of tolerance',
                    what: isKo
                        ? '목표에서 벗어난 종목'
                        : 'which holding drifted off target',
                  ),
                  const SizedBox(height: 12),
                  _point(
                    context,
                    when: isKo ? '매달 1일에' : 'On the 1st of each month',
                    what: isKo
                        ? '비중을 점검할 때라는 안내'
                        : 'a reminder to check your weights',
                  ),
                  const SizedBox(height: 12),
                  _point(
                    context,
                    when: isKo
                        ? '주·월·분기·연이 끝나면'
                        : 'When a week, month, quarter or year ends',
                    what: isKo
                        ? '결산이 나왔다는 안내'
                        : 'a note that your returns are ready',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              // **한 줄에 17자를 넘기지 않는다.** 넘으면 마지막 한두 글자만
              // 다음 줄로 떨어져(「…있습 / 니다.」) 보기 싫다. 문장을 줄여
              // 줄바꿈을 우리가 정한다.
              isKo
                  ? '앱을 열지 않아도 챙길 수 있습니다.\n'
                      '언제든 끌 수 있고, 광고는 없습니다.'
                  : "You don't need to open the app.\n"
                      'Turn it off any time. No ads.',
              style: TextStyle(
                  fontSize: 12, height: 1.55, color: context.textTertiary),
            ),
            const SizedBox(height: 20),
            // **「나중에」도 제대로 된 선택지로 보여야 한다.** 작게 흘려 놓으면
            // 떠밀린 느낌이 들고, 그 느낌으로 켠 알림은 곧 꺼진다.
            // 그래서 둘을 같은 크기로 나란히 둔다.
            Row(children: [
              Expanded(
                child: SizedBox(
                  height: DS.buttonHeight,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: context.borderColor),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(DS.buttonRadius)),
                    ),
                    child: Text(isKo ? '나중에' : 'Not now',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.textSecondary)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: DS.buttonHeight,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.appBarBg,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(DS.buttonRadius)),
                    ),
                    child: Text(isKo ? '알림 받기' : 'Turn on',
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _point(BuildContext context,
      {required String when, required String what}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Container(
            width: 4,
            height: 4,
            decoration: BoxDecoration(
                color: context.appBarBg, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(when,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.textTertiary)),
              const SizedBox(height: 1),
              Text(what,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                      color: context.textPrimary)),
            ],
          ),
        ),
      ],
    );
  }
}
