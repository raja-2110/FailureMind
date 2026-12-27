import 'dart:math';
import 'package:failuremind/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cold start and constant streams never fabricate scores', () {
    expect(auditForecasts(List.filled(60,false)).eligible,0);
    final a = auditForecasts(List.filled(240,true));
    expect(a.eligible,40);
    expect(a.issued,0);
    expect(auditSummary(a),contains('No predictions'));
  });

  test('the held-out outcome changes loss but cannot affect its forecast', () {
    final h = List.generate(60,(i)=>i.isOdd);
    final p = riskEstimate(h).value!;
    for (final target in [false,true]) {
      final a = auditForecasts([...h,target]);
      expect(a.issued,1);
      expect(a.loss,closeTo(pow(p-(target?1:0),2),1e-10));
      expect(a.baseline,.25);
    }
  });

  test('recent reversal overrides strong earlier evidence', () {
    final history = List.generate(230,(i)=>i.isOdd);
    expect(riskEstimate(history).value,isNotNull);
    final changed = riskEstimate([...history,...List.filled(10,true)]);
    expect(changed.value,isNull);
    expect(changed.message,contains('last 10'));
  });

  test('synthetic rolling evaluation and CPU timing', () {
    for (final mode in ['independent','clusters','shift']) {
      final rng = Random(1843);
      var count = 0, eligible = 0;
      var loss = 0.0, base = 0.0;
      final times = <int>[];
      for (var trial=0;trial<100;trial++) {
        final history = <bool>[];
        for (var i=0;i<240;i++) {
          final clustered = mode=='clusters' || (mode=='shift' && i<200);
          final probability = clustered ? (history.isNotEmpty && history.last ? .8 : .05) : .2;
          history.add(rng.nextDouble()<probability);
        }
        final watch = Stopwatch()..start();
        final a = auditForecasts(history);
        times.add(watch.elapsedMicroseconds);
        count+=a.issued;
        eligible+=a.eligible;
        loss+=a.loss;
        base+=a.baseline;
      }
      times.sort();
      expect(eligible,4000);
      expect(count,inInclusiveRange(0,eligible));
      if (mode=='clusters') {
        expect(count,greaterThan(2000));
        expect(loss,lessThan(base));
      }
      // ignore: avoid_print
      print('RC10BENCH $mode $count/$eligible lossSum=$loss baseSum=$base p95us=${times[94]}');
    }
  });
}
