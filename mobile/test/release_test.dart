import 'dart:convert';
import 'package:failuremind/monitor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final row = (code:200, ms:700, at:DateTime.utc(2026));
  Service service() => Service(endpoint('https://example.org'));
  test('limit changes preserve evidence and isolate delayed samples', () {
    final s = service();
    for (var i=0;i<250;i++) { s.record(row); }
    expect(s.forecastHistory.length,240);
    s.limit=1500;
    expect(s.forecastHistory.length,240);
    s.limit=500;
    expect(s.forecastHistory,isEmpty);
    s.record(row);
    expect(s.breaches,1);
    final restored=decodeService(s.encode());
    expect(restored.forecastHistory,[true]);
    restored.record(row,sampledLimit:1500);
    expect(restored.forecastHistory,isEmpty);
    restored.record(row);
    expect(restored.forecastHistory,[true]);
    expect(restored.breaches,2);
  });
  test('legacy history is retained without assuming a uniform limit', () {
    final data=jsonDecode((service()..record(row)).encode()) as Map;
    data.remove('consistent');
    final restored=decodeService(jsonEncode(data));
    expect(restored.forecastHistory,isEmpty);
    expect(restored.rows.length,1);
  });
  test('invalid persisted rows and counters are rejected', () {
    final data=jsonDecode((service()..record(row)).encode()) as Map;
    for (final bad in [{'consistent':2},{'limit':0},{'outcomes':[]},{'rows':[[200,-1,0]]}]) {
      expect(()=>decodeService(jsonEncode({...data,...bad})),throwsFormatException);
    }
  });
}
