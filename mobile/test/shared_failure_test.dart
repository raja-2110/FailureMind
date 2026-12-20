import 'package:failuremind/monitor.dart';
import 'package:failuremind/shared_failure.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final origin = DateTime.utc(2026, 12, 20, 21, 14, 45);
  void check(Service s, int seconds, int code) {
    s.record((at: origin.add(Duration(seconds: seconds)), code: code, ms: 373));
  }

  test('two hosts recover after two good samples at 32 seconds', () {
    final a = Service(endpoint('https://a.test'));
    final b = Service(endpoint('https://b.test'));
    for (final s in [a, b]) {
      check(s, 0, 0);
      check(s, 5, 0);
      check(s, 25, 200);
    }
    expect(sharedFailure([a, b]), contains('pending'));
    check(a, 32, 301);
    check(b, 32, 200);
    expect(sharedFailure([a, b]), contains('Recovered • 32s'));
    expect(sharedFailure([a, b].map((s) => decodeService(s.encode())).toList()),
        contains('Recovered • 32s'));
  });

  test('exclude duplicates, HTTP failures and separate incidents', () {
    final a = Service(endpoint('https://a.test'));
    check(a, 0, 0);
    for (final scenario in [('a.test/path', 0, 0), ('b.test', 0, 503), ('b.test', 11, 0)]) {
      final b = Service(endpoint('https://${scenario.$1}'));
      check(b, scenario.$2, scenario.$3);
      expect(sharedFailure([a, b]), isNull);
    }
    check(a, 1, 200);
    check(a, 2, 200);
    final c = Service(endpoint('https://c.test'));
    check(c, 3, 0);
    expect(sharedFailure([a, c]), isNull);
  });

  test('restore valid entries on both sides of damaged data', () {
    for (final legacy in [true, false]) {
      String entry(String host) {
        final url = 'https://$host.test';
        return legacy ? url : Service(endpoint(url)).encode();
      }
      final saved = restoreEntries([entry('a'), '{', entry('b')], legacy: legacy);
      expect(saved.map((s) => s.url.host), ['a.test', 'b.test']);
    }
  });
}
