import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rebalancing_app/services/api_service.dart';

/// 결산이 쓰는 두 값(직전 거래일 종가 · 마지막 종가)을 시세 응답에서 고르는 규칙.
void main() {
  DateTime d(int y, int m, int day) => DateTime(y, m, day);
  int utc(int y, int mo, int day, int h, int mi) =>
      DateTime.utc(y, mo, day, h, mi).millisecondsSinceEpoch ~/ 1000;

  Map<String, dynamic> chart(int offset, List<int> stamps, List<num?> closes) => {
        'chart': {
          'result': [
            {
              'meta': {'gmtoffset': offset},
              'timestamp': stamps,
              'indicators': {
                'quote': [
                  {'close': closes}
                ]
              },
            }
          ]
        }
      };

  group('날짜는 거래소의 날짜다', () {
    test('한국 새벽에 체결된 뉴욕장 마지막 값은 전날 것이다', () {
      // 뉴욕 11/30 15:59 = 한국 12/1 05:59. 폰 시간으로 자르면 12월로 넘어간다
      final r = ApiService.parseDailyCloses(
          chart(-18000, [utc(2026, 11, 30, 20, 59)], [100.5]));
      expect(r.single.day, d(2026, 11, 30));
      expect(r.single.close, 100.5);
    });

    test('서울장은 UTC 0시로 와도 그날이다', () {
      final r = ApiService.parseDailyCloses(
          chart(32400, [utc(2026, 11, 30, 0, 0)], [73000]));
      expect(r.single.day, d(2026, 11, 30));
    });

    test('빈 종가는 빼고, 자료가 없으면 빈 목록', () {
      final r = ApiService.parseDailyCloses(chart(32400,
          [utc(2026, 11, 27, 0, 0), utc(2026, 11, 30, 0, 0)], [null, 73000]));
      expect(r.length, 1);
      expect(ApiService.parseDailyCloses({'chart': {'result': null}}), isEmpty);
      expect(ApiService.parseDailyCloses({'chart': {'result': []}}), isEmpty);
      expect(
          ApiService.parseDailyCloses({
            'chart': {
              'result': [
                {
                  'meta': {'gmtoffset': 32400},
                  'indicators': {'quote': [{}]}
                }
              ]
            }
          }),
          isEmpty);
    });
  });

  group('양 끝 고르기', () {
    final closes = [
      (day: d(2026, 12, 17), close: 90.0),
      (day: d(2026, 12, 18), close: 100.0),
      (day: d(2026, 12, 21), close: 120.0),
      (day: d(2026, 12, 24), close: 130.0),
      (day: d(2026, 12, 28), close: 999.0),
    ];

    test('시작은 기간 직전 종가, 끝은 마지막 날까지의 마지막 종가', () {
      final r = ApiService.pickPeriodPrices(
          closes, d(2026, 12, 21), d(2026, 12, 27))!;
      expect(r.start, 100);
      expect(r.end, 130);
    });

    test('기간이 01시에 시작해도(서머타임) 월요일은 기간 안이다', () {
      final r = ApiService.pickPeriodPrices(
          closes, DateTime(2026, 12, 21, 1), DateTime(2026, 12, 27, 1))!;
      expect(r.start, 100);
    });

    test('기간 안에 장이 없으면 시작과 끝이 같다', () {
      final r = ApiService.pickPeriodPrices(
          closes, d(2026, 12, 25), d(2026, 12, 27))!;
      expect(r.start, 130);
      expect(r.end, 130);
    });

    test('직전 종가가 없으면 기간 안의 첫 종가, 둘 다 없으면 못 낸다', () {
      final r = ApiService.pickPeriodPrices(
          closes, d(2026, 12, 14), d(2026, 12, 20))!;
      expect(r.start, 90);
      expect(r.end, 100);
      expect(
          ApiService.pickPeriodPrices(closes, d(2026, 12, 1), d(2026, 12, 6)),
          isNull);
      expect(ApiService.pickPeriodPrices(const [], d(2026, 12, 1), d(2026, 12, 6)),
          isNull);
    });
  });

  test('두 주 앞부터, 마지막 날 다음 날까지 넘게 받는다', () async {
    late Uri asked;
    await http.runWithClient(
        () => ApiService.fetchPeriodPrices(
            'SPY', 'US', d(2026, 12, 21), d(2026, 12, 27)),
        () => MockClient((req) async {
              asked = req.url;
              return http.Response('', 404);
            }));
    DateTime at(String k) => DateTime.fromMillisecondsSinceEpoch(
        int.parse(asked.queryParameters[k]!) * 1000);
    expect(at('period1'), d(2026, 12, 7));
    expect(at('period2').isAfter(d(2026, 12, 28)), isTrue);
  });
}
