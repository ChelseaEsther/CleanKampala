import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_waste_app/main.dart';
import 'package:smart_waste_app/features/citizen/services/onboarding_storage.dart';

void main() {
  testWidgets('Smart Waste app loads home shell', (
    WidgetTester tester,
  ) async {
    // Exercise the returning-citizen startup path after onboarding is complete.
    OnboardingStorage.done.value = true;

    await tester.pumpWidget(const ProviderScope(child: CleanKampalaApp()));
    // Finish the 2-second splash animation, then advance its separate delay.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(); // Flush splash animation completion callback.
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    // Bottom navigation of the citizen shell is visible.
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('My Reports'), findsWidgets);
    expect(find.text('Map'), findsOneWidget);
  });
}
