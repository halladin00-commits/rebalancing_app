import 'dart:convert';

import '../models/portfolio.dart';
import '../utils/rebalancer.dart';
import 'api_service.dart';
import 'market_close.dart';

/// 한 포트에서 이미 알린 줄과 그때 시각.
class DriftMemo {
  /// 알렸고 아직 「돌아오지」 않은 줄 — `DriftCheck.key`(종목 id, 묶음은 `group:<id>`).
  final Set<String> items;

  /// 마지막으로 알린 시각 (epoch ms). 알린 적 없으면 0.
  final int at;

  const DriftMemo(this.items, this.at);

  static const empty = DriftMemo(<String>{}, 0);

  Map<String, dynamic> toJson() => {'items': items.toList(), 'at': at};

  factory DriftMemo.fromJson(Map<String, dynamic> j) => DriftMemo(
        {for (final e in (j['items'] as List? ?? const [])) '$e'},
        (j['at'] as num?)?.toInt() ?? 0,
      );

  /// 포트 id → 기억. 저장은 문자열 하나(`drift_alerted_v1`).
  static Map<String, DriftMemo> decodeAll(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in m.entries)
          e.key: DriftMemo.fromJson(e.value as Map<String, dynamic>),
      };
    } catch (_) {
      return {}; // 망가진 기억은 버린다 — 최악이 한 번 더 알리는 것이다
    }
  }

  static String encodeAll(Map<String, DriftMemo> all) =>
      jsonEncode({for (final e in all.entries) e.key: e.value.toJson()});
}

/// 허용 편차 알림 — **새로 벗어난 날 한 번** (2026-12-09 사용자와 정함).
///
/// 리밸런싱 규칙의 두 갈래(날짜 · 허용 편차) 중 지금까지 알림은 날짜 쪽뿐
/// 이었다. 장 마감 알림과 따로 켜고 끈다 — 묶으면 매일 오는 알림을 끈
/// 사람이 가장 값진 알림까지 잃는다.
///
/// 판정은 리밸런싱 화면과 **같은 함수**(`Rebalancer.needsAdjusting`)다.
/// 화면은 괜찮다는데 알림은 벗어났다고 하면 둘 다 못 믿게 된다.
class DriftAlert {
  DriftAlert._();

  /// [m] 장이 끝났을 때 볼 포트 — 그 시장 종목을 가졌고 허용 편차가 있는 포트.
  ///
  /// 국내·미국을 섞은 포트는 두 장 마감 때 다 본다 — 어느 쪽이 움직여도
  /// 비중이 바뀐다.
  static List<Portfolio> watched(List<Portfolio> portfolios, Market m) => [
        for (final pf in portfolios)
          if (pf.rebalancingThreshold > 0 &&
              MarketClose.holdings([pf], m).isNotEmpty)
            pf,
      ];

  /// 방금 받은 시세(와 환율)를 넣은 **사본.** 저장된 포트는 건드리지 않는다.
  ///
  /// 시세를 못 받은 종목은 마지막 값 그대로 둔다 — 앱도 새로고침에 실패한
  /// 종목은 그렇게 보여 준다. 환율은 「자동」인 포트에만 넣는다.
  static Portfolio withQuotes(
      Portfolio pf, Map<String, StockPriceData> quotes, double? rate) {
    final copy = pf.copyWith();
    for (final i in copy.items) {
      if (i.isCash) continue;
      final q = quotes[MarketClose.quoteKey(i)];
      if (q != null && q.currentPrice > 0) i.currentPrice = q.currentPrice;
    }
    if (rate != null && copy.exchangeAuto) copy.exchangeRate = rate;
    return copy;
  }

  /// 한 포트를 본다. [pf]에는 방금 받은 시세가 들어 있어야 한다.
  ///
  /// 돌려주는 것: 지금 알릴 줄(허용 폭 대비 큰 순, 없으면 빈 목록)과 저장할 기억.
  /// 줄은 종목 · 묶음 · 묶음 안 종목이다(`Rebalancer.checks`, 2026-12-17).
  ///
  /// - **벗어난 채로 있으면 다시 안 알린다.** 이미 알린 종목은 기억한다.
  /// - **경계에서 들락날락해도 조용하다.** 그 줄의 허용 편차 **절반 안으로**
  ///   돌아와야 기억에서 지운다(그 뒤 다시 벗어나면 새로 알린다).
  ///   허용 ±5%p면 2.5%p 안으로 와야 한다. 묶음 안 종목은 묶음의 허용 편차로. (내가 정함)
  /// - **리밸런싱을 기록하면**(조정 제안에서 일괄 기록) 기억을 비운다 —
  ///   손본 뒤에 다시 벗어난 것은 새 소식이다.
  /// - 포트마다 **하루 한 번.** 같은 날 또 새 종목이 벗어나면 다음 작업
  ///   때로 미룬다(기억에 넣지 않아 잃지 않는다).
  /// - 허용 편차가 0인 포트는 보지 않는다 — 늘 「벗어남」이라 뜻이 없다.
  /// - 시세가 하나라도 없어 편차를 못 내면 아무것도 바꾸지 않는다.
  static ({List<DriftCheck> fresh, DriftMemo memo}) evaluate(
      Portfolio pf, DriftMemo memo, DateTime now) {
    if (pf.rebalancingThreshold <= 0) return (fresh: const [], memo: memo);
    final all = Rebalancer.checks(pf);
    if (all.isEmpty) return (fresh: const [], memo: memo);

    var kept = memo.items;
    if ((pf.lastRebalancedAt ?? 0) > memo.at) kept = const <String>{};
    final byKey = {for (final c in all) c.key: c};
    kept = {
      for (final k in kept)
        if (byKey[k] case final c? when c.drift.abs() >= c.tolerance / 2) k,
    };

    final fresh = Rebalancer.needsAdjusting(pf)
        .where((c) => !kept.contains(c.key))
        .toList();
    final alertedToday = memo.at > 0 &&
        _sameDay(DateTime.fromMillisecondsSinceEpoch(memo.at), now);
    if (fresh.isEmpty || alertedToday) {
      return (fresh: const [], memo: DriftMemo(kept, memo.at));
    }
    return (
      fresh: fresh,
      memo: DriftMemo(
          {...kept, for (final c in fresh) c.key},
          now.millisecondsSinceEpoch),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// 알림 본문 — 「연금저축 · 채권 안 TIGER 미국채10년선물 목표 40% → 지금 52%」.
  /// 묶음 안 종목의 숫자는 묶음 안 비중이다(리밸런싱 화면과 같은 숫자).
  static String body(Portfolio pf, List<DriftCheck> fresh,
      {required bool isKo}) {
    final top = fresh.first;
    final name = label(top, isKo);
    if (fresh.length == 1) {
      final target = weightText(top.targetWeight);
      final now = weightText(top.currentWeight);
      return isKo
          ? '${pf.name} · $name 목표 $target → 지금 $now'
          : '${pf.name} · $name target $target → now $now';
    }
    final more = fresh.length - 1;
    // 묶음 줄이 섞이면 「종목」이 틀린 말이 된다.
    final unit =
        fresh.any((c) => c.scope == DriftScope.group) ? '개' : '종목';
    return isKo
        ? '${pf.name} · $name 외 $more$unit'
        : '${pf.name} · $name and $more more';
  }

  /// 줄 이름 — 묶음 안 종목은 「채권 안 미국채」.
  static String label(DriftCheck c, bool isKo) => c.scope == DriftScope.inner
      ? (isKo
          ? '${c.group!.name} 안 ${c.name(isKo)}'
          : '${c.name(isKo)} in ${c.group!.name}')
      : c.name(isKo);

  /// `46.3%` — 비중은 소수 한 자리, 끝의 0은 뗀다(`40%`).
  static String weightText(double w) {
    final r = (w * 10).roundToDouble() / 10;
    return r == r.roundToDouble()
        ? '${r.toStringAsFixed(0)}%'
        : '${r.toStringAsFixed(1)}%';
  }
}
