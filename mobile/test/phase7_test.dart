import 'package:failuremind/device.dart';
import 'package:failuremind/main.dart';
import 'package:failuremind/monitor.dart';
import 'package:failuremind/reports.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main(){
  test('limits preserve old evidence and escalation triggers once',(){
    final service=Service(endpoint('https://example.org/health'))..limit=500;
    Result row(int code,int ms)=>(code:code,ms:ms,at:DateTime.now());
    service.record(row(200,499));
    expect(service.priority,0);
    service.record(row(200,500));
    expect(service.severity,'Warning');
    service.limit=3000;
    expect(service.record(row(503,30)),contains('Escalated'));
    expect(service.priority,3);
    expect(service.record(row(503,40)),isNull);
    service.record(row(200,1000));
    expect(service.severity,'Recovering');
    final copy=decodeService(service.encode());
    copy.record(row(200,1000));
    expect(copy.open,isFalse);
    expect(copy.limit,3000);
    expect(copy.summary['breaches'],3);
    copy.record(row(200,1000),sampledLimit:750);
    expect(copy.open,isTrue);
  });

  const channel=MethodChannel('failuremind/alerts');
  void mock(WidgetTester tester,Future<dynamic> Function(MethodCall) handler){
    final messenger=tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel,handler);
    addTearDown(()=>messenger.setMockMethodCallHandler(channel,null));
  }
  testWidgets('onboarding to device without network or permissions',(tester) async {
    SharedPreferences.setMockInitialValues({});
    final methods=<String>[];
    mock(tester,(call)async{
      methods.add(call.method);
      if(call.method=='collect') return '[]';
      return {'ram':4096,'available':2048,'disk':100,'free':25,'low':false,
        'battery':67,'plugged':false,'temperature':null,'cpu':3.1,'cores':4};
    });
    await tester.pumpWidget(const FailureMind());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Get started'));
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Your first check'),findsNothing);
    await tester.tap(find.text('Device'));
    await tester.pumpAndSettle();
    expect(find.text('67%'),findsOneWidget);
    expect(find.text('50% used'),findsOneWidget);
    expect(find.text('75% used'),findsOneWidget);
    expect(find.text('3.1%'),findsOneWidget);
    expect(methods,['collect','health']);
  });
  testWidgets('missing readings show retry',(tester) async{
    mock(tester,(call)async => throw PlatformException(code:'missing'));
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:DevicePanel())));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to read'),findsOneWidget);
    expect(find.text('Refresh snapshot'),findsOneWidget);
  });
}
