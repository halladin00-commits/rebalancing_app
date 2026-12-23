// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get excludedShort => 'Skip';

  @override
  String get keepAsIs => 'Leave as is';

  @override
  String get firstRunTitle => 'How do you want to enter your holdings?';

  @override
  String get settlementCannotCompute =>
      'Could not fetch prices to compute this';

  @override
  String get settlementNoHoldings => 'No holdings in this period';

  @override
  String get targetWeightsTitle => 'Target weights';

  @override
  String get targetSum => 'Total';

  @override
  String get targetSumMustBe100 => 'Total must be 100%';

  @override
  String currentWeightIs(String pct) {
    return 'now $pct%';
  }

  @override
  String get notifRebalanceSection => 'Rebalancing reminders';

  @override
  String get settlementNotifNote => 'Sent when each period ends.';

  @override
  String get addPortfolioTitle => 'New portfolio';

  @override
  String get renamePortfolio => 'Rename';

  @override
  String get portfolioNameLabel => 'Name';

  @override
  String get portfolioNameHint => 'e.g. Retirement ETFs';

  @override
  String get hintTargetsInRebalanceTab =>
      'Set target weights in the Rebalance tab after adding holdings.';

  @override
  String get hintThenAddStocks => 'You will go straight to stock search.';

  @override
  String get createAndAddStocks => 'Create & add holdings';

  @override
  String get thresholdNote => 'Set 0 to adjust everything.';

  @override
  String get itemEditNote =>
      'Quantity is computed from transactions. Add or edit a transaction to change it.';

  @override
  String get itemName => 'Name';

  @override
  String get itemNameHint => 'e.g. Vanguard S&P 500';

  @override
  String get itemFormNote =>
      'Entering a quantity creates one buy transaction on that date.';

  @override
  String get cashFormNoteOff =>
      'Cash is what is left in the account. It is excluded from your weights.';

  @override
  String get cashFormNote =>
      'Cash is what is left in the account. It counts toward your weights.';

  @override
  String get validationNameRequired => 'Enter a name';

  @override
  String deleteLosesItems(int items, int txs) {
    return '$items holdings and $txs transactions go with it.';
  }

  @override
  String get deleteCannotUndo => 'This cannot be undone.';

  @override
  String yearMonth(int year, int month) {
    return '$month/$year';
  }

  @override
  String get netBuy => 'net buy';

  @override
  String get netSell => 'net sell';

  @override
  String get fractionalIntro =>
      'Applies to every holding. When off, trades are in whole shares only. Turn it on only where your broker allows fractional orders.';

  @override
  String get fractionalUse => 'Allow fractional shares';

  @override
  String refreshPartialFail(int count) {
    return '$count holdings still show older prices';
  }

  @override
  String refreshFailedNote(String time) {
    return 'Refresh failed · prices from $time';
  }

  @override
  String get refreshRetry => 'Retry';

  @override
  String excludedFromSettlement(int count, String amount) {
    return '$count excluded · $amount';
  }

  @override
  String get excludedFixLink => 'Details';

  @override
  String get excludedSheetTitle => 'Excluded from returns';

  @override
  String get excludedSheetBody =>
      'These holdings have no trades in this period, so they\'re left out of Returns only. Assets and Rebalance still include them.\n\nAdd a buy transaction from the holding\'s page to include it.';

  @override
  String get excludedNoHistory => 'no transactions';

  @override
  String lastMonthReturn(String rate) {
    return 'Last month $rate';
  }

  @override
  String get spark1w => '1W';

  @override
  String get spark1m => '1M';

  @override
  String get spark3m => '3M';

  @override
  String get spark6m => '6M';

  @override
  String get spark1y => '1Y';

  @override
  String sparklinePending(int count) {
    return 'Your trend appears once $count days are recorded';
  }

  @override
  String get searchPrompt => 'Type a name or ticker to search';

  @override
  String get searchNoResult => 'No results.\nTry the ticker or stock code';

  @override
  String get filterAll => 'All';

  @override
  String get filterKr => 'Korea';

  @override
  String get filterUs => 'Overseas';

  @override
  String get cashAddHint =>
      'Add the cash sitting in your account so it counts toward weights.';

  @override
  String get cashAddButton => 'Add cash';

  @override
  String get manualEntryHint => 'Add manually';

  @override
  String alreadyInPortfolio(String name) {
    return '$name is already in this portfolio';
  }

  @override
  String txCountLabel(int count) {
    return '$count trades';
  }

  @override
  String get editTransaction => 'Edit transaction';

  @override
  String get transactionAmount => 'Amount';

  @override
  String get saveTransaction => 'Save transaction';

  @override
  String get transactionAffectsAvg =>
      'Saving updates your quantity and average cost too.';

  @override
  String get validationQtyPositive => 'Enter a quantity greater than 0';

  @override
  String get validationPricePositive => 'Enter a price greater than 0';

  @override
  String validationSellExceeds(String owned) {
    return 'You cannot sell more than you hold ($owned)';
  }

  @override
  String get addPortfolio => 'Add portfolio';

  @override
  String get menuGroupView => 'View';

  @override
  String get menuGroupSetup => 'Setup';

  @override
  String get menuGroupData => 'Data';

  @override
  String get menuGroupThisPortfolio => 'This portfolio';

  @override
  String get editPortfolios => 'Edit portfolio list';

  @override
  String get reorderPortfolios => 'Reorder portfolios';

  @override
  String get reorderItems => 'Organize & group';

  @override
  String get holdingQty => 'Quantity';

  @override
  String get basedOnTransactions => 'from transactions';

  @override
  String get enteredDirectly => 'entered directly';

  @override
  String get noTransactionsYet => 'No transactions yet';

  @override
  String get proposalTitle => 'Adjustment';

  @override
  String get modeHoldings => 'Within holdings';

  @override
  String get modeAddCash => 'With new cash';

  @override
  String toleranceLabel(String value) {
    return '±${value}pp allowed';
  }

  @override
  String get withinTolerance => 'Within';

  @override
  String get calcBasisTitle => 'How this was calculated';

  @override
  String get roundingWholeShares => 'Whole shares only';

  @override
  String get roundingWholeSharesDesc =>
      'Trades are in whole shares only. Any fraction you already hold is left as is.';

  @override
  String get roundingFractional => 'Fractional shares';

  @override
  String roundingFractionalDesc(int digits) {
    return 'Rounded down at $digits decimal places so the total never exceeds your budget, leaving a tiny remainder.';
  }

  @override
  String get tradeMoneyTitle => 'Trade amounts';

  @override
  String get tradeMoneyLeft => 'Left over';

  @override
  String get tradeMoneyNeeded => 'Need more';

  @override
  String get tradeMoneyFromCash => 'Paid from cash';

  @override
  String get proposalBasisTitle => 'Price basis';

  @override
  String proposalBasisAt(String time) {
    return 'Calculated with prices as of $time';
  }

  @override
  String get proposalBasisNote =>
      'If prices move before you order, the quantities change too.';

  @override
  String get proposalBasisNever => 'No prices fetched yet';

  @override
  String get proposalCostTitle => 'Fees & taxes';

  @override
  String proposalCostWith(String rate) {
    return 'A $rate% fee is deducted. Taxes are not included, so your fills will differ slightly.';
  }

  @override
  String get proposalCostWithout =>
      'Fees and taxes are excluded, so your fills will differ slightly.';

  @override
  String get proposalDisclaimer =>
      'Place the orders with your broker. Record them below once filled.';

  @override
  String get noAdjustmentNeeded => 'Nothing to adjust right now';

  @override
  String get cannotCalculate => 'Can\'t calculate — some prices are missing';

  @override
  String get lastRebalancedNever => 'Never rebalanced';

  @override
  String get lastRebalancedToday => 'Rebalanced today';

  @override
  String get lastRebalancedYesterday => 'Rebalanced yesterday';

  @override
  String lastRebalancedDaysAgo(int days) {
    return 'Rebalanced ${days}d ago';
  }

  @override
  String lastRebalancedMonthsAgo(int months) {
    return 'Rebalanced ${months}mo ago';
  }

  @override
  String lastRebalancedYearsAgo(int years) {
    return 'Rebalanced ${years}y ago';
  }

  @override
  String get undoLastTitle => 'Undo last record';

  @override
  String undoFromProposal(int count, String when) {
    return 'Proposal · $count trades · $when';
  }

  @override
  String undoFromImport(int count, String when) {
    return 'Upload · $count trades · $when';
  }

  @override
  String get undoConfirmTitle => 'Undo this?';

  @override
  String undoConfirmTrades(int count) {
    return '$count transactions will be removed.';
  }

  @override
  String undoConfirmItems(int count) {
    return '$count holdings created by this upload will also be removed.';
  }

  @override
  String get undoConfirmCash => 'Cash returns to what it was.';

  @override
  String undoDone(int count) {
    return 'Undid $count transactions';
  }

  @override
  String undoKeptItems(String names) {
    return 'Kept $names — they have transactions added since';
  }

  @override
  String get undoAction => 'Undo';

  @override
  String get a11yBack => 'Back';

  @override
  String get a11yClose => 'Close';

  @override
  String get a11yRefresh => 'Refresh';

  @override
  String get a11yMenu => 'Open menu';

  @override
  String get a11yClearInput => 'Clear';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get confirm => 'OK';

  @override
  String get delete => 'Delete';

  @override
  String get edit => 'Edit';

  @override
  String get done => 'Done';

  @override
  String get exit => 'Exit';

  @override
  String get add => 'Add';

  @override
  String get editExitTitle => 'Exit Edit Mode';

  @override
  String get editExitContent => 'Exit edit mode?';

  @override
  String get saveChanges => 'Save Changes';

  @override
  String get deleteConfirmTitle => 'Delete';

  @override
  String deleteItemContent(String name) {
    return 'Delete \'$name\'?\nThis action cannot be undone.';
  }

  @override
  String get appExitContent => 'Exit the app?';

  @override
  String get neverUpdated => 'Not fetched yet';

  @override
  String updateFailed(String msg) {
    return 'Couldn\'t get prices: $msg';
  }

  @override
  String updateSuccessCount(int count) {
    return 'Refreshed $count holdings';
  }

  @override
  String get portfolioNotFound => 'Portfolio not found';

  @override
  String get additionalInvestmentHint =>
      'Money to add. Use − to take money out';

  @override
  String get evaluationAmount => 'Market value';

  @override
  String weightWarning(String pct) {
    return 'Target weight: $pct (not 100%)';
  }

  @override
  String get labelGraph => 'Graph';

  @override
  String get addStock => 'Add Stock';

  @override
  String get buy => 'Buy';

  @override
  String get sell => 'Sell';

  @override
  String get cash => 'Cash';

  @override
  String get captureFailed => 'Capture failed';

  @override
  String get savedToGallery => 'Saved to gallery';

  @override
  String get saveFailed => 'Save failed';

  @override
  String saveFailedError(String error) {
    return 'Save failed: $error';
  }

  @override
  String get editCenterText => 'Edit Center Text';

  @override
  String get editItem => 'Edit holding';

  @override
  String get displayName => 'Display Name';

  @override
  String get colorLabel => 'Color';

  @override
  String get portfolioEmpty => 'No Portfolio';

  @override
  String get portfolioGraph => 'Portfolio Graph';

  @override
  String get editCompleteTooltip => 'Done';

  @override
  String get editTooltip => 'Edit';

  @override
  String get saveImage => 'Save Image';

  @override
  String get shareImage => 'Share Image';

  @override
  String get capture => 'Export as image';

  @override
  String get targetWeight => 'Target Weight';

  @override
  String get currentWeight => 'Current Weight';

  @override
  String get noPriceInfo => 'No prices yet. Pull to refresh';

  @override
  String get tapToEdit => 'Tap to edit';

  @override
  String get dragToReorder => 'Press and hold, then drag to reorder';

  @override
  String get disclaimerTitle => 'Terms of Use & Disclaimer';

  @override
  String get disclaimerSectionPurpose => 'Purpose';

  @override
  String get disclaimerTextPurpose =>
      'This app (Rebalancing) is a reference tool to help individual investors calculate portfolio rebalancing and analyze period-based returns from transaction history. It does not provide financial investment advice, investment recommendations, or asset management services under any circumstances.';

  @override
  String get disclaimerSectionData => 'Data Accuracy';

  @override
  String get disclaimerTextData =>
      'The following information provided by the app is based on external public APIs and data sources, and may be subject to delays, errors, or omissions.\n\n• Stock information (name, ticker, market)\n• Real-time stock prices (Yahoo Finance)\n• Real-time exchange rates (public API)\n• ETF classification and related info\n• Rebalancing results (quantity, weight, remaining cash)\n• Estimated trading fees\n• Period returns and per-asset contribution (based on user-entered transactions and historical price data)\n\nPlease verify directly, as this may differ from actual market data.';

  @override
  String get disclaimerSectionRisk => 'Investment Risk';

  @override
  String get disclaimerTextRisk =>
      'The developer bears no legal responsibility for investment decisions made based on this app\'s information, or any resulting losses. All investment decisions must be made at the user\'s own judgment and risk.';

  @override
  String get disclaimerSectionTax => 'Tax & Legal';

  @override
  String get disclaimerTextTax =>
      'Users are responsible for fulfilling legal obligations such as tax reporting, capital gains tax, and financial income tax related to financial transactions. This app does not provide tax or legal advice.';

  @override
  String get disclaimerSectionService => 'Service Changes';

  @override
  String get disclaimerTextService =>
      'Features, data sources, and services may be changed or discontinued without prior notice.';

  @override
  String get disclaimerStartBtn => 'Confirm & Start';

  @override
  String get disclaimerConfirmBtn => 'Confirm';

  @override
  String get searchHint => 'Enter name or ticker';

  @override
  String get avgCost => 'Avg. Cost';

  @override
  String get profitLoss => 'P&L';

  @override
  String get currentPrice => 'Current Price';

  @override
  String get unitKRW => 'KRW';

  @override
  String get unitShares => 'shares';

  @override
  String get settings => 'Settings';

  @override
  String get baseCurrency => 'Base Currency';

  @override
  String get currencyKRW => 'KRW (₩)';

  @override
  String get currencyUSD => 'USD (\$)';

  @override
  String get tradingFee => 'Trading Fee';

  @override
  String get includeFee => 'Include Fee';

  @override
  String get feeRate => 'Fee Rate';

  @override
  String get exchangeRateSetting => 'Exchange Rate';

  @override
  String get exchangeRateInput => 'Rate (1 USD)';

  @override
  String get language => 'Language';

  @override
  String get portfolioAddBtn => 'Add Portfolio';

  @override
  String get holdingsSection => 'Holdings';

  @override
  String get cashExcluded => 'cash excl. from weights';

  @override
  String get cashIncluded => 'incl. cash';

  @override
  String itemCountLabel(int count) {
    return '$count stocks';
  }

  @override
  String get notice => 'Notices';

  @override
  String get dayChange => 'Day Change';

  @override
  String get disclaimerAgreeCheckbox =>
      'I have read and agree to all of the above.';

  @override
  String get validationNonNegative => 'Enter 0 or more';

  @override
  String get validationPositive => 'Enter more than 0';

  @override
  String get validationExchangeRatePositive =>
      'Exchange rate must be greater than 0.';

  @override
  String get tabAssets => 'Assets';

  @override
  String get tabRebalancing => 'Rebalance';

  @override
  String get tabSettlement => 'Returns';

  @override
  String get tabMore => 'More';

  @override
  String get settlementWeekly => 'Weekly';

  @override
  String get settlementMonthly => 'Monthly';

  @override
  String get settlementQuarterly => 'Quarterly';

  @override
  String get settlementYearly => 'Yearly';

  @override
  String get backupData => 'Backup';

  @override
  String get restoreData => 'Restore';

  @override
  String get noMatchingTransactions => 'No transactions match';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get filterByItem => 'Item';

  @override
  String get backupNever => 'Never';

  @override
  String get backupToday => 'Today';

  @override
  String get backupYesterday => 'Yesterday';

  @override
  String backupDaysAgo(int days) {
    return '$days days ago';
  }

  @override
  String backupMonthsAgo(int months) {
    return '$months months ago';
  }

  @override
  String backupYearsAgo(int years) {
    return '$years years ago';
  }

  @override
  String get backupFailed => 'Backup failed';

  @override
  String get backupReminderNever => 'You haven\'t backed up yet';

  @override
  String backupReminderDays(int days) {
    return 'Last backup was $days days ago';
  }

  @override
  String get backupReminderBody =>
      'Your records live only on this phone. They are lost if you switch phones or delete the app.';

  @override
  String get backupReminderNow => 'Back up now';

  @override
  String get backupReminderLater => 'Later';

  @override
  String get restoreConfirmTitle => 'Restore Data';

  @override
  String restoreConfirmContent(int count) {
    return 'Restore $count portfolios?\nAll current data will be replaced.';
  }

  @override
  String restoreSuccess(int count) {
    return 'Restored $count portfolios';
  }

  @override
  String get restoreFailed => 'That\'s not a valid backup file';

  @override
  String get notifReminder => 'Rebalancing reminders';

  @override
  String get notifEnableDesc => 'Periodic rebalancing reminders';

  @override
  String get notifEnableHint =>
      'We\'ll send you a reminder at the set interval';

  @override
  String get purchaseDateLabel => 'Purchase Date';

  @override
  String get transactionHistory => 'Transactions';

  @override
  String get deleteTransactionTitle => 'Delete this trade?';

  @override
  String get deleteTransactionBody =>
      'Your quantity and average cost will be recalculated without it.';

  @override
  String get transactionDeleted => 'Trade deleted';

  @override
  String get addTransaction => 'Add Transaction';

  @override
  String get transactionBuy => 'Buy';

  @override
  String get transactionSell => 'Sell';

  @override
  String get transactionDate => 'Date';

  @override
  String get transactionQty => 'Quantity';

  @override
  String get transactionPrice => 'Price';

  @override
  String settlementWeekNum(int week) {
    return 'Week $week';
  }

  @override
  String settlementQuarterNum(int q) {
    return 'Q$q';
  }

  @override
  String settlementYearLabel(int year) {
    return '$year';
  }

  @override
  String get excelImportTitle => 'Upload a transaction file';

  @override
  String get excelImportDone => 'Upload complete';

  @override
  String excelImportAdded(int count) {
    return '$count transactions added';
  }

  @override
  String excelImportCreated(int count) {
    return '$count new items created';
  }

  @override
  String excelImportSkipped(int count) {
    return '$count rows skipped';
  }

  @override
  String get excelImportNothingAdded => 'No transactions were added';

  @override
  String get settlementNotifHeader => 'Returns reminders';

  @override
  String get rebalancingThresholdLabel => 'Tolerance';

  @override
  String get rebalancingThresholdHint => 'No adjustment below this deviation';

  @override
  String get fractionalTrading => 'Fractional Shares';

  @override
  String get maxDriftAfter => 'Max drift after';

  @override
  String planMustRunAll(int count) {
    return 'If you place all $count orders';
  }

  @override
  String togetherNTrades(int count) {
    return '$count trades together';
  }

  @override
  String get uncheckToRecalc => 'Uncheck to recalculate';

  @override
  String cashLedgerTitle(int count) {
    return '$count buys share one cash balance';
  }

  @override
  String get ledgerDeposit => 'New cash';

  @override
  String get ledgerWithdraw => 'Cash taken out';

  @override
  String get ledgerFromCash => 'From cash';

  @override
  String get sellProceeds => 'Sale proceeds';

  @override
  String buyCostN(int count) {
    return 'Purchases ($count)';
  }

  @override
  String get cashCheckAtBroker =>
      'Copy the balance from your broker. The app does not calculate it for you.';

  @override
  String get cashInWeightTitle => 'Count toward weights';

  @override
  String get cashInWeightOn =>
      'Cash gets a target weight and takes part in rebalancing.';

  @override
  String get cashInWeightOff =>
      'Excluded from weights, and never spent when rebalancing — use «Add cash» in the plan to spend it.';

  @override
  String get cashCheckAfterTrade =>
      'Cash is not calculated for you. Check your broker after the fills and update it.';

  @override
  String get cashSharedNote =>
      'The buys draw on the same cash — computing them separately does not add up.';

  @override
  String get sellFirstNote =>
      'Sell first — foreign holdings can take a day or two if FX conversion is needed.';

  @override
  String recordNTransactions(int count) {
    return 'Record $count trades';
  }

  @override
  String driftedTogether(int count) {
    return '$count holdings together';
  }

  @override
  String selectedExcluded(int sel, int exc) {
    return '$sel selected · $exc excluded';
  }

  @override
  String nOutOfRange(int count) {
    return '$count left';
  }

  @override
  String excludedOnlyOutside(String name) {
    return 'Only the excluded $name is out of range';
  }

  @override
  String whereToSendShare(String name, String amount) {
    return 'Where should $name\'s $amount go?';
  }

  @override
  String excludedNItems(int count) {
    return 'the $count excluded';
  }

  @override
  String get toRemainingItems => 'To the other holdings';

  @override
  String get keepInCash => 'Leave it in cash';

  @override
  String wouldExceedBy(String value) {
    return 'Goes out of range at $value';
  }

  @override
  String get recalculated => 'recalculated';

  @override
  String keptAsIsDrift(String weight, String drift) {
    return '$weight unchanged · $drift';
  }

  @override
  String recordNTradesTitle(int count) {
    return 'Record $count trades';
  }

  @override
  String get fromProposal => 'from the proposal';

  @override
  String appliedToAllN(int count) {
    return 'Applies to all $count';
  }

  @override
  String commissionAutoSum(String rate, int count) {
    return 'Commission $rate% auto · $count trades';
  }

  @override
  String get priceIsProposalNote =>
      'Prices are the current prices at proposal time — correct them to your fills so the next adjustment is accurate.';

  @override
  String recordNButton(int count) {
    return 'Record $count';
  }

  @override
  String fxConverted(String rate, String amount) {
    return 'FX $rate · converts to $amount';
  }

  @override
  String get importStep1 => '1 / 2 · Pick a file';

  @override
  String importStep2(String file) {
    return '2 / 2 · $file';
  }

  @override
  String get targetPortfolio => 'Import into';

  @override
  String get uploadHow => 'How to upload';

  @override
  String get downloadTemplateTitle => 'Download the template';

  @override
  String get downloadTemplateDesc => 'XLSX · copying into it always works';

  @override
  String get brokerFileOk =>
      'You can upload your broker\'s own export as-is — column names like date, item, side, quantity and price are detected automatically.';

  @override
  String get pickFile => 'Pick a file';

  @override
  String get pickFileDesc => 'CSV · XLSX · up to 5MB';

  @override
  String get requiredColumns => 'Columns the file needs';

  @override
  String get requiredColumnsList => 'Date · Item · Buy/Sell · Quantity · Price';

  @override
  String get toImportLabel => 'Trades to import';

  @override
  String importCountOf(int ready, int total) {
    return '$ready / $total';
  }

  @override
  String importSummaryLine(String range, int items, int buy, int sell) {
    return '$range · $items items · $buy buys · $sell sells';
  }

  @override
  String get itemNotFound => 'Item not found';

  @override
  String get linkAction => 'Link';

  @override
  String get alreadyExists => 'Already recorded';

  @override
  String get skippedShort => 'skipped';

  @override
  String get unreadableRows => 'Rows we could not read';

  @override
  String get previewTitle => 'Preview';

  @override
  String newestNItems(int count) {
    return '$count, newest first';
  }

  @override
  String importNButton(int count) {
    return 'Add $count';
  }

  @override
  String get nothingToImport => 'Nothing to import';

  @override
  String get linkItemTitle => 'Link item';

  @override
  String linkItemDesc(String label, int count) {
    return 'Which holding should $count $label trades go to?';
  }

  @override
  String get createNewItem => 'Create as a new holding';

  @override
  String nRowsShort(int count) {
    return '$count';
  }

  @override
  String get firstRunSubtitle => 'You can change this later, or mix them.';

  @override
  String get firstRunUploadTitle => 'Upload a transaction file';

  @override
  String get firstRunNeedsPc => 'needs a PC';

  @override
  String get firstRunUploadDesc =>
      'If you can export a transaction file from your broker, dozens of trades come in at once.';

  @override
  String get firstRunUploadCta => 'Start from a file';

  @override
  String get firstRunRecordTitle => 'Search and enter';

  @override
  String get firstRunRecordDesc =>
      'Search for a stock and enter quantity, average cost and buy date. Record later buys and sells to keep Returns accurate.';

  @override
  String get firstRunRecordCta => 'Start by searching';

  @override
  String get hintThenUpload => 'You\'ll go straight to uploading a file.';

  @override
  String get createAndUpload => 'Create and upload';

  @override
  String get hintThenCapture =>
      'You\'ll go straight to importing from screenshots.';

  @override
  String get createAndCapture => 'Create and import';

  @override
  String get firstRunCaptureTitle => 'Import from screenshots';

  @override
  String get firstRunFastest => 'fastest';

  @override
  String get firstRunCaptureDesc =>
      'Pick screenshots of your broker app\'s holdings screen and we read the stocks and quantities.';

  @override
  String get firstRunCaptureCta => 'Start from screenshots';

  @override
  String get captureCardTitle => 'Add all at once from screenshots';

  @override
  String get captureCardDesc => 'Reads your broker app\'s holdings screen';

  @override
  String get sortManual => 'Manual';

  @override
  String get sortByValue => 'By value';

  @override
  String get sortByReturn => 'By return';

  @override
  String get sortManualNote =>
      'Once you arrange them yourself, the order stays even when values change.';

  @override
  String get rename => 'Rename';

  @override
  String duplicatedTo(String name) {
    return 'Duplicated as $name';
  }

  @override
  String get duplicate => 'Duplicate';

  @override
  String get copySuffix => '(copy)';

  @override
  String get feeLabel => 'Fee';

  @override
  String commissionAutoRate(String rate) {
    return '$rate% commission applied automatically';
  }

  @override
  String get noTransactionsNote =>
      'Holdings entered directly, without any transactions';

  @override
  String weightSumNotice(String pct) {
    return 'Target weights add up to $pct. They need to total 100% before an adjustment plan can be calculated.';
  }

  @override
  String get fixTargetWeights => 'Set target weights';

  @override
  String get needMoreItems => 'Add another holding before you can rebalance';

  @override
  String itemAdded(String name) {
    return 'Added $name';
  }

  @override
  String get createPortfolioCta => 'Create a portfolio';

  @override
  String partialSettlement(int count) {
    return 'Not fully loaded yet · $count holdings missing';
  }

  @override
  String get notifSystemOff => 'Notifications are off for this app';

  @override
  String get notifSystemOffHint =>
      'Turn them on for the settings below to work';

  @override
  String get notifOpenSettings => 'Open settings';

  @override
  String get notifPermissionTitle => 'Notification permission needed';

  @override
  String get notifPermissionBody =>
      'Turn on notifications for this app in your phone settings.';

  @override
  String get notifFrequencyLabel => 'Repeat';

  @override
  String get notifWeekdayLabel => 'Day';

  @override
  String get notifDayLabel => 'Date';

  @override
  String get notifTimeLabel => 'Time';

  @override
  String get notifEveryWeek => 'Weekly';

  @override
  String get notifEveryMonth => 'Monthly';

  @override
  String notifDayOfMonth(int day) {
    return 'Day $day';
  }

  @override
  String get notifDayLastDay => 'Last day';

  @override
  String get notifDayCapHint =>
      'In short months like February, it arrives on that month’s last day';

  @override
  String get notifMarketSection => 'Market close';

  @override
  String get notifMarketKr => 'Korea close';

  @override
  String get notifMarketUs => 'US close';

  @override
  String notifMarketSubToday(String time) {
    return 'Around $time · today\'s return';
  }

  @override
  String notifMarketSubOvernight(String time) {
    return 'Around $time · last night\'s return';
  }

  @override
  String get notifMarketKrStopped => 'Korea close alerts are off';

  @override
  String get notifMarketUsStopped => 'US close alerts are off';

  @override
  String get notifSettingsTitle => 'Notifications';

  @override
  String get notifMarketRow => 'Market close alerts';

  @override
  String get notifDriftRow => 'Tolerance alerts';

  @override
  String get notifDriftSection => 'Tolerance';

  @override
  String get notifDriftToggle => 'When out of tolerance';

  @override
  String get notifDriftSub => 'After the close, once when it first happens';

  @override
  String get notifDriftStopped => 'Tolerance alerts are off';

  @override
  String captureTruncated(int count) {
    return '…and $count more in the app';
  }

  @override
  String captureOthersSum(int count, String amount) {
    return '$count more, total $amount';
  }

  @override
  String get holdingsImportTitle => 'Import from screenshots';

  @override
  String get holdingsStep1 => '1 / 2 · Pick screenshots';

  @override
  String holdingsStep2(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '2 / 2 · $count screenshots',
      one: '2 / 2 · 1 screenshot',
    );
    return '$_temp0';
  }

  @override
  String get holdingsHowTitle => 'How to capture';

  @override
  String get holdingsHowBody =>
      'In your broker app, capture the positions screen that shows each symbol together with its number of shares. If you hold many stocks, scroll and take several screenshots, then pick them all at once. Stocks that appear twice are merged.';

  @override
  String get holdingsSupportNote =>
      'Reads US broker apps (English) and Korean broker apps. You\'ll see what was read before anything is added.';

  @override
  String get holdingsPrivacyNote =>
      'Screenshots are read on this phone and never sent anywhere.';

  @override
  String get pickScreenshots => 'Pick screenshots';

  @override
  String get pickScreenshotsDesc => 'Several at once';

  @override
  String holdingsReading(int done, int total) {
    return 'Reading $done / $total';
  }

  @override
  String get holdingsModelNotReady =>
      'Text reading isn\'t ready yet. Try again in a minute.';

  @override
  String get holdingsReadFailed =>
      'Couldn\'t read the screenshots. Please try again.';

  @override
  String get holdingsNoneFound =>
      'No holdings found. Make sure the screenshots show stock names and quantities.';

  @override
  String holdingsForeignSkipped(int count) {
    return 'Left out $count overseas holdings — they can\'t be imported yet.';
  }

  @override
  String holdingsNoQuantity(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Couldn\'t read $count screenshots that don\'t show quantities. Capture a screen that shows how many shares you hold.',
      one:
          'Couldn\'t read 1 screenshot that doesn\'t show quantities. Capture a screen that shows how many shares you hold.',
    );
    return '$_temp0';
  }

  @override
  String get issueNumbersUnchecked =>
      'There was nothing on screen to cross-check the quantity against. Please confirm it.';

  @override
  String holdingsSkippedShots(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skipped $count screenshots that aren\'t the balance screen.',
      one: 'Skipped 1 screenshot that isn\'t the balance screen.',
    );
    return '$_temp0';
  }

  @override
  String holdingsUnreadable(String names) {
    return 'Couldn\'t fully read: $names';
  }

  @override
  String get holdingsSummaryTitle => 'Found in screenshots';

  @override
  String holdingsSummaryCount(int count) {
    return '$count';
  }

  @override
  String holdingsSummaryLine(int add, int same, int diff) {
    return 'New $add · Match $same · Differs $diff';
  }

  @override
  String get holdingsNewSection => 'New holdings';

  @override
  String get holdingsCheckSection => 'Needs a look';

  @override
  String get holdingsExistingSection => 'Already in the app';

  @override
  String get holdingsBuyNote =>
      'Each holding you pick is recorded as one buy today at your average cost. Gains or losses so far all land in the current period.';

  @override
  String holdingsAvgLine(String price) {
    return 'Avg cost $price';
  }

  @override
  String get holdingsNoAvg =>
      'Average cost unreadable — recorded at today\'s price';

  @override
  String get historyHintTitle => 'Only one day of trades';

  @override
  String get historyHintBody =>
      'All gains and losses so far landed in this period. Enter your earlier trades to get past periods right.';

  @override
  String get holdingsExistingNote =>
      'Holdings already in the app are left as they are. If a count differs, check its transaction history.';

  @override
  String holdingsQtyLine(String qty, String value) {
    return '$qty sh · $value';
  }

  @override
  String holdingsQtyOnly(String qty) {
    return '$qty sh';
  }

  @override
  String get holdingsSameQty => 'Matches';

  @override
  String holdingsQtyDiff(String app, String broker) {
    return 'App $app · Broker $broker';
  }

  @override
  String get issueNumbersOff => 'Numbers may be misread. Check the count.';

  @override
  String issueNameGuessed(String name) {
    return 'Read as: $name';
  }

  @override
  String get issueNameAmbiguous => 'Several stocks match. Tap to choose.';

  @override
  String get issueNotFound => 'Not found. Please add it yourself.';

  @override
  String get issueNoPrice =>
      'Couldn\'t get a price. Check your connection and import again.';

  @override
  String get issueForeign => 'Overseas holdings aren\'t supported yet.';

  @override
  String get holdingsPickStock => 'Which stock is it?';

  @override
  String holdingsAddN(int count) {
    return 'Add $count holdings';
  }

  @override
  String get holdingsNothingToAdd => 'Nothing to add';

  @override
  String holdingsAdded(int count) {
    return 'Added $count holdings. Set their target weights next.';
  }

  @override
  String issueQtyConflict(String qtys) {
    return 'This stock appears with different counts ($qtys). Please check it yourself.';
  }

  @override
  String issuePriceOff(String shot, String live) {
    return 'Price differs from the screenshot ($shot vs $live now). It may be a different stock.';
  }

  @override
  String get issueSimilarNames =>
      'Similar names exist. Make sure it\'s the right one.';

  @override
  String get holdingsChooseOther => 'Choose another';

  @override
  String get holdingsInList => 'Already listed';

  @override
  String get holdingsCheckingPrices => 'Checking prices';

  @override
  String get holdingsPriceCheckFailed =>
      'Couldn\'t fetch prices, so holdings weren\'t cross-checked by price. Check stocks with similar names yourself.';

  @override
  String holdingsShotPrice(String price) {
    return 'Screenshot price $price';
  }

  @override
  String get holdingsNameUnknown => 'A holding with an unreadable name';

  @override
  String undoFromScan(int count, String when) {
    return 'Screenshot import · $count · $when';
  }

  @override
  String undoConfirmItemsScan(int count) {
    return '$count holdings created by this import will also be removed.';
  }

  @override
  String get portfolioSettings => 'Portfolio settings';

  @override
  String get exchangeRateAuto => 'Fetch automatically';

  @override
  String get totalsCurrency => 'Totals currency';

  @override
  String sharesCount(num count, String text) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$text shares',
      one: '$text share',
    );
    return '$_temp0';
  }

  @override
  String get dividendTitle => 'Dividends (est.)';

  @override
  String dividendLine(String date, String perShare, String shares) {
    return '$date · $perShare × $shares';
  }

  @override
  String dividendFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count holdings left out — no dividend data',
      one: '1 holding left out — no dividend data',
    );
    return '$_temp0';
  }

  @override
  String get dividendInfoTitle => 'About the dividend estimate';

  @override
  String get dividendInfoBody =>
      'Shares you held before each ex-dividend date, times the dividend per share.\n\n· Before tax. What reaches your account is less, and tax-advantaged accounts are taxed differently.\n· Counted by ex-dividend date. The payment usually arrives weeks later and can fall in the next period.\n· Dividend records come from public data and can be missing or late.\n· ETF distributions are counted as dividends.\n\nThis amount is not part of the return and gain shown above.';

  @override
  String get a11yDividendInfo => 'About the dividend estimate';

  @override
  String dividendGroupSub(int count, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments',
      one: '1 payment',
    );
    return '$_temp0 · avg $amount';
  }

  @override
  String get whatsNewDismiss => 'Dismiss';

  @override
  String get whatsNewLabel => 'New';

  @override
  String get whatsNewMarketAlerts => 'Market close & tolerance alerts';

  @override
  String get noticesCurrent => 'Your version';

  @override
  String get avgCalcTitle => 'Average Cost Calculator';

  @override
  String get avgCalcEntry => 'What if I buy more?';

  @override
  String get avgCalcFirstRunDesc => 'No holdings needed';

  @override
  String get avgCalcModeAverage => 'New average';

  @override
  String get avgCalcModeTarget => 'Target average';

  @override
  String get avgCalcPickTitle => 'Pick a holding';

  @override
  String get avgCalcPickDesc => 'Fills in its cost and shares';

  @override
  String get avgCalcNotListed => 'Not on the list?';

  @override
  String get avgCalcManual => 'Enter manually';

  @override
  String get avgCalcChangeItem => 'Change';

  @override
  String get avgCalcSwitchCurrency => 'Switch currency';

  @override
  String get avgCalcHolding => 'Current holding';

  @override
  String get avgCalcHoldingHint => 'Leave blank if new';

  @override
  String get avgCalcBuys => 'Additional buys';

  @override
  String get avgCalcBuyPrice => 'Buy price';

  @override
  String avgCalcBuyN(int n) {
    return 'Buy $n';
  }

  @override
  String avgCalcRemoveBuy(int n) {
    return 'Remove buy $n';
  }

  @override
  String get avgCalcAddBuy => 'Add another buy';

  @override
  String get avgCalcAmount => 'Amount';

  @override
  String get avgCalcTarget => 'Target';

  @override
  String get avgCalcDetails => 'Details';

  @override
  String get avgCalcFootnote => 'Fees and taxes are not included.';

  @override
  String get avgCalcNewAvg => 'New average';

  @override
  String get avgCalcBuyCost => 'Added cost';

  @override
  String get avgCalcReturn => 'Return';

  @override
  String avgCalcReturnNow(String pct) {
    return 'now $pct';
  }

  @override
  String avgCalcAvgOfBuys(int n) {
    return 'Average of $n buys';
  }

  @override
  String get avgCalcNeededQty => 'Shares needed';

  @override
  String get avgCalcNeededCost => 'Cost';

  @override
  String avgCalcIfBuyAt(String price) {
    return 'buying at $price';
  }

  @override
  String get avgCalcTotalQty => 'Total shares';

  @override
  String get avgCalcTotalCost => 'Total cost';

  @override
  String get avgCalcToBreakEven => 'To break even';

  @override
  String get avgCalcFromBuyPrice => 'from buy price';

  @override
  String get avgCalcFromLastBuy => 'from last buy';

  @override
  String get avgCalcExactQty => 'Exact shares';

  @override
  String avgCalcRoundedUp(String shares) {
    return 'rounded up to $shares';
  }

  @override
  String get avgCalcErrHalf => 'Enter both cost and shares';

  @override
  String get avgCalcHintEmpty => 'Results appear as you type';

  @override
  String get avgCalcErrNeedHolding => 'Enter your holding first';

  @override
  String get avgCalcErrTargetHigh => 'Target must be below average';

  @override
  String get avgCalcErrPriceHigh => 'Price must be below target';

  @override
  String get avgCalcRecord => 'Record this trade';

  @override
  String get avgCalcRecorded => 'Trade recorded';
}
