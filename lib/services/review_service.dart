import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'full_screen_ads.dart';

/// 스토어 별점 창.
///
/// **언제 묻나** (2026-12-07 넓힘 — 1.3.0까지 리뷰가 하나도 없었다)
/// - 조정 제안을 거래 기록으로 남긴 직후 — 이 앱이 할 일을 다 한 순간이다.
///   예전에는 **세 번째부터** 물어서, 한 달에 한 번 조정하는 사람은 석 달 뒤에야
///   처음 물었고 대부분은 그 전에 안 쓰게 된다. 이제 첫 번째부터.
/// - 결산 이미지를 저장하거나 공유한 직후, **그 기간이 손실이 아니면.** 보여 주고
///   싶은 순간이다. 손실 난 기간에 물으면 시장 때문에 언짢은 사람에게 앱 별점을
///   묻게 된다.
///
/// **공통 조건**
/// - 앱을 [minUse]는 써 본 사람 — 첫 거래(잔고를 넣은 날)부터 센다. 첫날부터 조르지 않는다.
/// - 마지막 요청에서 [reaskAfter]가 지났다.
/// - 광고가 화면을 덮고 있지 않다.
///
/// 묻기 전에 「앱이 마음에 드세요?」 같은 질문을 **하지 않는다.** 만족한 사람만
/// 골라 별점 창으로 보내는 것은 Google 정책이 금한다.
///
/// 별점 창은 Google이 띄울지 정하고, 앱은 떴는지 알 수 없다. 최근에 다른 앱이
/// 띄웠으면 조용히 안 뜬다. 그래서 한 번으로 끝내지 않고 간격을 두고 다시 묻는다.
/// 너무 자주 뜨는 것은 Google이 알아서 막는다.
class ReviewService {
  static const _keyCount = 'rebalance_apply_count';

  /// 마지막으로 별점 창을 **요청한** 시각 (ms).
  static const _keyLastAsked = 'review_last_asked_at';

  /// 예전 판이 쓰던 「한 번 요청했으면 끝」 표시. 읽기만 한다.
  static const _keyDoneLegacy = 'review_requested';

  static const minUse = Duration(days: 14);
  static const reaskAfter = Duration(days: 90);

  /// 조정 제안을 거래 기록으로 남긴 직후.
  static Future<void> onRebalancingApplied(
      {required DateTime? firstTransaction, DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCount, (prefs.getInt(_keyCount) ?? 0) + 1);
    await _maybeAsk(prefs, firstTransaction, now ?? DateTime.now());
  }

  /// 결산 이미지를 저장했거나 공유한 직후. [returnRate]는 그 기간 수익률.
  static Future<void> onSettlementExported(
      {required double returnRate,
      required DateTime? firstTransaction,
      DateTime? now}) async {
    if (returnRate < 0) return;
    final prefs = await SharedPreferences.getInstance();
    await _maybeAsk(prefs, firstTransaction, now ?? DateTime.now());
  }

  static Future<void> _maybeAsk(
      SharedPreferences prefs, DateTime? firstTransaction, DateTime at) async {
    if (!usedLongEnough(firstTransaction, at)) return;

    // 예전 판에서 이미 한 번 요청한 사람 — 언제였는지 모르니 **지금부터**
    // 90일을 센다. 업데이트하자마자 다시 뜨지 않게 한다.
    final lastMs = prefs.getInt(_keyLastAsked);
    if (lastMs == null && prefs.getBool(_keyDoneLegacy) == true) {
      await prefs.setInt(_keyLastAsked, at.millisecondsSinceEpoch);
      return;
    }
    if (!shouldAsk(lastMs, at)) return;
    if (FullScreenAds.isShowing) return;

    await prefs.setInt(_keyLastAsked, at.millisecondsSinceEpoch);
    try {
      final review = InAppReview.instance;
      if (await review.isAvailable()) {
        await review.requestReview();
      }
    } catch (_) {
      // 별점 창을 못 띄웠다고 하던 일을 막지 않는다
    }
  }

  /// 앱을 [minUse] 넘게 썼는가. 거래가 하나도 없으면 아니다.
  static bool usedLongEnough(DateTime? firstTransaction, DateTime now) =>
      firstTransaction != null && now.difference(firstTransaction) >= minUse;

  /// 마지막 요청([lastMs])에서 [reaskAfter]가 지났는가. 한 번도 안 했으면 참.
  static bool shouldAsk(int? lastMs, DateTime now) {
    if (lastMs == null) return true;
    final last = DateTime.fromMillisecondsSinceEpoch(lastMs);
    return now.difference(last) >= reaskAfter;
  }

  /// 스토어의 앱 페이지를 연다 — 더보기의 「앱 평가하기」.
  ///
  /// 별점 창과 달리 **제한이 없다.** 만족한 사람이 언제든 직접 남길 수 있다.
  /// 열지 못하면 false.
  static Future<bool> openStorePage() async {
    try {
      await InAppReview.instance.openStoreListing();
      return true;
    } catch (_) {
      return false;
    }
  }
}
