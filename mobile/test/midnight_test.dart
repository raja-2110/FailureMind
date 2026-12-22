import 'dart:io';
import 'package:failuremind/analysis.dart';
import 'package:failuremind/midnight.dart';
import 'package:failuremind/models.dart';
import 'package:failuremind/replay.dart';
import 'package:failuremind/reports.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main(){
  testWidgets('select a failed sample in the trend chart',(tester)async{
    final service=replayServices(3).first;
    await tester.pumpWidget(MaterialApp(theme:midnightTheme(),home:Scaffold(body:TrendCard(service))));
    await tester.pumpAndSettle();
    expect(find.text('Checks 11–11 • 100% passed'),findsOneWidget);
    final rect=tester.getRect(find.byType(InkWell).at(7));
    await tester.tapAt(rect.center);
    await tester.pumpAndSettle();
    expect(find.text('Checks 8–8 • 0% passed'),findsOneWidget);
  });
  test('withheld predictions have no visible probability',(){
    expect(riskEstimate([true,false]).value,isNull);
    expect(riskEstimate(List.generate(90,(i)=>i.isEven)).value,isNotNull);
  });
  test('export a simulated report for layout review',()async{
    final bytes=await reliabilityPdf(replayServices(3).map((s)=>s.summary).toList());
    expect(String.fromCharCodes(bytes.take(4)),'%PDF');
    if(Platform.environment['FM_SAMPLE_PDF']=='1'){
      await File('sample-report.pdf').writeAsBytes(bytes);
    }
  });
}
