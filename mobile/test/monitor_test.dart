import 'package:failuremind/monitor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('HTTPS only and no embedded credentials', () {
    for (final url in ['http://a.test', 'https://a:b@x.test', 'https://x.test/?key=value','https://x.test/#fragment']) {
      expect(() => endpoint(url), throwsFormatException);
    }
  });
  test('incidents and baseline are separate for each service', () {
    final a = Service(endpoint('https://a.test'));
    final b = Service(endpoint('https://b.test'));
    Result row(int code, int ms) => (at: DateTime.now(), code: code, ms: ms);
    for (int i=0;i<5;i++) { a.record(row(200,100)); }
    a.record(row(200,450));
    expect(a.signal, isNotNull);
    expect(a.open, isFalse);
    a.record(row(0,8000));
    a.record(row(500,20));
    expect(a.events.length,1);
    expect(b.open,isFalse);
    a.record(row(200,120));
    expect(a.open,isTrue);
    a.record(row(200,130));
    expect(a.open,isFalse);
    expect(a.events.length,2);
    for (int i=0;i<30;i++) { a.record(row(200,100)); }
    expect(a.rows.length,20);
  });
}
