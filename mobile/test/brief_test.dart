import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:failuremind/analysis.dart';
import 'package:failuremind/brief.dart';
import 'package:failuremind/replay.dart';

void main() {
  testWidgets('example labelled and real snapshot kept separate',(tester) async {
    await tester.pumpWidget(MaterialApp(home:IncidentBrief([])));
    expect(find.text('SIMULATED INCIDENT'), findsOneWidget);
    expect(find.textContaining('32s'),findsOneWidget);
    await tester.pumpWidget(MaterialApp(home:IncidentBrief(replayServices(0))));
    expect(find.text('ON THIS DEVICE'),findsOneWidget);
    expect(find.text('Shared evidence'),findsNothing);
  });
  test('generate report with long explanation',() async {
    final bytes=await reliabilityPdf([{'checks':10,'breaches':2,'active':true,'last':503,'p95':280}],
      explanation: 'Verify logs. '*320);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
