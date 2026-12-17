import 'package:rebalancing_app/models/portfolio.dart';

/// 자산군 묶기 시안 예시 — 연금저축 ₩40,015,200 (2026-12-17).
///
/// 묶으면: 주식 50 (S&P 60 · KODEX 200 40), 채권 40 (미국채 40 · 국채 40 ·
/// 회사채 20), 금 10은 묶지 않음. 채권 안 미국채가 51.9%로 +11.9%p.
Portfolio pensionFixture({bool grouped = true, double threshold = 5}) {
  PortfolioItem kr(String id, String name, double target, double shares,
          double price, double avg, double prev) =>
      PortfolioItem(
          id: id,
          name: name,
          ticker: id,
          market: 'KR',
          targetWeight: target,
          shares: shares,
          currentPrice: price,
          avgPrice: avg,
          previousClose: prev);
  final pf = Portfolio(
    id: 'p',
    name: '연금저축',
    rebalancingThreshold: threshold,
    items: [
      kr('spx', 'TIGER 미국S&P500', 30, 538, 24610, 19850, 24890),
      kr('k200', 'KODEX 200', 20, 168, 46150, 39200, 46720),
      kr('ust', 'TIGER 미국채10년선물', 16, 688, 11425, 10980, 11390),
      kr('ktb', 'KOSEF 국고채10년', 16, 64, 75600, 77100, 75520),
      kr('corp', 'RISE 중기우량회사채', 8, 50, 48830, 48100, 48810),
      kr('gold', 'ACE KRX금현물', 10, 162, 23960, 17400, 24130),
    ],
  );
  if (grouped) {
    pf.createGroup('주식', ['spx', 'k200']);
    pf.createGroup('채권', ['ust', 'ktb', 'corp']);
  }
  return pf;
}
