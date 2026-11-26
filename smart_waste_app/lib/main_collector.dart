import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/app_theme.dart';
import 'features/collector/pages/collector_app_gate.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: CleanKampalaCollectorApp()));
}

class CleanKampalaCollectorApp extends StatelessWidget {
  const CleanKampalaCollectorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CleanKampala Team',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const CollectorAppGate(),
    );
  }
}
