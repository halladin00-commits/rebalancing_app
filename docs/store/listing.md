# Play Console 스토어 등록정보 (v1.6.0 — 설명은 2026-12-27에 다시 씀)

스토어에 올리는 내용 전부입니다. 한국어·영어 둘 다 여기 있습니다.
**코드 블록(회색 상자) 안은 그대로 복사해 붙입니다.** 바깥 글은 왜 그렇게
썼는지 적은 메모입니다.

다음 판을 준비할 때도 이 파일을 고칩니다. 이전 판 문구는 git 기록에 남아
있습니다.

붙이기 전에 `python tools/check_listing.py`로 글자 수와 줄바꿈을 검사합니다.

---

## 공통 규칙

- **줄바꿈은 적은 그대로 스토어에 나갑니다.** 그래서 줄글을 중간에서 접으면
  안 됩니다. 원고를 70자에서 접어 뒀더니 스토어에 「…목표 비중을 정해 /
  둡니다.」처럼 문장 한복판에서 끊겨 나갔습니다. 한 문단은 아무리 길어도
  한 줄입니다.
- **Console의 「애셋 리뷰」 화면으로 판단하지 않습니다.** 줄바꿈이 전부 뭉쳐
  보여 실제 스토어와 다릅니다.
- **마크다운은 안 됩니다.** `**굵게**`는 별표가 그대로 보입니다. 굵게는
  `<b>…</b>`이지만 `■` 기호로 충분해 안 씁니다.
- **영어는 번역이 아닙니다.** 영어 독자는 한국어판을 보지 않습니다. 영어로
  자연스럽게 다시 썼고, 용어는 앱 영어 화면을 따릅니다(결산 = **Returns**,
  허용 편차 = **tolerance**, 벗어남 = **drift**).
- **증권사 이름과 「14곳」 같은 숫자는 쓰지 않습니다.** 증권사가 화면을
  바꾸면 안 읽히는 곳이 생기고, 내건 숫자가 틀리면 별점 1개가 됩니다. 남의
  상표를 설명에 쓰는 것도 Play가 문제 삼을 수 있습니다.

---

## 출시 노트 (언어마다 500자 제한)

Play Console 「출시 노트」 칸에 상자째 붙입니다. `<ko-KR>` 같은 태그로 언어가 나뉩니다.

```
<ko-KR>
v1.6.0 — 종목을 자산군으로 묶기

✨ 새로워진 것
• 자산군 묶기: 종목을 주식 · 채권처럼 묶어, 묶음의 비중으로 리밸런싱합니다. 포트폴리오 메뉴(⋮)의 「종목 정리 · 묶기」에서 묶습니다
• 묶음 안 비중과 허용 편차는 묶음마다 따로 정합니다. 묶거나 풀어도 종목의 목표 비중은 그대로입니다

🔧 바뀐 것
• 결산의 시작 금액을 그 기간 직전 거래일의 종가로 바꿨습니다. 빠져 있던 첫 거래일 등락이 들어가면서 지난 결산의 숫자도 조금 달라집니다
• 긴 종목 이름은 두 줄로 보여 줍니다

🐞 고친 것
• 거래를 적어도 결산이 바로 바뀌지 않던 문제
• 추가 입금이나 예수금으로 살 때 「더 필요」가 잘못 뜨던 문제
• 오늘 넣은 종목이 「결산 제외」로 나오던 문제
• 시세를 못 받아도 시세 시각이 바뀌던 문제
• 백업을 복원한 뒤에도 전의 「되돌리기」가 남아 있던 문제
</ko-KR>
<en-US>
v1.6.0 — Group holdings by asset class

✨ New
• Group holdings (stocks, bonds…) and rebalance by group: open a portfolio, then ⋮ › Organize & group
• Each group has its own weights and tolerance. Grouping keeps each holding's target

🔧 Changed
• Returns now start from the last close before the period. The first trading day's move used to be left out, so past figures change slightly

🐞 Fixed
• Returns not updating after a recorded trade
• "Need more" shown when a deposit or cash covers the buys
</en-US>
```

- **원고는 `assets/release_notes.json` 하나입니다** — 더보기 「공지사항」과 같은 글입니다.
  고칠 때는 JSON을 고치고 `python tools/release_notes.py`로 이 상자를 다시 만듭니다.
  상자를 손으로 고치면 `check_listing.py`가 잡습니다.
- **「바뀐 것」을 빼지 않습니다.** 쓰던 분의 숫자가 어제와 달라지는 변경은 적어 두지 않으면 버그로 읽힙니다.
- v1.6.0: 「바뀐 것」의 결산 줄은 꼭 남깁니다. 업데이트하면 지난 결산의 숫자가 달라지는 까닭이
  여기에만 적혀 있습니다(docs/DECISIONS.md 2026-12-26).
- 영어는 500자에 맞추느라 이름 두 줄과 「고친 것」 셋(결산 제외 · 시세 시각 · 복원 뒤 되돌리기)을 뺐습니다.
- 업데이트한 분에게는 첫 화면에 「새 기능 · 종목을 자산군으로 묶기」 띠가 한 번 뜹니다.

---

# 한국어 (ko-KR)

## 앱 이름 (30자 제한)

```
리밸런싱 - 주식 ETF 포트폴리오 자산배분 계산기
```

- **2026-12-27 사용자가 「주식 ETF」를 더했습니다** (28자). 전에는 「리밸런싱 - 포트폴리오
  자산배분 계산기」였습니다. 검색어 넷(리밸런싱·포트폴리오·자산배분·계산기)은 그대로 있습니다.
- 폰 홈 화면에 보이는 이름은 「Rebalancing」 그대로입니다. 여기 이름은 스토어에서만 보입니다.

## 간단한 설명 (80자 제한)

```
보유 종목과 목표 비중을 넣으면 무엇을 몇 주 사고팔지 알려드립니다. ISA·IRP·연금저축·미국주식 리밸런싱, 수익률·물타기 평단가 계산까지
```

- **2026-12-27 사용자가 다시 썼습니다.** 무엇을 해 주는 앱인지부터 말하고, 검색어(ISA·IRP·
  연금저축·미국주식·수익률·물타기)는 뒤에 둡니다. 전에는 검색어를 앞에서부터 늘어놓았습니다.
- 처음 안은 「목표 비중만 정하면…」이었는데, 보유 종목과 수량도 넣어야 계산되므로 「보유 종목과
  목표 비중을 넣으면」으로 바꿨습니다.
- 스토어의 큰 글씨로는 다섯 줄로 접힙니다(`check_listing.py`). 한 줄 맞춤보다 검색 유입을
  택했습니다(2026-11-17).
- 79자라 더 넣을 자리가 없습니다. 검색어만 늘어놓으면 Play 정책 위반이고, 「무료」 같은 가격
  홍보도 못 씁니다.
- 효과는 Play Console 유입 보고서에서 「스토어 검색」 설치 수 전후로 잽니다.

## 자세한 설명 (4000자 제한)

```
여러 계좌에 흩어진 주식·ETF 포트폴리오를 한곳에서 보고, 계좌마다 처음 정한 자산배분 비중으로 되돌리게 돕는 리밸런싱 앱입니다.

예를 들어 S&P500 50%, 코스피200 30%, 금 20%로 정했는데 S&P500이 올라 56%가 됐다면, 무엇을 몇 주 팔고 무엇을 몇 주 사면 되는지 바로 나옵니다. 그 수량대로 증권사 앱에서 주문하면 됩니다. 엑셀을 켤 일이 없어집니다.


■ 리밸런싱 계산

• 종목마다 목표 비중을 정해 두면, 지금 비중이 얼마나 벗어났는지 보여줍니다
• 허용 편차를 넘어선 종목이 하나라도 생기면, 전체를 목표 비중으로 되돌리는 수량을 계산합니다
• 종목을 주식·채권 같은 자산군으로 묶고, 묶음의 비중으로 리밸런싱할 수 있습니다
• 묶음 안 비중과 허용 편차는 묶음마다 따로 정합니다
• 무엇을 몇 주 사고팔면 되는지 그대로 알려드립니다
• 환율을 반영해 계산하고, 거래 수수료도 설정에서 켜면 함께 반영합니다
• 적립식으로 새로 넣을 돈이나 뺄 돈도 금액을 적으면 그에 맞춰 계산합니다
• 소수점 매매를 하는 계좌는 소수점까지 계산합니다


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

• 위탁계좌·ISA·연금저축·퇴직연금(IRP)처럼 계좌별로 나눠 관리하고, 합계는 한 화면에서 봅니다
• 국내주식·미국주식 현재가와 환율을 자동으로 받아옵니다
• 애플·테슬라 같은 주요 미국 종목은 한글 이름으로도 찾습니다
• 평가손익과 전일대비를 계좌별·종목별로 확인합니다
• 자산 추이를 1주부터 1년까지 기간을 바꿔 가며 봅니다


■ 기간별 결산

• 주간·월간·분기·연간 수익률을 기간을 골라 확인합니다
• 어느 계좌가, 어느 종목이 얼마나 기여했는지 나눠 봅니다
• 넣고 뺀 돈은 수익률에서 제외해 계산합니다
• 기간마다 배당금·분배금이 얼마였는지 따로 보여줍니다 (세전 어림값, 수익률과 별도)


■ 거래 내역

• 매매일지에 적던 매수·매도의 날짜·수량·단가를 넣으면 보유 수량과 평단가가 자동으로 잡힙니다. 평단가는 증권사와 같은 이동평균법으로 냅니다
• 증권사에서 받은 거래 내역 파일을 올리면 한 번에 들어옵니다


■ 이미지로 저장·공유

• 자산 현황, 조정 제안, 기간 결산, 종목 상세를 그림 한 장으로 저장하거나 공유합니다


■ 알림

• 국내장은 오후 4시쯤, 미국장은 다음 날 아침 9시쯤 내 종목의 그날 수익률을 알려드립니다
• 앱을 열지 않아도 옵니다. 폰이 절전 모드일 때는 늦거나 오지 않을 수 있습니다
• 비중이 허용 범위를 새로 벗어나면 그날 한 번 알려드립니다
• 정해 둔 날에 리밸런싱을 점검할 때라고 알려드립니다
• 주·월·분기·연이 끝나면 결산이 나왔다고 알려드립니다
• 알림은 기기 안에서 만들어집니다. 광고나 홍보는 보내지 않습니다


■ 이런 분께

• 자산배분 포트폴리오를 정기적으로 리밸런싱하시는 분
• 여러 계좌에 나눠 담아 계좌마다 비중을 챙기기 번거로운 분
• 매도·매수 수량을 매번 계산기나 엑셀로 두드리던 분
• 물타기 전에 평단가가 얼마나 내려갈지 미리 보고 싶은 분
• 내 투자가 이번 달·이번 분기에 어땠는지 알고 싶은 분


■ 개인정보

• 포트폴리오·거래 내역·평가금액은 기기에 저장되고, 앱이 서버로 보내지 않습니다. 폰의 Google 백업을 켜 두셨다면 내 Google 계정에 함께 백업될 수 있습니다
• 잔고 캡처 이미지도 기기 안에서만 읽습니다
• 시세 조회에는 종목코드만 보냅니다. 보유 수량이나 금액은 보내지 않습니다
• 백업·복원으로 기기를 바꿔도 그대로 옮길 수 있고, 백업한 지 오래되면 알려드립니다


■ 안내

이 앱은 참고용 계산 도구입니다. 투자 자문이나 매매 중개를 하지 않으며, 주문은 증권사에서 직접 하셔야 합니다. 시세는 외부 공개 데이터를 쓰므로 지연이나 오류가 있을 수 있습니다. 잔고 캡처는 글자를 읽어 옮기는 기능이라 틀리게 읽을 수 있으니, 넣기 전에 확인해 주십시오.
```

- **순서**: 2026-12-27 사용자가 「리밸런싱 계산」을 맨 앞으로 옮겼습니다. 소개 글의 예시가 그대로
  이어집니다. 「잔고 캡처로 시작」은 바로 다음입니다. 손으로 다 넣어야 하는 앱은 거기서 닫으므로
  더 뒤로 보내지 않습니다.
- **쓰지 않는 말** (2026-12-27에 1.6.0 코드와 견주어 사실과 달랐던 것):
  - 「목표 비중만 정하면」: 보유 종목과 수량도 있어야 계산됩니다.
  - 「허용 편차를 넘은 종목만 조정」: 하나라도 넘으면 모든 종목을 목표로 되돌립니다.
  - 「수수료를 반영해」: 처음에는 꺼져 있습니다. 켜야 들어갑니다.
  - 「미국 종목도 한글 이름으로」: 주요 종목만 됩니다. ETF는 티커나 영어 이름으로 찾습니다.
  - 「매매일지처럼」: 날짜 · 수량 · 단가만 적습니다. 메모나 매매마다의 손익은 없습니다.
  - 「전체 비중이 한눈에」: 계좌를 합친 비중 화면은 없습니다. 합계 금액만 있습니다.
  - 점검일 · 결산 알림에 「비중이 얼마나」 「수익률을」: 두 알림에는 숫자가 없습니다.
  - 「기기 안에만 저장」: 폰의 Google 백업에 함께 들어갈 수 있습니다.
- **절전 모드 문장**은 1.6.0에 맞춘 것입니다. 절전 모드에서도 알림이 오게 고친 코드는
  2026-12-27에 만들어 뒀고, **그 판을 내는 날** 두 문장을 같이 바꿉니다.
  - 한국어: 「앱을 열지 않아도 옵니다. 폰이 절전 모드일 때는 조금 늦을 수 있습니다」
  - 영어: 「…, even with the app closed (battery saver can delay it)」

## 스크린샷

`screenshots_next/framed/` 다섯 장을 순서대로 올립니다(1440×2560, 투명도 없는 PNG).

| 순서 | 파일 | 제목 | 설명 줄 |
|---|---|---|---|
| 1 | `1_drift` | 처음 정한 비중, 아직 그대로일까요? | 주가가 움직이면 비중도 달라집니다 |
| 2 | `2_plan` | 무엇을 몇 주 사고팔지 계산해 드립니다 | 벗어난 비중을 처음 정한 대로 되돌립니다 |
| 3 | `3_capture` | 보유 종목 입력은 캡처 한 장으로 | 증권사 앱 화면에서 종목과 수량을 읽어 옵니다 |
| 4 | `4_accounts` | 여러 증권 계좌를 한 화면에서 | 계좌별로 나눠 관리하고, 전체도 함께 봅니다 |
| 5 | `5_returns` | 이번 달 수익을 한눈에 | 주 · 월 · 분기 · 연 단위 수익률을 계산해 줍니다 |

---

# English (en-US)

## App name (30 char limit)

```
Rebalancing - Stock Calculator
```

- 30자를 꽉 채웁니다. 전에는 「Rebalancing - Portfolio Tool」이었는데,
  「tool」로 검색하는 사람은 없습니다.
- **앱 이름 「Rebalancing」을 앞에 둡니다.** 홈 화면 이름과 공유 이미지 로고가
  이 단어라서, 그 그림을 본 사람이 스토어에서 같은 단어를 찾게 합니다.
- 뺀 후보:
  - 「- ETFs」: 뜬금없어 보입니다.
  - 「Stock Manager」: 재고 관리로 읽힙니다.
  - 「port」: 포트폴리오를 이렇게 줄여 쓰지 않습니다.

## Short description (80 char limit)

```
Rebalance your stock & ETF portfolio, down to the exact share count
```

- 이름에 못 넣은 검색어(ETF, portfolio)를 담았습니다.
- 사람들이 실제로 치는 동사 「Rebalance」로 시작합니다.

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
• Small drift is left alone. Once one passes your tolerance, the plan brings them all back to target
• Group holdings by asset class, such as stocks and bonds, and rebalance by group
• Each group has its own weights and tolerance for the holdings inside it
• Get the actual number of shares to buy or sell
• Exchange rates are built into the math, plus trading fees if you turn them on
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


■ Alerts

• After the Korean or US market closes, see your holdings' return for the day, even with the app closed (battery saver can delay or block it)
• Hear once on the day a holding first drifts past your tolerance
• Get a reminder to check your weights on the days you pick
• Hear when your weekly, monthly, quarterly or yearly returns are ready
• Alerts are built on your device. Nothing promotional is ever sent


■ Who it's for

• Index-fund and ETF investors who keep a fixed asset allocation and rebalance on a schedule
• Anyone holding across several accounts with no single view of the whole
• Anyone who reaches for a calculator or a spreadsheet every single time
• Anyone who wants to know how this month, or this quarter, actually went


■ Privacy

• Portfolios, transactions and valuations are stored on your device. The app never uploads them, though your phone's Google backup may include them
• Screenshots you import are read on your device too
• Fetching prices sends ticker symbols only — never your quantities or amounts
• Back up and restore to carry everything to a new phone — the app reminds you when a backup is overdue


■ Please note

This app is a calculator for your own reference. It does not give investment advice and it does not place trades — orders go through your broker. Prices come from public data sources and can be delayed or wrong. Screenshot import reads text from an image and can misread it — check the result before you add it.
```

- 2026-12-27에 한국어판과 같은 까닭으로 여섯 줄을 고쳤습니다(허용 편차 · 수수료 · 장 마감 알림 ·
  점검일 알림 · 결산 알림 · 저장 위치). 이름 · 간단한 설명 · 순서는 그대로입니다.
- 3,990자라 한 줄만 더해도 넘칩니다. 늘리려면 다른 줄을 줄여야 합니다.

## Screenshots

`screenshots_next/framed_en/` 다섯 장을 순서대로 올립니다. 한국어판과 같은 순서와
같은 구성이지만, 문구는 영어로 새로 썼습니다.

| # | File | Headline | Subline |
|---|---|---|---|
| 1 | `1_drift` | Has your portfolio drifted off target? | Prices move, and your weights move with them |
| 2 | `2_plan` | Know exactly what to buy and sell | Share counts that bring you back to target |
| 3 | `3_capture` | Add your holdings from a screenshot | Reads symbols and quantities off your broker app |
| 4 | `4_accounts` | All your accounts on one screen | Keep accounts separate and still see the total |
| 5 | `5_returns` | Your returns, month by month | Weekly to yearly returns, calculated for you |

화면은 미국 예시 데이터(`tools/make_demo_data_en.py`)로 찍었습니다. Roth IRA,
Traditional IRA, Brokerage 세 계좌이고, 앱은 영어·달러로 설정했습니다. 원본
캡처는 `screenshots_next/en/`에 있습니다.

---

# 스크린샷을 다시 만들 때

## 사용자와 정한 것 (2026-11-17)

- **앱을 처음 보는 사람이 읽는 그림입니다.** 제목에 앱 안에서만 쓰는 말(목표
  비중·허용 편차·잔고 캡처·위탁·예수금)을 쓰지 않습니다. 「처음 정한 비중」
  「캡처 한 장」처럼 풀어 씁니다.
- **1·2번은 한 쌍입니다.** 1번이 묻고(비중이 그대로인가), 2번이 답합니다(몇 주
  사고팔지). 화면 속 용어가 가장 낯선 이 두 장에만 말풍선을 붙였습니다.
- **3번에는 지어낸 예시 잔고 표를 그렸습니다.** 어느 증권사 화면도 아니고
  「(예시)」라고 적었습니다. 표에는 평가금액 칸이 꼭 있어야 합니다. 없으면
  수량을 맞춰 볼 숫자가 없어 전부 「확인이 필요한 종목」으로 나옵니다.
- **「ISA · 연금저축 · 주식 계좌를 합쳐서 보여 줍니다」는 쓰지 않습니다.**
  계좌를 자동으로 연결하는 것처럼 읽힙니다.
- **종목 상세 장은 뺐습니다.** 어느 주식 앱에나 있는 기능입니다.
- **결산은 5월 화면입니다.** 6~11월은 실제 시세가 내려 손실로 나옵니다.
- **남은 흠:**
  - 화면 속 계좌 이름이 「위탁계좌」입니다.
  - 4번에 「조정 필요」「결산 준비」 카드가 보입니다.
  - 5번 제목은 「이번 달」인데 화면은 5월입니다.

## 만드는 법

1. **예시 데이터를 만들어 앱에 넣습니다.**
   - 한국어용은 `tools/make_demo_data.py`, 영어용은
     `tools/make_demo_data_en.py`가 만듭니다.
   - 수량은 지어낸 값이고, 시세와 매수 시점은 야후 파이낸스에서 받은
     진짜입니다. 전부 지어내면 과거 시세와 어긋나 결산이 망가집니다.
   - 만든 JSON을 `adb push`로 폰에 넣고, 앱 「더보기 → 복원」으로
     불러옵니다.
2. **상태 표시줄을 고정합니다.** 시계 09:30, 배터리 100%로 맞춥니다.
   `com.android.systemui.demo` 브로드캐스트를 씁니다.
3. **광고 없이 찍습니다.**
   - 비행기 모드에서 앱을 켠 뒤 망을 다시 켭니다.
   - 켤 때 망이 없으면 광고가 안 붙고, 그 뒤 망을 켜도 붙지 않습니다.
   - 비행기 모드인 채로 찍으면 결산이 전부 +₩0으로 나옵니다.
4. **잔고 캡처 장은 망이 켜져 있어야 합니다.** 시세로 수량을 맞춰 보기
   때문입니다.
5. **첫 화면의 백업 알림 카드는 「나중에」로 닫고 찍습니다.**
6. **찍은 것을 Claude Design 캔버스에 올려 감쌉니다.**
   - 캔버스 주소: https://claude.ai/artifact/FEVuSwt22cY7cFB6rxwPun
   - 내려받은 PNG는 투명도가 붙어 나옵니다(RGBA).
   - 올리기 전에 배경색 (10,58,53)으로 RGB로 바꿉니다. Play는 투명도 있는
     PNG를 받지 않습니다.

**규격**: 2~8장, PNG 또는 JPEG, 각 변 320~3840px. 긴 변은 짧은 변의 두 배를
넘으면 안 됩니다. 그래서 1080×2400 캡처를 1440×2560 바탕에 얹습니다.
