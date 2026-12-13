import 'package:failuremind/insights.dart';
import 'package:failuremind/history.dart';
import 'package:failuremind/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Sample point(int i)=>{'time':i*600000,'CPU':4.0,'RAM':46.0,'Storage':70.0,
  'Battery':65-i,'plugged':false,'temperature':28.5,'disk':2000000000,'free':500000000-i*1048576};

void main(){
  test('personal baseline waits, gates duplicate times and detects deviation',(){
    final series=List.generate(12,point);
    expect(assessment(series),contains('Learning'));
    series.add(point(11));
    expect(assessment(series),contains('Learning'));
    series.add(point(12));
    expect(assessment(series),contains('Within'));
    series.last['RAM']=91;
    expect(assessment(series),contains('Unusual'));
    expect(assessment(series),contains('45.0 points'));
  });
  test('network validation and sign-in cues',(){
    expect(connectivity(null),contains('unavailable'));
    expect(connectivity({'kind':'Offline'}),contains('No active'));
    expect(connectivity({'kind':'Wi-Fi','portal':true}),contains('Sign-in'));
    expect(connectivity({'kind':'VPN','validated':true}),contains('validated'));
  });
  test('battery projection and storage comparisons',(){
    final rows=List.generate(3,point);
    final d={...rows.last,'battery':63};
    expect(energy(d,rows),contains('430 minutes'));
    expect(energy({...d,'plugged':true},rows),contains('paused'));
    expect(storage(d,rows),contains('2.0 MiB consumed'));
    expect(storage({...d,'disk':1000000000},rows),contains('Save two'));
  });
  testWidgets('preferred page restored without network requests',(tester)async{
    SharedPreferences.setMockInitialValues({'startTab':3});
    const channel=MethodChannel('failuremind/alerts');
    final messenger=tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel,(call)async=>'[]');
    addTearDown(()=>messenger.setMockMethodCallHandler(channel,null));
    await tester.pumpWidget(const FailureMind());
    await tester.pumpAndSettle();
    expect(find.text('Run a service check to start a report.'),findsOneWidget);
  });
  testWidgets('insights surface without historical samples',(tester)async{
    await tester.pumpWidget(MaterialApp(home:Insights({...point(0),'cpu':5.0,'battery':65},const [])));
    await tester.pumpAndSettle();
    expect(find.textContaining('Learning your baseline'),findsOneWidget);
    expect(find.text('Network diagnostics'),findsOneWidget);
  });
}
