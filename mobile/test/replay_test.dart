import 'package:failuremind/replay.dart';
import 'package:failuremind/shared_failure.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('replay uses the real recovery state machine', () {
    expect(replayServices(0).map((s) => s.severity), ['Clear', 'Clear']);
    expect(replayServices(1).map((s) => s.severity), ['Critical', 'Critical']);
    expect(replayServices(2).map((s) => s.severity), ['Recovering', 'Recovering']);
    expect(replayServices(3).map((s) => s.severity), ['Clear', 'Clear']);
    expect(sharedFailure(replayServices(3)), contains('32s'));
    expect(replayServices(0).first.rows.length, 7);
  });

  testWidgets('reviewer can replay and reset without network access', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Replay()));
    for (var i = 0; i < 3; i++) {
      await tester.ensureVisible(find.text('Next stage'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next stage'));
      await tester.pumpAndSettle();
    }
    expect(find.text('18 of 22 checks'), findsOneWidget);
    await tester.ensureVisible(find.text('Restart replay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restart replay'));
    await tester.pumpAndSettle();
    expect(find.text('14 of 14 checks'), findsOneWidget);
  });
}
