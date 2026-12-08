import 'package:flutter/material.dart';

import '../main.dart';
import '../models/portfolio.dart';
import '../theme/design_system.dart';
import '../utils/money_format.dart';
import '../utils/share_format.dart';
import 'list_card.dart';

/// 「어느 종목 이야기인가」를 못 박아 두는 작은 카드.
///
///     [KR] KODEX 2차전지산업
///     305720 · 현재가 ₩17,080 · 보유 수량 120주
///
/// 거래 추가 화면과 평단가 계산기가 같이 쓴다. [trailing]에는 계산기의
/// 「불러온 종목 빼기」(✕)가 들어간다.
class ItemMiniCard extends StatelessWidget {
  final PortfolioItem item;
  final Widget? trailing;

  const ItemMiniCard({super.key, required this.item, this.trailing});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final parts = <String>[
      if (item.ticker.isNotEmpty) item.ticker,
      if (item.currentPrice > 0)
        '${l10n.currentPrice} ${fmtPrice(item.currentPrice, item.market)}',
      '${l10n.holdingQty} ${l10n.sharesCount(item.shares, formatShares(item.shares))}',
    ];

    return Container(
      padding: EdgeInsets.fromLTRB(14, 12, trailing == null ? 14 : 4, 13),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(DS.tileRadius),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D16130F), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              MarketChip(
                  market: item.isCash ? 'CASH' : item.market,
                  label: item.isCash ? l10n.cash : item.market),
              const SizedBox(width: 6),
              Expanded(
                child: Text(item.displayName(context),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: context.textPrimary),
                    overflow: TextOverflow.ellipsis),
              ),
            ]),
            const SizedBox(height: 5),
            Text(parts.join(' · '),
                style: TextStyle(
                    fontSize: DS.body,
                    fontWeight: FontWeight.w600,
                    color: context.textSecondary),
                overflow: TextOverflow.ellipsis),
          ]),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}
