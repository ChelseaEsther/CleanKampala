import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_waste_app/features/citizen/models/backend_report.dart';
import 'package:smart_waste_app/features/citizen/widgets/report_priority_panel.dart';

BackendReport _report({String? severity, num? score, String? level}) =>
    BackendReport(
      id: 'id',
      referenceCode: 'KMP-2026-ABCDEF0123',
      aiStatus: 'succeeded',
      collectionStatus: 'reported',
      duplicate: false,
      severity: severity,
      priorityScore: score,
      priorityLevel: level,
    );

Widget _harness(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('displays backend priority level, severity and score', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        ReportPriorityPanel(
          report: _report(severity: 'high', score: 84.5, level: 'High'),
          aiStatus: 'succeeded',
        ),
      ),
    );

    expect(find.text('Collection priority'), findsOneWidget);
    expect(find.text('Priority level'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('Severity'), findsOneWidget);
    expect(find.text('high'), findsOneWidget);
    expect(find.text('Priority score'), findsOneWidget);
    expect(find.text('84.5'), findsOneWidget);
  });

  testWidgets('handles missing priority during human review', (tester) async {
    await tester.pumpWidget(
      _harness(
        ReportPriorityPanel(report: _report(), aiStatus: 'needs_review'),
      ),
    );

    expect(find.text('Priority is pending human review.'), findsOneWidget);
  });

  testWidgets('handles missing priority when review is not pending', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(ReportPriorityPanel(report: null, aiStatus: 'succeeded')),
    );

    expect(
      find.text('Priority details are not available yet.'),
      findsOneWidget,
    );
  });

  testWidgets('explains when priority lookup fails', (tester) async {
    await tester.pumpWidget(
      _harness(
        ReportPriorityPanel(
          report: null,
          aiStatus: 'succeeded',
          loadError: true,
          onRetry: () {},
        ),
      ),
    );

    expect(
      find.text(
        'Priority details could not be loaded. Check your connection and refresh.',
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Refresh priority details'), findsOneWidget);
  });
}
