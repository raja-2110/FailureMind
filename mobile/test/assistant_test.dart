import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:failuremind/assistant.dart';
import 'package:failuremind/replay.dart';

void main() {
  test('local answers distinguish downtime, redirects and forecast limits', () {
    final data = replayServices(3);
    expect(answer(data, data.last, 'why?'), contains('32s'));
    expect(answer(data, data.last, 'status'), contains('redirect destination'));
    expect(answer(data, data.first, 'pass rate'), contains('81.8%'));
    expect(answer(data, data.first, 'will it fail?'), contains('Learning'));
    expect(answer(data, data.first, 'battery'), contains('phone readings'));
    expect(answer(data, data.first, 'pizza'), contains('suggestion'));
    expect(answer(data, data.first, 'network'), contains('DNS'));
  });
  test('robust latency baseline excludes the current sample', () {
    final data = replayServices(0);
    data.first.record((code: 200, ms: 1350, at: DateTime.utc(2027)));
    expect(answer(data, data.first, 'slow'), contains('Unusual delay'));
    expect(answer(data, data.first, 'slow'), contains('615 ms'));
  });
  testWidgets('sample conversation clears on request', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: OfflineAssistant([])));
    await tester.tap(find.text('Try sample incident'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'what happened?');
    await tester.tap(find.byTooltip('Ask offline'));
    await tester.pumpAndSettle();
    expect(find.textContaining('32s'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear conversation'));
    await tester.pumpAndSettle();
    expect(find.textContaining('32s'), findsNothing);
  });
}
