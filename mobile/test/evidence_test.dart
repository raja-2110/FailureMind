import 'package:flutter_test/flutter_test.dart';
import 'package:failuremind/monitor.dart';

void main() {
  test('recovery continues after restart and preserves evidence', () {
    final s = Service(endpoint('https://test.example/health'));
    final now = DateTime.now();
    s.record((code:503,ms:30,at:now));
    expect(s.investigation, contains('503'));
    s.record((code:200,ms:10,at:now));
    final restored = decodeService(s.encode());
    expect(restored.open,isTrue);
    expect(restored.events,s.events);
    expect(restored.rows,s.rows);
    restored.record((code:200,ms:11,at:now));
    expect(restored.open,isFalse);
    expect(restored.outcomes,[true,false,false]);
  });
  test('model gates and forward validation', () {
    expect(forecast([]),contains('Learning'));
    expect(forecast(List.filled(80,false)),contains('Insufficient'));
    expect(forecast(List.generate(90,(i)=>i%2==0)),contains('Brier'));
    final shift = List.generate(90,(i)=>i<60 ? i%2==0 : i%10<5);
    expect(forecast(shift),contains('withheld'));
  });
}
