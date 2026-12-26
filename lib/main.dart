import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'models/portfolio.dart';
import 'services/storage_service.dart';
import 'services/api_service.dart';
import 'services/asset_backfill_service.dart';
import 'services/asset_history_service.dart';
import 'services/background_check.dart';
import 'services/settlement_service.dart';
import 'services/undo_service.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/stock_search_service.dart';
import 'services/consent_service.dart';
import 'services/full_screen_ads.dart';
import 'services/notification_service.dart';
import 'widgets/disclaimer_dialog.dart';
import 'widgets/whats_new_card.dart';
import 'widgets/notification_primer.dart';
import 'widgets/app_logo.dart';
import 'l10n/app_localizations.dart';

/// 검토용 빌드에서 접근성 트리를 항상 켤지.
///
/// `flutter build --dart-define=A11Y_ALWAYS=true` 로 만든 빌드에서만 참이다.
/// 스토어에 올리는 빌드에는 영향이 없다.
const bool _a11yAlways = bool.fromEnvironment('A11Y_ALWAYS');

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // **화면을 글자로 읽을 수 있게 한다 (검토용 빌드 전용).**
  //
  // Flutter는 캔버스에 직접 그리기 때문에, 접근성 트리가 없으면 `uiautomator`
  // 로 화면을 읽을 수 없다. 그래서 지금까지 에뮬레이터에서 무엇이 떠 있는지
  // 확인하려면 매번 화면을 캡처해서 눈으로 봐야 했다 — 느리고, 비싸고,
  // 전환 중에 찍히면 엉뚱한 걸 보게 된다.
  //
  // 이걸 켜 두면 화면의 글자와 좌표를 텍스트로 읽을 수 있어, 눌러야 할 것을
  // **좌표 계산 없이 이름으로** 찾고 화면이 바뀔 때까지 기다릴 수 있다.
  if (_a11yAlways) SemanticsBinding.instance.ensureSemantics();

  // **세로로 고정한다.** 가로로 돌리면 자산 탭 헤더가 화면을 다 먹고
  // `BOTTOM OVERFLOWED BY 69 PIXELS`와 함께 포트폴리오 목록이 사라진다.
  // 이 앱은 세로로 긴 목록을 훑는 도구라 가로 레이아웃을 따로 만들 이유가
  // 없다. 태블릿 대응을 하게 되면 그때 푼다.
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // **광고는 동의를 확인한 뒤에 시작한다.** 유럽에서는 동의 창을 먼저
  // 띄워야 하고, 그 전에 광고를 요청하면 그 자체가 위반이다. 한국처럼
  // 동의가 필요 없는 지역에서는 창 없이 곧바로 참이 되므로, 실제로
  // 늦어지는 건 Google에 한 번 물어보는 시간뿐이다.
  //
  // 기다리지 **않는다** — 앱 화면은 광고와 무관하게 바로 떠야 한다.
  unawaited(ConsentService.gather().then((_) {
    if (!ConsentService.canShowAds) return;
    MobileAds.instance.initialize();
    // 스플래시가 떠 있는 동안 앱 오프닝 광고를 미리 받는다 —
    // 켠 다음에 받기 시작하면 사용자가 이미 화면을 쓰는 중에 튀어나온다.
    FullScreenAds.preload();
  }));
  StockSearchService.initialize();
  NotificationService.initialize();
  // 결산 알림이 13시 고정으로 바뀌기 전에 다른 시각을 골라 둔 사람이 있다.
  // 예약은 예전 시각 그대로 남으므로 여기서 한 번 옮긴다.
  unawaited(NotificationService.rescheduleSettlementsAtFixedHour());
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PortfolioProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => PnlColorNotifier()),
        ChangeNotifierProvider(create: (_) => MainCurrencyNotifier()),
        ChangeNotifierProvider(create: (_) => PortfolioSortNotifier()),
      ],
      // **화면에 손이 닿으면 앱 오프닝 광고를 접는다.**
      //
      // 켜자마자 뜨는 광고와, 뭔가 누르는 도중에 튀어나오는 광고는 전혀
      // 다른 것이다. 뒤엣것은 하던 일을 끊는다. 광고를 기다리는 동안
      // 사용자가 먼저 움직이면 그걸로 끝낸다.
      child: Listener(
        onPointerDown: (_) => FullScreenAds.noteUserTouch(),
        child: const RebalancingApp(),
      ),
    ),
  );
}

// ── 언어 관리 ──

class LocaleProvider extends ChangeNotifier {
  Locale _locale = const Locale('ko');
  Locale get locale => _locale;

  LocaleProvider() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('locale');
    if (saved != null) {
      // 저장된 값 있으면 그대로 사용
      _locale = Locale(saved);
    } else {
      // 첫 실행: 기기 언어가 한국어면 한국어, 아니면 영어
      final deviceLang = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      _locale = Locale(deviceLang == 'ko' ? 'ko' : 'en');
    }
    notifyListeners();
  }

  Future<void> setLocale(Locale locale) async {
    _locale = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('locale', locale.languageCode);
    notifyListeners();
    // 폰 설정에 보이는 알림 종류 이름도 같은 말로
    unawaited(NotificationService.localizeChannels(prefs));
  }
}

// ── l10n 편의 Extension ──

extension L10nExt on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

// ── 오름·내림 색상 관리 ──
//
// 손익뿐 아니라 **매수·매도 배지와 현금 드나듦**도 이 색을 따른다.
// 국내 HTS에서 매수 호가는 빨강, 상승도 빨강이다 — 따로 배운 두 관습이
// 아니라 하나다. 그래서 설정 하나로 같이 움직여야 사용자의 머릿속과 맞는다.
//
// 예전에는 기본 스킴에서만 우연히 같았고 설정을 바꾸면 손익만 뒤집혔다.

enum PnlColorScheme { greenRed, redBlue }

class PnlColorNotifier extends ChangeNotifier {
  PnlColorScheme _scheme = PnlColorScheme.greenRed;
  PnlColorScheme get scheme => _scheme;

  PnlColorNotifier() { _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString('pnlColorScheme') == 'redBlue') {
      _scheme = PnlColorScheme.redBlue;
      notifyListeners();
    }
  }

  Future<void> setScheme(PnlColorScheme scheme) async {
    _scheme = scheme;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pnlColorScheme', scheme == PnlColorScheme.redBlue ? 'redBlue' : 'greenRed');
    notifyListeners();
  }

  /// 스킴별 색 — 설정 화면 미리보기도 이 값을 쓴다(정의는 여기 한 곳).
  static Color positiveOf(PnlColorScheme s) => s == PnlColorScheme.redBlue
      ? const Color(0xFFB85127)
      : const Color(0xFF0E7A52);

  static Color negativeOf(PnlColorScheme s) => s == PnlColorScheme.redBlue
      ? const Color(0xFF2A5C8A)
      : const Color(0xFFB85127);

  Color get positiveColor => positiveOf(_scheme);
  Color get negativeColor => negativeOf(_scheme);

  // ── 딥그린 헤더 위에서 쓰는 손익색 ──
  // 위 값들은 밝은 배경 기준이라 딥그린(#0E4F49) 위에서는 대비가 나온다.
  // 같은 색상 계열을 명도만 올려 대응시킨다.

  Color get onBrandPositive => _scheme == PnlColorScheme.redBlue
      ? const Color(0xFFE88C6A)
      : const Color(0xFF8FE7B0);

  Color get onBrandNegative => _scheme == PnlColorScheme.redBlue
      ? const Color(0xFF7FB5E0)
      : const Color(0xFFE88C6A);
}

// ── 메인페이지 기준 통화 관리 ──

/// 자산 탭에서 포트폴리오를 어떤 순서로 보일지 (시안 v16c).
///
/// `manual`은 사용자가 직접 끌어다 놓은 순서다. 금액이 바뀌어도 그대로 둔다 —
/// 정렬 규칙을 골라 두면 자리가 계속 움직여서 어느 포트가 어디 있는지
/// 외울 수가 없다. 그걸 원하지 않는 사람을 위해 직접 배치를 한 축으로 뒀다.
enum PortfolioSort { manual, value, returnRate }

class PortfolioSortNotifier extends ChangeNotifier {
  static const _key = 'portfolio_sort';
  PortfolioSort _sort = PortfolioSort.manual;
  PortfolioSort get sort => _sort;

  PortfolioSortNotifier() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    _sort = PortfolioSort.values.firstWhere((e) => e.name == saved,
        orElse: () => PortfolioSort.manual);
    notifyListeners();
  }

  Future<void> setSort(PortfolioSort s) async {
    _sort = s;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, s.name);
  }
}

class MainCurrencyNotifier extends ChangeNotifier {
  static const _key = 'main_currency';
  String _currency = 'KRW';
  String get currency => _currency;

  MainCurrencyNotifier() { _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _currency = prefs.getString(_key) ?? defaultFor(
        WidgetsBinding.instance.platformDispatcher.locale.languageCode);
    notifyListeners();
  }

  /// 고른 적이 없을 때의 기본값. **기기 언어가 한국어가 아니면 달러.**
  ///
  /// 예전에는 누구나 원화였다. 미국 사용자가 달러 계좌를 만들어도 홈 합계는
  /// ₩로 나와, 처음 보는 숫자부터 낯설었다. 언어를 고르는 규칙
  /// (`LocaleProvider` — 한국어 기기만 한국어)과 같은 기준을 쓴다.
  ///
  /// 저장하지 않는다. 한 번이라도 고르면 그 값이 이긴다.
  static String defaultFor(String languageCode) =>
      languageCode == 'ko' ? 'KRW' : 'USD';

  Future<void> setCurrency(String c) async {
    _currency = c;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, c);
  }
}

// ── 앱 색상 확장 ──
// 라이트 전용. 다크 모드는 제공하지 않는다.

/// 종목을 화면에 낼 때 쓰는 이름.
extension PortfolioItemDisplay on PortfolioItem {
  /// 예수금 종목은 **저장된 이름 대신 지금 언어의 라벨**을 쓴다.
  ///
  /// 예전 버전이 `현금`이라는 이름으로 만들어 둔 것이 남아 있고, 이름은
  /// 저장된 값이라 언어를 바꿔도 안 따라온다. 예수금은 사용자가 지은
  /// 이름이 아니라 앱이 붙인 말이므로 라벨로 취급하는 게 맞다.
  String displayName(BuildContext context) =>
      isCash ? context.l10n.cash : name;
}

extension AppColors on BuildContext {
  // ── 배경 · 표면 ──
  Color get scaffoldBg => const Color(0xFFFBF8F1);   // 크림 배경
  Color get cardBg => Colors.white;
  Color get rowBg => const Color(0xFFF7F3EA);
  Color get fieldFill => const Color(0xFFF7F3EA);
  Color get infoBoxBg => const Color(0xFFF7F3EA);
  Color get subtleFill => const Color(0xFFF7F3EA);
  Color get trackBg => const Color(0xFFF2EDE1);      // 진행 막대 트랙 · 세그먼트
  Color get disabledFill => const Color(0xFFEFEADC);

  // ── 텍스트 ──
  Color get textPrimary => const Color(0xFF16130F);
  Color get textStrong => const Color(0xFF4A443B);   // 표 라벨 등 강한 보조
  Color get textSecondary => const Color(0xFF726B5F);
  Color get textTertiary => const Color(0xFF8A8478); // 기여도 · 부가 수치
  Color get textHint => const Color(0xFFA39B8C);
  Color get textDisabled => const Color(0xFFC3BCAC); // 비활성 · 미래 기간
  Color get sectionLabel => const Color(0xFF8A8478);

  // ── 선 ──
  Color get dividerColor => const Color(0xFFEFEADC); // 카드 안 행 구분선
  Color get borderColor => const Color(0xFFE4DECF);  // 카드 밖 경계
  Color get cardBorder => const Color(0xFFE4DECF);   // 카드 테두리 (크림 배경 대비 보강)

  // ── 브랜드 (딥 그린) ──
  Color get brand => const Color(0xFF0E4F49);        // AppBar · CTA · 선택
  Color get appBarBg => const Color(0xFF0E4F49);
  Color get brandOnLight => const Color(0xFF3D5C58); // 밝은 배경 위 브랜드 텍스트
  Color get brandTint => const Color(0xFFE6EEEC);    // 브랜드 옅은 배경

  /// 편차 막대에서 **허용 편차 안**인 구간.
  ///
  /// 트랙 배경(trackBg)과 같은 색을 쓰면 모두 정상일 때 막대가 통째로 비어
  /// 보인다 — 종목이 몇 개인지도, 무엇을 보라는 건지도 알 수 없다.
  /// 경고색·브랜드색을 이기지 않으면서 「점검했고 괜찮다」로 읽히는 톤.
  Color get weightOkFill => const Color(0xFFA9C7BF);

  /// 편차 막대에서 **묶음은 허용 안인데 묶음 안 종목이 벗어난** 구간.
  /// 넘친 색([warningText])보다 옅어야 「묶음은 괜찮다」가 함께 읽힌다.
  Color get innerDriftFill => const Color(0xFFD9A066);
  Color get onBrandAccent => const Color(0xFF8FE7B0); // 딥그린 위 강조 숫자
  Color get onBrandSecondary => Colors.white.withValues(alpha: 0.72);
  Color get onBrandWarning => const Color(0xFFF2C36B);
  Color get highlightBg => const Color(0xFFE6EEEC);
  Color get highlightText => const Color(0xFF3D5C58);

  // ── 손익 배지 배경 (색 자체는 PnlColorNotifier를 통과시킬 것) ──
  Color get pnlUpTint => const Color(0xFFE6EEEC);
  Color get pnlDownTint => const Color(0xFFF7E4DA);

  // ── 주의 · 진행중 ──
  Color get warningBg => const Color(0xFFF5EEDF);
  Color get warningText => const Color(0xFF9C4A16);

  // 액션 카드 안쪽 글자 — 배경(warningBg · brandTint) 위에서 읽히도록
  // 시안이 따로 잡아 둔 값이다. textPrimary/textSecondary보다 배경에 가깝다.
  Color get onWarningTitle => const Color(0xFF4A3512);
  Color get onWarningBody => const Color(0xFF7A5F22);
  Color get onTintTitle => const Color(0xFF123D39);
  Color get onTintBody => const Color(0xFF3D5C58);
  Color get progressAccent => const Color(0xFFC08A3E); // 진행 중 기간 점 · 테두리
  /// 파괴적 액션 (앱 종료 · 삭제) 버튼 채움
  /// **손익 색이다. 다른 뜻에 쓰지 말 것.**
  ///
  /// 이 값은 기본 스킴에서 하락색이고, 사용자가 「+빨강 / −파랑」으로
  /// 바꾸면 **상승색**이 된다. 그래서 이 색으로 삭제·오류·편차를 칠하면
  /// 설정 한 번에 그 뜻들이 전부 반대 색이 된다. 실제로 그랬다.
  ///
  ///   편차가 넘쳤다        → [warningText] 앰버 (막대도 같은 색을 쓴다)
  ///   삭제·오류           → [destructive]
  ///   매수·매도           → [PnlColorNotifier]의 상승·하락색
  Color get danger => const Color(0xFFB85127);

  /// 되돌릴 수 없는 것과 잘못된 것 — 삭제·입력 오류·저장 실패.
  ///
  /// 손익 하락색(#B85127)과 **명도로 1.65:1** 벌어져 있어 나란히 놓여도
  /// 다른 색으로 읽힌다. 색만으로 구분하지 않으므로 색맹에게도 통한다.
  Color get destructive => const Color(0xFF9B1C1C);

  // ── 시장 칩 ──
  Color get chipKrText => const Color(0xFF1E4E6B);
  Color get chipKrBg => const Color(0xFFDCE9F0);
  Color get chipUsText => const Color(0xFF4C2A72);
  Color get chipUsBg => const Color(0xFFEBE4F3);
  Color get chipCashText => const Color(0xFF3F5218);
  Color get chipCashBg => const Color(0xFFE9EFDC);

  // ── 결산 차트 ──
  Color get barSettled => const Color(0xFFBFE3CF);    // 확정 기간
  Color get barSelected => const Color(0xFF0E4F49);   // 선택된 기간
  Color get barNegative => const Color(0xFFEED4C6);   // 손실 기간
  Color get barInProgress => const Color(0xFFA9CBBB); // 진행 중 (점선 테두리)
  Color get chartBaseline => const Color(0xFFE4DECF);
}

// ── 앱 ──

class RebalancingApp extends StatelessWidget {
  const RebalancingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<LocaleProvider>(
      builder: (context, localeProvider, _) {
        return MaterialApp(
          title: 'Rebalancing',
          debugShowCheckedModeBanner: false,
          locale: localeProvider.locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('ko'),
            Locale('en'),
          ],
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0E4F49),
              brightness: Brightness.light,
            ),
            scaffoldBackgroundColor: const Color(0xFFFBF8F1),
            fontFamily: 'Pretendard',
            useMaterial3: true,
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF0E4F49),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            cardTheme: const CardThemeData(
              color: Colors.white,
              elevation: 0,
              shadowColor: Color(0x0D16130F),
            ),
            dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
            dividerTheme: const DividerThemeData(color: Color(0xFFEFEADC)),
            switchTheme: SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? Colors.white
                      : const Color(0xFFFBF8F1)),
              trackColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? const Color(0xFF0E4F49)
                      : const Color(0xFFEFEADC)),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF0E4F49)),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: const Color(0xFFF7F3EA),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFE4DECF)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFE4DECF)),
              ),
              hintStyle: const TextStyle(color: Color(0xFFA39B8C)),
            ),
          ),
          // **넓은 화면에서는 폭을 묶는다.**
          //
          // 태블릿(800dp)에서 그대로 늘리면 목록 한 줄이 화면을 가로질러,
          // 왼쪽 끝 종목명과 오른쪽 끝 금액 사이가 텅 빈다. 눈이 한 줄을
          // 따라가느라 읽기가 더 어려워진다 — 넓어서 좋을 게 없는 화면이다.
          //
          // 이 앱은 세로로 긴 목록을 훑는 도구다. 폰에서 잘 읽히는 폭
          // (560dp)을 넘지 않게 가운데로 모으고, 남는 자리는 배경으로 둔다.
          // 폰에서는 화면이 이보다 좁아 아무것도 달라지지 않는다.
          builder: (context, child) {
            if (child == null) return const SizedBox.shrink();
            return ColoredBox(
              color: const Color(0xFFFBF8F1),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: child,
                ),
              ),
            );
          },
          home: const _AppEntryPoint(),
        );
      },
    );
  }
}

// ── 첫 실행 처리 ──

class _AppEntryPoint extends StatefulWidget {
  const _AppEntryPoint();
  @override
  State<_AppEntryPoint> createState() => _AppEntryPointState();
}

class _AppEntryPointState extends State<_AppEntryPoint> {
  bool _timerDone = false;
  bool? _onboardingDone; // null = 아직 로딩 중

  @override
  void initState() {
    super.initState();
    // 스플래시는 1.4초. 그 사이 광고가 다 안 왔으면 **2초까지만 더** 기다린다 —
    // 그 안에 오면 스플래시에서 바로 이어지고, 안 오면 그냥 앱을 연다.
    // 광고를 기다리느라 앱이 안 열리는 게 광고가 안 뜨는 것보다 나쁘다.
    Future.delayed(const Duration(milliseconds: 1400), () async {
      if (!mounted) return;
      if (!FullScreenAds.isReady) {
        // 100ms마다 왔는지 본다 — 오자마자 이어지게
        for (var i = 0; i < 20; i++) {
          await Future.delayed(const Duration(milliseconds: 100));
          if (FullScreenAds.isReady || !mounted) break;
        }
      }
      if (!mounted) return;
      setState(() => _timerDone = true);
    });
    _checkOnboarding();
  }

  bool _promptsDone = false;

  /// 첫 실행에 물어볼 것들. 순서가 있다 — 면책 고지를 먼저 받고 알림을 묻는다.
  ///
  /// 알림 권한은 **여기서 한 번** 묻는다. 예전에는 안 묻고 기본값만 켜 뒀는데,
  /// 그러면 설정 화면은 켜져 있다고 하면서 알림은 한 번도 오지 않는다.
  /// 껐다 다시 켜야 시스템이 물어보는 게 유일한 방법이었다.
  Future<void> _firstRunPrompts() async {
    if (_promptsDone) return;
    _promptsDone = true;
    if (!mounted) return;
    await DisclaimerDialog.showIfNeeded(context);

    // **시스템 알림 창을 띄우기 전에 무엇을 보낼지 먼저 말한다.**
    //
    // 안드로이드는 그 창을 사실상 한 번만 띄워 준다. 처음 켠 사람은 무엇에
    // 대한 것인지 모르는 채로 받게 되고, 많은 사람이 반사적으로 거부한다.
    // 한 번 거부당하면 나중에 켜고 싶어져도 요청이 안 먹는다.
    //
    // 「나중에」를 고르면 **요청하지 않는다** — 시스템의 한 번을 아껴 두고,
    // 더보기에서 알림을 켤 때 그 창이 제대로 뜬다.
    if (!mounted) return;
    if (await NotificationPrimer.askFirst(context)) {
      await NotificationService.setUpOnFirstRun();
      // 장 마감 · 허용 편차를 허용과 함께 켰다 — 작업을 잡는다
      unawaited(BackgroundCheck.sync());
    }

    // **깔고 처음 여는 날은 앱 오프닝 광고를 띄우지 않는다.**
    //
    // 온보딩을 넘기고, 면책 고지에 동의하고, 알림까지 정하고 나서 이제야
    // 앱을 둘러보려는 참이다. 그 자리에서 전면 광고가 뜨면 지금까지 쌓은
    // 인상이 한 번에 뒤집힌다 — 첫인상은 두 번 만들 수 없다.
    //
    // 다음 실행부터는 평소대로 띄운다. 하루치 노출을 잃는 대신, 그날 앱을
    // 지울 사람을 남긴다.
    final prefs = await SharedPreferences.getInstance();
    final opened = prefs.getBool(_keyOpenedBefore) ?? false;
    await prefs.setBool(_keyOpenedBefore, true);
    if (!opened) return;

    // **앞으로 돌아올 때도 띄운다.**
    //
    // 켤 때만 보면 앱 오프닝 광고는 사실상 안 나간다 — 동의 확인과 광고
    // 요청에 망 왕복이 두 번 드는데, 확인하는 시점은 첫 프레임 직후다.
    // 그때 광고가 아직 안 와 있고, 그러면 다시 안 본다.
    //
    // 잠깐 나갔다 오는 것(증권사 앱에서 주문 내고 돌아오기)에는 안 뜬다 —
    // [FullScreenAds.awayEnough] 참고.
    FullScreenAds.armForegroundShows();

    // **짧게 기다렸다 띄운다.** 여기서 한 번만 보고 말면 사실상 한 번도
    // 안 뜬다 — 이 시점에는 동의 확인도 광고 요청도 아직 안 끝나 있다.
    // 끝까지 기다리지는 않는다 (FullScreenAds._grace).
    unawaited(FullScreenAds.showWhenReady());
  }

  /// 이 기기에서 앱을 한 번이라도 끝까지 열어 봤는가.
  ///
  /// 첫 실행에만 앱 오프닝 광고를 건너뛰는 데 쓴다. 온보딩 완료 플래그로
  /// 대신할 수 없다 — 온보딩을 건너뛴 사람도 **그날이 첫날인 건 같다.**
  static const _keyOpenedBefore = 'opened_before';

  Future<void> _checkOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool('onboarding_done') ?? false;
    // 새로 깐 기기에는 「새 기능」 카드를 띄우지 않는다 — 처음 쓰는
    // 사람에게는 전부 새 기능이다. 자산 화면이 그려지기 **전에** 적어 둔다.
    await WhatsNew.markIfFreshInstall(prefs, onboardingDone: done);
    // 장 마감 · 허용 편차 알림의 기본값(한 번만). 업데이트로 켜졌으면 작업을
    // 잡는다 — 포트를 불러온 뒤의 맞추기가 이보다 먼저 끝났을 수 있다.
    if (await NotificationService.applyAlertDefaults(prefs,
        onboardingDone: done)) {
      unawaited(BackgroundCheck.sync());
    }
    if (mounted) setState(() => _onboardingDone = done);
  }

  @override
  Widget build(BuildContext context) {
    final loaded = context.watch<PortfolioProvider>().loaded;

    if (!_timerDone || !loaded || _onboardingDone == null) {
      // **네이티브 스플래시와 같은 딥그린이어야 한다.** 여기만 다른 색이면
      // 앱을 켤 때 한 번 번쩍인다.
      return const Scaffold(
        backgroundColor: Color(0xFF0E4F49),
        body: Center(child: AppLogo(iconSize: 38)),
      );
    }

    if (!_onboardingDone!) {
      return OnboardingScreen(
        onComplete: () => setState(() => _onboardingDone = true),
      );
    }

    // 첫 전환 시 공지사항 팝업 → 그다음 알림 권한
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstRunPrompts());

    return const MainShell();
  }
}

// ── 포트폴리오 Provider ──

class PortfolioProvider extends ChangeNotifier {
  List<Portfolio> _portfolios = [];
  bool _loaded = false;

  bool _refreshing = false;

  List<Portfolio> get portfolios => _portfolios;
  bool get loaded => _loaded;

  /// 시세 갱신 중 여부. 자산 탭과 리밸런싱 탭이 같은 상태를 본다.
  bool get refreshing => _refreshing;

  bool _backfilling = false;

  /// 자산 추이의 빈 날을 메우는 중인가. 화면은 이걸 보고 `업데이트 중`을 띄운다.
  bool get backfilling => _backfilling;

  /// 메우기가 끝날 때마다 오르는 번호. 화면이 기록을 다시 읽는 신호다.
  int _historySeq = 0;
  int get historySeq => _historySeq;

  int _lastFailed = 0;
  int _lastTried = 0;

  /// 마지막 갱신에서 시세를 못 받은 종목 수.
  ///
  /// 실패해도 마지막 값을 유지하므로 화면의 숫자는 그대로 보인다.
  /// 그래서 **실패했다는 사실을 따로 알리지 않으면** 사용자는 낡은 시세를
  /// 최신인 줄 알고 판단한다. 돈이 걸린 화면에서 그건 그냥 거짓말이다.
  int get lastRefreshFailed => _lastFailed;

  /// 마지막 갱신에서 시도한 종목 수. 0이면 아직 갱신한 적이 없다.
  int get lastRefreshTried => _lastTried;

  /// 이보다 오래된 시세는 새로 받는다.
  static const staleAfter = Duration(minutes: 5);

  /// 시세를 새로 받아야 하는가 — [staleAfter]보다 오래 안 받은 포트가 있으면.
  ///
  /// **받는 중이면 아니다.** 알림을 눌러 앱을 켜면 셸과 자산 탭이 둘 다
  /// 부른다. 둘째가 또 받으려 들면 [refreshAll]은 그냥 돌아오고, 자산 탭은
  /// 지난 갱신의 숫자로 「0종목 업데이트」 같은 엉뚱한 줄을 하나 더 띄운다.
  bool needsRefresh([DateTime? now]) {
    if (_refreshing || _portfolios.isEmpty) return false;
    return _portfolios.any((p) => isStale(p, now));
  }

  /// 이 포트의 시세를 새로 받으러 갈 때가 됐나.
  ///
  /// 받은 때와 **받으러 간 때** 중 늦은 쪽부터 [staleAfter]. 받은 때만 보면
  /// 인터넷이 없는 동안 화면을 열 때마다 다시 받으러 간다.
  bool isStale(Portfolio p, [DateTime? now]) {
    final got = p.lastUpdated ?? 0, went = _wentAt[p.id] ?? 0;
    final at = got > went ? got : went;
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return at == 0 || t - at > staleAfter.inMilliseconds;
  }

  /// 포트마다 시세를 마지막으로 받으러 간 때. 메모리에만 둔다.
  final Map<String, int> _wentAt = {};

  /// 시세를 받으러 갔다 왔다. **하나라도 받았을 때만** 시세 시각을 지금으로 적는다.
  ///
  /// 화면은 [Portfolio.lastUpdated]를 「12.23 13:47 시세로 계산했습니다」로 적는다.
  /// 못 받았을 때도 적었더니 인터넷이 끊긴 채 열면 지난주 시세가 방금 것으로
  /// 보였다 — 그 숫자를 보고 주문을 낸다. 받을 종목이 없는 포트([tried] 0)는
  /// 지금이 맞다.
  void markFetched(Portfolio pf, {required int tried, required int ok}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _wentAt[pf.id] = now;
    if (tried == 0 || ok > 0) pf.lastUpdated = now;
  }

  /// 자동 설정된 환율·주가를 모두 갱신하고, 끝나면 총자산을 하루 한 점 기록한다.
  ///
  /// 두 탭이 같은 동작을 하므로 화면이 아니라 여기에 둔다.
  /// 실패한 종목은 건너뛰고 마지막 값을 유지한다 — 화면의 숫자를 비우지 않는다.
  Future<void> refreshAll() async {
    if (_refreshing) return;
    _refreshing = true;
    notifyListeners();

    var failed = 0;
    var tried = 0;

    double? cachedRate;
    for (final pf in List<Portfolio>.from(_portfolios)) {
      var pfTried = 0, pfOk = 0;
      if (pf.exchangeAuto) {
        cachedRate ??= await ApiService.fetchExchangeRate()
            .then((r) => r.ok ? r.data : null);
        if (cachedRate != null) {
          await updateSettings(pf.id, exchangeRate: cachedRate);
        }
      }
      {
        final targets = pf.items
            .where((i) => !i.isCash && i.ticker.isNotEmpty)
            .toList();
        tried += targets.length;
        pfTried = targets.length;

        // 종목마다 순서대로 기다리면 **종목 수만큼 왕복이 쌓인다** —
        // 10종목이면 앱을 켤 때마다 그 시간을 전부 기다린다.
        //
        // 그렇다고 전부 한꺼번에 던지지는 않는다. 이 코드는 앱을 열 때마다
        // 도는데, 한도에 걸려 몇 종목이 실패하면 사용자가 매번
        // `2종목 시세를 못 받았습니다`를 보게 된다. 4개씩 나눠 받는다 —
        // 직렬보다 4배 빠르면서 한 번에 던지는 요청은 4개를 넘지 않는다.
        const lanes = 4;
        final fetched = <({PortfolioItem item, ApiResult<StockPriceData> r})>[];
        for (var i = 0; i < targets.length; i += lanes) {
          final chunk = targets.skip(i).take(lanes);
          fetched.addAll(await Future.wait(chunk.map((item) async =>
              (item: item, r: await ApiService.fetchStockPrice(
                  item.ticker, item.market)))));
        }

        // 받아온 값은 **메모리에만** 반영한다. 종목마다 저장하면 열두 종목이면
        // 파일을 열두 번 쓰고 화면을 열두 번 다시 그린다. 저장은 마지막에 한 번.
        for (final f in fetched) {
          if (f.r.ok && f.r.data != null) {
            pfOk++;
            final idx = pf.items.indexWhere((i) => i.id == f.item.id);
            if (idx != -1) {
              pf.items[idx] = pf.items[idx].copyWith(
                currentPrice: f.r.data!.currentPrice,
                previousClose: f.r.data!.previousClose,
              );
            }
          } else {
            failed++;
          }
        }
      }
      markFetched(pf, tried: pfTried, ok: pfOk);
    }
    // 시세만 바뀌었다 — 결산 캐시는 그대로 둔다
    await _save(settlementAffected: false);

    _lastFailed = failed;
    _lastTried = tried;

    await _recordTotalAssets();

    _refreshing = false;
    notifyListeners();

    // 안 켠 날의 자산도 채운다. 기다리지 않는다 — 시세는 이미 화면에 있고,
    // 추이는 채워지는 대로 다시 그리면 된다.
    unawaited(_backfillHistory());

    // 받는 사이 복원으로 포트가 통째로 바뀌었다 — 방금 받은 것은 옛 포트다.
    if (_refreshAgain) {
      _refreshAgain = false;
      unawaited(refreshAll());
    }
  }

  /// 받는 중에 포트가 통째로 바뀌면([replaceAll]) 끝난 뒤 한 번 더 받는다.
  ///
  /// 앱으로 돌아오면 시세를 받는다(2026-12-10). 백업을 복원할 때는 파일을
  /// 고르고 앱으로 돌아오는 순간 그 새로고침이 먼저 시작되고, 복원은 확인을
  /// 누른 뒤에 들어온다. 그대로 두면 복원한 포트는 백업할 때의 가격으로 남는다
  /// — 결산이 그 가격을 진행 중인 기간의 끝값으로 써서 부호까지 뒤집힌다.
  bool _refreshAgain = false;

  /// 앱을 켜지 않은 날의 자산을 거래 내역 + 과거 종가로 계산해 채운다.
  ///
  /// 기록만 쌓는 방식은 선을 **접속 기록**으로 만든다. 며칠 쉬면 그 사이가
  /// 통째로 비고, 앱 구조를 모르는 사람에게는 데이터가 사라진 것으로 보인다.
  Future<void> _backfillHistory() async {
    if (_backfilling) return;
    final pending = await AssetBackfillService.pendingRange(_portfolios);
    if (pending == null) return;

    _backfilling = true;
    notifyListeners();
    try {
      final filled = await AssetBackfillService.run(_portfolios);
      if (filled > 0) _historySeq++;
    } catch (_) {
      // 못 채워도 기록은 그대로다 — 다음 새로고침에 다시 시도한다
    }
    _backfilling = false;
    notifyListeners();
  }

  /// 갱신 직후의 총자산(원화 환산)을 자산 추이 그래프의 재료로 남긴다.
  Future<void> _recordTotalAssets() async {
    if (!_portfolios.any((p) => p.hasPriceData)) return;
    final totalKrw = _portfolios.fold(0.0, (sum, pf) {
      final v = pf.totalValue;
      return sum + (pf.currency == 'USD' ? v * pf.exchangeRate : v);
    });
    await AssetHistoryService.record(totalKrw);

    // 포트별로도 남긴다 — 포트 상세 헤더의 추이가 이 기록을 쓴다
    final byId = <String, double>{};
    for (final pf in _portfolios) {
      if (!pf.hasPriceData) continue;
      final v = pf.totalValue;
      byId[pf.id] = pf.currency == 'USD' ? v * pf.exchangeRate : v;
    }
    await AssetHistoryService.recordPortfolios(byId);
  }

  PortfolioProvider() {
    _loadData();
  }

  Future<void> _loadData() async {
    _portfolios = await StorageService.loadPortfolios();
    _loaded = true;
    notifyListeners();
    // 장 마감 알림 작업을 지금 종목에 맞춘다 — 끊긴 사슬도 여기서 다시 잇는다
    unawaited(BackgroundCheck.sync(_portfolios));
  }

  /// 저장하고 알린다.
  ///
  /// [settlementAffected]가 참이면 결산 캐시를 비운다. **시세가 바뀐 것만으로는
  /// 비우지 않는다** — 지난 기간의 결산은 그때의 과거 종가로 계산하므로 지금
  /// 시세와 무관하고, 진행 중인 기간은 애초에 캐시하지 않는다.
  ///
  /// 예전에는 무조건 비웠다. 새로고침 한 번이 종목 수만큼 `_save()`를 부르니
  /// 앱을 열 때마다 캐시가 열두 번 날아갔고, 결산 탭은 매번 12개월치를 처음부터
  /// 다시 받아 계산했다.
  Future<void> _save({bool settlementAffected = true}) async {
    // 묶음과 종목 목표를 맞춘다 — 종목을 지워 빈 묶음이 생겼거나, 묶음
    // 비중을 고쳤으면 종목 목표가 여기서 난다. 묶음 없는 포트는 그냥 지나간다.
    for (final p in _portfolios) {
      p.syncGroupTargets();
    }
    await StorageService.savePortfolios(_portfolios);
    if (settlementAffected) SettlementService.clearCache();
    notifyListeners();
    // 그 시장 종목이 처음 생기거나 다 없어졌으면 장 마감 작업을 잡거나 거둔다.
    // 바뀐 게 없으면 아무 일도 안 한다.
    unawaited(BackgroundCheck.sync(_portfolios));
  }

  Future<void> addPortfolio(Portfolio pf) async {
    _portfolios.add(pf);
    await _save();
  }

  Future<void> updatePortfolio(String id, Portfolio updated) async {
    final idx = _portfolios.indexWhere((p) => p.id == id);
    if (idx != -1) {
      _portfolios[idx] = updated;
      await _save();
    }
  }

  Future<void> deletePortfolio(String id) async {
    _portfolios.removeWhere((p) => p.id == id);
    await _save();
  }

  Future<void> reorderPortfolios(List<Portfolio> newOrder) async {
    _portfolios = newOrder;
    await _save();
  }

  /// 백업 파일로 데이터를 통째로 갈아끼운다 (복원).
  ///
  /// 백업에는 **백업을 뜬 시점의 현재가**가 같이 들어 있다. 그대로 두면
  /// 자산 화면이 며칠 전 가격으로 총자산을 보여주고, 결산은 그 가격을
  /// 진행 중인 기간의 끝값으로 써서 손익 부호까지 뒤집힌다.
  /// 시세 자동 갱신은 자산 탭이 처음 뜰 때 한 번만 도는 터라, 복원으로는
  /// 다시 돌지 않는다 — 여기서 직접 받는다.
  ///
  /// 결산 캐시도 비운다. 캐시 키가 포트 id라 같은 id로 다른 데이터가
  /// 들어오면 옛 계산 결과가 그대로 붙는다.
  Future<void> replaceAll(List<Portfolio> portfolios) async {
    _portfolios = portfolios;
    SettlementService.clearCache();
    // 자산 추이 기록은 옛 포트의 것이다. 메운 표시도 같이 지워 다시 채우게 한다.
    await AssetHistoryService.clear();
    await AssetBackfillService.reset();
    // 되돌리기도 옛 포트의 거래 · 예수금을 가리킨다
    await UndoService.clearAll();
    await _save();
    // 이미 받는 중이면 그건 옛 포트를 받는 중이다 — 끝난 뒤 한 번 더
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    // 기다리지 않는다 — 복원한 목록은 바로 보여주고, 시세는 들어오는 대로
    // 갈아끼운다. 여기서 기다리면 확인을 누른 뒤 십수 초 동안 아무 일도
    // 일어나지 않는 것처럼 보인다.
    unawaited(refreshAll());
  }

  Portfolio? getPortfolio(String id) {
    try {
      return _portfolios.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  /// 종목을 넣는다. [groupId]나 [newGroupName]을 주면 그 묶음에 넣는다 —
  /// 종목 목표는 넣은 그대로, 묶음 목표가 그만큼 늘어난다(「묶음으로 옮기기」와 같다).
  Future<void> addItem(String pfId, PortfolioItem item,
      {String? groupId, String? newGroupName}) async {
    final pf = getPortfolio(pfId);
    if (pf != null) {
      pf.items.add(item);
      if (!item.isCash) {
        if (newGroupName != null) {
          pf.createGroup(newGroupName, [item.id]);
        } else if (groupId != null && pf.groupById(groupId) != null) {
          pf.moveToGroup([item.id], groupId);
        }
      }
      await _save();
    }
  }

  /// 묶음 하나를 통째로 되돌린다.
  ///
  /// 되돌릴 수 없는 것을 조용히 넘기지 않는다 — 이미 사용자가 손댄
  /// 종목은 남기고, **무엇이 남았는지 돌려준다.** 화면이 그걸 말해준다.
  ///
  /// 반환: 남겨둔 종목 이름들 (그 뒤에 다른 거래가 붙어 못 지운 것).
  Future<List<String>> undoBatch(UndoBatch batch) async {
    final pf = getPortfolio(batch.portfolioId);
    if (pf == null) return const [];

    // 1. 거래를 뺀다
    for (final t in batch.transactions) {
      final item = pf.items.where((i) => i.id == t.itemId).firstOrNull;
      if (item == null) continue;
      item.transactions.removeWhere((x) => x.id == t.txId);
      _recalcFromTransactions(item);
    }

    // 2. 예수금을 되돌린다
    if (batch.cashItemId != null && batch.cashBefore != null) {
      final cash = pf.items.where((i) => i.id == batch.cashItemId).firstOrNull;
      if (cash != null) cash.shares = batch.cashBefore!;
    }

    // 3. 조정 시각을 되돌린다
    pf.lastRebalancedAt = batch.lastRebalancedBefore;

    // 4. 업로드가 만든 종목을 지운다.
    //    **그 뒤에 다른 거래가 붙었으면 남긴다** — 사용자가 손댄 것을
    //    되돌리기가 말없이 지우면 안 된다.
    final kept = <String>[];
    for (final id in batch.createdItemIds) {
      final item = pf.items.where((i) => i.id == id).firstOrNull;
      if (item == null) continue;
      if (item.transactions.isEmpty) {
        pf.items.removeWhere((i) => i.id == id);
      } else {
        kept.add(item.name);
      }
    }

    await _save();
    return kept;
  }

  /// 거래 내역만으로 보유 수량과 평균 단가를 다시 만든다.
  ///
  /// 계산은 `PortfolioItem.syncFromTransactions`가 한다 — 같은 식을 여러 벌
  /// 두면 한 벌만 고쳐지는 날이 온다. 거래가 다 지워진 경우만 여기서 본다.
  void _recalcFromTransactions(PortfolioItem item) {
    if (item.transactions.isEmpty) {
      item.shares = 0;
      item.avgPrice = 0;
      return;
    }
    item.syncFromTransactions();
  }

  /// 리밸런싱을 실행한 날을 남긴다.
  ///
  /// 조정 제안에서 거래를 **일괄 기록할 때만** 부른다. 사용자가 고른
  /// 거래 일자를 그대로 쓴다 — 실제로 체결한 날이 그날이기 때문이다.
  Future<void> markRebalanced(String pfId, DateTime when) async {
    final pf = getPortfolio(pfId);
    if (pf == null) return;
    pf.lastRebalancedAt = when.millisecondsSinceEpoch;
    await _save();
  }

  Future<void> updateItem(String pfId, PortfolioItem item) async {
    final pf = getPortfolio(pfId);
    if (pf != null) {
      final idx = pf.items.indexWhere((i) => i.id == item.id);
      if (idx != -1) {
        pf.items[idx] = item;
        await _save();
      }
    }
  }

  /// 포트를 [edit]으로 고치고 한 번 저장한다 — 묶음 만들기 · 옮기기 · 풀기,
  /// 목표 비중 화면처럼 **여러 곳을 함께 고쳐야 맞는** 일에 쓴다.
  /// 저장할 때 묶음과 종목 목표를 맞춘다([Portfolio.syncGroupTargets]).
  Future<void> editPortfolio(String pfId, void Function(Portfolio pf) edit) async {
    final pf = getPortfolio(pfId);
    if (pf == null) return;
    edit(pf);
    await _save();
  }

  Future<void> deleteItem(String pfId, String itemId) async {
    final pf = getPortfolio(pfId);
    if (pf != null) {
      pf.items.removeWhere((i) => i.id == itemId);
      await _save();
    }
  }

  // ── 거래 내역 관리 ──


  Future<void> upsertTransaction(
      String pfId, String itemId, StockTransaction tx) async {
    final pf = getPortfolio(pfId);
    if (pf == null) return;
    final idx = pf.items.indexWhere((i) => i.id == itemId);
    if (idx == -1) return;
    final item = pf.items[idx];
    final txs = List<StockTransaction>.from(item.transactions);
    final existing = txs.indexWhere((t) => t.id == tx.id);
    if (existing != -1) {
      txs[existing] = tx;
    } else {
      txs.add(tx);
    }
    // 같은 날 거래끼리는 넣은 순서를 지킨다 — 이동평균 평단이 그 순서로 난다
    pf.items[idx] =
        item.copyWith(transactions: PortfolioItem.byDate(txs))
          ..syncFromTransactions();
    await _save();
  }

  Future<void> deleteTransaction(
      String pfId, String itemId, String txId) async {
    final pf = getPortfolio(pfId);
    if (pf == null) return;
    final idx = pf.items.indexWhere((i) => i.id == itemId);
    if (idx == -1) return;
    final item = pf.items[idx];
    final txs = item.transactions.where((t) => t.id != txId).toList();
    // 마지막 한 건을 지우면 거래가 없어진다 — 그때는 0으로 되돌린다.
    pf.items[idx] = item.copyWith(
        transactions: txs,
        shares: txs.isEmpty ? 0 : null,
        avgPrice: txs.isEmpty ? 0 : null)
      ..syncFromTransactions();
    await _save();
  }

  Future<void> reorderItems(String pfId, List<PortfolioItem> newOrder) async {
    final pf = getPortfolio(pfId);
    if (pf != null) {
      pf.items = newOrder;
      await _save();
    }
  }

  Future<void> updateSettings(
    String pfId, {
    String? currency,
    double? commissionRate,
    bool? commissionEnabled,
    double? exchangeRate,
    bool? exchangeAuto,
    double? rebalancingThreshold,
    bool? fractionalEnabled,
  }) async {
    final pf = getPortfolio(pfId);
    if (pf != null) {
      // 결산 캐시를 비울지 **값이 실제로 바뀌었을 때만** 정한다.
      //
      // 새로고침은 포트마다 `updateSettings(exchangeRate:)`를 부른다. 그때마다
      // 비우면 앱을 열 때마다 결산이 12개월치를 처음부터 다시 계산했다.
      // 환율은 종목 통화와 포트 통화가 다를 때만 결산에 들어간다 — 국내
      // 종목만 담은 원화 포트에는 아무 영향이 없다.
      var affects = false;
      if (currency != null && currency != pf.currency) affects = true;
      if (exchangeRate != null && exchangeRate != pf.exchangeRate) {
        if (pf.usesExchangeRate) affects = true;
        // 여러 포트를 더한 값에는 어느 포트의 환율이든 끼어 있다
        SettlementService.clearCombined();
      }

      if (currency != null) pf.currency = currency;
      if (commissionRate != null) pf.commissionRate = commissionRate;
      if (commissionEnabled != null) pf.commissionEnabled = commissionEnabled;
      if (exchangeRate != null) pf.exchangeRate = exchangeRate;
      if (exchangeAuto != null) pf.exchangeAuto = exchangeAuto;
      if (rebalancingThreshold != null) pf.rebalancingThreshold = rebalancingThreshold;
      if (fractionalEnabled != null) pf.fractionalEnabled = fractionalEnabled;
      await _save(settlementAffected: affects);
    }
  }

  Future<void> setAdditionalInvestment(String pfId, double amount) async {
    final pf = getPortfolio(pfId);
    if (pf != null) {
      pf.additionalInvestment = amount;
      await _save();
    }
  }


  /// 예수금을 **사용자가 적은 값으로** 바꾼다.
  ///
  /// 앱이 계산해 주지 않기로 한 값이므로, 금액이 바뀌면 적은 시각을 같이
  /// 남긴다 — 화면이 「3일 전에 적은 값」이라고 말할 수 있어야 낡은 걸 안다.
  Future<void> updateCash(
    String pfId,
    String itemId, {
    double? amount,
    bool? inWeight,
  }) async {
    final pf = getPortfolio(pfId);
    if (pf == null) return;
    final idx = pf.items.indexWhere((i) => i.id == itemId);
    if (idx == -1) return;
    final item = pf.items[idx];
    if (amount != null && amount != item.shares) {
      item.shares = amount;
      item.cashUpdatedAt = DateTime.now().millisecondsSinceEpoch;
    }
    if (inWeight != null) item.inWeight = inWeight;
    await _save();
  }

  Future<void> updateCashAndResidual(
    String pfId,
    List<Map<String, dynamic>> cashItems,
    double residualCash,
  ) async {
    final pf = getPortfolio(pfId);
    if (pf == null) return;
    for (final r in cashItems) {
      final idx = pf.items.indexWhere((i) => i.id == r['id']);
      if (idx == -1) continue;
      pf.items[idx].shares = (r['newShares'] as num).toDouble();
    }
    pf.additionalInvestment = residualCash;
    await _save();
  }

  Future<void> updateLastRefreshed(String pfId) async {
    final pf = getPortfolio(pfId);
    if (pf != null) {
      pf.lastUpdated = DateTime.now().millisecondsSinceEpoch;
      await _save(settlementAffected: false);
    }
  }

  void refresh() => notifyListeners();
}
