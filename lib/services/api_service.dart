import 'dart:convert';
import 'package:http/http.dart' as http;

class StockPriceData {
  final double currentPrice;
  final double previousClose;

  /// 마지막 체결 시각 (UTC). 야후가 안 주면 null.
  final DateTime? marketTime;

  /// 거래소 시간대가 UTC에서 몇 초 떨어져 있는가 — 서머타임이 반영된 값.
  final int? gmtOffsetSeconds;

  StockPriceData({
    required this.currentPrice,
    required this.previousClose,
    this.marketTime,
    this.gmtOffsetSeconds,
  });

  /// 이 시세가 **어느 날 장**의 것인가 — 거래소 날짜.
  ///
  /// 장이 쉬는 날에도 야후는 시세를 준다 — 마지막으로 열린 날의 값이다.
  /// 그래서 「오늘 장」 알림은 이 날짜가 오늘 장과 같을 때만 보낸다.
  /// 공휴일 달력 없이 쉬는 날이 가려진다.
  DateTime? get sessionDate {
    final t = marketTime;
    final off = gmtOffsetSeconds;
    if (t == null || off == null) return null;
    final ex = t.add(Duration(seconds: off));
    return DateTime(ex.year, ex.month, ex.day);
  }

  /// 야후 차트 응답의 `meta`를 읽는다. 현재가가 없으면 null.
  ///
  /// 전일 종가는 `regularMarketPreviousClose`가 비어 오면(2026-12 지금은 늘
  /// 비어 온다) `chartPreviousClose` — `range=1d`면 직전 거래일 종가다.
  static StockPriceData? fromChartMeta(Map<String, dynamic>? meta) {
    final price = meta?['regularMarketPrice'];
    if (price is! num) return null;
    final prev = meta?['regularMarketPreviousClose'] ??
        meta?['chartPreviousClose'] ??
        0;
    final t = meta?['regularMarketTime'];
    final off = meta?['gmtoffset'];
    return StockPriceData(
      currentPrice: price.toDouble(),
      previousClose: (prev as num).toDouble(),
      marketTime: t is num
          ? DateTime.fromMillisecondsSinceEpoch(t.toInt() * 1000, isUtc: true)
          : null,
      gmtOffsetSeconds: off is num ? off.toInt() : null,
    );
  }
}

class ApiService {
  /// 환율 조회 (USD → KRW)
  static Future<ApiResult<double>> fetchExchangeRate() async {
    try {
      final response = await http
          .get(Uri.parse('https://open.er-api.com/v6/latest/USD'))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        return ApiResult.error('HTTP ${response.statusCode}', ApiErrorKind.network);
      }

      final data = json.decode(response.body);
      final krw = data['rates']?['KRW'];
      if (krw == null) {
        return ApiResult.error('환율 데이터 없음', ApiErrorKind.noData);
      }

      return ApiResult.success(
        (krw as num).toDouble(),
      );
    } catch (e) {
      return ApiResult.error('환율 조회 실패: $e', ApiErrorKind.network);
    }
  }

  /// 주가 조회 (Yahoo Finance)
  static Future<ApiResult<StockPriceData>> fetchStockPrice(
    String ticker,
    String market,
  ) async {
    if (ticker.isEmpty) {
      return ApiResult.error('티커 없음', ApiErrorKind.badTicker);
    }

    try {
      if (market == 'KR') {
        // 'A' 접두사만 제거 (신규 ETF는 0035T0 같이 영문 포함)
        String cleanTicker = ticker;
        if (cleanTicker.startsWith('A') && cleanTicker.length > 1) {
          final rest = cleanTicker.substring(1);
          if (rest.contains(RegExp(r'^[0-9]'))) {
            cleanTicker = rest;
          }
        }
        if (cleanTicker.isEmpty) {
          return ApiResult.error('$ticker: 유효하지 않은 종목코드', ApiErrorKind.badTicker);
        }

        // KOSPI(.KS) 시도 → 실패 시 KOSDAQ(.KQ) 시도
        final kospiResult = await _fetchYahoo('$cleanTicker.KS');
        if (kospiResult.ok) return kospiResult;

        final kosdaqResult = await _fetchYahoo('$cleanTicker.KQ');
        // 코스피 쪽이 **연결 문제**로 실패했으면 코스닥의 「없음」을 믿지
        // 않는다 — 코스피 종목인데 잠깐 끊긴 것일 수 있다. 「없음」으로
        // 넘기면 뒤에서 도는 장 마감 알림이 그 종목을 영영 빼고 계산한다.
        if (!kosdaqResult.ok && kospiResult.kind == ApiErrorKind.network) {
          return kospiResult;
        }
        return kosdaqResult;
      } else {
        return await _fetchYahoo(ticker);
      }
    } catch (e) {
      return ApiResult.error('$ticker: $e', ApiErrorKind.network);
    }
  }

  /// 기간 내 첫/마지막 거래일 종가 조회 (결산용)
  /// periodStart~periodEnd 범위의 일별 종가 중 첫 번째와 마지막 반환
  static Future<ApiResult<({double first, double last})>> fetchWeekPrices(
    String ticker,
    String market,
    DateTime periodStart,
    DateTime periodEnd,
  ) async {
    if (ticker.isEmpty) return ApiResult.error('티커 없음', ApiErrorKind.badTicker);
    try {
      if (market == 'KR') {
        String cleanTicker = ticker;
        if (cleanTicker.startsWith('A') && cleanTicker.length > 1) {
          final rest = cleanTicker.substring(1);
          if (rest.contains(RegExp(r'^[0-9]'))) cleanTicker = rest;
        }
        if (cleanTicker.isEmpty) return ApiResult.error('유효하지 않은 종목코드', ApiErrorKind.badTicker);

        final r = await _fetchYahooPeriodPrices('$cleanTicker.KS', periodStart, periodEnd);
        if (r.ok) return r;
        return await _fetchYahooPeriodPrices('$cleanTicker.KQ', periodStart, periodEnd);
      } else {
        return await _fetchYahooPeriodPrices(ticker, periodStart, periodEnd);
      }
    } catch (e) {
      return ApiResult.error('$ticker: $e', ApiErrorKind.network);
    }
  }

  /// 기간 안의 **날짜별 종가 전부**를 받는다.
  ///
  /// [fetchWeekPrices]는 양 끝 두 값만 쓰는데, 자산 추이를 메우려면 그 사이
  /// 날들이 다 필요하다. 야후 차트 API는 어차피 기간 전체를 한 번에 주므로
  /// **호출 횟수는 똑같다** — 버리던 값을 쓰는 것뿐이다.
  static Future<ApiResult<Map<DateTime, double>>> fetchDailyCloses(
    String ticker,
    String market,
    DateTime start,
    DateTime end,
  ) async {
    if (ticker.isEmpty) return ApiResult.error('티커 없음', ApiErrorKind.badTicker);
    try {
      if (market == 'KR') {
        var clean = ticker;
        if (clean.startsWith('A') && clean.length > 1) {
          final rest = clean.substring(1);
          if (rest.contains(RegExp(r'^[0-9]'))) clean = rest;
        }
        if (clean.isEmpty) return ApiResult.error('유효하지 않은 종목코드', ApiErrorKind.badTicker);
        final r = await _fetchYahooDailyCloses('$clean.KS', start, end);
        if (r.ok) return r;
        return await _fetchYahooDailyCloses('$clean.KQ', start, end);
      }
      return await _fetchYahooDailyCloses(ticker, start, end);
    } catch (e) {
      return ApiResult.error('$ticker: $e', ApiErrorKind.network);
    }
  }

  static Future<ApiResult<Map<DateTime, double>>> _fetchYahooDailyCloses(
      String symbol, DateTime start, DateTime end) async {
    try {
      final p1 = start.millisecondsSinceEpoch ~/ 1000;
      final p2 = end.add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000;
      final url =
          'https://query1.finance.yahoo.com/v8/finance/chart/$symbol?interval=1d&period1=$p1&period2=$p2';
      final response = await http
          .get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0'})
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        return ApiResult.error('HTTP ${response.statusCode}', ApiErrorKind.network);
      }

      final data = json.decode(response.body);
      final result = data['chart']?['result']?[0];
      final stamps = result?['timestamp'];
      final closes = result?['indicators']?['quote']?[0]?['close'];
      if (stamps == null || closes == null) return ApiResult.error('데이터 없음', ApiErrorKind.noData);

      // 거래소 시간대의 장 시작 시각이 찍혀 온다. 날짜만 쓰므로 현지 날짜로 자른다.
      final out = <DateTime, double>{};
      final ts = stamps as List;
      final cs = closes as List;
      for (var i = 0; i < ts.length && i < cs.length; i++) {
        final c = cs[i];
        if (c is! num) continue; // 휴장일은 null로 온다
        final d = DateTime.fromMillisecondsSinceEpoch((ts[i] as num).toInt() * 1000);
        out[DateTime(d.year, d.month, d.day)] = c.toDouble();
      }
      if (out.isEmpty) return ApiResult.error('유효한 종가 없음', ApiErrorKind.noData);
      return ApiResult.success(out);
    } catch (e) {
      return ApiResult.error('$symbol: $e', ApiErrorKind.network);
    }
  }

  static Future<ApiResult<({double first, double last})>> _fetchYahooPeriodPrices(
      String symbol, DateTime start, DateTime end) async {
    try {
      // period2를 하루 더해서 end 당일 데이터 포함
      final p1 = start.millisecondsSinceEpoch ~/ 1000;
      final p2 = end.add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000;
      final url =
          'https://query1.finance.yahoo.com/v8/finance/chart/$symbol?interval=1d&period1=$p1&period2=$p2';
      final response = await http
          .get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0'})
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) return ApiResult.error('HTTP ${response.statusCode}', ApiErrorKind.network);

      final data = json.decode(response.body);
      final closes = data['chart']?['result']?[0]?['indicators']?['quote']?[0]?['close'];
      if (closes == null || (closes as List).isEmpty) return ApiResult.error('데이터 없음', ApiErrorKind.noData);

      final validCloses = closes.whereType<num>().map((c) => c.toDouble()).toList();
      if (validCloses.isEmpty) return ApiResult.error('유효한 종가 없음', ApiErrorKind.noData);

      return ApiResult.success((first: validCloses.first, last: validCloses.last));
    } catch (e) {
      return ApiResult.error('$symbol: $e', ApiErrorKind.network);
    }
  }

  static Future<ApiResult<StockPriceData>> _fetchYahoo(String symbol) async {
    try {
      final url =
          'https://query1.finance.yahoo.com/v8/finance/chart/$symbol?interval=1d&range=1d';
      final response = await http
          .get(
            Uri.parse(url),
            headers: {'User-Agent': 'Mozilla/5.0'},
          )
          .timeout(const Duration(seconds: 10));

      // 404는 야후가 「그런 종목 없음」이라고 답한 것이다 — 연결 문제가 아니다.
      // 다시 해도 소용없으니 「시세 없음」으로 가른다.
      if (response.statusCode == 404) {
        return ApiResult.error('HTTP 404', ApiErrorKind.noData);
      }
      if (response.statusCode != 200) {
        return ApiResult.error('HTTP ${response.statusCode}', ApiErrorKind.network);
      }

      final data = json.decode(response.body);
      final parsed = StockPriceData.fromChartMeta(
          data['chart']?['result']?[0]?['meta'] as Map<String, dynamic>?);
      if (parsed == null) {
        return ApiResult.error('가격 데이터 없음', ApiErrorKind.noData);
      }
      return ApiResult.success(parsed);
    } catch (e) {
      return ApiResult.error('$symbol: $e', ApiErrorKind.network);
    }
  }
}

/// 왜 실패했는가 — **화면에 보일 말은 화면이 정한다.**
///
/// 예전에는 여기서 한국어 문장을 만들어 돌려줬고, 그게 영어 화면의 스낵바
/// 안에 그대로 박혀 나갔다. 서비스는 **무슨 일이 있었는지**만 말하고,
/// 어느 말로 적을지는 화면이 정한다.
enum ApiErrorKind {
  /// 망이 없거나 서버가 응답하지 않는다.
  network,

  /// 응답은 왔는데 쓸 값이 없다.
  noData,

  /// 종목코드가 비었거나 형식이 아니다.
  badTicker,

  unknown,
}

/// API 결과 래퍼
class ApiResult<T> {
  final T? data;

  /// 개발자용 자세한 내용. **화면에 그대로 내지 말 것** — 번역이 안 된다.
  final String? error;

  final ApiErrorKind kind;
  final bool ok;

  ApiResult.success(this.data)
      : ok = true,
        error = null,
        kind = ApiErrorKind.unknown;
  ApiResult.error(this.error, [this.kind = ApiErrorKind.unknown])
      : ok = false,
        data = null;
}
