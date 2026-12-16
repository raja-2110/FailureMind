import 'package:failuremind/phone_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('offline is valid and raw readings stay private', () {
    final results = validateReadings({
      'battery': 0, 'cpu': 123.45, 'ram': 20, 'available': 0,
      'disk': 20, 'free': 20, 'network': {'kind': 'Offline', 'validated': false}
    });
    expect(results.values, everyElement(isTrue));
    expect(reportText(results), isNot(contains('123.45')));
  });

  test('missing and invalid metrics are unavailable', () {
    expect(validateReadings({'battery': 101, 'cpu': double.nan,
      'ram': 1, 'available': 2, 'network': {}}).values, everyElement(isFalse));
  });

  test('settings probe cleans up and preserves existing data', () async {
    SharedPreferences.setMockInitialValues({'existing': true});
    expect(await checkPreferences(), isTrue);
    expect((await SharedPreferences.getInstance()).getKeys(), {'existing'});
  });
}
