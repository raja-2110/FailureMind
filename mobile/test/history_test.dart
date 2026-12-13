import 'package:failuremind/history.dart';
import 'package:failuremind/inbox.dart';
import 'package:failuremind/monitor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Sample point(int minutes,int level,{bool plugged=false})=>{
  'time':minutes*60000,'Battery':level,'plugged':plugged,
  'Storage':45.0,'RAM':33.0,'low':false,'CPU':2.0,
};

void main(){
  test('drain is withheld for short, interrupted and charging sessions',(){
    expect(drain([point(0,30),point(5,29),point(10,28)]),isNull);
    expect(drain([point(0,30),point(10,29,plugged:true),point(20,27)]),isNull);
    expect(drain([point(0,30),point(10,29),point(31,27)]),isNull);
    expect(drain([point(0,30),point(10,31),point(20,27)]),isNull);
    final rows=[point(0,30),point(10,29),point(20,27)];
    expect(drain(rows),9);
    expect(warnings(rows).single,contains('within an hour'));
  });
  test('opt-in, retention, restore, clear and disable',()async{
    SharedPreferences.setMockInitialValues({});
    final prefs=await SharedPreferences.getInstance();
    final history=DeviceHistory(prefs);
    await history.append(point(0,99));
    expect(history.rows,isEmpty);
    await history.toggle(true);
    for(int i=0;i<121;i++){await history.append(point(i,90));}
    final restored=DeviceHistory(prefs);
    expect(restored.rows.length,120);
    expect(restored.rows.first['time'],60000);
    await restored.clear();
    expect(DeviceHistory(prefs).rows,isEmpty);
    await restored.append(point(130,80));
    await restored.toggle(false);
    expect(prefs.containsKey('deviceSamples'),isFalse);
  });
  testWidgets('inbox combines warnings and incidents and marks read',(tester)async{
    SharedPreferences.setMockInitialValues({});
    final history=DeviceHistory(await SharedPreferences.getInstance());
    await history.toggle(true);
    await history.append(point(1,15));
    final s=Service(endpoint('https://test.example'));
    s.record((code:503,ms:100,at:DateTime(2025)));
    final items=notices([s],history);
    expect(items.length,2);
    expect(items.first.detail,contains('503'));
    var read=false;
    await tester.pumpWidget(MaterialApp(home:Inbox(items,DateTime(1970),()=>read=true)));
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unread only'));
    await tester.pumpAndSettle();
    expect(read,isTrue);
    expect(find.text('No notifications here'),findsOneWidget);
  });
  testWidgets('trend renders unavailable values and switches metrics',(tester)async{
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:HistoryChart([
      point(0,70),point(10,69)..['Battery']=null,point(20,68),
    ]))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RAM'));
    await tester.pumpAndSettle();
    expect(find.text('Device trends'),findsOneWidget);
  });
}
