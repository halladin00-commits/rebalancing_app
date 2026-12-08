# 다음 판(v1.4.0) 스토어 문구

**2026-12-08 사용자와 정함:** 설명 문구(간단한·자세한 설명)에 계산기를 넣는다 ·
**앱 이름은 그대로** · **스크린샷은 더하지 않는다.** 출시 노트는 출시 때 다시 본다.

**출시하는 날 Play Console에 붙이고**, 그때 `listing.md`에 합친 뒤 이 파일은 지웁니다.
규칙(줄바꿈·마크다운·증권사 이름)은 `listing.md` 「공통 규칙」 그대로입니다.

검사: `python tools/check_listing.py docs/store/listing_next.md`

왜 바꾸나 — 2026-12-08 조사(네이버 상대 검색량, 자산배분 = 1): **물타기 계산기 67 ·
평단가 계산기 24**, 리밸런싱 계산기 0.005. 「리밸런싱」 검색은 이미 Play 1위라
더 올릴 곳이 없다. 계산기를 넣었으니 그 검색어를 스토어 문구에 담는다.

---

## 출시 노트 (언어마다 500자 제한)

```
<ko-KR>
v1.4.0 — 물타기 · 평단가 계산기

✨ 새로워진 것
• 물타기 · 평단가 계산기: 몇 주를 더 사면 평단가가 얼마가 되는지, 평단가를 목표까지 낮추려면 몇 주가 필요한지 바로 계산합니다
• 종목 화면의 「더 사면 평단가는?」을 누르면 그 종목 숫자가 채워진 채 열리고, 「이대로 거래 기록」으로 바로 기록합니다. 더보기 「도구」에서도 엽니다
• 종목 화면의 거래 내역 맨 아래에서 바로 거래를 추가합니다

🔧 바뀐 것
• 평단가를 증권사와 같은 이동평균법으로 계산합니다. 판 뒤에 다시 산 종목은 평단가와 평가손익이 달라질 수 있습니다
</ko-KR>
<en-US>
v1.4.0 — Average cost calculator

✨ New
• Average cost calculator: your new average before you buy more, or the shares it takes to reach a target average
• Open it from a holding ("What if I buy more?") with its numbers filled in and record the trade in one tap. Also in More › Tools
• Add a trade from the bottom of a holding's history

🔧 Changed
• Average cost now uses the moving-average method brokers use. Holdings sold and bought again may show a new average and gain
</en-US>
```

- **「바뀐 것」의 평단가 줄은 빼면 안 됩니다.** 판 적이 있는 종목은 업데이트 뒤
  평단가가 바뀝니다. 적어 두지 않으면 버그로 읽힙니다.

---

# 한국어 (ko-KR)

## 앱 이름 (30자 제한)

```
리밸런싱 - 포트폴리오 자산배분 계산기
```

- **그대로 둡니다 (2026-12-08 다시 판단).** 처음에는 「…자산배분·물타기 계산기」를
  권했지만 근거가 네이버 검색량뿐이었다. Play를 보니:
  - 「물타기 계산기」를 이름으로 단 전용 앱이 이미 10개가 넘고 2026년에도 고쳐 가며
    운영 중이다. 순위는 이름 낱말만이 아니라 그 검색어로 설치가 이어지는지·별점이
    함께 가는데 우리는 리뷰 0개 — 긴 이름 끝의 세 글자로 앞지르기 어렵다.
  - 대가는 확실하다: 「리밸런싱 계산기」라는 정체성이 흐려지고, 「물타기」(떨어진 종목에
    더 넣기)는 원칙대로 비중을 맞추는 리밸런싱과 결이 다르다.
- 설명 두 칸에만 넣고, 출시 뒤 Play Console 검색어 보고서에 「물타기」·「평단가」가
  잡히는지 본다. 의미 있게 잡히면 그때 다시 — 이름에 넣는다면 「물타기」보다
  앱이 늘 보여 주는 숫자인 「평단가」가 결이 맞다.

## 간단한 설명 (80자 제한)

```
주식·ETF 리밸런싱 계산기. ISA·연금저축·미국주식 비중과 사고팔 수량, 수익률, 물타기 평단가까지 한 번에
```

- 지금 문구 끝에 「물타기 평단가까지」만 더했습니다.

## 자세한 설명 (4000자 제한)

```
여러 계좌에 흩어진 주식·ETF 포트폴리오를 한곳에서 보고 리밸런싱합니다. 종목마다 목표 비중을 정해 두면, 시세가 움직여 비중이 밀렸을 때 무엇을 몇 주 사고팔면 되는지 계산해 드립니다. 엑셀을 켤 일이 없어집니다.


■ 잔고 캡처로 시작

• 증권사 앱의 잔고 화면을 캡처해 고르면 종목·수량·평단가를 읽어 옵니다
• 국내 주요 증권사와 미국 증권사 앱의 화면을 읽습니다
• 읽은 내용은 넣기 전에 확인하고 고를 수 있습니다
• 이미지는 기기 안에서만 읽습니다. 어디로도 보내지 않습니다


■ 물타기 · 평단가 계산기

• 지금 평단가와 수량에 몇 주를 더 사면 평단가가 얼마가 되는지 바로 계산합니다
• 평단가를 목표까지 낮추려면 그 값에 몇 주를 사야 하는지 알려드립니다
• 1차·2차로 나눠 사는 경우도 한 번에 계산합니다
• 종목을 등록하지 않아도 바로 쓸 수 있고, 등록한 종목은 숫자가 채워진 채로 열립니다


■ 자산 현황

• 위탁계좌·ISA·연금저축·IRP처럼 계좌별로 나눠 관리하고, 합계는 한 화면에서 봅니다
• 국내·미국 주식 현재가와 환율을 자동으로 받아옵니다
• 미국 종목도 한글 이름으로 찾습니다
• 평가손익과 전일대비를 계좌별·종목별로 확인합니다
• 자산 추이를 1주부터 1년까지 기간을 바꿔 가며 봅니다


■ 리밸런싱 계산

• 종목마다 목표 비중을 정해 두면, 지금 비중이 얼마나 벗어났는지 보여줍니다
• 허용 편차를 넘어선 종목만 조정 대상으로 잡습니다
• 무엇을 몇 주 사고팔면 되는지 그대로 알려드립니다
• 환율과 거래 수수료를 반영해 계산합니다
• 추가로 넣을 돈이나 뺄 돈이 있어도 그에 맞춰 계산합니다
• 소수점 매매를 하는 계좌는 소수점까지 계산합니다


■ 기간별 결산

• 주간·월간·분기·연간 수익률을 기간을 골라 확인합니다
• 어느 계좌가, 어느 종목이 얼마나 기여했는지 나눠 봅니다
• 넣고 뺀 돈은 수익률에서 제외해 계산합니다
• 기간마다 배당이 얼마였는지 따로 보여줍니다 (세전 어림값, 수익률과 별도)


■ 거래 내역

• 매수·매도를 날짜·수량·단가로 기록하면 보유 수량과 평단가가 자동으로 잡힙니다. 평단가는 증권사와 같은 이동평균법으로 냅니다
• 증권사에서 받은 거래 내역 파일을 올리면 한 번에 들어옵니다


■ 이미지로 저장·공유

• 자산 현황, 조정 제안, 기간 결산, 종목 상세를 그림 한 장으로 저장하거나 공유합니다


■ 알림

• 정해 둔 날에 비중이 얼마나 벌어졌는지 알려드립니다
• 월·분기·연이 끝나면 그 기간 수익률을 알려드립니다
• 알림은 기기 안에서 만들어집니다. 광고나 홍보는 보내지 않습니다


■ 이런 분께

• 자산배분 포트폴리오를 정기적으로 리밸런싱하시는 분
• 여러 계좌에 나눠 담아 전체 비중이 한눈에 안 들어오는 분
• 매도·매수 수량을 매번 계산기나 엑셀로 두드리던 분
• 물타기 전에 평단가가 얼마나 내려갈지 미리 보고 싶은 분
• 내 투자가 이번 달·이번 분기에 어땠는지 알고 싶은 분


■ 개인정보

• 포트폴리오·거래 내역·평가금액은 기기 안에만 저장됩니다. 서버로 보내지 않습니다
• 잔고 캡처 이미지도 기기 안에서만 읽습니다
• 시세 조회에는 종목코드만 보냅니다. 보유 수량이나 금액은 보내지 않습니다
• 백업·복원으로 기기를 바꿔도 그대로 옮길 수 있고, 백업한 지 오래되면 알려드립니다


■ 안내

이 앱은 참고용 계산 도구입니다. 투자 자문이나 매매 중개를 하지 않으며, 주문은 증권사에서 직접 하셔야 합니다. 시세는 외부 공개 데이터를 쓰므로 지연이나 오류가 있을 수 있습니다. 잔고 캡처는 글자를 읽어 옮기는 기능이라 틀리게 읽을 수 있으니, 넣기 전에 확인해 주십시오.
```

- 바뀐 곳은 세 군데입니다: 「물타기 · 평단가 계산기」 구역(새로), 「거래 내역」
  첫 줄 끝(이동평균법), 「이런 분께」 넷째 줄(새로).
- 계산기 구역을 둘째에 둔 이유: 「잔고 캡처」는 받을지 말지를 가르는 기능이라
  맨 앞을 지킵니다. 계산기로 검색해 온 사람에게는 바로 다음에 보입니다.

---

# English (en-US)

## App name (30 char limit)

```
Rebalancing - Stock Calculator
```

- 그대로입니다. 30자를 이미 꽉 채웠습니다.

## Short description (80 char limit)

```
Rebalance your stock & ETF portfolio, down to the exact share count
```

- 그대로입니다. 영어권 검색량은 조사하지 않았습니다 — 근거 없이 바꾸지 않습니다.

## Full description (4000 char limit)

```
A portfolio rebalancing calculator and tracker for stocks and ETFs. See holdings scattered across several accounts in one place. Set a target weight for each, and when prices push those weights off target, the app tells you how many shares to buy or sell. No more spreadsheets.

Covers listings in Korea and the United States.


■ Start from a screenshot

• Pick screenshots of your broker app's holdings screen — the app reads the stocks, quantities and average cost
• Works with the positions screens of major US and Korean broker apps
• Review what was read and choose what to add before anything is saved
• Images are read on your device. They are never uploaded


■ Average cost calculator

• See what your average cost becomes before you buy more shares
• Find how many shares it takes to bring your average down to a target price
• Plan buys in several rounds and see the combined result
• Use it without adding any holdings, or open it from a holding with its numbers filled in


■ Assets

• Keep accounts apart — brokerage, IRA, 401(k) — and still see one combined total
• Korean and US prices and the exchange rate are fetched for you
• Unrealized gain and daily change, per account and per holding
• Chart your total over a week, a month, or a year


■ Rebalancing

• Set a target weight per holding and see how far each one has drifted
• Only holdings past your threshold are flagged — small drift is left alone
• Get the actual number of shares to buy or sell
• Exchange rates and trading fees are built into the math
• Putting money in or taking some out? The plan is calculated around it
• Accounts that trade fractional shares are worked out to the decimal


■ Returns

• Weekly, monthly, quarterly and yearly returns — pick any period
• See which account and which holding contributed how much
• Money paid in and taken out is excluded from the return
• See an estimate of the dividends paid in each period, kept separate from your return


■ Transactions

• Record buys and sells by date, quantity and price — share count and average cost follow on their own, using the moving-average method brokers use
• Upload a transaction file from your broker and it all comes in at once


■ Save and share

• Turn your assets, an adjustment plan, a period's returns, or a single holding into one image


■ Reminders

• On the days you pick, hear how far your weights have drifted
• When a month, quarter or year closes, hear what that period returned
• Reminders are built on your device. Nothing promotional is ever sent


■ Who it's for

• Index-fund and ETF investors who keep a fixed asset allocation and rebalance on a schedule
• Anyone holding across several accounts with no single view of the whole
• Anyone who reaches for a calculator or a spreadsheet every single time
• Anyone who wants to know how this month, or this quarter, actually went


■ Privacy

• Portfolios, transactions and valuations stay on your device. They are never sent to a server
• Screenshots you import are read on your device too
• Fetching prices sends ticker symbols only — never your quantities or amounts
• Back up and restore to carry everything to a new phone — the app reminds you when a backup is overdue


■ Please note

This app is a calculator for your own reference. It does not give investment advice and it does not place trades — orders go through your broker. Prices come from public data sources and can be delayed or wrong. Screenshot import reads text from an image and can misread it — check the result before you add it.
```

---

## 스크린샷 — 더하지 않는다 (2026-12-08 사용자와 정함)

- 6번째 장은 거의 안 보인다(앞 두세 장에서 판단이 끝난다). 앞쪽에 넣으면 리밸런싱
  이야기를 밀어내 앱 이름을 지킨 판단과 어긋난다.
- 출시 뒤 검색어 보고서에 「물타기」·「평단가」 유입이 보이면 **앱 이름과 함께** 다시 본다.
