/// 매수/매도 거래 내역
class StockTransaction {
  final String id;
  final DateTime date;
  final double quantity; // 양수 = 매수, 음수 = 매도
  final double price;   // 종목 통화 기준 주당 단가

  StockTransaction({
    required this.id,
    required this.date,
    required this.quantity,
    required this.price,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.millisecondsSinceEpoch,
    'quantity': quantity,
    'price': price,
  };

  factory StockTransaction.fromJson(Map<String, dynamic> json) => StockTransaction(
    id: json['id'] ?? '',
    date: DateTime.fromMillisecondsSinceEpoch(json['date'] ?? 0),
    quantity: (json['quantity'] ?? 0).toDouble(),
    price: (json['price'] ?? 0).toDouble(),
  );

  StockTransaction copyWith({DateTime? date, double? quantity, double? price}) =>
      StockTransaction(id: id, date: date ?? this.date,
          quantity: quantity ?? this.quantity, price: price ?? this.price);
}

/// 종목 항목
class PortfolioItem {
  String id;
  String name;
  String ticker;
  String market; // "KR", "US", "CASH"
  bool isCash;

  /// 비중 계산에 넣을지. **예수금에만 뜻이 있다.**
  ///
  /// 끄면 목표 비중을 갖지 않고, 조정 대상에서도 빠지고, 매수 예산으로도
  /// 쓰이지 않는다. 그 돈을 쓰려면 `추가 입금으로`에 직접 넣는다 —
  /// 앱이 알아서 사용자의 돈을 쓰지 않는다.
  bool inWeight;

  /// 예수금 금액을 마지막으로 적은 시각 (ms). 예수금이 아니면 null.
  ///
  /// 앱은 예수금을 계산해 주지 않는다 — 세금·수수료·체결가·환율·이자까지
  /// 알 수 없기 때문이다. 사용자가 적는 값이므로 **언제 적은 것인지**가
  /// 보여야 한다. 낡은 값은 티가 나야 고칠 수 있다.
  int? cashUpdatedAt;

  /// 포트 전체 대비 목표 비중 (%).
  ///
  /// 묶인 종목도 **이 값을 그대로 갖는다** — `묶음 목표 × groupWeight ÷ 100`.
  /// [Portfolio.syncGroupTargets]가 맞춘다. 그래서 조정 계산 · 결산 · 그래프
  /// 처럼 이 값을 읽는 곳은 묶음을 몰라도 그대로 맞고, 묶음을 모르는 옛 판이
  /// 새 백업을 읽어도 종목별 목표로 평범하게 돈다 (2026-12-17 사용자 결정).
  double targetWeight;

  /// 묶음 id. 묶지 않았으면 null. 예수금은 묶지 않는다.
  String? groupId;

  /// 묶음 **안**에서의 목표 비중 (%). 묶음 안 종목끼리 합이 100이다.
  /// 묶지 않았으면 뜻이 없다(0).
  double groupWeight;

  double shares;
  double currentPrice;
  double avgPrice;
  double previousClose;
  String createdAt;               // 'yyyy-MM-dd'
  List<StockTransaction> transactions;

  PortfolioItem({
    required this.id,
    required this.name,
    this.ticker = '',
    this.market = 'KR',
    this.isCash = false,
    this.inWeight = true,
    this.cashUpdatedAt,
    this.targetWeight = 0,
    this.groupId,
    this.groupWeight = 0,
    this.shares = 0,
    this.currentPrice = 0,
    this.avgPrice = 0,
    this.previousClose = 0,
    String? createdAt,
    List<StockTransaction>? transactions,
  })  : createdAt = createdAt ?? _todayKey(),
        transactions = transactions ?? [];

  static String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'ticker': ticker,
    'market': market,
    'isCash': isCash,
    'inWeight': inWeight,
    'cashUpdatedAt': cashUpdatedAt,
    'targetWeight': targetWeight,
    // 묶은 종목만 적는다 — 묶음 없는 포트는 저장 내용이 예전과 같다.
    if (groupId != null) 'groupId': groupId,
    if (groupId != null) 'groupWeight': groupWeight,
    'shares': shares,
    'currentPrice': currentPrice,
    'avgPrice': avgPrice,
    'previousClose': previousClose,
    'createdAt': createdAt,
    'transactions': transactions.map((t) => t.toJson()).toList(),
  };

  /// 거래 내역이 **하나뿐인 진실**이다. 수량과 평균 매수단가를 거기서 다시 낸다.
  ///
  /// 왜 모델에 두나 — 같은 계산이 provider에 세 벌 흩어져 있었다
  /// (`upsertTransaction`·`deleteTransaction`·`_recalcFromTransactions`).
  /// 세 벌이면 한 벌만 고쳐지는 날이 온다. 실제로 **거래를 만들지 않고
  /// `shares`만 덮어쓰는 네 번째 경로**가 있었고, 그래서 자료가 갈라졌다.
  ///
  /// 예수금은 건드리지 않는다 — 거래가 없고 `shares`가 곧 금액이다.
  ///
  /// ## 평단가는 이동평균법 (2026-12-08 사용자 확인)
  ///
  /// 개편 시안 v14b에서 사용자가 고른 방식이고 증권사 표기와 같다. 살 때마다
  /// 평단을 다시 내고, 팔면 수량만 줄인다. **다 팔면 평단을 비운다** — 그
  /// 뒤에 다시 산 것은 새로 시작한다.
  ///
  /// 전에는 「지금까지 산 것 전부의 평균」이라 판 몫의 옛 단가가 평균에
  /// 계속 남았다. 100주@10,000을 전부 팔고 10주@20,000을 다시 사면
  /// 10,909원(실제 20,000원)으로 나와, 본전인 종목이 +83%로 보였다.
  /// 저장 형식은 그대로다 — 읽을 때마다 거래로 다시 낸다.
  void syncFromTransactions() {
    if (isCash || transactions.isEmpty) return;
    double held = 0, avg = 0;
    for (final t in byDate(transactions)) {
      if (t.quantity > 0) {
        // 들고 있는 게 없으면(다 팔았거나 자료가 어긋나 음수) 새로 시작
        avg = held > _epsilon
            ? (held * avg + t.quantity * t.price) / (held + t.quantity)
            : t.price;
        held += t.quantity;
      } else {
        held += t.quantity;
        if (held <= _epsilon) avg = 0;
      }
    }
    // 수량은 **저장된 순서대로** 더한다 — 소수점 수량은 더하는 순서에 따라
    // 끝자리가 달라지고, 「수량 = 거래 합」 시험이 그 순서로 잰다.
    shares = transactions.fold(0.0, (s, t) => s + t.quantity);
    avgPrice = avg;
  }

  /// 이보다 적게 남으면 다 판 것으로 본다 (`share_format.sharesEpsilon`과 같은 값).
  static const double _epsilon = 0.00005;

  /// 거래를 날짜순으로 — **같은 날은 넣은 순서 그대로.**
  ///
  /// 같은 날 사고판 순서가 이동평균 평단을 바꾼다(판 뒤에 산 것과 산 뒤에
  /// 판 것은 다르다). Dart의 `sort`는 같은 값끼리의 순서를 지켜 주지
  /// 않으므로(거래가 32건을 넘으면 실제로 섞인다) 원래 자리로 가른다.
  static List<StockTransaction> byDate(List<StockTransaction> txs) {
    final order = List<int>.generate(txs.length, (i) => i)
      ..sort((a, b) {
        final c = txs[a].date.compareTo(txs[b].date);
        return c != 0 ? c : a.compareTo(b);
      });
    return [for (final i in order) txs[i]];
  }

  factory PortfolioItem.fromJson(Map<String, dynamic> json) {
    final shares = (json['shares'] ?? 0).toDouble();
    final avgPrice = (json['avgPrice'] ?? 0).toDouble();
    final today = _todayKey();

    final txList = (json['transactions'] as List<dynamic>?)
            ?.map((e) => StockTransaction.fromJson(e))
            .toList() ??
        [];

    // 마이그레이션: 거래 내역 없고 수량 있으면 합성 거래 생성
    if (txList.isEmpty && shares > 0 && !(json['isCash'] ?? false)) {
      final uid = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
      txList.add(StockTransaction(
        id: 'migrated_$uid',
        date: DateTime.now(),
        quantity: shares,
        price: avgPrice,
      ));
    }

    final item = PortfolioItem(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      ticker: json['ticker'] ?? '',
      market: json['market'] ?? 'KR',
      isCash: json['isCash'] ?? false,
      // 없던 데이터는 지금까지처럼 비중에 포함된 것으로 읽는다
      inWeight: json['inWeight'] ?? true,
      cashUpdatedAt: json['cashUpdatedAt'],
      targetWeight: (json['targetWeight'] ?? 0).toDouble(),
      groupId: json['groupId'] as String?,
      groupWeight: (json['groupWeight'] ?? 0).toDouble(),
      shares: shares,
      currentPrice: (json['currentPrice'] ?? 0).toDouble(),
      avgPrice: avgPrice,
      previousClose: (json['previousClose'] ?? 0).toDouble(),
      createdAt: json['createdAt'] ?? today,
      transactions: txList,
    );

    // **들어오는 자리에서 한 번 맞춘다.**
    //
    // 옛 판에서는 거래를 넣어도 `shares`를 다시 계산하지 않았다. 그때 어긋난
    // 값이 저장 파일에 그대로 남아, 쓰기 경로를 고친 뒤에도 계속 따라다녔다.
    // 실제 자료에서 12종목 중 2종목이 1주씩 어긋나 있었다 — 목록의 평가금액은
    // 저장된 수량으로, 상세의 평균 매수단가는 거래 합으로 계산돼 **한 화면
    // 안에서 두 기준이 섞였다.** 경고도 예외도 없었다.
    //
    // 고치는 자리를 여기로 잡은 이유: 저장 파일이든 백업 복원이든 자료는
    // 반드시 이 문을 지난다. 앞으로 어떤 코드가 들어와도 **읽는 순간 다시
    // 맞춰진다.**
    item.syncFromTransactions();
    return item;
  }

  PortfolioItem copyWith({
    String? id,
    String? name,
    String? ticker,
    String? market,
    bool? isCash,
    bool? inWeight,
    int? cashUpdatedAt,
    double? targetWeight,
    String? groupId,
    double? groupWeight,
    bool ungroup = false,
    double? shares,
    double? currentPrice,
    double? avgPrice,
    double? previousClose,
    String? createdAt,
    List<StockTransaction>? transactions,
  }) => PortfolioItem(
    id: id ?? this.id,
    name: name ?? this.name,
    ticker: ticker ?? this.ticker,
    market: market ?? this.market,
    isCash: isCash ?? this.isCash,
    inWeight: inWeight ?? this.inWeight,
    cashUpdatedAt: cashUpdatedAt ?? this.cashUpdatedAt,
    targetWeight: targetWeight ?? this.targetWeight,
    groupId: ungroup ? null : (groupId ?? this.groupId),
    groupWeight: ungroup ? 0 : (groupWeight ?? this.groupWeight),
    shares: shares ?? this.shares,
    currentPrice: currentPrice ?? this.currentPrice,
    avgPrice: avgPrice ?? this.avgPrice,
    previousClose: previousClose ?? this.previousClose,
    createdAt: createdAt ?? this.createdAt,
    transactions: transactions ?? List.from(this.transactions),
  );
}

/// 종목 묶음 — 「주식 · 채권」처럼 자산군으로 묶어 비중을 정한다
/// (2026-12-17 사용자 결정, Play 리뷰 요청).
///
/// 종목 목표 = 묶음 목표 × 종목의 묶음 안 비중. 「조정 필요」는 두 겹으로 본다 —
/// 묶음 비중은 포트의 허용 편차로, 묶음 안 종목은 [threshold]로
/// (`Rebalancer.checks`).
class ItemGroup {
  String id;
  String name;

  /// 포트 전체 대비 목표 비중 (%).
  double targetWeight;

  /// 묶음 **안** 비중의 허용 편차 (%p). 0이면 조금만 벗어나도 조정 필요.
  double threshold;

  /// 새 묶음의 허용 편차. 40%인 종목이 30~50% 안이면 그대로 둔다.
  static const defaultThreshold = 10.0;

  /// 묶음 이름 최대 길이 — 「채권 안 최대 편차」처럼 문장 속에 들어가므로
  /// 길면 좁은 폰에서 줄이 갈라진다.
  static const maxNameLength = 10;

  ItemGroup({
    required this.id,
    required this.name,
    this.targetWeight = 0,
    this.threshold = defaultThreshold,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'targetWeight': targetWeight,
        'threshold': threshold,
      };

  factory ItemGroup.fromJson(Map<String, dynamic> json) => ItemGroup(
        id: json['id'] ?? '',
        name: json['name'] ?? '',
        targetWeight: (json['targetWeight'] ?? 0).toDouble(),
        threshold: (json['threshold'] ?? defaultThreshold).toDouble(),
      );

  ItemGroup copyWith({String? name, double? targetWeight, double? threshold}) =>
      ItemGroup(
        id: id,
        name: name ?? this.name,
        targetWeight: targetWeight ?? this.targetWeight,
        threshold: threshold ?? this.threshold,
      );
}

/// 화면에 늘어놓는 한 줄 — 묶음(안에 든 종목과 함께)이거나 묶지 않은 종목
/// ([Portfolio.tree]).
class TreeNode {
  final ItemGroup? group;
  final PortfolioItem? item;

  /// 묶음에 든 종목 — 포트의 종목 순서대로. 종목 줄이면 비어 있다.
  final List<PortfolioItem> members;

  const TreeNode.group(ItemGroup this.group, this.members) : item = null;
  const TreeNode.item(PortfolioItem this.item)
      : group = null,
        members = const [];

  bool get isGroup => group != null;
}

/// 포트폴리오
class Portfolio {
  String id;
  String name;
  String currency; // "KRW", "USD"
  double commissionRate;
  bool commissionEnabled;
  double exchangeRate;
  bool exchangeAuto;
  double additionalInvestment;
  double rebalancingThreshold;

  /// 소수점 단위 매매 허용 여부. 기본은 온주(1주 단위) 거래다.
  /// 증권사·계좌에 따라 소수점 매매가 되는 곳만 켠다.
  ///
  /// 수량은 늘 **예산을 넘지 않게 내림**한다. 예전에는 반올림(편차 최소)도
  /// 고를 수 있었는데, 그쪽은 예수금이 모자랄 수 있는 제안을 냈다.
  /// 옛 저장본의 `fractionalRounding` · `priceAuto` 키는 읽지 않고 버린다.
  bool fractionalEnabled;

  int? lastUpdated;

  /// 마지막으로 **리밸런싱을 실행한** 시각 (epoch ms). 한 적 없으면 null.
  ///
  /// 리밸런싱 규율은 보통 둘 중 하나이거나 병행이다 —
  /// **밴드**(허용 편차를 넘으면)와 **기간**(반년·1년마다). 이 앱은 밴드만
  /// 있었다. 마지막으로 언제 손봤는지가 어디에도 없으니 기간 쪽 판단을
  /// 할 수가 없었다.
  ///
  /// 조정 제안에서 거래를 일괄 기록할 때만 찍는다. 종목 하나를 사는 건
  /// 리밸런싱이 아니다 — **아무 거래에나 찍으면 이 값이 아무 뜻도 없어진다.**
  int? lastRebalancedAt;

  List<PortfolioItem> items;

  /// 종목 묶음. 순서가 곧 화면 순서다. 비어 있으면 지금까지와 똑같은 포트다.
  List<ItemGroup> groups;

  // 그래프 커스터마이즈
  String graphTitle;                   // 도넛 중앙 텍스트
  Map<String, String> graphColors;    // itemId → hex color
  Map<String, String> graphNames;     // itemId → 표시 이름
  List<String> graphOrder;            // itemId 순서 (비어있으면 비중 내림차순)

  Portfolio({
    required this.id,
    required this.name,
    this.currency = 'KRW',
    this.commissionRate = 0.015,
    this.commissionEnabled = false,
    this.exchangeRate = 1370,
    this.exchangeAuto = true,
    this.additionalInvestment = 0,
    this.rebalancingThreshold = 3.0,
    this.fractionalEnabled = false,
    this.lastUpdated,
    this.lastRebalancedAt,
    List<PortfolioItem>? items,
    List<ItemGroup>? groups,
    String? graphTitle,
    Map<String, String>? graphColors,
    Map<String, String>? graphNames,
    List<String>? graphOrder,
  })  : items = items ?? [],
        groups = groups ?? [],
        graphTitle = graphTitle ?? '',
        graphColors = graphColors ?? {},
        graphNames = graphNames ?? {},
        graphOrder = graphOrder ?? [];

  /// 총 자산 평가액
  /// 환율이 이 포트의 계산에 들어가는가.
  ///
  /// 종목 통화와 포트 기준통화가 같으면 환율은 아무 데도 안 쓰인다 —
  /// 국내 종목만 담은 원화 포트가 그렇다. 환율이 흔들릴 때마다 결산을
  /// 다시 계산할 이유가 없다.
  bool get usesExchangeRate => items.any((i) =>
      (i.market == 'US' && currency == 'KRW') ||
      (i.market == 'KR' && currency == 'USD'));

  /// **가진 돈 전부.** 화면의 「총 자산」이 이것이다.
  ///
  /// 비중에서 뺀 예수금도 여기엔 들어간다 — 비중에 안 넣는다고 내 돈이
  /// 아닌 게 아니다. 비중의 분모는 [weighedValue]로 따로 낸다.
  double get totalValue {
    return items.fold(0.0, (sum, item) {
      if (item.isCash) return sum + item.shares;
      final price = _priceInBase(item);
      return sum + item.shares * price;
    });
  }

  /// 비중 계산과 조정에 참여하는 종목.
  ///
  /// 「비중에 포함」을 끈 예수금만 빠진다.
  List<PortfolioItem> get weighedItems =>
      items.where((i) => !i.isCash || i.inWeight).toList();

  /// **비중을 나눌 몫.** [totalValue]와 다르다.
  ///
  /// 둘을 하나로 쓰면 예수금을 비중에서 뺀 순간 총 자산까지 같이 줄어든다.
  double get weighedValue {
    return weighedItems.fold(0.0, (sum, item) {
      if (item.isCash) return sum + item.shares;
      return sum + item.shares * _priceInBase(item);
    });
  }

  /// 미실현 손익 (기준통화, avgPrice > 0인 종목만)
  double get unrealizedPnL {
    return items.fold(0.0, (sum, item) {
      if (item.isCash || item.avgPrice <= 0 || item.shares <= 0) return sum;
      return sum + (_priceInBase(item) - _avgInBase(item)) * item.shares;
    });
  }

  /// 전일대비 손익 (기준통화, previousClose > 0인 종목만)
  double get dayPnL {
    return items.fold(0.0, (sum, item) {
      if (item.isCash || item.previousClose <= 0 || item.shares <= 0) return sum;
      return sum + (_priceInBase(item) - _prevCloseInBase(item)) * item.shares;
    });
  }

  bool get hasPriceData => items.any((i) => !i.isCash && i.currentPrice > 0);
  bool get hasAvgData => items.any((i) => !i.isCash && i.avgPrice > 0);
  bool get hasDayData => items.any((i) => !i.isCash && i.previousClose > 0);

  /// 목표비중 합계. 비중에서 뺀 예수금은 세지 않는다 —
  /// 그 종목은 목표 비중 화면에도 안 나오므로 합에 넣으면 100%가 안 맞는다.
  double get weightSum =>
      weighedItems.fold(0.0, (sum, item) => sum + item.targetWeight);

  // ── 묶음 ──

  bool get hasGroups => groups.isNotEmpty;

  ItemGroup? groupById(String? id) {
    if (id == null) return null;
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  ItemGroup? groupOf(PortfolioItem item) => groupById(item.groupId);

  /// 묶음 안 종목 — 포트의 종목 순서대로.
  List<PortfolioItem> membersOf(String groupId) =>
      items.where((i) => i.groupId == groupId).toList();

  /// 묶지 않은 종목(예수금 포함) — 포트의 종목 순서대로.
  List<PortfolioItem> get ungroupedItems =>
      items.where((i) => i.groupId == null).toList();

  /// 화면에 늘어놓는 순서 — **묶음 먼저**(묶음 순서대로, 안은 종목 순서),
  /// 그다음 묶지 않은 종목. 자산 목록 · 비중 막대 · 목표 비중 · 종목 정리가
  /// 모두 이 순서를 쓴다 — 화면마다 순서가 다르면 같은 포트가 달라 보인다.
  /// 묶음이 없으면 종목 순서 그대로다.
  List<TreeNode> get tree => [
        for (final g in groups)
          if (membersOf(g.id) case final m when m.isNotEmpty)
            TreeNode.group(g, m),
        for (final i in ungroupedItems) TreeNode.item(i),
      ];

  /// 묶음과 종목 목표를 맞춘다 — 읽은 뒤와 고친 뒤마다 부른다.
  ///
  /// - 없는 묶음을 가리키는 종목 · 예수금은 묶음에서 뺀다(목표는 그대로 갖고 나온다).
  /// - 종목이 하나도 없는 묶음은 지운다.
  /// - 묶인 종목의 목표 = 묶음 목표 × 묶음 안 비중 ÷ 100.
  void syncGroupTargets() {
    if (groups.isEmpty && items.every((i) => i.groupId == null)) return;
    final ids = {for (final g in groups) g.id};
    for (final i in items) {
      if (i.groupId == null) continue;
      if (i.isCash || !ids.contains(i.groupId)) {
        i.groupId = null;
        i.groupWeight = 0;
      }
    }
    final used = {for (final i in items) if (i.groupId != null) i.groupId!};
    groups.removeWhere((g) => !used.contains(g.id));
    // 묶음 안 비중 합이 100이 아니면(묶음 종목을 지웠을 때) 남은 종목의
    // 목표를 지키며 다시 낸다 — 지운 종목의 몫은 합에서 빠진다.
    // 묶지 않은 종목을 지울 때와 같은 동작이다.
    final off = <String>{
      for (final g in groups)
        if ((membersOf(g.id).fold(0.0, (s, i) => s + i.groupWeight) - 100)
                .abs() >
            0.01)
          g.id
    };
    if (off.isNotEmpty) _refitGroups(off);
    for (final i in items) {
      final g = groupOf(i);
      if (g != null) {
        i.targetWeight = _clean(g.targetWeight * i.groupWeight / 100);
      }
    }
  }

  /// 곱셈 · 나눗셈 찌꺼기를 턴다 — 16이 `15.999999999999998`로 저장되면
  /// 목표 비중 칸에 그대로 찍힌다. 소수 아홉째 자리면 계산에는 차이가 없다.
  static double _clean(double v) => double.parse(v.toStringAsFixed(9));

  static int _groupSeq = 0;
  static String newGroupId() =>
      'g${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_groupSeq++}';

  /// [itemIds]로 새 묶음을 만든다. **종목 목표는 바뀌지 않는다** —
  /// 묶음 목표는 고른 종목 목표의 합이다. 예수금은 묶지 않는다.
  ItemGroup createGroup(String name, Iterable<String> itemIds) {
    final g = ItemGroup(id: newGroupId(), name: name);
    groups.add(g);
    moveToGroup(itemIds, g.id);
    return g;
  }

  /// [itemIds]를 [groupId] 묶음으로 옮긴다(다른 묶음에 있던 것도).
  /// 종목 목표는 그대로이고, 오가는 묶음의 목표와 묶음 안 비중이 다시 난다.
  void moveToGroup(Iterable<String> itemIds, String groupId) {
    if (groupById(groupId) == null) return;
    final wanted = itemIds.toSet();
    final touched = <String>{groupId};
    for (final i in items) {
      if (!wanted.contains(i.id) || i.isCash || i.groupId == groupId) continue;
      if (i.groupId != null) touched.add(i.groupId!);
      i.groupId = groupId;
    }
    _refitGroups(touched);
    syncGroupTargets();
  }

  /// [itemIds]를 묶음에서 뺀다. 종목은 그때 목표를 그대로 갖고 나온다.
  void ungroupItems(Iterable<String> itemIds) {
    final wanted = itemIds.toSet();
    final touched = <String>{};
    for (final i in items) {
      if (!wanted.contains(i.id) || i.groupId == null) continue;
      touched.add(i.groupId!);
      i.groupId = null;
      i.groupWeight = 0;
    }
    _refitGroups(touched);
    syncGroupTargets();
  }

  /// 묶음 풀기 — 종목은 남고 목표도 그대로다.
  void dissolveGroup(String groupId) =>
      ungroupItems([for (final i in membersOf(groupId)) i.id]);

  /// 종목 목표(`targetWeight`)를 **지키면서** 묶음 목표와 묶음 안 비중을 다시 낸다.
  /// 목표가 모두 0이면 묶음 안은 똑같이 나눈다.
  void _refitGroups(Set<String> groupIds) {
    for (final id in groupIds) {
      final g = groupById(id);
      if (g == null) continue;
      final members = membersOf(id);
      if (members.isEmpty) continue;
      final sum = members.fold(0.0, (s, i) => s + i.targetWeight);
      g.targetWeight = _clean(sum);
      for (final i in members) {
        i.groupWeight =
            sum > 0 ? i.targetWeight / sum * 100 : 100 / members.length;
      }
    }
  }

  /// 종목의 기준통화 환산 가격
  double _priceInBase(PortfolioItem item) {
    if (item.isCash) return 1;
    if (item.market == 'US' && currency == 'KRW') {
      return item.currentPrice * exchangeRate;
    }
    if (item.market == 'KR' && currency == 'USD') {
      return item.currentPrice / exchangeRate;
    }
    return item.currentPrice;
  }

  double _avgInBase(PortfolioItem item) {
    if (item.market == 'US' && currency == 'KRW') {
      return item.avgPrice * exchangeRate;
    }
    if (item.market == 'KR' && currency == 'USD') {
      return item.avgPrice / exchangeRate;
    }
    return item.avgPrice;
  }

  double _prevCloseInBase(PortfolioItem item) {
    if (item.market == 'US' && currency == 'KRW') {
      return item.previousClose * exchangeRate;
    }
    if (item.market == 'KR' && currency == 'USD') {
      return item.previousClose / exchangeRate;
    }
    return item.previousClose;
  }

  /// 그래프 표시용 정렬된 종목 목록 (비중 내림차순, 또는 graphOrder 순)
  List<PortfolioItem> get graphSortedItems {
    final nonCash = items.where((i) => !i.isCash).toList();
    if (graphOrder.isNotEmpty) {
      final ordered = <PortfolioItem>[];
      for (final id in graphOrder) {
        final found = nonCash.where((i) => i.id == id).firstOrNull;
        if (found != null) ordered.add(found);
      }
      // graphOrder에 없는 항목 뒤에 추가
      for (final item in nonCash) {
        if (!graphOrder.contains(item.id)) ordered.add(item);
      }
      return ordered;
    }
    return nonCash..sort((a, b) => b.targetWeight.compareTo(a.targetWeight));
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'currency': currency,
    'commissionRate': commissionRate,
    'commissionEnabled': commissionEnabled,
    'exchangeRate': exchangeRate,
    'exchangeAuto': exchangeAuto,
    'additionalInvestment': additionalInvestment,
    'rebalancingThreshold': rebalancingThreshold,
    'fractionalEnabled': fractionalEnabled,
    'lastUpdated': lastUpdated,
    'lastRebalancedAt': lastRebalancedAt,
    'items': items.map((e) => e.toJson()).toList(),
    // 묶음이 있을 때만 — 없으면 저장 내용이 예전과 같다.
    if (groups.isNotEmpty) 'groups': groups.map((g) => g.toJson()).toList(),
    'graphTitle': graphTitle,
    'graphColors': graphColors,
    'graphNames': graphNames,
    'graphOrder': graphOrder,
  };

  /// 읽는 자리에서 묶음과 종목 목표를 한 번 맞춘다([syncGroupTargets]) —
  /// 저장 파일이든 백업 복원이든 자료는 반드시 이 문을 지난다.
  factory Portfolio.fromJson(Map<String, dynamic> json) =>
      Portfolio._fromJson(json)..syncGroupTargets();

  factory Portfolio._fromJson(Map<String, dynamic> json) => Portfolio(
    id: json['id'] ?? '',
    name: json['name'] ?? '',
    currency: json['currency'] ?? 'KRW',
    commissionRate: (json['commissionRate'] ?? 0.015).toDouble(),
    commissionEnabled: json['commissionEnabled'] ?? false,
    exchangeRate: (json['exchangeRate'] ?? 1370).toDouble(),
    exchangeAuto: json['exchangeAuto'] ?? true,
    additionalInvestment: (json['additionalInvestment'] ?? 0).toDouble(),
    rebalancingThreshold: (json['rebalancingThreshold'] ?? 0.0).toDouble(),
    fractionalEnabled: json['fractionalEnabled'] ?? false,
    lastUpdated: json['lastUpdated'],
    // 옛 저장본에는 이 키가 없다. null이면 화면이 「기록 없음」이라고
    // 말한다 — 없는 날짜를 지어내지 않는다.
    lastRebalancedAt: json['lastRebalancedAt'],
    items: (json['items'] as List<dynamic>?)
            ?.map((e) => PortfolioItem.fromJson(e))
            .toList() ??
        [],
    groups: (json['groups'] as List<dynamic>?)
            ?.map((e) => ItemGroup.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
    graphTitle: json['graphTitle'] ?? '',
    graphColors: (json['graphColors'] as Map<String, dynamic>?)
            ?.map((k, v) => MapEntry(k, v.toString())) ??
        {},
    graphNames: (json['graphNames'] as Map<String, dynamic>?)
            ?.map((k, v) => MapEntry(k, v.toString())) ??
        {},
    graphOrder: (json['graphOrder'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [],
  );

  Portfolio copyWith({
    String? id,
    String? name,
    String? currency,
    double? commissionRate,
    bool? commissionEnabled,
    double? exchangeRate,
    bool? exchangeAuto,
    double? additionalInvestment,
    double? rebalancingThreshold,
    bool? fractionalEnabled,
    int? lastUpdated,
    int? lastRebalancedAt,
    List<PortfolioItem>? items,
    List<ItemGroup>? groups,
    String? graphTitle,
    Map<String, String>? graphColors,
    Map<String, String>? graphNames,
    List<String>? graphOrder,
  }) => Portfolio(
    id: id ?? this.id,
    name: name ?? this.name,
    currency: currency ?? this.currency,
    commissionRate: commissionRate ?? this.commissionRate,
    commissionEnabled: commissionEnabled ?? this.commissionEnabled,
    exchangeRate: exchangeRate ?? this.exchangeRate,
    exchangeAuto: exchangeAuto ?? this.exchangeAuto,
    additionalInvestment: additionalInvestment ?? this.additionalInvestment,
    rebalancingThreshold: rebalancingThreshold ?? this.rebalancingThreshold,
    fractionalEnabled: fractionalEnabled ?? this.fractionalEnabled,
    lastUpdated: lastUpdated ?? this.lastUpdated,
    lastRebalancedAt: lastRebalancedAt ?? this.lastRebalancedAt,
    items: items ?? this.items.map((e) => e.copyWith()).toList(),
    groups: groups ?? this.groups.map((g) => g.copyWith()).toList(),
    graphTitle: graphTitle ?? this.graphTitle,
    graphColors: graphColors ?? Map.from(this.graphColors),
    graphNames: graphNames ?? Map.from(this.graphNames),
    graphOrder: graphOrder ?? List.from(this.graphOrder),
  );
}

/// 리밸런싱 결과
class RebalanceResult {
  final List<RebalanceItemResult> results;
  final double cash;
  final double commission;
  final double total;

  RebalanceResult({
    required this.results,
    required this.cash,
    required this.commission,
    required this.total,
  });

  bool get hasChanges => results.any((r) => r.delta != 0);
}

class RebalanceItemResult {
  final String id;
  final double currentWeight;
  final double finalWeight;
  /// 목표 수량. 소수점 거래가 꺼져 있으면 항상 정수값이다.
  final double newShares;
  final double newCashAmount;

  /// 목표 − 현재. 양수면 매수, 음수면 매도.
  final double delta;
  final double cashDelta;
  final bool isCash;

  RebalanceItemResult({
    required this.id,
    required this.currentWeight,
    required this.finalWeight,
    this.newShares = 0,
    this.newCashAmount = 0,
    this.delta = 0,
    this.cashDelta = 0,
    this.isCash = false,
  });
}

