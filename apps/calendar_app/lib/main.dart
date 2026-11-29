import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'core/adaptive_shell/universal_shell.dart';
import 'core/l10n/app_l10n.dart';
import 'core/theme/app_theme.dart';
import 'data/local/app_state_controller.dart';
import 'features/onboarding/onboarding_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ko_KR', null);
  await initializeDateFormatting('en_US', null);
  runApp(const ProviderScope(child: SmartCalUniversalApp()));
}

class SmartCalUniversalApp extends ConsumerWidget {
  final bool showOpeningSplash;
  const SmartCalUniversalApp({super.key, this.showOpeningSplash = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    final homeContent =
        state.onboardingDone ? const UniversalShell() : const OnboardingScreen();

    return MaterialApp(
      title: 'ShareCal',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: state.themeMode,
      locale: AppL10n.resolveAppLocale(state.languageMode),
      localeResolutionCallback: AppL10n.resolutionCallback,
      supportedLocales: const [
        Locale('ko', 'KR'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(state.fontScale)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: showOpeningSplash
          ? _OpeningSplashGate(child: homeContent)
          : homeContent,
    );
  }
}

class _OpeningSplashGate extends StatefulWidget {
  final Widget child;
  const _OpeningSplashGate({required this.child});

  @override
  State<_OpeningSplashGate> createState() => _OpeningSplashGateState();
}

class _OpeningSplashGateState extends State<_OpeningSplashGate> {
  static const Color _splashBg = Color(0xFFE1EDE1);
  bool _fadingOut = false;
  bool _removed = false;
  Timer? _holdTimer;
  Timer? _removeTimer;

  @override
  void initState() {
    super.initState();
    _holdTimer = Timer(const Duration(milliseconds: 1350), _startFadeOut);
  }

  void _startFadeOut() {
    if (!mounted || _fadingOut) return;
    setState(() => _fadingOut = true);
    _removeTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _removed = true);
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _removeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (!_removed)
          GestureDetector(
            onTap: _startFadeOut,
            child: AnimatedOpacity(
              opacity: _fadingOut ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut,
              child: ColoredBox(
                color: _splashBg,
                child: SafeArea(
                  child: Center(
                    child: Image.asset(
                      'assets/images/opening_splash.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
