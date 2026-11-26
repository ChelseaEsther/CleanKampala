import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_waste_app/features/collector/models/collector.dart';
import 'package:smart_waste_app/features/collector/pages/collector_app_gate.dart';
import 'package:smart_waste_app/features/collector/providers/collector_providers.dart';
import 'package:smart_waste_app/features/collector/repositories/mock_task_repository.dart';
import 'package:smart_waste_app/features/collector/services/collector_api_client.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('opens sign-in when no Collector session is saved', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(MockTaskRepository()),
        ],
        child: const MaterialApp(home: CollectorAppGate()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Team member sign-in'), findsOneWidget);
    expect(
      find.text(
        'Could not check the Collector session. Check the API connection and retry.',
      ),
      findsNothing,
    );
  });

  testWidgets(
    'shows a useful API connection error when session restore fails',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentCollectorProvider.overrideWith(
              (ref) => Future<Collector?>.error(
                const CollectorApiException(
                  'Could not reach the CleanKampala API. Check the connection and API address.',
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: CollectorAppGate()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Could not reach the CleanKampala API. Check the connection and API address.',
        ),
        findsOneWidget,
      );
      expect(find.text('Team member sign-in'), findsNothing);
    },
  );
}
