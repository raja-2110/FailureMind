import 'package:failuremind/coach.dart';
import 'package:failuremind/monitor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('triage prioritizes failed connections and qualifies redirects', () {
    final a = Service(endpoint('https://a.test'));
    final b = Service(endpoint('https://b.test'));
    a.record((at: DateTime.utc(2026), ms: 373, code: 301));
    b.record((at: DateTime.utc(2026), ms: 8000, code: 0));
    final brief = localBrief([a,b], 0);
    expect(brief, startsWith('b.test'));
    expect(brief, contains('Redirect destination was not checked'));
    expect(localBrief([a,b], 1), contains('No overlapping'));
    expect(localBrief([a,b], 2), contains('Learning'));
  });

  test('withhold when holdout has only one breach', () {
    final samples = List.generate(90, (i) => i < 60 ? i.isEven : i == 89);
    expect(forecast(samples), contains('withheld'));
  });
}
