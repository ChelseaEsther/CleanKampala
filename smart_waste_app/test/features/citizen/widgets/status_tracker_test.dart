import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_waste_app/features/citizen/widgets/status_tracker.dart';

Widget _harness({
  required String? collectionStatus,
  required String? aiStatus,
  String? priorityLevel,
  String? assignedTeamId,
}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: StatusTracker(
        collectionStatus: collectionStatus,
        aiStatus: aiStatus,
        priorityLevel: priorityLevel,
        assignedTeamId: assignedTeamId,
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'successful AI is complete without implying review or assignment',
    (tester) async {
      await tester.pumpWidget(
        _harness(
          collectionStatus: 'reported',
          aiStatus: 'succeeded',
          priorityLevel: 'High',
        ),
      );

      expect(find.text('AI analysis complete'), findsOneWidget);
      expect(
        find.text(
          'AI analysis does not mean the report has been human-verified.',
        ),
        findsOneWidget,
      );
      expect(find.text('Priority assigned'), findsOneWidget);
      expect(find.text('Team assignment'), findsOneWidget);
      expect(
        find.text('Waiting for a collection team assignment.'),
        findsOneWidget,
      );
      expect(find.text('Team assigned'), findsNothing);
    },
  );

  testWidgets('needs review is distinct and does not imply priority or team', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(collectionStatus: 'reported', aiStatus: 'needs_review'),
    );

    expect(find.text('Human review required'), findsOneWidget);
    expect(
      find.text('A person must review this report before it proceeds.'),
      findsOneWidget,
    );
    expect(find.text('Priority pending'), findsOneWidget);
    expect(find.text('Team assignment'), findsOneWidget);
    expect(find.text('Team assigned'), findsNothing);
  });

  testWidgets('only backend assignment data marks the team step done', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        collectionStatus: 'assigned',
        aiStatus: 'succeeded',
        priorityLevel: 'Medium',
        assignedTeamId: 'team-id',
      ),
    );

    expect(find.text('Team assigned'), findsOneWidget);
  });
}
