import 'package:failuremind/fleet.dart';
import 'package:failuremind/boundary.dart';
import 'package:failuremind/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main(){
  test('reject oversized server responses including chunked responses',() async {
    expect(await readServerJson(Stream.fromIterable([[123],[125]])),isEmpty);
    await expectLater(readServerJson(Stream.fromIterable([List.filled(262144,32),[32]])),throwsFormatException);
  });
  test('chat cannot switch host or port with context',(){
    const first='https://one.example';
    expect(sameConversation(first,Uri.parse('https://one.example/')),isTrue);
    expect(sameConversation(first,Uri.parse('https://one.example:444')),isFalse);
    expect(sameConversation(first,Uri.parse('https://other.example')),isFalse);
  });
  testWidgets('reduced polling restored and service removal can be cancelled',(tester)async{
    const channel=MethodChannel('failuremind/alerts');
    final messenger=tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel,(call)async=>'[]');
    addTearDown(()=>messenger.setMockMethodCallHandler(channel,null));
    SharedPreferences.setMockInitialValues({'conserve':true,'interval':15,'services':<String>['https://test.example/health']});
    await tester.pumpWidget(const FailureMind());
    await tester.pumpAndSettle();
    expect(find.text('Every 120 seconds while open'),findsOneWidget);
    await tester.tap(find.text('test.example'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Remove service'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove service'));
    await tester.pumpAndSettle();
    expect(find.text('Remove service?'),findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('test.example'),findsOneWidget);
  });
  testWidgets('adding a second service checks only the new endpoint',(tester)async{
    const channel=MethodChannel('failuremind/alerts');
    final messenger=tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel,(call)async=>'[]');
    addTearDown(()=>messenger.setMockMethodCallHandler(channel,null));
    SharedPreferences.setMockInitialValues({'services':<String>['https://old.example']});
    final calls=<String>[];
    await tester.pumpWidget(MaterialApp(home:Fleet((_,token)=>const SizedBox(),probe:(uri)async{
      calls.add(uri.host);
      return (code:200,ms:11,at:DateTime.now());
    })));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add service'));
    await tester.tap(find.text('Add service'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField),'https://new.example');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(calls,['new.example']);
  });
}
