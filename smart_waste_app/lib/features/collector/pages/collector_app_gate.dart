import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../providers/collector_providers.dart';
import '../services/collector_api_client.dart';
import '../services/collector_api_config.dart';
import 'collector_shell.dart';
import 'sign_in_page.dart';

/// Routes unauthenticated users to sign-in and shows the Step 0 gate after login.
class CollectorAppGate extends ConsumerWidget {
  const CollectorAppGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collector = ref.watch(currentCollectorProvider);

    return collector.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppColors.forest)),
      ),
      error: (error, stack) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_outlined,
                  color: AppColors.forest,
                  size: 42,
                ),
                const SizedBox(height: 12),
                Text(
                  error is CollectorApiConfigurationException ||
                          error is CollectorApiException
                      ? error.toString()
                      : 'Could not check the Collector session. Check the API connection and retry.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(currentCollectorProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (member) => member == null
          ? const SignInPage()
          : CollectorShell(collector: member),
    );
  }
}
