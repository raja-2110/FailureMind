import 'package:flutter_test/flutter_test.dart';
import 'package:failuremind/main.dart';

void main() {
  testWidgets('recover from failed probe and view history', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(FailureMind(load: () async {
      if (++attempts == 1) throw const FormatException();
      return (engine: 'SQLite', history: [(time: DateTime(2026), ms: 4.5)]);
    }));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('4.50 ms'), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Check history'), findsOneWidget);
    expect(find.text('4.50 ms'), findsOneWidget);
  });
}
