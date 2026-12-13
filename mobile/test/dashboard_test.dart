import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:failuremind/main.dart';

void main() {
  testWidgets('recover from failed probe and view history', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(FailureMind(load: () async {
      if (++attempts == 1) throw const FormatException();
      return (operatorName: 'Test', samples: <Metric>[(time: DateTime.now(), ms: 550.0, status: 200)],
        events: <Incident>[(opened: DateTime.now(), reason: 'slow', closed: null)], engine: 'SQLite', history: [(time: DateTime(2026), ms: 4.5)]);
    }));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('4.50 ms'), findsOneWidget);
    expect(find.text('Incident open'), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Check history'), findsOneWidget);
    expect(find.text('4.50 ms'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.notifications_none));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    await tester.tap(find.text('Live updates'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(attempts, greaterThanOrEqualTo(4));
    await tester.pumpWidget(const SizedBox());
  });
}
