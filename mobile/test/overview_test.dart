import 'package:failuremind/monitor.dart';
import 'package:failuremind/overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('recovered services retain historical failures at large text sizes', (tester) async {
    final services = [for (final name in ['a', 'b']) Service(endpoint('https://$name.test'))];
    for (final s in services) {
      for (var i = 0; i < 11; i++) {
        s.record((code: i < 2 ? 0 : 200, ms: 300, at: DateTime.utc(2026, 12, 20, 0, 0, i)));
      }
    }
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2)),
      child: SingleChildScrollView(child: SizedBox(width: 280,
        child: ServiceOverview(services, live: false, background: false))),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('81.8% passed'), findsOneWidget);
    expect(find.text('18 of 22 checks'), findsOneWidget);
    expect(find.text('No open incidents'), findsOneWidget);
    expect(find.text('Manual checks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unchecked service has no fabricated percentage', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
        ServiceOverview([Service(endpoint('https://a.test'))], live: true, background: false))));
    expect(find.text('1 awaiting checks'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
