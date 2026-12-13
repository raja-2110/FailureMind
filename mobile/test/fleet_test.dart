import 'package:flutter/services.dart';
import 'package:failuremind/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('restores idle services and rejects HTTP', (tester) async {
    const channel = MethodChannel("failuremind/alerts");
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => call.method == "collect" ? "[]" : true);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    SharedPreferences.setMockInitialValues({'services': <String>['https://example.org/health']});
    await tester.pumpWidget(const FailureMind());
    await tester.pumpAndSettle();
    expect(find.text('example.org'), findsOneWidget);
    expect(find.text('Not checked'), findsOneWidget);
    await tester.ensureVisible(find.text('Add service'));
    await tester.tap(find.text('Add service'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'http://example.org');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use HTTPS without'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Device alerts'), findsOneWidget);
    expect(find.text('Critical alerts only'), findsOneWidget);
  });
}
