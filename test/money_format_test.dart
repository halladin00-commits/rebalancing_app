import 'package:flutter_test/flutter_test.dart';

import 'package:rebalancing_app/utils/money_format.dart';

/// 금액 표기는 화면마다 복사돼 있던 탓에 서로 달랐다.
/// 한곳으로 모은 뒤 규칙이 지켜지는지 확인한다.
void main() {
  group('기준통화 금액', () {
    test('원화는 정수 + 천 단위 구분', () {
      expect(fmtMoney(1457695000, 'KRW'), '₩1,457,695,000');
      expect(fmtMoney(999, 'KRW'), '₩999');
      expect(fmtMoney(1000, 'KRW'), '₩1,000');
    });

    test('원화는 소수점을 반올림해 버린다', () {
      expect(fmtMoney(1234.6, 'KRW'), '₩1,235');
    });

    test('달러는 소수 둘째 자리 + 천 단위 구분', () {
      // 이게 빠져 있어 거래 내역에 `$7230.00`으로 나왔다
      expect(fmtMoney(7230, 'USD'), r'$7,230.00');
      expect(fmtMoney(18810.4, 'USD'), r'$18,810.40');
      expect(fmtMoney(215.63, 'USD'), r'$215.63');
    });

    test('음수는 하이픈이 아니라 빼기 기호를 쓴다', () {
      expect(fmtMoney(-9758553, 'KRW'), '−₩9,758,553');
      expect(fmtMoney(-1240.5, 'USD'), '−\$1,240.50');
      expect(fmtMoney(-1, 'KRW').codeUnitAt(0), 0x2212);
    });

    test('0은 부호가 없다', () {
      expect(fmtMoney(0, 'KRW'), '₩0');
    });
  });

  test('종목 수 — 영어는 하나일 때 「1 holding」', () {
    expect(fmtHoldings(1, true), '1종목');
    expect(fmtHoldings(3, true), '3종목');
    expect(fmtHoldings(1, false), '1 holding');
    expect(fmtHoldings(3, false), '3 holdings');
    expect(fmtHoldings(0, false), '0 holdings');
  });

  group('퍼센트포인트', () {
    test('부호를 붙인다', () {
      expect(fmtPp(11.87, true, digits: 1), '+11.9%p');
      expect(fmtPp(-0.24, true, digits: 1), '−0.2%p');
      expect(fmtPp(2.46, false), '+2.46pp');
    });

    test('반올림해서 0이면 부호가 없다 — 「−0.0%p」는 틀린 값처럼 보인다', () {
      expect(fmtPp(-0.04, true, digits: 1), '0.0%p');
      expect(fmtPp(0.04, true, digits: 1), '0.0%p');
      expect(fmtPp(0, true), '0.00%p');
      // 자릿수가 늘면 값이 보이니 부호도 돌아온다
      expect(fmtPp(-0.04, true), '−0.04%p');
    });
  });

  group('종목 단가', () {
    test('시장으로 통화를 정한다', () {
      expect(fmtPrice(134000, 'KR'), '₩134,000');
      expect(fmtPrice(215.63, 'US'), r'$215.63');
    });

    test('현금(CASH)은 원화로 본다', () {
      expect(fmtPrice(500000, 'CASH'), '₩500,000');
    });
  });

  group('부호 있는 손익', () {
    test('양수에는 +를 붙인다', () {
      expect(fmtSigned(347424141, 'KRW'), '+₩347,424,141');
    });

    test('음수는 빼기 기호 하나만 (+−가 겹치지 않는다)', () {
      expect(fmtSigned(-10024389, 'KRW'), '−₩10,024,389');
    });
  });
}
