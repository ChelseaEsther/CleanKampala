import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/app_routes.dart';
import 'core/app_theme.dart';
import 'features/citizen/pages/citizen_shell.dart';
import 'features/citizen/pages/onboarding_page.dart';
import 'features/citizen/pages/splash_screen.dart';
import 'features/citizen/providers/my_reports_provider.dart';
import 'features/citizen/services/onboarding_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await OnboardingStorage.load();
  runApp(const ProviderScope(child: CleanKampalaApp()));
}

class CleanKampalaApp extends StatelessWidget {
  const CleanKampalaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CleanKampala',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const _AppGate(),
      routes: AppRoutes.table,
    );
  }
}

/// Opening screen first (once per app start), then the intro the first time,
/// then the app. Any later push to '/' goes straight to the app.
class _AppGate extends ConsumerStatefulWidget {
  const _AppGate();

  @override
  ConsumerState<_AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<_AppGate> {
  static bool _splashShown = false;
  late bool _showSplash = !_splashShown;

  @override
  void initState() {
    super.initState();
    // Start loading saved reports while the opening screen plays
    ref.read(myReportsProvider);
  }

  void _finishSplash() {
    _splashShown = true;
    if (mounted) setState(() => _showSplash = false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: _showSplash
          ? SplashScreen(
        key: const ValueKey('splash'),
        onFinished: _finishSplash,
      )
          : const _AppContent(key: ValueKey('content')),
    );
  }
}

class _AppContent extends StatelessWidget {
  const _AppContent({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: OnboardingStorage.done,
      builder: (context, done, _) {
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: done
              ? const AnnotatedRegion<SystemUiOverlayStyle>(
            key: ValueKey('app'),
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.dark,
              statusBarBrightness: Brightness.light,
            ),
            child: CitizenShell(),
          )
              : const OnboardingPage(key: ValueKey('onboarding')),
        );
      },
    );
  }
}