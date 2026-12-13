import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:failuremind/monitor.dart';
import 'package:failuremind/reports.dart';

void main() {
  final s=Service(endpoint('https://private.example/health'));
  void add(int code,int ms) => s.record((code:code,ms:ms,at:DateTime.now()));
  test('summary excludes URLs and failed connections from p95',(){
    add(0,8000);
    expect(s.summary['p95'],isNull);
    for(int i=0;i<5;i++){add(200,100);}
    for(int i=0;i<3;i++){add(200,400);}
    expect(s.drift,contains('Sustained'));
    expect(s.summary['p95'],400);
    expect(s.summary['breaches'],1);
    expect(s.summary.toString(),isNot(contains('private')));
  });
  testWidgets('local investigation is available offline',(tester) async {
    final service=Service(endpoint('https://private.example/health'));
    service.record((code:503,ms:20,at:DateTime.now()));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:SingleChildScrollView(child:Reports([service])))));
    await tester.ensureVisible(find.text('Investigate'));
    await tester.tap(find.text('Investigate'));
    await tester.pumpAndSettle();
    expect(find.text('Local investigation'),findsOneWidget);
    expect(find.textContaining('HTTP 503 from the server'),findsOneWidget);
  });
}
