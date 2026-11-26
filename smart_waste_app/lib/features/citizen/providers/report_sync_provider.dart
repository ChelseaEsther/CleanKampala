import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'citizen_session_provider.dart';
import 'connectivity_provider.dart';
import 'my_reports_provider.dart';

final reportSyncBootstrapProvider = Provider<void>((ref) {
  ref.listen<AsyncValue<bool>>(connectivityProvider, (previous, next) {
    final online = next.maybeWhen(data: (value) => value, orElse: () => false);
    if (!online) return;
    unawaited(() async {
      try {
        await ref.read(reportSyncServiceProvider).syncPendingReports();
      } catch (_) {
        // Missing local API configuration must not block the citizen shell.
      } finally {
        ref.invalidate(myReportsProvider);
      }
    }());
  }, fireImmediately: true);
});
