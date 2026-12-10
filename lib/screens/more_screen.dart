import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_info.dart';
import '../main.dart';
import '../l10n/app_localizations.dart';
import '../utils/elapsed.dart';
import '../services/consent_service.dart';
import '../services/market_close.dart';
import '../services/notification_service.dart';
import '../services/review_service.dart';
import '../services/storage_service.dart';
import '../theme/design_system.dart';
import '../widgets/app_logo.dart';
import '../widgets/brand_header.dart';
import '../widgets/disclaimer_dialog.dart';
import 'avg_cost_calculator_screen.dart';
import 'notices_screen.dart';
import 'notification_settings_screen.dart';

/// 더보기 탭 (v23a).
///
/// **값이 있는 설정은 현재 값을 오른쪽에 적는다.** 눌러야 확인되는 설정은
/// 목록으로 둘 이유가 없기 때문이다. 설명 문구는 값으로 대신할 수 있으면 넣지 않는다.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  bool _notifEnabled = false;
  String _notifFreq = 'weekly';
  int _notifDay = DateTime.monday;
  TimeOfDay _notifTime = const TimeOfDay(hour: 9, minute: 0);
  List<String> _settlementNotifs = const [];
  List<Market> _markets = const [];
  bool _driftOn = false;
  DateTime? _lastBackup;
  bool _backupLoaded = false;

  /// 광고 동의를 다시 고를 수 있는 사용자인가 (유럽권).
  ///
  /// 기본이 거짓이라, 알아내기 전이나 알아낼 수 없을 때는 줄이 안 보인다.
  /// 한국 사용자에게는 끝까지 거짓이다.
  bool _adConsentAvailable = false;

  @override
  void initState() {
    super.initState();
    _loadNotifState();
    // 이 탭은 앱을 켤 때 만들어진다 — 첫 실행 안내 · 알림의 「그만 받기」처럼
    // 이 화면 밖에서 바뀐 값도 따라가야 한다 (2026-12-10 사용자 지적)
    NotificationService.settingsChanged.addListener(_loadNotifState);
    _loadLastBackup();
    _loadAdConsentState();
  }

  @override
  void dispose() {
    NotificationService.settingsChanged.removeListener(_loadNotifState);
    super.dispose();
  }

  Future<void> _loadAdConsentState() async {
    final required = await ConsentService.isPrivacyOptionsRequired();
    if (!mounted) return;
    setState(() => _adConsentAvailable = required);
  }

  /// 광고 동의를 다시 고르는 창을 띄운다.
  ///
  /// 동의를 거부로 바꾸면 **다음에 켤 때부터** 광고가 사라진다. 이미 붙어
  /// 있는 배너까지 그 자리에서 걷어내지는 않으므로, 그 사실을 말해 준다.
  /// 아무 말이 없으면 「눌렀는데 그대로네」로 읽힌다.
  Future<void> _openAdConsent() async {
    final r = await ConsentService.showPrivacyOptions();
    if (!mounted) return;
    // 「아직 준비 중」과 「정말 실패」를 가른다 — 앞은 다시 누르면 되고,
    // 뒤는 다시 눌러도 안 된다. 같은 말을 하면 될 것도 포기하게 된다.
    final msg = switch (r) {
      ConsentFormResult.done => _isKo
          ? '저장했습니다. 앱을 다시 켜면 적용됩니다.'
          : 'Saved. Takes effect next time you open the app.',
      ConsentFormResult.notReady => _isKo
          ? '아직 준비 중입니다. 잠시 뒤 다시 눌러 주세요.'
          : 'Still loading. Please try again in a moment.',
      ConsentFormResult.failed =>
        _isKo ? '설정 창을 열지 못했습니다.' : 'Could not open the options.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _loadLastBackup() async {
    final at = await StorageService.lastBackupAt();
    if (!mounted) return;
    setState(() {
      _lastBackup = at;
      _backupLoaded = true;
    });
  }

  /// 마지막 백업이 30일보다 오래됐거나 아예 없으면 눈에 띄어야 한다
  bool get _backupStale => _backupLoaded && elapsedSince(_lastBackup).stale;

  /// 백업 행 오른쪽에 적을 값. 읽기 전에는 빈 문자열이라 아무것도 안 뜬다.
  String _backupSummary(AppLocalizations l10n) {
    if (!_backupLoaded) return '';
    final age = elapsedSince(_lastBackup);
    return switch (age.unit) {
      ElapsedUnit.never => l10n.backupNever,
      ElapsedUnit.today => l10n.backupToday,
      ElapsedUnit.yesterday => l10n.backupYesterday,
      ElapsedUnit.days => l10n.backupDaysAgo(age.count),
      ElapsedUnit.months => l10n.backupMonthsAgo(age.count),
      ElapsedUnit.years => l10n.backupYearsAgo(age.count),
    };
  }

  bool get _isKo => Localizations.localeOf(context).languageCode == 'ko';

  /// 몇 번째 읽기인가. 읽기가 겹치면 **마지막에 시작한 것만** 화면에 쓴다 —
  /// 먼저 시작한 읽기가 늦게 끝나 옛 값으로 덮지 않게.
  int _notifLoads = 0;

  /// 알림 상태는 SharedPreferences에 있어 목록에 값을 적으려면 미리 읽어야 한다
  Future<void> _loadNotifState() async {
    final load = ++_notifLoads;
    final enabled = await NotificationService.isEnabled();
    final freq = await NotificationService.getFrequency();
    final day = await NotificationService.getDay();
    final hour = await NotificationService.getHour();
    final minute = await NotificationService.getMinute();
    final types = <String>[];
    for (final t in NotificationService.settlementTypes) {
      if (await NotificationService.isSettlementEnabled(t)) types.add(t);
    }
    final markets = <Market>[
      for (final m in Market.values)
        if (await NotificationService.isMarketCloseEnabled(m)) m,
    ];
    final drift = await NotificationService.isDriftEnabled();
    if (!mounted || load != _notifLoads) return;
    setState(() {
      _markets = markets;
      _driftOn = drift;
      _notifEnabled = enabled;
      _notifFreq = freq;
      _notifDay = day;
      _notifTime = TimeOfDay(hour: hour, minute: minute);
      _settlementNotifs = types;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Consumer<PortfolioProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          backgroundColor: context.scaffoldBg,
          body: Column(
            children: [
              // 이 탭만 총자산 없이 제목 한 줄로 시작한다
              BrandHeader(title: l10n.tabMore),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [

                    // 포트폴리오가 있는 사람이 계산기를 언제든 여는 곳
                    // (2026-12-08). 종목 화면에서 열면 그 종목 숫자가 채워진다.
                    _group(context, _isKo ? '도구' : 'Tools', [
                      _row(
                        context,
                        label: l10n.avgCalcTitle,
                        value: '',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const AvgCostCalculatorScreen()),
                        ),
                      ),
                    ]),

                    _group(context, _isKo ? '표시' : 'Display', [
                      _row(
                        context,
                        label: l10n.language,
                        value: _isKo ? '한국어' : 'English',
                        onTap: _pickLanguage,
                      ),
                      _row(
                        context,
                        label: _isKo ? '오름·내림 색상' : 'Up / down colors',
                        value: context.watch<PnlColorNotifier>().scheme ==
                                PnlColorScheme.greenRed
                            ? (_isKo ? '+초록 / −빨강' : '+green / −red')
                            : (_isKo ? '+빨강 / −파랑' : '+red / −blue'),
                        onTap: _pickPnlScheme,
                      ),
                      _row(
                        context,
                        label: l10n.totalsCurrency,
                        value: context.watch<MainCurrencyNotifier>().currency ==
                                'KRW'
                            ? l10n.currencyKRW
                            : l10n.currencyUSD,
                        onTap: _pickCurrency,
                      ),
                    ]),

                    _group(context, _isKo ? '결산 · 알림' : 'Returns & alerts', [
                      // 행들이 같은 곳을 열지만 값은 각각 보여준다 —
                      // 목록에서 지금 어떻게 설정돼 있는지 보이는 게 요점이다.
                      // 장 마감 · 허용 편차가 위 — 알림 설정 화면과 같은 순서.
                      _row(
                        context,
                        label: l10n.notifMarketRow,
                        value: _marketSummary(),
                        onTap: _openNotifSettings,
                      ),
                      _row(
                        context,
                        label: l10n.notifDriftRow,
                        value: _driftOn
                            ? (_isKo ? '켜짐' : 'On')
                            : (_isKo ? '꺼짐' : 'Off'),
                        onTap: _openNotifSettings,
                      ),
                      _row(
                        context,
                        label: l10n.notifReminder,
                        value: _notifSummary(context, l10n),
                        onTap: _openNotifSettings,
                      ),
                      _row(
                        context,
                        label: l10n.settlementNotifHeader,
                        value: _settlementNotifSummary(l10n),
                        onTap: _openNotifSettings,
                      ),
                    ]),

                    _group(context, _isKo ? '데이터 · 앱' : 'Data & app', [
                      // 값 자리에 'JSON'을 적어봐야 아무도 궁금해하지 않는다.
                      // 정작 알아야 할 건 "마지막으로 언제 받아뒀나"다.
                      _row(
                        context,
                        label: l10n.backupData,
                        value: _backupSummary(l10n),
                        valueColor: _backupStale ? context.warningText : null,
                        onTap: _backup,
                      ),
                      _row(
                        context,
                        label: l10n.restoreData,
                        value: _isKo ? '파일에서' : 'From file',
                        onTap: _restore,
                      ),
                      // 판마다 바뀐 것 (2026-12-08). 원래 이 줄은 투자 유의
                      // 문구를 열었다 — 그 문구는 바로 아래 줄로 옮겼다.
                      _row(
                        context,
                        label: l10n.notice,
                        value: '',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const NoticesScreen()),
                        ),
                      ),
                      _row(
                        context,
                        label: l10n.disclaimerTitle,
                        value: '',
                        onTap: () => DisclaimerDialog.showAlways(context),
                      ),
                      // **광고를 띄우는 앱은 앱 안에서도 방침을 볼 수 있어야
                      // 한다.** Play Console에 주소를 넣는 것만으로는 모자란다.
                      _row(
                        context,
                        label: _isKo ? '개인정보처리방침' : 'Privacy policy',
                        value: '',
                        onTap: _openPrivacyPolicy,
                      ),
                      // **유럽 사용자만 보이는 줄이다.** 한 번 정한 광고 동의를
                      // 나중에 바꿀 통로가 없으면 그것만으로 정책 위반이다.
                      // 한국 사용자에게는 아예 안 보인다 — 뜻 없는 설정을
                      // 목록에 늘리지 않는다.
                      if (_adConsentAvailable)
                        _row(
                          context,
                          label: _isKo ? '광고 동의 설정' : 'Ad privacy options',
                          value: '',
                          onTap: _openAdConsent,
                        ),
                      // 플러터와 여러 꾸러미를 쓰므로 **고지 의무가 있다.**
                      // 지금까지 앱 어디에도 없었다.
                      _row(
                        context,
                        label: _isKo ? '오픈소스 라이선스' : 'Open source licenses',
                        value: '',
                        onTap: _openLicenses,
                      ),
                      // 만족한 사람이 **스스로** 별점을 남길 길. 별점 창은
                      // Google이 띄울지 정하고 횟수도 막지만, 이건 언제든 된다.
                      _row(
                        context,
                        label: _isKo ? '앱 평가하기' : 'Rate this app',
                        value: '',
                        onTap: _openStorePage,
                      ),
                      // 문의를 받을 때 제일 먼저 물어보게 되는 값이다.
                      _row(
                        context,
                        label: _isKo ? '앱 버전' : 'App version',
                        value: appVersionLabel,
                        onTap: null,
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── 값 요약 ──

  Future<void> _openNotifSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const NotificationSettingsScreen(),
      ),
    );
    _loadNotifState();
  }
  /// 목록에 적을 리밸런싱 알림 요약.
  ///
  /// 예전에는 `매주 월요일 오전 9시`를 문자열로 박아 뒀다. 이제 요일과 시간을
  /// 고를 수 있으므로, 박아 두면 **고른 값과 다른 값이 목록에 적힌다.**
  String _notifSummary(BuildContext context, dynamic l10n) {
    if (!_notifEnabled) return _isKo ? '꺼짐' : 'Off';
    final time = MaterialLocalizations.of(context).formatTimeOfDay(_notifTime);
    if (_notifFreq == 'weekly') {
      final d = DateTime(2026, 1, 4 + _notifDay.clamp(1, 7));
      final locale = Localizations.localeOf(context).toLanguageTag();
      final name = DateFormat.E(locale).format(d);
      return _isKo ? '매주 $name · $time' : '$name · $time';
    }
    final day = _notifDay.clamp(1, 28);
    return _isKo ? '매월 $day일 · $time' : 'Day $day · $time';
  }

  /// `국내 · 미국` / `국내` / `꺼짐`
  String _marketSummary() {
    if (_markets.isEmpty) return _isKo ? '꺼짐' : 'Off';
    return _markets
        .map((m) => switch (m) {
              Market.kr => _isKo ? '국내' : 'Korea',
              Market.us => _isKo ? '미국' : 'US',
            })
        .join(' · ');
  }

  String _settlementNotifSummary(dynamic l10n) {
    if (_settlementNotifs.isEmpty) return _isKo ? '꺼짐' : 'Off';
    // 넷을 다 나열하면 잘린다 — 전부 켜져 있으면 한 단어로 줄인다
    if (_settlementNotifs.length == 4) return _isKo ? '전체' : 'All';
    final names = {
      'weekly': l10n.settlementWeekly,
      'monthly': l10n.settlementMonthly,
      'quarterly': l10n.settlementQuarterly,
      'yearly': l10n.settlementYearly,
    };
    return _settlementNotifs.map((t) => names[t]).join(' · ');
  }

  // ── 목록 조각 ──

  Widget _group(BuildContext context, String label, List<Widget> rows) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 7),
            child: Text(
              label,
              style: TextStyle(
                  fontSize: DS.groupLabel,
                  fontWeight: FontWeight.w800,
                  color: context.sectionLabel),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: context.cardBg,
              borderRadius: BorderRadius.circular(DS.listCardRadius),
              border: Border.all(color: context.cardBorder),
            ),
            padding: const EdgeInsets.symmetric(horizontal: DS.cardPaddingH),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++)
                  DecoratedBox(
                    decoration: i == rows.length - 1
                        ? const BoxDecoration()
                        : BoxDecoration(
                            border: Border(
                                bottom: BorderSide(
                                    color: context.dividerColor))),
                    child: rows[i],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required String label,
    required String value,
    String? sub,
    Color? valueColor,

    /// 안 주면 눌리지 않는다 — 앱 버전처럼 **보여주기만 하는 줄**에 쓴다.
    /// 누를 수 없으면 화살표도 안 그린다.
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: sub == null ? DS.minTouch : 56,
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.textPrimary),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (sub != null)
                    Text(
                      sub,
                      style: TextStyle(
                          fontSize: DS.body,
                          fontWeight: FontWeight.w500,
                          color: context.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (value.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      fontSize: DS.returnPct,
                      fontWeight: FontWeight.w600,
                      color: valueColor ?? context.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(width: 2),
            // 못 누르는 줄에 화살표를 그리면 눌러 보고 나서야 안다.
            if (onTap != null)
              Icon(Icons.chevron_right, size: 18, color: context.textTertiary)
            else
              const SizedBox(width: 18),
          ],
        ),
      ),
    );
  }

  // ── 선택 시트 ──

  Future<void> _pickSheet({
    required String title,
    required List<({String label, bool selected, VoidCallback onTap})> options,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: context.scaffoldBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(DS.sheetRadius)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 10, 16, MediaQuery.of(sheetCtx).padding.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD6CFBC),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text(title,
                  style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: context.textPrimary)),
            ),
            Container(
              decoration: BoxDecoration(
                color: context.cardBg,
                borderRadius: BorderRadius.circular(DS.listCardRadius),
                border: Border.all(color: context.cardBorder),
              ),
              padding: const EdgeInsets.symmetric(horizontal: DS.cardPaddingH),
              child: Column(
                children: [
                  for (var i = 0; i < options.length; i++)
                    DecoratedBox(
                      decoration: i == options.length - 1
                          ? const BoxDecoration()
                          : BoxDecoration(
                              border: Border(
                                  bottom: BorderSide(
                                      color: context.dividerColor))),
                      child: InkWell(
                        onTap: () {
                          options[i].onTap();
                          Navigator.pop(sheetCtx);
                        },
                        child: SizedBox(
                          height: 48,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(options[i].label,
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: context.textPrimary)),
                              ),
                              if (options[i].selected)
                                Icon(Icons.check,
                                    size: 18, color: context.brand),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _pickLanguage() {
    final provider = context.read<LocaleProvider>();
    final code = provider.locale.languageCode;
    _pickSheet(
      title: context.l10n.language,
      options: [
        (
          label: '한국어',
          selected: code == 'ko',
          onTap: () => provider.setLocale(const Locale('ko')),
        ),
        (
          label: 'English',
          selected: code == 'en',
          onTap: () => provider.setLocale(const Locale('en')),
        ),
      ],
    );
  }

  void _pickPnlScheme() {
    final notifier = context.read<PnlColorNotifier>();
    _pickSheet(
      title: _isKo ? '오름·내림 색상' : 'Up / down colors',
      options: [
        (
          label: _isKo ? '+초록 / −빨강' : '+green / −red',
          selected: notifier.scheme == PnlColorScheme.greenRed,
          onTap: () => notifier.setScheme(PnlColorScheme.greenRed),
        ),
        (
          label: _isKo ? '+빨강 / −파랑' : '+red / −blue',
          selected: notifier.scheme == PnlColorScheme.redBlue,
          onTap: () => notifier.setScheme(PnlColorScheme.redBlue),
        ),
      ],
    );
  }

  void _pickCurrency() {
    final l10n = context.l10n;
    final notifier = context.read<MainCurrencyNotifier>();
    _pickSheet(
      title: l10n.totalsCurrency,
      options: [
        (
          label: l10n.currencyKRW,
          selected: notifier.currency == 'KRW',
          onTap: () => notifier.setCurrency('KRW'),
        ),
        (
          label: l10n.currencyUSD,
          selected: notifier.currency == 'USD',
          onTap: () => notifier.setCurrency('USD'),
        ),
      ],
    );
  }

  // ── 백업 · 복원 ──

  /// 오픈소스 라이선스 고지.
  ///
  /// [showLicensePage]를 그냥 부르면 **바탕이 앱과 다른 색으로 나온다.**
  /// 플러터가 만드는 화면이라 우리 `scaffoldBg`를 안 쓰고, 머티리얼이
  /// 씨앗 색에서 뽑아낸 옅은 초록빛 흰색이 깔린다. 앱 안에서 여기만
  /// 남의 화면처럼 보인다.
  ///
  /// 그래서 직접 밀면서 두 색을 **모두** 덮어쓴다 — 플러터 판에 따라
  /// `scaffoldBackgroundColor`를 보기도 하고 `colorScheme.surface`를
  /// 보기도 해서, 한쪽만 고치면 어느 판에서 다시 어긋난다.
  void _openLicenses() {
    final cream = context.scaffoldBg;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) {
        final base = Theme.of(ctx);
        return Theme(
          data: base.copyWith(
            // **[LicensePage]는 `cardColor`로 칠한다.** 플러터 소스에서
            // 확인했다(material/about.dart). `scaffoldBackgroundColor`나
            // `colorScheme.surface`를 아무리 바꿔도 안 먹었던 이유다 —
            // 머티리얼3에서 `cardColor`의 기본값이 씨앗 색에서 뽑은
            // 옅은 초록빛 흰색이라, 앱 안에서 여기만 남의 화면처럼 보였다.
            cardColor: cream,
            scaffoldBackgroundColor: cream,
            colorScheme: base.colorScheme.copyWith(surface: cream),
            // **글자도 앱과 맞춘다.** 플러터가 만드는 화면이라 제목과 앱
            // 이름이 머티리얼 기본 크기·굵기로 나온다 — 다른 화면은 굵게
            // 좁혀 쓰는데 여기만 헐렁해서 남의 화면처럼 보인다.
            appBarTheme: base.appBarTheme.copyWith(
              backgroundColor: context.appBarBg,
              foregroundColor: Colors.white,
              elevation: 0,
              titleTextStyle: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: Colors.white),
            ),
            textTheme: base.textTheme.copyWith(
              // 「Rebalancing」 — LicensePage가 앱 이름에 쓰는 자리
              headlineSmall: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: context.textPrimary),
              // 판 번호
              bodySmall: TextStyle(
                  fontSize: 12.5, color: context.textSecondary),
            ),
          ),
          child: LicensePage(
            // **앱 이름은 다른 화면과 같은 로고 잠금 구성으로 쓴다.**
            // 플러터 기본은 이름을 그냥 굵은 글자로 찍는데, 헤더·스플래시·
            // 온보딩이 모두 「마크 + REBALANCING」을 쓰므로 여기만 따로 논다.
            //
            // 그래서 이름 자리는 비우고 [applicationIcon]에 로고를 통째로
            // 넣는다. 크림 바탕이라 밝은 바탕용 색을 쓴다 — 기본 마크는
            // 조각 두 개가 크림과 같은 색이라 통째로 사라진다.
            applicationName: '',
            applicationVersion: appVersionLabel,
            applicationIcon: const Padding(
              padding: EdgeInsets.only(top: 8, bottom: 4),
              child: AppLogo(iconSize: 24, onLight: true),
            ),
          ),
        );
      },
    ));
  }

  /// 방침을 기기 브라우저로 연다.
  ///
  /// 앱 안에 글을 박아 두지 않는 이유는 **고칠 때마다 앱을 새로 내야 하기
  /// 때문이다.** 방침은 스토어 심사 중에도 고쳐야 할 수 있다.
  ///
  /// 못 열었을 때 조용히 넘어가면 안 된다 — 방침은 「볼 수 있어야」 의무를
  /// 다한 것이라, 주소를 글로 띄워 직접 칠 수 있게 남긴다.
  Future<void> _openPrivacyPolicy() async {
    final ok = await launchUrl(Uri.parse(privacyPolicyUrl),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_isKo
            ? '브라우저를 열지 못했습니다.\n$privacyPolicyUrl'
            : 'Could not open a browser.\n$privacyPolicyUrl'),
        duration: const Duration(seconds: 8),
      ));
    }
  }

  /// 스토어의 앱 페이지를 연다. 못 열면 말없이 넘어가지 않는다.
  Future<void> _openStorePage() async {
    final ok = await ReviewService.openStorePage();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_isKo
            ? '스토어를 열지 못했습니다. Play 스토어에서 Rebalancing을 검색해 주세요.'
            : 'Could not open the store. Search for Rebalancing on Google Play.'),
        duration: const Duration(seconds: 5),
      ));
    }
  }

  Future<void> _backup() async {
    final l10n = context.l10n;
    final portfolios = context.read<PortfolioProvider>().portfolios;
    try {
      if (await StorageService.exportPortfolios(portfolios)) {
        await _loadLastBackup(); // 방금 받아둔 게 목록에 바로 보여야 한다
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.backupFailed)));
    }
  }

  Future<void> _restore() async {
    final l10n = context.l10n;
    try {
      final portfolios = await StorageService.importPortfolios();
      if (portfolios == null || !mounted) return;

      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: context.cardBg,
          title: Text(l10n.restoreConfirmTitle),
          content: Text(l10n.restoreConfirmContent(portfolios.length)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n.cancel)),
            TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.confirm)),
          ],
        ),
      );
      if (ok != true || !mounted) return;

      await context.read<PortfolioProvider>().replaceAll(portfolios);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.restoreSuccess(portfolios.length))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.restoreFailed)));
    }
  }
}
