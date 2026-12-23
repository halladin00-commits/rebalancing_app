import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ko.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ko')
  ];

  /// No description provided for @excludedShort.
  ///
  /// In ko, this message translates to:
  /// **'제외'**
  String get excludedShort;

  /// No description provided for @keepAsIs.
  ///
  /// In ko, this message translates to:
  /// **'그대로 둠'**
  String get keepAsIs;

  /// No description provided for @firstRunTitle.
  ///
  /// In ko, this message translates to:
  /// **'보유 종목을 어떻게 넣으시겠어요?'**
  String get firstRunTitle;

  /// No description provided for @settlementCannotCompute.
  ///
  /// In ko, this message translates to:
  /// **'시세를 받지 못해 계산할 수 없습니다'**
  String get settlementCannotCompute;

  /// No description provided for @settlementNoHoldings.
  ///
  /// In ko, this message translates to:
  /// **'해당 기간 보유 종목 없음'**
  String get settlementNoHoldings;

  /// No description provided for @targetWeightsTitle.
  ///
  /// In ko, this message translates to:
  /// **'목표 비중 설정'**
  String get targetWeightsTitle;

  /// No description provided for @targetSum.
  ///
  /// In ko, this message translates to:
  /// **'목표 합계'**
  String get targetSum;

  /// No description provided for @targetSumMustBe100.
  ///
  /// In ko, this message translates to:
  /// **'합계를 100%로 맞춰 주세요'**
  String get targetSumMustBe100;

  /// No description provided for @currentWeightIs.
  ///
  /// In ko, this message translates to:
  /// **'현재 {pct}%'**
  String currentWeightIs(String pct);

  /// No description provided for @notifRebalanceSection.
  ///
  /// In ko, this message translates to:
  /// **'리밸런싱 점검 알림'**
  String get notifRebalanceSection;

  /// No description provided for @settlementNotifNote.
  ///
  /// In ko, this message translates to:
  /// **'각 기간이 끝나면 알려드립니다.'**
  String get settlementNotifNote;

  /// No description provided for @addPortfolioTitle.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 만들기'**
  String get addPortfolioTitle;

  /// No description provided for @renamePortfolio.
  ///
  /// In ko, this message translates to:
  /// **'이름 변경'**
  String get renamePortfolio;

  /// No description provided for @portfolioNameLabel.
  ///
  /// In ko, this message translates to:
  /// **'이름'**
  String get portfolioNameLabel;

  /// No description provided for @portfolioNameHint.
  ///
  /// In ko, this message translates to:
  /// **'예: 연금저축 ETF'**
  String get portfolioNameHint;

  /// No description provided for @hintTargetsInRebalanceTab.
  ///
  /// In ko, this message translates to:
  /// **'목표 비중은 종목을 담은 뒤 리밸런싱 탭에서 정합니다.'**
  String get hintTargetsInRebalanceTab;

  /// No description provided for @hintThenAddStocks.
  ///
  /// In ko, this message translates to:
  /// **'만들면 바로 종목 검색으로 넘어갑니다.'**
  String get hintThenAddStocks;

  /// No description provided for @createAndAddStocks.
  ///
  /// In ko, this message translates to:
  /// **'만들고 종목 담기'**
  String get createAndAddStocks;

  /// No description provided for @thresholdNote.
  ///
  /// In ko, this message translates to:
  /// **'0이면 모든 종목을 조정합니다.'**
  String get thresholdNote;

  /// No description provided for @itemEditNote.
  ///
  /// In ko, this message translates to:
  /// **'보유 수량은 거래 내역에서 계산됩니다. 바꾸려면 거래를 추가하거나 고치세요.'**
  String get itemEditNote;

  /// No description provided for @itemName.
  ///
  /// In ko, this message translates to:
  /// **'종목명'**
  String get itemName;

  /// No description provided for @itemNameHint.
  ///
  /// In ko, this message translates to:
  /// **'예: TIGER 미국S&P500'**
  String get itemNameHint;

  /// No description provided for @itemFormNote.
  ///
  /// In ko, this message translates to:
  /// **'수량을 넣으면 그 날짜의 매수 거래가 하나 만들어집니다.'**
  String get itemFormNote;

  /// No description provided for @cashFormNoteOff.
  ///
  /// In ko, this message translates to:
  /// **'예수금은 계좌에 남은 현금입니다. 비중 계산에서는 빠집니다.'**
  String get cashFormNoteOff;

  /// No description provided for @cashFormNote.
  ///
  /// In ko, this message translates to:
  /// **'예수금은 계좌에 남은 현금입니다. 비중 계산에 함께 잡힙니다.'**
  String get cashFormNote;

  /// No description provided for @validationNameRequired.
  ///
  /// In ko, this message translates to:
  /// **'종목명을 입력해 주세요'**
  String get validationNameRequired;

  /// No description provided for @deleteLosesItems.
  ///
  /// In ko, this message translates to:
  /// **'종목 {items}개 · 거래 {txs}건이 함께 지워집니다.'**
  String deleteLosesItems(int items, int txs);

  /// No description provided for @deleteCannotUndo.
  ///
  /// In ko, this message translates to:
  /// **'되돌릴 수 없습니다.'**
  String get deleteCannotUndo;

  /// No description provided for @yearMonth.
  ///
  /// In ko, this message translates to:
  /// **'{year}년 {month}월'**
  String yearMonth(int year, int month);

  /// No description provided for @netBuy.
  ///
  /// In ko, this message translates to:
  /// **'순매수'**
  String get netBuy;

  /// No description provided for @netSell.
  ///
  /// In ko, this message translates to:
  /// **'순매도'**
  String get netSell;

  /// No description provided for @fractionalIntro.
  ///
  /// In ko, this message translates to:
  /// **'국내·해외 종목에 같이 적용됩니다. 끄면 1주 단위로만 사고팝니다. 소수점 매매가 되는 계좌에서만 켜세요.'**
  String get fractionalIntro;

  /// No description provided for @fractionalUse.
  ///
  /// In ko, this message translates to:
  /// **'소수점 매매 허용'**
  String get fractionalUse;

  /// No description provided for @refreshPartialFail.
  ///
  /// In ko, this message translates to:
  /// **'{count}종목은 예전 시세 그대로입니다'**
  String refreshPartialFail(int count);

  /// No description provided for @refreshFailedNote.
  ///
  /// In ko, this message translates to:
  /// **'새로고침 실패 · {time} 시세'**
  String refreshFailedNote(String time);

  /// No description provided for @refreshRetry.
  ///
  /// In ko, this message translates to:
  /// **'다시 시도'**
  String get refreshRetry;

  /// No description provided for @excludedFromSettlement.
  ///
  /// In ko, this message translates to:
  /// **'{count}종목 결산 제외 · {amount}'**
  String excludedFromSettlement(int count, String amount);

  /// No description provided for @excludedFixLink.
  ///
  /// In ko, this message translates to:
  /// **'자세히'**
  String get excludedFixLink;

  /// No description provided for @excludedSheetTitle.
  ///
  /// In ko, this message translates to:
  /// **'결산에서 빠진 종목'**
  String get excludedSheetTitle;

  /// No description provided for @excludedSheetBody.
  ///
  /// In ko, this message translates to:
  /// **'아래 종목은 이 기간의 거래 기록이 없어 결산에만 안 잡힙니다. 자산과 리밸런싱에는 그대로 들어갑니다.\n\n종목 상세에서 매수 거래를 넣으면 결산에도 들어갑니다.'**
  String get excludedSheetBody;

  /// No description provided for @excludedNoHistory.
  ///
  /// In ko, this message translates to:
  /// **'거래 기록 없음'**
  String get excludedNoHistory;

  /// No description provided for @lastMonthReturn.
  ///
  /// In ko, this message translates to:
  /// **'전월 {rate}'**
  String lastMonthReturn(String rate);

  /// No description provided for @spark1w.
  ///
  /// In ko, this message translates to:
  /// **'1주'**
  String get spark1w;

  /// No description provided for @spark1m.
  ///
  /// In ko, this message translates to:
  /// **'1개월'**
  String get spark1m;

  /// No description provided for @spark3m.
  ///
  /// In ko, this message translates to:
  /// **'3개월'**
  String get spark3m;

  /// No description provided for @spark6m.
  ///
  /// In ko, this message translates to:
  /// **'6개월'**
  String get spark6m;

  /// No description provided for @spark1y.
  ///
  /// In ko, this message translates to:
  /// **'1년'**
  String get spark1y;

  /// No description provided for @sparklinePending.
  ///
  /// In ko, this message translates to:
  /// **'{count}일치는 모여야 자산 추이가 그려집니다'**
  String sparklinePending(int count);

  /// No description provided for @searchPrompt.
  ///
  /// In ko, this message translates to:
  /// **'종목명이나 티커를 입력해 주세요'**
  String get searchPrompt;

  /// No description provided for @searchNoResult.
  ///
  /// In ko, this message translates to:
  /// **'검색 결과가 없습니다.\n티커나 종목코드로도 찾아보세요'**
  String get searchNoResult;

  /// No description provided for @filterAll.
  ///
  /// In ko, this message translates to:
  /// **'전체'**
  String get filterAll;

  /// No description provided for @filterKr.
  ///
  /// In ko, this message translates to:
  /// **'국내'**
  String get filterKr;

  /// No description provided for @filterUs.
  ///
  /// In ko, this message translates to:
  /// **'해외'**
  String get filterUs;

  /// No description provided for @cashAddHint.
  ///
  /// In ko, this message translates to:
  /// **'계좌에 남은 현금을 예수금으로 넣어 두면 비중 계산에 함께 잡힙니다.'**
  String get cashAddHint;

  /// No description provided for @cashAddButton.
  ///
  /// In ko, this message translates to:
  /// **'예수금 추가'**
  String get cashAddButton;

  /// No description provided for @manualEntryHint.
  ///
  /// In ko, this message translates to:
  /// **'직접 입력해서 추가'**
  String get manualEntryHint;

  /// No description provided for @alreadyInPortfolio.
  ///
  /// In ko, this message translates to:
  /// **'{name} 이미 담겨 있습니다'**
  String alreadyInPortfolio(String name);

  /// No description provided for @txCountLabel.
  ///
  /// In ko, this message translates to:
  /// **'{count}건'**
  String txCountLabel(int count);

  /// No description provided for @editTransaction.
  ///
  /// In ko, this message translates to:
  /// **'거래 수정'**
  String get editTransaction;

  /// No description provided for @transactionAmount.
  ///
  /// In ko, this message translates to:
  /// **'거래금액'**
  String get transactionAmount;

  /// No description provided for @saveTransaction.
  ///
  /// In ko, this message translates to:
  /// **'거래 저장'**
  String get saveTransaction;

  /// No description provided for @transactionAffectsAvg.
  ///
  /// In ko, this message translates to:
  /// **'저장하면 보유 수량과 평단가도 같이 바뀝니다.'**
  String get transactionAffectsAvg;

  /// No description provided for @validationQtyPositive.
  ///
  /// In ko, this message translates to:
  /// **'수량을 0보다 크게 입력해 주세요'**
  String get validationQtyPositive;

  /// No description provided for @validationPricePositive.
  ///
  /// In ko, this message translates to:
  /// **'단가를 0보다 크게 입력해 주세요'**
  String get validationPricePositive;

  /// No description provided for @validationSellExceeds.
  ///
  /// In ko, this message translates to:
  /// **'보유 수량({owned})보다 많이 팔 수 없습니다'**
  String validationSellExceeds(String owned);

  /// No description provided for @addPortfolio.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 추가'**
  String get addPortfolio;

  /// No description provided for @menuGroupView.
  ///
  /// In ko, this message translates to:
  /// **'보기'**
  String get menuGroupView;

  /// No description provided for @menuGroupSetup.
  ///
  /// In ko, this message translates to:
  /// **'설정'**
  String get menuGroupSetup;

  /// No description provided for @menuGroupData.
  ///
  /// In ko, this message translates to:
  /// **'데이터'**
  String get menuGroupData;

  /// No description provided for @menuGroupThisPortfolio.
  ///
  /// In ko, this message translates to:
  /// **'이 포트폴리오'**
  String get menuGroupThisPortfolio;

  /// No description provided for @editPortfolios.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 목록 편집'**
  String get editPortfolios;

  /// No description provided for @reorderPortfolios.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 순서 변경'**
  String get reorderPortfolios;

  /// No description provided for @reorderItems.
  ///
  /// In ko, this message translates to:
  /// **'종목 정리 · 묶기'**
  String get reorderItems;

  /// No description provided for @holdingQty.
  ///
  /// In ko, this message translates to:
  /// **'보유 수량'**
  String get holdingQty;

  /// No description provided for @basedOnTransactions.
  ///
  /// In ko, this message translates to:
  /// **'거래 기준'**
  String get basedOnTransactions;

  /// No description provided for @enteredDirectly.
  ///
  /// In ko, this message translates to:
  /// **'직접 입력'**
  String get enteredDirectly;

  /// No description provided for @noTransactionsYet.
  ///
  /// In ko, this message translates to:
  /// **'아직 거래 내역이 없습니다'**
  String get noTransactionsYet;

  /// No description provided for @proposalTitle.
  ///
  /// In ko, this message translates to:
  /// **'조정 제안'**
  String get proposalTitle;

  /// No description provided for @modeHoldings.
  ///
  /// In ko, this message translates to:
  /// **'보유 안에서'**
  String get modeHoldings;

  /// No description provided for @modeAddCash.
  ///
  /// In ko, this message translates to:
  /// **'추가 입금으로'**
  String get modeAddCash;

  /// No description provided for @toleranceLabel.
  ///
  /// In ko, this message translates to:
  /// **'허용 ±{value}%p'**
  String toleranceLabel(String value);

  /// No description provided for @withinTolerance.
  ///
  /// In ko, this message translates to:
  /// **'허용 안'**
  String get withinTolerance;

  /// 접히는 안내 묶음의 제목
  ///
  /// In ko, this message translates to:
  /// **'계산 기준'**
  String get calcBasisTitle;

  /// No description provided for @roundingWholeShares.
  ///
  /// In ko, this message translates to:
  /// **'1주 단위 매매'**
  String get roundingWholeShares;

  /// No description provided for @roundingWholeSharesDesc.
  ///
  /// In ko, this message translates to:
  /// **'1주 단위로만 사고팝니다. 소수점으로 가진 수량은 그대로 둡니다.'**
  String get roundingWholeSharesDesc;

  /// No description provided for @roundingFractional.
  ///
  /// In ko, this message translates to:
  /// **'소수점 매매'**
  String get roundingFractional;

  /// No description provided for @roundingFractionalDesc.
  ///
  /// In ko, this message translates to:
  /// **'소수점 {digits}자리에서 버립니다. 예산을 넘지 않게 하려는 것이라 아주 적은 금액이 남습니다.'**
  String roundingFractionalDesc(int digits);

  /// No description provided for @tradeMoneyTitle.
  ///
  /// In ko, this message translates to:
  /// **'거래 대금'**
  String get tradeMoneyTitle;

  /// No description provided for @tradeMoneyLeft.
  ///
  /// In ko, this message translates to:
  /// **'남는 돈'**
  String get tradeMoneyLeft;

  /// No description provided for @tradeMoneyNeeded.
  ///
  /// In ko, this message translates to:
  /// **'더 필요'**
  String get tradeMoneyNeeded;

  /// No description provided for @tradeMoneyFromCash.
  ///
  /// In ko, this message translates to:
  /// **'예수금에서 나갈 돈'**
  String get tradeMoneyFromCash;

  /// No description provided for @proposalBasisTitle.
  ///
  /// In ko, this message translates to:
  /// **'시세 기준'**
  String get proposalBasisTitle;

  /// No description provided for @proposalBasisAt.
  ///
  /// In ko, this message translates to:
  /// **'{time} 시세로 계산했습니다'**
  String proposalBasisAt(String time);

  /// No description provided for @proposalBasisNote.
  ///
  /// In ko, this message translates to:
  /// **'주문할 때 가격이 달라져 있으면 수량도 달라집니다.'**
  String get proposalBasisNote;

  /// No description provided for @proposalBasisNever.
  ///
  /// In ko, this message translates to:
  /// **'아직 시세를 받지 못했습니다'**
  String get proposalBasisNever;

  /// No description provided for @proposalCostTitle.
  ///
  /// In ko, this message translates to:
  /// **'수수료 · 세금'**
  String get proposalCostTitle;

  /// No description provided for @proposalCostWith.
  ///
  /// In ko, this message translates to:
  /// **'수수료 {rate}%는 반영했습니다. 세금이 빠져 있어 실제 체결액과 조금 다릅니다.'**
  String proposalCostWith(String rate);

  /// No description provided for @proposalCostWithout.
  ///
  /// In ko, this message translates to:
  /// **'수수료·세금이 빠져 있어 실제 체결액과 조금 다릅니다.'**
  String get proposalCostWithout;

  /// No description provided for @proposalDisclaimer.
  ///
  /// In ko, this message translates to:
  /// **'주문은 증권사에서 직접 하세요. 체결한 뒤 아래 버튼으로 기록합니다.'**
  String get proposalDisclaimer;

  /// No description provided for @noAdjustmentNeeded.
  ///
  /// In ko, this message translates to:
  /// **'지금은 조정할 것이 없습니다'**
  String get noAdjustmentNeeded;

  /// No description provided for @cannotCalculate.
  ///
  /// In ko, this message translates to:
  /// **'시세를 못 받은 종목이 있어 계산할 수 없습니다'**
  String get cannotCalculate;

  /// No description provided for @lastRebalancedNever.
  ///
  /// In ko, this message translates to:
  /// **'조정 기록 없음'**
  String get lastRebalancedNever;

  /// No description provided for @lastRebalancedToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘 조정'**
  String get lastRebalancedToday;

  /// No description provided for @lastRebalancedYesterday.
  ///
  /// In ko, this message translates to:
  /// **'어제 조정'**
  String get lastRebalancedYesterday;

  /// No description provided for @lastRebalancedDaysAgo.
  ///
  /// In ko, this message translates to:
  /// **'{days}일 전 조정'**
  String lastRebalancedDaysAgo(int days);

  /// No description provided for @lastRebalancedMonthsAgo.
  ///
  /// In ko, this message translates to:
  /// **'{months}개월 전 조정'**
  String lastRebalancedMonthsAgo(int months);

  /// No description provided for @lastRebalancedYearsAgo.
  ///
  /// In ko, this message translates to:
  /// **'{years}년 전 조정'**
  String lastRebalancedYearsAgo(int years);

  /// No description provided for @undoLastTitle.
  ///
  /// In ko, this message translates to:
  /// **'마지막 기록 되돌리기'**
  String get undoLastTitle;

  /// No description provided for @undoFromProposal.
  ///
  /// In ko, this message translates to:
  /// **'조정 제안 {count}건 · {when}'**
  String undoFromProposal(int count, String when);

  /// No description provided for @undoFromImport.
  ///
  /// In ko, this message translates to:
  /// **'파일 올리기 {count}건 · {when}'**
  String undoFromImport(int count, String when);

  /// No description provided for @undoConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'되돌릴까요?'**
  String get undoConfirmTitle;

  /// No description provided for @undoConfirmTrades.
  ///
  /// In ko, this message translates to:
  /// **'거래 {count}건을 지웁니다.'**
  String undoConfirmTrades(int count);

  /// No description provided for @undoConfirmItems.
  ///
  /// In ko, this message translates to:
  /// **'이 파일이 만든 종목 {count}개도 함께 지웁니다.'**
  String undoConfirmItems(int count);

  /// No description provided for @undoConfirmCash.
  ///
  /// In ko, this message translates to:
  /// **'예수금도 기록 전으로 돌아갑니다.'**
  String get undoConfirmCash;

  /// No description provided for @undoDone.
  ///
  /// In ko, this message translates to:
  /// **'{count}건을 되돌렸습니다'**
  String undoDone(int count);

  /// No description provided for @undoKeptItems.
  ///
  /// In ko, this message translates to:
  /// **'{names}은(는) 그 뒤에 넣은 거래가 있어 남겼습니다'**
  String undoKeptItems(String names);

  /// No description provided for @undoAction.
  ///
  /// In ko, this message translates to:
  /// **'되돌리기'**
  String get undoAction;

  /// No description provided for @a11yBack.
  ///
  /// In ko, this message translates to:
  /// **'뒤로'**
  String get a11yBack;

  /// No description provided for @a11yClose.
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get a11yClose;

  /// No description provided for @a11yRefresh.
  ///
  /// In ko, this message translates to:
  /// **'새로고침'**
  String get a11yRefresh;

  /// No description provided for @a11yMenu.
  ///
  /// In ko, this message translates to:
  /// **'메뉴 열기'**
  String get a11yMenu;

  /// No description provided for @a11yClearInput.
  ///
  /// In ko, this message translates to:
  /// **'입력 지우기'**
  String get a11yClearInput;

  /// No description provided for @cancel.
  ///
  /// In ko, this message translates to:
  /// **'취소'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In ko, this message translates to:
  /// **'저장'**
  String get save;

  /// No description provided for @confirm.
  ///
  /// In ko, this message translates to:
  /// **'확인'**
  String get confirm;

  /// No description provided for @delete.
  ///
  /// In ko, this message translates to:
  /// **'삭제'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In ko, this message translates to:
  /// **'편집'**
  String get edit;

  /// No description provided for @done.
  ///
  /// In ko, this message translates to:
  /// **'완료'**
  String get done;

  /// No description provided for @exit.
  ///
  /// In ko, this message translates to:
  /// **'종료'**
  String get exit;

  /// No description provided for @add.
  ///
  /// In ko, this message translates to:
  /// **'추가'**
  String get add;

  /// No description provided for @editExitTitle.
  ///
  /// In ko, this message translates to:
  /// **'편집 종료'**
  String get editExitTitle;

  /// No description provided for @editExitContent.
  ///
  /// In ko, this message translates to:
  /// **'편집 모드를 종료하시겠습니까?'**
  String get editExitContent;

  /// No description provided for @saveChanges.
  ///
  /// In ko, this message translates to:
  /// **'수정 완료'**
  String get saveChanges;

  /// No description provided for @deleteConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'삭제 확인'**
  String get deleteConfirmTitle;

  /// No description provided for @deleteItemContent.
  ///
  /// In ko, this message translates to:
  /// **'{name} 삭제하시겠습니까?\n이 작업은 되돌릴 수 없습니다.'**
  String deleteItemContent(String name);

  /// No description provided for @appExitContent.
  ///
  /// In ko, this message translates to:
  /// **'앱을 종료하시겠습니까?'**
  String get appExitContent;

  /// No description provided for @neverUpdated.
  ///
  /// In ko, this message translates to:
  /// **'아직 안 받음'**
  String get neverUpdated;

  /// No description provided for @updateFailed.
  ///
  /// In ko, this message translates to:
  /// **'시세를 받지 못했습니다: {msg}'**
  String updateFailed(String msg);

  /// No description provided for @updateSuccessCount.
  ///
  /// In ko, this message translates to:
  /// **'{count}종목 새로고침했습니다'**
  String updateSuccessCount(int count);

  /// No description provided for @portfolioNotFound.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오를 찾을 수 없습니다'**
  String get portfolioNotFound;

  /// No description provided for @additionalInvestmentHint.
  ///
  /// In ko, this message translates to:
  /// **'더 넣을 돈. 뺄 돈은 −를 붙이세요'**
  String get additionalInvestmentHint;

  /// No description provided for @evaluationAmount.
  ///
  /// In ko, this message translates to:
  /// **'평가금액'**
  String get evaluationAmount;

  /// No description provided for @weightWarning.
  ///
  /// In ko, this message translates to:
  /// **'목표 비중 합계: {pct} (100%가 아닙니다)'**
  String weightWarning(String pct);

  /// No description provided for @labelGraph.
  ///
  /// In ko, this message translates to:
  /// **'그래프'**
  String get labelGraph;

  /// No description provided for @addStock.
  ///
  /// In ko, this message translates to:
  /// **'종목 추가'**
  String get addStock;

  /// No description provided for @buy.
  ///
  /// In ko, this message translates to:
  /// **'매수'**
  String get buy;

  /// No description provided for @sell.
  ///
  /// In ko, this message translates to:
  /// **'매도'**
  String get sell;

  /// No description provided for @cash.
  ///
  /// In ko, this message translates to:
  /// **'예수금'**
  String get cash;

  /// No description provided for @captureFailed.
  ///
  /// In ko, this message translates to:
  /// **'캡처 실패'**
  String get captureFailed;

  /// No description provided for @savedToGallery.
  ///
  /// In ko, this message translates to:
  /// **'갤러리에 저장됐어요'**
  String get savedToGallery;

  /// No description provided for @saveFailed.
  ///
  /// In ko, this message translates to:
  /// **'저장 실패'**
  String get saveFailed;

  /// No description provided for @saveFailedError.
  ///
  /// In ko, this message translates to:
  /// **'저장 실패: {error}'**
  String saveFailedError(String error);

  /// No description provided for @editCenterText.
  ///
  /// In ko, this message translates to:
  /// **'중앙 텍스트 수정'**
  String get editCenterText;

  /// No description provided for @editItem.
  ///
  /// In ko, this message translates to:
  /// **'종목 편집'**
  String get editItem;

  /// No description provided for @displayName.
  ///
  /// In ko, this message translates to:
  /// **'표시 이름'**
  String get displayName;

  /// No description provided for @colorLabel.
  ///
  /// In ko, this message translates to:
  /// **'색상'**
  String get colorLabel;

  /// No description provided for @portfolioEmpty.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 없음'**
  String get portfolioEmpty;

  /// No description provided for @portfolioGraph.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 그래프'**
  String get portfolioGraph;

  /// No description provided for @editCompleteTooltip.
  ///
  /// In ko, this message translates to:
  /// **'편집 완료'**
  String get editCompleteTooltip;

  /// No description provided for @editTooltip.
  ///
  /// In ko, this message translates to:
  /// **'편집'**
  String get editTooltip;

  /// No description provided for @saveImage.
  ///
  /// In ko, this message translates to:
  /// **'이미지 저장'**
  String get saveImage;

  /// No description provided for @shareImage.
  ///
  /// In ko, this message translates to:
  /// **'이미지 공유'**
  String get shareImage;

  /// No description provided for @capture.
  ///
  /// In ko, this message translates to:
  /// **'이미지로 내보내기'**
  String get capture;

  /// No description provided for @targetWeight.
  ///
  /// In ko, this message translates to:
  /// **'목표 비중'**
  String get targetWeight;

  /// No description provided for @currentWeight.
  ///
  /// In ko, this message translates to:
  /// **'현재 비중'**
  String get currentWeight;

  /// No description provided for @noPriceInfo.
  ///
  /// In ko, this message translates to:
  /// **'아직 시세를 받지 못했습니다. 새로고침해 주세요'**
  String get noPriceInfo;

  /// No description provided for @tapToEdit.
  ///
  /// In ko, this message translates to:
  /// **'탭하여 수정'**
  String get tapToEdit;

  /// No description provided for @dragToReorder.
  ///
  /// In ko, this message translates to:
  /// **'길게 눌러 끌면 순서가 바뀝니다'**
  String get dragToReorder;

  /// No description provided for @disclaimerTitle.
  ///
  /// In ko, this message translates to:
  /// **'서비스 이용 안내 및 면책고지'**
  String get disclaimerTitle;

  /// No description provided for @disclaimerSectionPurpose.
  ///
  /// In ko, this message translates to:
  /// **'목적'**
  String get disclaimerSectionPurpose;

  /// No description provided for @disclaimerTextPurpose.
  ///
  /// In ko, this message translates to:
  /// **'본 앱(Rebalancing)은 개인 투자자의 포트폴리오 리밸런싱 계산 및 거래 내역 기반 기간별 수익률 분석을 돕기 위한 참고용 도구입니다. 어떠한 경우에도 금융투자 조언, 투자 권유, 자산 운용 서비스를 제공하지 않습니다.'**
  String get disclaimerTextPurpose;

  /// No description provided for @disclaimerSectionData.
  ///
  /// In ko, this message translates to:
  /// **'데이터 정확성'**
  String get disclaimerSectionData;

  /// No description provided for @disclaimerTextData.
  ///
  /// In ko, this message translates to:
  /// **'앱이 제공하는 다음 정보는 외부 공개 API 및 데이터 소스를 기반으로 하며, 지연·오류·누락이 발생할 수 있습니다.\n\n• 종목 정보 (종목명, 티커, 시장 구분)\n• 실시간 주가 (Yahoo Finance 기반)\n• 실시간 환율 (공개 환율 API 기반)\n• ETF 분류 및 관련 정보\n• 리밸런싱 계산 결과 (수량, 비중, 잔여 현금 등)\n• 예상 수수료 계산값\n• 결산 기간 수익률 및 종목별 기여도 (사용자 입력 거래 내역 및 과거 주가 데이터 기반)\n\n실제 시장 데이터 및 금융기관 정보와 다를 수 있으므로, 반드시 직접 확인하시기 바랍니다.'**
  String get disclaimerTextData;

  /// No description provided for @disclaimerSectionRisk.
  ///
  /// In ko, this message translates to:
  /// **'투자 손실 책임'**
  String get disclaimerSectionRisk;

  /// No description provided for @disclaimerTextRisk.
  ///
  /// In ko, this message translates to:
  /// **'본 앱의 정보를 바탕으로 내린 투자 결정 및 그로 인한 손실·손해에 대해 개발자는 어떠한 법적 책임도 지지 않습니다. 모든 투자 결정은 사용자 본인의 판단과 책임 하에 이루어져야 합니다.'**
  String get disclaimerTextRisk;

  /// No description provided for @disclaimerSectionTax.
  ///
  /// In ko, this message translates to:
  /// **'세금 및 법적 사항'**
  String get disclaimerSectionTax;

  /// No description provided for @disclaimerTextTax.
  ///
  /// In ko, this message translates to:
  /// **'금융거래에 따른 세금 신고, 양도소득세, 금융소득 종합과세 등 법적 의무는 사용자가 직접 확인하고 이행해야 합니다. 본 앱은 세무·법률 조언을 제공하지 않습니다.'**
  String get disclaimerTextTax;

  /// No description provided for @disclaimerSectionService.
  ///
  /// In ko, this message translates to:
  /// **'서비스 변경 및 중단'**
  String get disclaimerSectionService;

  /// No description provided for @disclaimerTextService.
  ///
  /// In ko, this message translates to:
  /// **'앱의 기능, 데이터 소스, 서비스는 사전 고지 없이 변경되거나 중단될 수 있습니다.'**
  String get disclaimerTextService;

  /// No description provided for @disclaimerStartBtn.
  ///
  /// In ko, this message translates to:
  /// **'확인하고 시작하기'**
  String get disclaimerStartBtn;

  /// No description provided for @disclaimerConfirmBtn.
  ///
  /// In ko, this message translates to:
  /// **'확인'**
  String get disclaimerConfirmBtn;

  /// No description provided for @searchHint.
  ///
  /// In ko, this message translates to:
  /// **'종목명 또는 티커 입력'**
  String get searchHint;

  /// No description provided for @avgCost.
  ///
  /// In ko, this message translates to:
  /// **'평단가'**
  String get avgCost;

  /// No description provided for @profitLoss.
  ///
  /// In ko, this message translates to:
  /// **'평가손익'**
  String get profitLoss;

  /// No description provided for @currentPrice.
  ///
  /// In ko, this message translates to:
  /// **'현재가'**
  String get currentPrice;

  /// No description provided for @unitKRW.
  ///
  /// In ko, this message translates to:
  /// **'원'**
  String get unitKRW;

  /// No description provided for @unitShares.
  ///
  /// In ko, this message translates to:
  /// **'주'**
  String get unitShares;

  /// No description provided for @settings.
  ///
  /// In ko, this message translates to:
  /// **'설정'**
  String get settings;

  /// No description provided for @baseCurrency.
  ///
  /// In ko, this message translates to:
  /// **'기준 통화'**
  String get baseCurrency;

  /// No description provided for @currencyKRW.
  ///
  /// In ko, this message translates to:
  /// **'KRW (₩)'**
  String get currencyKRW;

  /// No description provided for @currencyUSD.
  ///
  /// In ko, this message translates to:
  /// **'USD (\$)'**
  String get currencyUSD;

  /// No description provided for @tradingFee.
  ///
  /// In ko, this message translates to:
  /// **'거래 수수료'**
  String get tradingFee;

  /// No description provided for @includeFee.
  ///
  /// In ko, this message translates to:
  /// **'수수료 반영'**
  String get includeFee;

  /// No description provided for @feeRate.
  ///
  /// In ko, this message translates to:
  /// **'수수료율'**
  String get feeRate;

  /// No description provided for @exchangeRateSetting.
  ///
  /// In ko, this message translates to:
  /// **'환율'**
  String get exchangeRateSetting;

  /// No description provided for @exchangeRateInput.
  ///
  /// In ko, this message translates to:
  /// **'환율 (1 USD)'**
  String get exchangeRateInput;

  /// No description provided for @language.
  ///
  /// In ko, this message translates to:
  /// **'언어'**
  String get language;

  /// No description provided for @portfolioAddBtn.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 추가'**
  String get portfolioAddBtn;

  /// No description provided for @holdingsSection.
  ///
  /// In ko, this message translates to:
  /// **'구성 종목'**
  String get holdingsSection;

  /// No description provided for @cashExcluded.
  ///
  /// In ko, this message translates to:
  /// **'예수금 비중 제외'**
  String get cashExcluded;

  /// No description provided for @cashIncluded.
  ///
  /// In ko, this message translates to:
  /// **'예수금 포함'**
  String get cashIncluded;

  /// No description provided for @itemCountLabel.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 종목'**
  String itemCountLabel(int count);

  /// No description provided for @notice.
  ///
  /// In ko, this message translates to:
  /// **'공지사항'**
  String get notice;

  /// No description provided for @dayChange.
  ///
  /// In ko, this message translates to:
  /// **'전일대비'**
  String get dayChange;

  /// No description provided for @disclaimerAgreeCheckbox.
  ///
  /// In ko, this message translates to:
  /// **'위 내용을 모두 확인했으며 동의합니다.'**
  String get disclaimerAgreeCheckbox;

  /// No description provided for @validationNonNegative.
  ///
  /// In ko, this message translates to:
  /// **'0 이상으로 입력해 주세요'**
  String get validationNonNegative;

  /// No description provided for @validationPositive.
  ///
  /// In ko, this message translates to:
  /// **'0보다 크게 입력해 주세요'**
  String get validationPositive;

  /// No description provided for @validationExchangeRatePositive.
  ///
  /// In ko, this message translates to:
  /// **'환율은 0보다 큰 값이어야 합니다.'**
  String get validationExchangeRatePositive;

  /// No description provided for @tabAssets.
  ///
  /// In ko, this message translates to:
  /// **'자산'**
  String get tabAssets;

  /// No description provided for @tabRebalancing.
  ///
  /// In ko, this message translates to:
  /// **'리밸런싱'**
  String get tabRebalancing;

  /// No description provided for @tabSettlement.
  ///
  /// In ko, this message translates to:
  /// **'결산'**
  String get tabSettlement;

  /// No description provided for @tabMore.
  ///
  /// In ko, this message translates to:
  /// **'더보기'**
  String get tabMore;

  /// No description provided for @settlementWeekly.
  ///
  /// In ko, this message translates to:
  /// **'주간'**
  String get settlementWeekly;

  /// No description provided for @settlementMonthly.
  ///
  /// In ko, this message translates to:
  /// **'월간'**
  String get settlementMonthly;

  /// No description provided for @settlementQuarterly.
  ///
  /// In ko, this message translates to:
  /// **'분기'**
  String get settlementQuarterly;

  /// No description provided for @settlementYearly.
  ///
  /// In ko, this message translates to:
  /// **'연간'**
  String get settlementYearly;

  /// No description provided for @backupData.
  ///
  /// In ko, this message translates to:
  /// **'백업'**
  String get backupData;

  /// No description provided for @restoreData.
  ///
  /// In ko, this message translates to:
  /// **'복원'**
  String get restoreData;

  /// No description provided for @noMatchingTransactions.
  ///
  /// In ko, this message translates to:
  /// **'조건에 맞는 거래가 없습니다'**
  String get noMatchingTransactions;

  /// No description provided for @clearFilters.
  ///
  /// In ko, this message translates to:
  /// **'필터 해제'**
  String get clearFilters;

  /// No description provided for @filterByItem.
  ///
  /// In ko, this message translates to:
  /// **'종목'**
  String get filterByItem;

  /// No description provided for @backupNever.
  ///
  /// In ko, this message translates to:
  /// **'아직 없음'**
  String get backupNever;

  /// No description provided for @backupToday.
  ///
  /// In ko, this message translates to:
  /// **'오늘'**
  String get backupToday;

  /// No description provided for @backupYesterday.
  ///
  /// In ko, this message translates to:
  /// **'어제'**
  String get backupYesterday;

  /// No description provided for @backupDaysAgo.
  ///
  /// In ko, this message translates to:
  /// **'{days}일 전'**
  String backupDaysAgo(int days);

  /// No description provided for @backupMonthsAgo.
  ///
  /// In ko, this message translates to:
  /// **'{months}개월 전'**
  String backupMonthsAgo(int months);

  /// No description provided for @backupYearsAgo.
  ///
  /// In ko, this message translates to:
  /// **'{years}년 전'**
  String backupYearsAgo(int years);

  /// No description provided for @backupFailed.
  ///
  /// In ko, this message translates to:
  /// **'백업 실패'**
  String get backupFailed;

  /// No description provided for @backupReminderNever.
  ///
  /// In ko, this message translates to:
  /// **'아직 백업한 적이 없습니다'**
  String get backupReminderNever;

  /// No description provided for @backupReminderDays.
  ///
  /// In ko, this message translates to:
  /// **'백업한 지 {days}일 지났습니다'**
  String backupReminderDays(int days);

  /// No description provided for @backupReminderBody.
  ///
  /// In ko, this message translates to:
  /// **'기록은 이 폰에만 저장됩니다. 폰을 바꾸거나 앱을 지우면 사라집니다.'**
  String get backupReminderBody;

  /// No description provided for @backupReminderNow.
  ///
  /// In ko, this message translates to:
  /// **'지금 백업'**
  String get backupReminderNow;

  /// No description provided for @backupReminderLater.
  ///
  /// In ko, this message translates to:
  /// **'나중에'**
  String get backupReminderLater;

  /// No description provided for @restoreConfirmTitle.
  ///
  /// In ko, this message translates to:
  /// **'데이터 복원'**
  String get restoreConfirmTitle;

  /// No description provided for @restoreConfirmContent.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 {count}개를 복원합니다.\n현재 데이터는 모두 교체됩니다.'**
  String restoreConfirmContent(int count);

  /// No description provided for @restoreSuccess.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 {count}개를 복원했습니다'**
  String restoreSuccess(int count);

  /// No description provided for @restoreFailed.
  ///
  /// In ko, this message translates to:
  /// **'올바른 백업 파일이 아닙니다'**
  String get restoreFailed;

  /// No description provided for @notifReminder.
  ///
  /// In ko, this message translates to:
  /// **'리밸런싱 알림'**
  String get notifReminder;

  /// No description provided for @notifEnableDesc.
  ///
  /// In ko, this message translates to:
  /// **'정기 리밸런싱 점검 알림'**
  String get notifEnableDesc;

  /// No description provided for @notifEnableHint.
  ///
  /// In ko, this message translates to:
  /// **'지정한 주기마다 앱 알림을 보내드립니다'**
  String get notifEnableHint;

  /// No description provided for @purchaseDateLabel.
  ///
  /// In ko, this message translates to:
  /// **'매수 일자'**
  String get purchaseDateLabel;

  /// No description provided for @transactionHistory.
  ///
  /// In ko, this message translates to:
  /// **'거래 내역'**
  String get transactionHistory;

  /// No description provided for @deleteTransactionTitle.
  ///
  /// In ko, this message translates to:
  /// **'이 거래를 지울까요?'**
  String get deleteTransactionTitle;

  /// No description provided for @deleteTransactionBody.
  ///
  /// In ko, this message translates to:
  /// **'수량과 평단가가 이 거래를 뺀 값으로 다시 계산됩니다.'**
  String get deleteTransactionBody;

  /// No description provided for @transactionDeleted.
  ///
  /// In ko, this message translates to:
  /// **'거래를 지웠습니다'**
  String get transactionDeleted;

  /// No description provided for @addTransaction.
  ///
  /// In ko, this message translates to:
  /// **'거래 추가'**
  String get addTransaction;

  /// No description provided for @transactionBuy.
  ///
  /// In ko, this message translates to:
  /// **'매수'**
  String get transactionBuy;

  /// No description provided for @transactionSell.
  ///
  /// In ko, this message translates to:
  /// **'매도'**
  String get transactionSell;

  /// No description provided for @transactionDate.
  ///
  /// In ko, this message translates to:
  /// **'거래 일자'**
  String get transactionDate;

  /// No description provided for @transactionQty.
  ///
  /// In ko, this message translates to:
  /// **'수량'**
  String get transactionQty;

  /// No description provided for @transactionPrice.
  ///
  /// In ko, this message translates to:
  /// **'단가'**
  String get transactionPrice;

  /// No description provided for @settlementWeekNum.
  ///
  /// In ko, this message translates to:
  /// **'{week}주차'**
  String settlementWeekNum(int week);

  /// No description provided for @settlementQuarterNum.
  ///
  /// In ko, this message translates to:
  /// **'{q}분기'**
  String settlementQuarterNum(int q);

  /// No description provided for @settlementYearLabel.
  ///
  /// In ko, this message translates to:
  /// **'{year}년'**
  String settlementYearLabel(int year);

  /// No description provided for @excelImportTitle.
  ///
  /// In ko, this message translates to:
  /// **'거래 내역 파일 올리기'**
  String get excelImportTitle;

  /// No description provided for @excelImportDone.
  ///
  /// In ko, this message translates to:
  /// **'올리기 완료'**
  String get excelImportDone;

  /// No description provided for @excelImportAdded.
  ///
  /// In ko, this message translates to:
  /// **'{count}건 거래 추가됨'**
  String excelImportAdded(int count);

  /// No description provided for @excelImportCreated.
  ///
  /// In ko, this message translates to:
  /// **'신규 종목 {count}개 생성됨'**
  String excelImportCreated(int count);

  /// No description provided for @excelImportSkipped.
  ///
  /// In ko, this message translates to:
  /// **'{count}행 건너뜀'**
  String excelImportSkipped(int count);

  /// No description provided for @excelImportNothingAdded.
  ///
  /// In ko, this message translates to:
  /// **'추가된 거래 내역이 없습니다'**
  String get excelImportNothingAdded;

  /// No description provided for @settlementNotifHeader.
  ///
  /// In ko, this message translates to:
  /// **'결산 알림'**
  String get settlementNotifHeader;

  /// No description provided for @rebalancingThresholdLabel.
  ///
  /// In ko, this message translates to:
  /// **'허용 편차'**
  String get rebalancingThresholdLabel;

  /// No description provided for @rebalancingThresholdHint.
  ///
  /// In ko, this message translates to:
  /// **'이 값보다 작으면 조정 안 함'**
  String get rebalancingThresholdHint;

  /// No description provided for @fractionalTrading.
  ///
  /// In ko, this message translates to:
  /// **'소수점 매매'**
  String get fractionalTrading;

  /// No description provided for @maxDriftAfter.
  ///
  /// In ko, this message translates to:
  /// **'조정 후 최대 편차'**
  String get maxDriftAfter;

  /// No description provided for @planMustRunAll.
  ///
  /// In ko, this message translates to:
  /// **'{count}건을 모두 주문했을 때'**
  String planMustRunAll(int count);

  /// No description provided for @togetherNTrades.
  ///
  /// In ko, this message translates to:
  /// **'함께 실행할 {count}건'**
  String togetherNTrades(int count);

  /// No description provided for @uncheckToRecalc.
  ///
  /// In ko, this message translates to:
  /// **'체크를 끄면 다시 계산'**
  String get uncheckToRecalc;

  /// No description provided for @cashLedgerTitle.
  ///
  /// In ko, this message translates to:
  /// **'예수금 하나로 매수 {count}건'**
  String cashLedgerTitle(int count);

  /// No description provided for @ledgerDeposit.
  ///
  /// In ko, this message translates to:
  /// **'추가 입금'**
  String get ledgerDeposit;

  /// No description provided for @ledgerWithdraw.
  ///
  /// In ko, this message translates to:
  /// **'빼는 돈'**
  String get ledgerWithdraw;

  /// No description provided for @ledgerFromCash.
  ///
  /// In ko, this message translates to:
  /// **'예수금에서'**
  String get ledgerFromCash;

  /// No description provided for @sellProceeds.
  ///
  /// In ko, this message translates to:
  /// **'매도 대금'**
  String get sellProceeds;

  /// No description provided for @buyCostN.
  ///
  /// In ko, this message translates to:
  /// **'매수 대금 {count}건'**
  String buyCostN(int count);

  /// No description provided for @cashCheckAtBroker.
  ///
  /// In ko, this message translates to:
  /// **'증권사 앱에서 예수금을 확인해 그대로 적어 주세요. 앱이 대신 계산하지 않습니다.'**
  String get cashCheckAtBroker;

  /// No description provided for @cashInWeightTitle.
  ///
  /// In ko, this message translates to:
  /// **'비중에 포함'**
  String get cashInWeightTitle;

  /// No description provided for @cashInWeightOn.
  ///
  /// In ko, this message translates to:
  /// **'예수금도 목표 비중을 갖고, 조정 대상에 들어갑니다.'**
  String get cashInWeightOn;

  /// No description provided for @cashInWeightOff.
  ///
  /// In ko, this message translates to:
  /// **'비중에서 빠집니다. 조정할 때 쓰지도 않습니다 — 쓰려면 조정 제안에서 «추가 입금으로»에 넣으세요.'**
  String get cashInWeightOff;

  /// No description provided for @cashCheckAfterTrade.
  ///
  /// In ko, this message translates to:
  /// **'예수금은 앱이 계산하지 않습니다. 체결 뒤 증권사에서 확인해 직접 고쳐 주세요.'**
  String get cashCheckAfterTrade;

  /// No description provided for @cashSharedNote.
  ///
  /// In ko, this message translates to:
  /// **'매수가 같은 예수금을 나눠 씁니다 — 따로 계산하면 맞지 않습니다.'**
  String get cashSharedNote;

  /// No description provided for @sellFirstNote.
  ///
  /// In ko, this message translates to:
  /// **'매도 먼저 실행 — 해외 종목은 환전이 필요하면 하루 이틀 늦어질 수 있습니다.'**
  String get sellFirstNote;

  /// No description provided for @recordNTransactions.
  ///
  /// In ko, this message translates to:
  /// **'{count}건 거래 내역으로 기록'**
  String recordNTransactions(int count);

  /// No description provided for @driftedTogether.
  ///
  /// In ko, this message translates to:
  /// **'{count}종목 함께'**
  String driftedTogether(int count);

  /// No description provided for @selectedExcluded.
  ///
  /// In ko, this message translates to:
  /// **'{sel}건 선택 · {exc}건 제외'**
  String selectedExcluded(int sel, int exc);

  /// No description provided for @nOutOfRange.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 남음'**
  String nOutOfRange(int count);

  /// No description provided for @excludedOnlyOutside.
  ///
  /// In ko, this message translates to:
  /// **'제외한 {name}만 허용 밖'**
  String excludedOnlyOutside(String name);

  /// No description provided for @whereToSendShare.
  ///
  /// In ko, this message translates to:
  /// **'{name} 몫 {amount} 어디로 보낼까요'**
  String whereToSendShare(String name, String amount);

  /// No description provided for @excludedNItems.
  ///
  /// In ko, this message translates to:
  /// **'제외한 {count}건'**
  String excludedNItems(int count);

  /// No description provided for @toRemainingItems.
  ///
  /// In ko, this message translates to:
  /// **'나머지 종목에'**
  String get toRemainingItems;

  /// No description provided for @keepInCash.
  ///
  /// In ko, this message translates to:
  /// **'예수금에 남김'**
  String get keepInCash;

  /// No description provided for @wouldExceedBy.
  ///
  /// In ko, this message translates to:
  /// **'{value}로 허용을 벗어납니다'**
  String wouldExceedBy(String value);

  /// No description provided for @recalculated.
  ///
  /// In ko, this message translates to:
  /// **'재계산'**
  String get recalculated;

  /// No description provided for @keptAsIsDrift.
  ///
  /// In ko, this message translates to:
  /// **'{weight} 그대로 · {drift}'**
  String keptAsIsDrift(String weight, String drift);

  /// No description provided for @recordNTradesTitle.
  ///
  /// In ko, this message translates to:
  /// **'거래 {count}건 기록'**
  String recordNTradesTitle(int count);

  /// No description provided for @fromProposal.
  ///
  /// In ko, this message translates to:
  /// **'조정 제안에서'**
  String get fromProposal;

  /// No description provided for @appliedToAllN.
  ///
  /// In ko, this message translates to:
  /// **'{count}건에 같이 적용됩니다'**
  String appliedToAllN(int count);

  /// No description provided for @commissionAutoSum.
  ///
  /// In ko, this message translates to:
  /// **'수수료 {rate}% 자동 · {count}건 합'**
  String commissionAutoSum(String rate, int count);

  /// No description provided for @priceIsProposalNote.
  ///
  /// In ko, this message translates to:
  /// **'단가는 제안 시점 현재가입니다 — 체결가로 고쳐야 다음 조정이 정확합니다.'**
  String get priceIsProposalNote;

  /// No description provided for @recordNButton.
  ///
  /// In ko, this message translates to:
  /// **'{count}건 기록하기'**
  String recordNButton(int count);

  /// No description provided for @fxConverted.
  ///
  /// In ko, this message translates to:
  /// **'환율 {rate} · 환산 {amount}'**
  String fxConverted(String rate, String amount);

  /// No description provided for @importStep1.
  ///
  /// In ko, this message translates to:
  /// **'1 / 2 · 파일 선택'**
  String get importStep1;

  /// No description provided for @importStep2.
  ///
  /// In ko, this message translates to:
  /// **'2 / 2 · {file}'**
  String importStep2(String file);

  /// No description provided for @targetPortfolio.
  ///
  /// In ko, this message translates to:
  /// **'담을 포트폴리오'**
  String get targetPortfolio;

  /// No description provided for @uploadHow.
  ///
  /// In ko, this message translates to:
  /// **'올리는 방법'**
  String get uploadHow;

  /// No description provided for @downloadTemplateTitle.
  ///
  /// In ko, this message translates to:
  /// **'표준 양식 내려받기'**
  String get downloadTemplateTitle;

  /// No description provided for @downloadTemplateDesc.
  ///
  /// In ko, this message translates to:
  /// **'XLSX · 옮겨 적으면 확실하게 들어갑니다'**
  String get downloadTemplateDesc;

  /// No description provided for @brokerFileOk.
  ///
  /// In ko, this message translates to:
  /// **'증권사에서 받은 파일을 그대로 올려도 됩니다 — 거래일 · 종목 · 구분 · 수량 · 단가 같은 열 이름을 자동으로 찾습니다.'**
  String get brokerFileOk;

  /// No description provided for @pickFile.
  ///
  /// In ko, this message translates to:
  /// **'파일 선택'**
  String get pickFile;

  /// No description provided for @pickFileDesc.
  ///
  /// In ko, this message translates to:
  /// **'CSV · XLSX · 최대 5MB'**
  String get pickFileDesc;

  /// No description provided for @requiredColumns.
  ///
  /// In ko, this message translates to:
  /// **'파일에 있어야 하는 열'**
  String get requiredColumns;

  /// No description provided for @requiredColumnsList.
  ///
  /// In ko, this message translates to:
  /// **'거래일 · 종목 · 매수/매도 · 수량 · 단가'**
  String get requiredColumnsList;

  /// No description provided for @toImportLabel.
  ///
  /// In ko, this message translates to:
  /// **'가져올 거래'**
  String get toImportLabel;

  /// No description provided for @importCountOf.
  ///
  /// In ko, this message translates to:
  /// **'{ready} / {total}건'**
  String importCountOf(int ready, int total);

  /// No description provided for @importSummaryLine.
  ///
  /// In ko, this message translates to:
  /// **'{range} · 종목 {items}개 · 매수 {buy} · 매도 {sell}'**
  String importSummaryLine(String range, int items, int buy, int sell);

  /// No description provided for @itemNotFound.
  ///
  /// In ko, this message translates to:
  /// **'종목을 못 찾았습니다'**
  String get itemNotFound;

  /// No description provided for @linkAction.
  ///
  /// In ko, this message translates to:
  /// **'연결'**
  String get linkAction;

  /// No description provided for @alreadyExists.
  ///
  /// In ko, this message translates to:
  /// **'이미 있는 거래'**
  String get alreadyExists;

  /// No description provided for @skippedShort.
  ///
  /// In ko, this message translates to:
  /// **'건너뜀'**
  String get skippedShort;

  /// No description provided for @unreadableRows.
  ///
  /// In ko, this message translates to:
  /// **'읽지 못한 줄'**
  String get unreadableRows;

  /// No description provided for @previewTitle.
  ///
  /// In ko, this message translates to:
  /// **'미리보기'**
  String get previewTitle;

  /// No description provided for @newestNItems.
  ///
  /// In ko, this message translates to:
  /// **'최근순 {count}건'**
  String newestNItems(int count);

  /// No description provided for @importNButton.
  ///
  /// In ko, this message translates to:
  /// **'{count}건 추가'**
  String importNButton(int count);

  /// No description provided for @nothingToImport.
  ///
  /// In ko, this message translates to:
  /// **'가져올 거래가 없습니다'**
  String get nothingToImport;

  /// No description provided for @linkItemTitle.
  ///
  /// In ko, this message translates to:
  /// **'종목 연결'**
  String get linkItemTitle;

  /// No description provided for @linkItemDesc.
  ///
  /// In ko, this message translates to:
  /// **'{label} 거래 {count}건을 어느 종목에 넣을까요'**
  String linkItemDesc(String label, int count);

  /// No description provided for @createNewItem.
  ///
  /// In ko, this message translates to:
  /// **'새 종목으로 만들기'**
  String get createNewItem;

  /// No description provided for @nRowsShort.
  ///
  /// In ko, this message translates to:
  /// **'{count}건'**
  String nRowsShort(int count);

  /// No description provided for @firstRunSubtitle.
  ///
  /// In ko, this message translates to:
  /// **'나중에 바꾸거나 섞어 쓸 수 있습니다.'**
  String get firstRunSubtitle;

  /// No description provided for @firstRunUploadTitle.
  ///
  /// In ko, this message translates to:
  /// **'거래 내역 파일 올리기'**
  String get firstRunUploadTitle;

  /// No description provided for @firstRunNeedsPc.
  ///
  /// In ko, this message translates to:
  /// **'PC 필요'**
  String get firstRunNeedsPc;

  /// No description provided for @firstRunUploadDesc.
  ///
  /// In ko, this message translates to:
  /// **'HTS·홈페이지에서 거래 내역 파일을 받을 수 있다면 수십 건이 한 번에 들어옵니다.'**
  String get firstRunUploadDesc;

  /// No description provided for @firstRunUploadCta.
  ///
  /// In ko, this message translates to:
  /// **'파일로 시작'**
  String get firstRunUploadCta;

  /// No description provided for @firstRunRecordTitle.
  ///
  /// In ko, this message translates to:
  /// **'검색해서 직접 입력'**
  String get firstRunRecordTitle;

  /// No description provided for @firstRunRecordDesc.
  ///
  /// In ko, this message translates to:
  /// **'종목을 검색해 수량 · 평단가 · 매수일을 넣습니다. 이후 매수·매도를 기록하면 결산이 맞게 나옵니다.'**
  String get firstRunRecordDesc;

  /// No description provided for @firstRunRecordCta.
  ///
  /// In ko, this message translates to:
  /// **'검색으로 시작'**
  String get firstRunRecordCta;

  /// No description provided for @hintThenUpload.
  ///
  /// In ko, this message translates to:
  /// **'만들면 바로 파일 올리기로 넘어갑니다.'**
  String get hintThenUpload;

  /// No description provided for @createAndUpload.
  ///
  /// In ko, this message translates to:
  /// **'만들고 파일 올리기'**
  String get createAndUpload;

  /// No description provided for @hintThenCapture.
  ///
  /// In ko, this message translates to:
  /// **'만들면 바로 잔고 캡처 불러오기로 넘어갑니다.'**
  String get hintThenCapture;

  /// No description provided for @createAndCapture.
  ///
  /// In ko, this message translates to:
  /// **'만들고 캡처 불러오기'**
  String get createAndCapture;

  /// No description provided for @firstRunCaptureTitle.
  ///
  /// In ko, this message translates to:
  /// **'잔고 캡처로 불러오기'**
  String get firstRunCaptureTitle;

  /// No description provided for @firstRunFastest.
  ///
  /// In ko, this message translates to:
  /// **'가장 빠름'**
  String get firstRunFastest;

  /// No description provided for @firstRunCaptureDesc.
  ///
  /// In ko, this message translates to:
  /// **'증권사 앱의 잔고 화면을 캡처해 고르면 종목과 수량을 읽어 옵니다.'**
  String get firstRunCaptureDesc;

  /// No description provided for @firstRunCaptureCta.
  ///
  /// In ko, this message translates to:
  /// **'캡처로 시작'**
  String get firstRunCaptureCta;

  /// No description provided for @captureCardTitle.
  ///
  /// In ko, this message translates to:
  /// **'잔고 캡처로 한꺼번에 담기'**
  String get captureCardTitle;

  /// No description provided for @captureCardDesc.
  ///
  /// In ko, this message translates to:
  /// **'증권사 앱 잔고 화면에서 읽어 옵니다'**
  String get captureCardDesc;

  /// No description provided for @sortManual.
  ///
  /// In ko, this message translates to:
  /// **'직접 배치'**
  String get sortManual;

  /// No description provided for @sortByValue.
  ///
  /// In ko, this message translates to:
  /// **'금액순'**
  String get sortByValue;

  /// No description provided for @sortByReturn.
  ///
  /// In ko, this message translates to:
  /// **'수익률순'**
  String get sortByReturn;

  /// No description provided for @sortManualNote.
  ///
  /// In ko, this message translates to:
  /// **'직접 배치 후에는 금액이 바뀌어도 순서가 그대로입니다.'**
  String get sortManualNote;

  /// No description provided for @rename.
  ///
  /// In ko, this message translates to:
  /// **'이름 변경'**
  String get rename;

  /// No description provided for @duplicatedTo.
  ///
  /// In ko, this message translates to:
  /// **'{name} (으)로 복제했습니다'**
  String duplicatedTo(String name);

  /// No description provided for @duplicate.
  ///
  /// In ko, this message translates to:
  /// **'복제'**
  String get duplicate;

  /// No description provided for @copySuffix.
  ///
  /// In ko, this message translates to:
  /// **'(복사)'**
  String get copySuffix;

  /// No description provided for @feeLabel.
  ///
  /// In ko, this message translates to:
  /// **'수수료'**
  String get feeLabel;

  /// No description provided for @commissionAutoRate.
  ///
  /// In ko, this message translates to:
  /// **'수수료율 {rate}% 자동 적용'**
  String commissionAutoRate(String rate);

  /// No description provided for @noTransactionsNote.
  ///
  /// In ko, this message translates to:
  /// **'거래 내역 없이 현재 보유만 입력한 종목입니다'**
  String get noTransactionsNote;

  /// No description provided for @weightSumNotice.
  ///
  /// In ko, this message translates to:
  /// **'목표 비중 합계가 {pct}입니다. 100%가 되어야 조정 제안을 계산할 수 있습니다.'**
  String weightSumNotice(String pct);

  /// No description provided for @fixTargetWeights.
  ///
  /// In ko, this message translates to:
  /// **'목표 비중 맞추기'**
  String get fixTargetWeights;

  /// No description provided for @needMoreItems.
  ///
  /// In ko, this message translates to:
  /// **'종목을 더 담아야 조정할 수 있습니다'**
  String get needMoreItems;

  /// No description provided for @itemAdded.
  ///
  /// In ko, this message translates to:
  /// **'{name} 담았습니다'**
  String itemAdded(String name);

  /// No description provided for @createPortfolioCta.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 만들기'**
  String get createPortfolioCta;

  /// No description provided for @partialSettlement.
  ///
  /// In ko, this message translates to:
  /// **'아직 다 받지 못한 값입니다 · {count}종목 남음'**
  String partialSettlement(int count);

  /// No description provided for @notifSystemOff.
  ///
  /// In ko, this message translates to:
  /// **'휴대폰에서 알림이 꺼져 있습니다'**
  String get notifSystemOff;

  /// No description provided for @notifSystemOffHint.
  ///
  /// In ko, this message translates to:
  /// **'켜야 아래 설정이 동작합니다'**
  String get notifSystemOffHint;

  /// No description provided for @notifOpenSettings.
  ///
  /// In ko, this message translates to:
  /// **'설정 열기'**
  String get notifOpenSettings;

  /// No description provided for @notifPermissionTitle.
  ///
  /// In ko, this message translates to:
  /// **'알림 권한이 필요합니다'**
  String get notifPermissionTitle;

  /// No description provided for @notifPermissionBody.
  ///
  /// In ko, this message translates to:
  /// **'휴대폰 설정에서 이 앱의 알림을 켜 주세요.'**
  String get notifPermissionBody;

  /// No description provided for @notifFrequencyLabel.
  ///
  /// In ko, this message translates to:
  /// **'주기'**
  String get notifFrequencyLabel;

  /// No description provided for @notifWeekdayLabel.
  ///
  /// In ko, this message translates to:
  /// **'요일'**
  String get notifWeekdayLabel;

  /// No description provided for @notifDayLabel.
  ///
  /// In ko, this message translates to:
  /// **'일자'**
  String get notifDayLabel;

  /// No description provided for @notifTimeLabel.
  ///
  /// In ko, this message translates to:
  /// **'시간'**
  String get notifTimeLabel;

  /// No description provided for @notifEveryWeek.
  ///
  /// In ko, this message translates to:
  /// **'매주'**
  String get notifEveryWeek;

  /// No description provided for @notifEveryMonth.
  ///
  /// In ko, this message translates to:
  /// **'매월'**
  String get notifEveryMonth;

  /// No description provided for @notifDayOfMonth.
  ///
  /// In ko, this message translates to:
  /// **'{day}일'**
  String notifDayOfMonth(int day);

  /// No description provided for @notifDayLastDay.
  ///
  /// In ko, this message translates to:
  /// **'말일'**
  String get notifDayLastDay;

  /// No description provided for @notifDayCapHint.
  ///
  /// In ko, this message translates to:
  /// **'2월처럼 짧은 달에는 그 달의 마지막 날에 알려드립니다'**
  String get notifDayCapHint;

  /// No description provided for @notifMarketSection.
  ///
  /// In ko, this message translates to:
  /// **'장 마감'**
  String get notifMarketSection;

  /// No description provided for @notifMarketKr.
  ///
  /// In ko, this message translates to:
  /// **'국내장 마감'**
  String get notifMarketKr;

  /// No description provided for @notifMarketUs.
  ///
  /// In ko, this message translates to:
  /// **'미국장 마감'**
  String get notifMarketUs;

  /// No description provided for @notifMarketSubToday.
  ///
  /// In ko, this message translates to:
  /// **'{time}쯤 · 오늘 수익률'**
  String notifMarketSubToday(String time);

  /// No description provided for @notifMarketSubOvernight.
  ///
  /// In ko, this message translates to:
  /// **'{time}쯤 · 간밤 수익률'**
  String notifMarketSubOvernight(String time);

  /// No description provided for @notifMarketKrStopped.
  ///
  /// In ko, this message translates to:
  /// **'국내장 마감 알림을 껐어요'**
  String get notifMarketKrStopped;

  /// No description provided for @notifMarketUsStopped.
  ///
  /// In ko, this message translates to:
  /// **'미국장 마감 알림을 껐어요'**
  String get notifMarketUsStopped;

  /// No description provided for @notifSettingsTitle.
  ///
  /// In ko, this message translates to:
  /// **'알림 설정'**
  String get notifSettingsTitle;

  /// No description provided for @notifMarketRow.
  ///
  /// In ko, this message translates to:
  /// **'장 마감 알림'**
  String get notifMarketRow;

  /// No description provided for @notifDriftRow.
  ///
  /// In ko, this message translates to:
  /// **'허용 편차 알림'**
  String get notifDriftRow;

  /// No description provided for @notifDriftSection.
  ///
  /// In ko, this message translates to:
  /// **'허용 편차'**
  String get notifDriftSection;

  /// No description provided for @notifDriftToggle.
  ///
  /// In ko, this message translates to:
  /// **'허용 범위를 벗어나면'**
  String get notifDriftToggle;

  /// No description provided for @notifDriftSub.
  ///
  /// In ko, this message translates to:
  /// **'장이 끝난 뒤, 새로 벗어난 날 한 번'**
  String get notifDriftSub;

  /// No description provided for @notifDriftStopped.
  ///
  /// In ko, this message translates to:
  /// **'허용 편차 알림을 껐어요'**
  String get notifDriftStopped;

  /// 캡처가 목록을 잘랐을 때. 잘린 줄 없이 두면 그림이 전부인 줄 안다.
  ///
  /// In ko, this message translates to:
  /// **'…외 {count}건은 앱에서 보세요'**
  String captureTruncated(int count);

  /// 결산 그림이 줄을 뺐을 때 마지막 줄. 뺀 줄의 합계를 적어 그림 속 금액이 맨 위 손익과 맞게 한다.
  ///
  /// In ko, this message translates to:
  /// **'그 외 {count}건 합계 {amount}'**
  String captureOthersSum(int count, String amount);

  /// No description provided for @holdingsImportTitle.
  ///
  /// In ko, this message translates to:
  /// **'잔고 캡처로 불러오기'**
  String get holdingsImportTitle;

  /// No description provided for @holdingsStep1.
  ///
  /// In ko, this message translates to:
  /// **'1 / 2 · 캡처 고르기'**
  String get holdingsStep1;

  /// No description provided for @holdingsStep2.
  ///
  /// In ko, this message translates to:
  /// **'2 / 2 · 캡처 {count}장'**
  String holdingsStep2(int count);

  /// No description provided for @holdingsHowTitle.
  ///
  /// In ko, this message translates to:
  /// **'이렇게 찍어 주세요'**
  String get holdingsHowTitle;

  /// No description provided for @holdingsHowBody.
  ///
  /// In ko, this message translates to:
  /// **'증권사 앱에서 종목명과 보유수량이 함께 보이는 잔고 화면을 캡처하세요. 종목이 많으면 스크롤하며 여러 장 찍어 한꺼번에 고르면 됩니다. 겹쳐 찍힌 종목은 하나로 합칩니다.'**
  String get holdingsHowBody;

  /// No description provided for @holdingsSupportNote.
  ///
  /// In ko, this message translates to:
  /// **'국내 증권사와 미국 증권사(영어) 앱의 화면을 읽습니다. 넣기 전에 읽은 내용을 보여 드립니다.'**
  String get holdingsSupportNote;

  /// No description provided for @holdingsPrivacyNote.
  ///
  /// In ko, this message translates to:
  /// **'캡처는 이 폰 안에서만 읽고, 어디로도 보내지 않습니다.'**
  String get holdingsPrivacyNote;

  /// No description provided for @pickScreenshots.
  ///
  /// In ko, this message translates to:
  /// **'캡처 고르기'**
  String get pickScreenshots;

  /// No description provided for @pickScreenshotsDesc.
  ///
  /// In ko, this message translates to:
  /// **'여러 장 한 번에'**
  String get pickScreenshotsDesc;

  /// No description provided for @holdingsReading.
  ///
  /// In ko, this message translates to:
  /// **'읽는 중 {done} / {total}'**
  String holdingsReading(int done, int total);

  /// No description provided for @holdingsModelNotReady.
  ///
  /// In ko, this message translates to:
  /// **'글자 읽기 준비가 아직 안 됐습니다. 1분쯤 뒤에 다시 해 주세요.'**
  String get holdingsModelNotReady;

  /// No description provided for @holdingsReadFailed.
  ///
  /// In ko, this message translates to:
  /// **'캡처를 읽지 못했습니다. 다시 시도해 주세요.'**
  String get holdingsReadFailed;

  /// No description provided for @holdingsNoneFound.
  ///
  /// In ko, this message translates to:
  /// **'종목을 찾지 못했습니다. 종목명과 보유수량이 보이는 잔고 화면인지 확인해 주세요.'**
  String get holdingsNoneFound;

  /// No description provided for @holdingsForeignSkipped.
  ///
  /// In ko, this message translates to:
  /// **'해외 종목 {count}개는 아직 못 불러와서 뺐습니다.'**
  String holdingsForeignSkipped(int count);

  /// No description provided for @holdingsNoQuantity.
  ///
  /// In ko, this message translates to:
  /// **'수량이 안 보이는 화면 {count}장은 읽지 못했습니다. 보유수량이 나오는 화면을 캡처해 주세요.'**
  String holdingsNoQuantity(int count);

  /// No description provided for @issueNumbersUnchecked.
  ///
  /// In ko, this message translates to:
  /// **'수량을 맞춰 볼 숫자가 화면에 없었어요. 맞는지 확인하세요.'**
  String get issueNumbersUnchecked;

  /// No description provided for @holdingsSkippedShots.
  ///
  /// In ko, this message translates to:
  /// **'잔고 화면이 아닌 캡처 {count}장은 건너뛰었습니다.'**
  String holdingsSkippedShots(int count);

  /// No description provided for @holdingsUnreadable.
  ///
  /// In ko, this message translates to:
  /// **'다 읽지 못한 종목: {names}'**
  String holdingsUnreadable(String names);

  /// No description provided for @holdingsSummaryTitle.
  ///
  /// In ko, this message translates to:
  /// **'캡처에서 찾은 종목'**
  String get holdingsSummaryTitle;

  /// No description provided for @holdingsSummaryCount.
  ///
  /// In ko, this message translates to:
  /// **'{count}개'**
  String holdingsSummaryCount(int count);

  /// No description provided for @holdingsSummaryLine.
  ///
  /// In ko, this message translates to:
  /// **'새 종목 {add} · 일치 {same} · 수량 차이 {diff}'**
  String holdingsSummaryLine(int add, int same, int diff);

  /// No description provided for @holdingsNewSection.
  ///
  /// In ko, this message translates to:
  /// **'새 종목'**
  String get holdingsNewSection;

  /// No description provided for @holdingsCheckSection.
  ///
  /// In ko, this message translates to:
  /// **'확인이 필요한 종목'**
  String get holdingsCheckSection;

  /// No description provided for @holdingsExistingSection.
  ///
  /// In ko, this message translates to:
  /// **'이미 있는 종목'**
  String get holdingsExistingSection;

  /// No description provided for @holdingsBuyNote.
  ///
  /// In ko, this message translates to:
  /// **'고른 종목은 오늘 날짜에 평단가로 매수 1건씩 기록합니다. 지금까지의 평가손익은 이번 결산에 한꺼번에 잡힙니다.'**
  String get holdingsBuyNote;

  /// No description provided for @holdingsAvgLine.
  ///
  /// In ko, this message translates to:
  /// **'평단가 {price}'**
  String holdingsAvgLine(String price);

  /// No description provided for @holdingsNoAvg.
  ///
  /// In ko, this message translates to:
  /// **'평단가를 못 읽어 현재가로 기록합니다'**
  String get holdingsNoAvg;

  /// No description provided for @historyHintTitle.
  ///
  /// In ko, this message translates to:
  /// **'거래 내역이 하루치뿐입니다'**
  String get historyHintTitle;

  /// No description provided for @historyHintBody.
  ///
  /// In ko, this message translates to:
  /// **'지금까지의 평가손익이 이 기간에 한꺼번에 잡혔습니다. 이전 거래를 입력하면 과거 결산까지 맞게 나옵니다.'**
  String get historyHintBody;

  /// No description provided for @holdingsExistingNote.
  ///
  /// In ko, this message translates to:
  /// **'이미 있는 종목은 바꾸지 않습니다. 수량이 다르면 거래 내역을 확인해 주세요.'**
  String get holdingsExistingNote;

  /// No description provided for @holdingsQtyLine.
  ///
  /// In ko, this message translates to:
  /// **'{qty}주 · 평가 {value}'**
  String holdingsQtyLine(String qty, String value);

  /// No description provided for @holdingsQtyOnly.
  ///
  /// In ko, this message translates to:
  /// **'{qty}주'**
  String holdingsQtyOnly(String qty);

  /// No description provided for @holdingsSameQty.
  ///
  /// In ko, this message translates to:
  /// **'수량 일치'**
  String get holdingsSameQty;

  /// No description provided for @holdingsQtyDiff.
  ///
  /// In ko, this message translates to:
  /// **'앱 {app}주 · 증권사 {broker}주'**
  String holdingsQtyDiff(String app, String broker);

  /// No description provided for @issueNumbersOff.
  ///
  /// In ko, this message translates to:
  /// **'숫자를 잘못 읽었을 수 있어요. 수량을 확인하세요.'**
  String get issueNumbersOff;

  /// No description provided for @issueNameGuessed.
  ///
  /// In ko, this message translates to:
  /// **'읽은 이름: {name}'**
  String issueNameGuessed(String name);

  /// No description provided for @issueNameAmbiguous.
  ///
  /// In ko, this message translates to:
  /// **'비슷한 종목이 여럿이에요. 눌러서 고르세요.'**
  String get issueNameAmbiguous;

  /// No description provided for @issueNotFound.
  ///
  /// In ko, this message translates to:
  /// **'종목을 못 찾았어요. 직접 추가해 주세요.'**
  String get issueNotFound;

  /// No description provided for @issueNoPrice.
  ///
  /// In ko, this message translates to:
  /// **'시세를 받지 못했어요. 인터넷을 확인하고 다시 불러와 주세요.'**
  String get issueNoPrice;

  /// No description provided for @issueForeign.
  ///
  /// In ko, this message translates to:
  /// **'해외 종목은 아직 못 불러와요.'**
  String get issueForeign;

  /// No description provided for @holdingsPickStock.
  ///
  /// In ko, this message translates to:
  /// **'어느 종목인가요?'**
  String get holdingsPickStock;

  /// No description provided for @holdingsAddN.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 종목 추가'**
  String holdingsAddN(int count);

  /// No description provided for @holdingsNothingToAdd.
  ///
  /// In ko, this message translates to:
  /// **'추가할 종목 없음'**
  String get holdingsNothingToAdd;

  /// No description provided for @holdingsAdded.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 종목을 추가했습니다. 목표 비중을 정해 주세요.'**
  String holdingsAdded(int count);

  /// No description provided for @issueQtyConflict.
  ///
  /// In ko, this message translates to:
  /// **'같은 종목이 다른 수량으로 나와요({qtys}). 직접 확인해 주세요.'**
  String issueQtyConflict(String qtys);

  /// No description provided for @issuePriceOff.
  ///
  /// In ko, this message translates to:
  /// **'시세가 캡처와 달라요(캡처 {shot} · 지금 {live}). 다른 종목일 수 있어요.'**
  String issuePriceOff(String shot, String live);

  /// No description provided for @issueSimilarNames.
  ///
  /// In ko, this message translates to:
  /// **'이름이 비슷한 종목이 있어요. 맞는지 확인하세요.'**
  String get issueSimilarNames;

  /// No description provided for @holdingsChooseOther.
  ///
  /// In ko, this message translates to:
  /// **'다른 종목 고르기'**
  String get holdingsChooseOther;

  /// No description provided for @holdingsInList.
  ///
  /// In ko, this message translates to:
  /// **'목록에 있음'**
  String get holdingsInList;

  /// No description provided for @holdingsCheckingPrices.
  ///
  /// In ko, this message translates to:
  /// **'시세 확인 중'**
  String get holdingsCheckingPrices;

  /// No description provided for @holdingsPriceCheckFailed.
  ///
  /// In ko, this message translates to:
  /// **'시세를 받지 못해 종목을 시세로 대조하지 못했습니다. 이름이 비슷한 종목은 직접 확인해 주세요.'**
  String get holdingsPriceCheckFailed;

  /// No description provided for @holdingsShotPrice.
  ///
  /// In ko, this message translates to:
  /// **'캡처 현재가 {price}'**
  String holdingsShotPrice(String price);

  /// No description provided for @holdingsNameUnknown.
  ///
  /// In ko, this message translates to:
  /// **'이름을 못 읽은 종목'**
  String get holdingsNameUnknown;

  /// No description provided for @undoFromScan.
  ///
  /// In ko, this message translates to:
  /// **'캡처 불러오기 {count}건 · {when}'**
  String undoFromScan(int count, String when);

  /// No description provided for @undoConfirmItemsScan.
  ///
  /// In ko, this message translates to:
  /// **'이 불러오기가 만든 종목 {count}개도 함께 지웁니다.'**
  String undoConfirmItemsScan(int count);

  /// No description provided for @portfolioSettings.
  ///
  /// In ko, this message translates to:
  /// **'포트폴리오 설정'**
  String get portfolioSettings;

  /// No description provided for @exchangeRateAuto.
  ///
  /// In ko, this message translates to:
  /// **'자동으로 받기'**
  String get exchangeRateAuto;

  /// No description provided for @totalsCurrency.
  ///
  /// In ko, this message translates to:
  /// **'합계 표시 통화'**
  String get totalsCurrency;

  /// No description provided for @sharesCount.
  ///
  /// In ko, this message translates to:
  /// **'{text}주'**
  String sharesCount(num count, String text);

  /// No description provided for @dividendTitle.
  ///
  /// In ko, this message translates to:
  /// **'배당(추정)'**
  String get dividendTitle;

  /// 배당 한 건. 날짜 · 1주당 배당 × 수량
  ///
  /// In ko, this message translates to:
  /// **'{date} · {perShare} × {shares}'**
  String dividendLine(String date, String perShare, String shares);

  /// No description provided for @dividendFailed.
  ///
  /// In ko, this message translates to:
  /// **'{count}개 종목은 배당 기록을 받지 못해 빠졌습니다'**
  String dividendFailed(int count);

  /// No description provided for @dividendInfoTitle.
  ///
  /// In ko, this message translates to:
  /// **'배당 추정이란'**
  String get dividendInfoTitle;

  /// No description provided for @dividendInfoBody.
  ///
  /// In ko, this message translates to:
  /// **'배당락일 전날까지 갖고 있던 수량에 1주당 배당금을 곱해 어림한 값입니다.\n\n· 세금을 떼기 전 금액입니다. 실제 입금액은 이보다 적고, ISA·연금 계좌는 세금 처리가 다릅니다.\n· 배당락일로 기간을 나눕니다. 실제 입금은 보통 몇 주 뒤라 다음 기간에 들어올 수 있습니다.\n· 배당 기록은 외부 공개 데이터라 빠지거나 늦을 수 있습니다.\n· ETF 분배금도 배당으로 셉니다.\n\n이 금액은 위의 수익률과 손익에 들어 있지 않습니다.'**
  String get dividendInfoBody;

  /// No description provided for @a11yDividendInfo.
  ///
  /// In ko, this message translates to:
  /// **'배당 추정 설명'**
  String get a11yDividendInfo;

  /// 배당 세부에서 같은 종목을 여러 번 받았을 때 묶은 줄의 둘째 줄. 누르면 날짜별로 펼친다.
  ///
  /// In ko, this message translates to:
  /// **'{count}회 · 회당 평균 {amount}'**
  String dividendGroupSub(int count, String amount);

  /// No description provided for @whatsNewDismiss.
  ///
  /// In ko, this message translates to:
  /// **'닫기'**
  String get whatsNewDismiss;

  /// No description provided for @whatsNewLabel.
  ///
  /// In ko, this message translates to:
  /// **'새 기능'**
  String get whatsNewLabel;

  /// 업데이트 뒤 자산 화면에 한 번 뜨는 「새 기능」 띠(1.5.0). 누르면 공지사항이 그 판을 펼친 채 열린다. 한 줄에 들어가야 한다.
  ///
  /// In ko, this message translates to:
  /// **'장 마감 · 허용 편차 알림'**
  String get whatsNewMarketAlerts;

  /// No description provided for @noticesCurrent.
  ///
  /// In ko, this message translates to:
  /// **'지금 쓰는 판'**
  String get noticesCurrent;

  /// 계산기 화면 제목 · 더보기 「도구」 줄 · 첫 화면 줄. 「물타기 계산기」「평단가 계산기」 검색어를 둘 다 담는다.
  ///
  /// In ko, this message translates to:
  /// **'물타기 · 평단가 계산기'**
  String get avgCalcTitle;

  /// 종목 화면 요약 카드 맨 아래 줄. 누르면 그 종목 숫자로 채운 계산기가 열린다.
  ///
  /// In ko, this message translates to:
  /// **'더 사면 평단가는?'**
  String get avgCalcEntry;

  /// No description provided for @avgCalcFirstRunDesc.
  ///
  /// In ko, this message translates to:
  /// **'등록 없이 바로 계산합니다'**
  String get avgCalcFirstRunDesc;

  /// No description provided for @avgCalcModeAverage.
  ///
  /// In ko, this message translates to:
  /// **'평단가 계산'**
  String get avgCalcModeAverage;

  /// No description provided for @avgCalcModeTarget.
  ///
  /// In ko, this message translates to:
  /// **'목표 평단가'**
  String get avgCalcModeTarget;

  /// No description provided for @avgCalcPickTitle.
  ///
  /// In ko, this message translates to:
  /// **'어느 종목을 계산할까요?'**
  String get avgCalcPickTitle;

  /// No description provided for @avgCalcPickDesc.
  ///
  /// In ko, this message translates to:
  /// **'고르면 평단가·수량이 채워집니다'**
  String get avgCalcPickDesc;

  /// No description provided for @avgCalcNotListed.
  ///
  /// In ko, this message translates to:
  /// **'목록에 없는 종목은'**
  String get avgCalcNotListed;

  /// No description provided for @avgCalcManual.
  ///
  /// In ko, this message translates to:
  /// **'직접 입력'**
  String get avgCalcManual;

  /// No description provided for @avgCalcChangeItem.
  ///
  /// In ko, this message translates to:
  /// **'바꾸기'**
  String get avgCalcChangeItem;

  /// No description provided for @avgCalcSwitchCurrency.
  ///
  /// In ko, this message translates to:
  /// **'통화 바꾸기'**
  String get avgCalcSwitchCurrency;

  /// No description provided for @avgCalcHolding.
  ///
  /// In ko, this message translates to:
  /// **'지금 보유'**
  String get avgCalcHolding;

  /// No description provided for @avgCalcHoldingHint.
  ///
  /// In ko, this message translates to:
  /// **'처음 사는 거면 비워 두세요'**
  String get avgCalcHoldingHint;

  /// No description provided for @avgCalcBuys.
  ///
  /// In ko, this message translates to:
  /// **'추가 매수'**
  String get avgCalcBuys;

  /// No description provided for @avgCalcBuyPrice.
  ///
  /// In ko, this message translates to:
  /// **'매수가'**
  String get avgCalcBuyPrice;

  /// No description provided for @avgCalcBuyN.
  ///
  /// In ko, this message translates to:
  /// **'{n}차 매수'**
  String avgCalcBuyN(int n);

  /// No description provided for @avgCalcRemoveBuy.
  ///
  /// In ko, this message translates to:
  /// **'{n}차 매수 빼기'**
  String avgCalcRemoveBuy(int n);

  /// No description provided for @avgCalcAddBuy.
  ///
  /// In ko, this message translates to:
  /// **'매수 한 번 더'**
  String get avgCalcAddBuy;

  /// No description provided for @avgCalcAmount.
  ///
  /// In ko, this message translates to:
  /// **'금액'**
  String get avgCalcAmount;

  /// No description provided for @avgCalcTarget.
  ///
  /// In ko, this message translates to:
  /// **'목표'**
  String get avgCalcTarget;

  /// No description provided for @avgCalcDetails.
  ///
  /// In ko, this message translates to:
  /// **'자세히'**
  String get avgCalcDetails;

  /// No description provided for @avgCalcFootnote.
  ///
  /// In ko, this message translates to:
  /// **'수수료·세금은 빼고 계산합니다.'**
  String get avgCalcFootnote;

  /// No description provided for @avgCalcNewAvg.
  ///
  /// In ko, this message translates to:
  /// **'새 평단가'**
  String get avgCalcNewAvg;

  /// No description provided for @avgCalcBuyCost.
  ///
  /// In ko, this message translates to:
  /// **'추가 매수금액'**
  String get avgCalcBuyCost;

  /// No description provided for @avgCalcReturn.
  ///
  /// In ko, this message translates to:
  /// **'수익률'**
  String get avgCalcReturn;

  /// No description provided for @avgCalcReturnNow.
  ///
  /// In ko, this message translates to:
  /// **'지금 {pct}'**
  String avgCalcReturnNow(String pct);

  /// No description provided for @avgCalcAvgOfBuys.
  ///
  /// In ko, this message translates to:
  /// **'매수 {n}건의 평균'**
  String avgCalcAvgOfBuys(int n);

  /// No description provided for @avgCalcNeededQty.
  ///
  /// In ko, this message translates to:
  /// **'필요한 수량'**
  String get avgCalcNeededQty;

  /// No description provided for @avgCalcNeededCost.
  ///
  /// In ko, this message translates to:
  /// **'필요 금액'**
  String get avgCalcNeededCost;

  /// No description provided for @avgCalcIfBuyAt.
  ///
  /// In ko, this message translates to:
  /// **'{price}에 사면'**
  String avgCalcIfBuyAt(String price);

  /// No description provided for @avgCalcTotalQty.
  ///
  /// In ko, this message translates to:
  /// **'총 수량'**
  String get avgCalcTotalQty;

  /// No description provided for @avgCalcTotalCost.
  ///
  /// In ko, this message translates to:
  /// **'총 매입금액'**
  String get avgCalcTotalCost;

  /// No description provided for @avgCalcToBreakEven.
  ///
  /// In ko, this message translates to:
  /// **'본전까지'**
  String get avgCalcToBreakEven;

  /// No description provided for @avgCalcFromBuyPrice.
  ///
  /// In ko, this message translates to:
  /// **'매수가에서'**
  String get avgCalcFromBuyPrice;

  /// No description provided for @avgCalcFromLastBuy.
  ///
  /// In ko, this message translates to:
  /// **'마지막 매수가에서'**
  String get avgCalcFromLastBuy;

  /// No description provided for @avgCalcExactQty.
  ///
  /// In ko, this message translates to:
  /// **'딱 맞는 수량'**
  String get avgCalcExactQty;

  /// No description provided for @avgCalcRoundedUp.
  ///
  /// In ko, this message translates to:
  /// **'올려서 {shares}'**
  String avgCalcRoundedUp(String shares);

  /// No description provided for @avgCalcErrHalf.
  ///
  /// In ko, this message translates to:
  /// **'평단가·수량을 함께 넣어 주세요'**
  String get avgCalcErrHalf;

  /// No description provided for @avgCalcHintEmpty.
  ///
  /// In ko, this message translates to:
  /// **'값을 넣으면 바로 계산됩니다'**
  String get avgCalcHintEmpty;

  /// No description provided for @avgCalcErrNeedHolding.
  ///
  /// In ko, this message translates to:
  /// **'지금 보유를 먼저 넣어 주세요'**
  String get avgCalcErrNeedHolding;

  /// No description provided for @avgCalcErrTargetHigh.
  ///
  /// In ko, this message translates to:
  /// **'목표는 평단가보다 낮아야 합니다'**
  String get avgCalcErrTargetHigh;

  /// No description provided for @avgCalcErrPriceHigh.
  ///
  /// In ko, this message translates to:
  /// **'매수가가 목표보다 낮아야 합니다'**
  String get avgCalcErrPriceHigh;

  /// No description provided for @avgCalcRecord.
  ///
  /// In ko, this message translates to:
  /// **'이대로 거래 기록'**
  String get avgCalcRecord;

  /// No description provided for @avgCalcRecorded.
  ///
  /// In ko, this message translates to:
  /// **'거래를 기록했습니다'**
  String get avgCalcRecorded;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ko'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ko':
      return AppLocalizationsKo();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
