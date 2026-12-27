import 'dart:math';

// One-dimensional batch Isolation Forest. Include the candidate in the batch
// so a point beyond the previous maximum can be isolated from that maximum.
double isolationScore(List<int> values) {
  if (values.length < 2 || values.every((v) => v == values.first)) return .5;
  final random = Random(605);
  final limit = (log(values.length) / ln2).ceil();
  final target = values.last;
  double correction(int n) {
    var sum = 0.0;
    for (var i = 1; i < n; i++) { sum += 1 / i; }
    return 2 * (sum - (n-1)/n);
  }
  var total = 0.0;
  for (var tree = 0; tree < 64; tree++) {
    var subset = values;
    var depth = 0;
    while (depth < limit && subset.length > 1) {
      final lo = subset.reduce(min), hi = subset.reduce(max);
      if (lo == hi) break;
      final split = lo + random.nextDouble() * (hi-lo);
      subset = subset.where((v) => (v <= split) == (target <= split)).toList();
      depth++;
    }
    total += depth + correction(subset.length);
  }
  return pow(2, -total / (64 * correction(values.length))).toDouble();
}

typedef Delay = ({bool flagged, double score, int median, int margin});

Delay? detectDelay(List<int> previous, int latest) {
  if (previous.length < 12) return null;
  final sorted = previous.toList()..sort();
  final median = sorted[sorted.length ~/ 2];
  final deviations = sorted.map((x) => (x - median).abs()).toList()..sort();
  final margin = max(150, 4 * deviations[deviations.length ~/ 2]);
  final score = isolationScore([...previous, latest]);
  return (flagged: score >= .65 && latest > median + margin,
      score: score, median: median, margin: margin);
}

// A smoothed two-state model with a second-order estimate shrunk toward it.
// Evaluate one step ahead, keeping weights fixed for the final third.
class BreachModel {
  final counts = [0,0], fails = [0,0];
  final pairs = [0,0,0,0], pairFails = [0,0,0,0];
  final double prior;
  BreachModel(List<bool> train)
      : prior = (1 + train.where((b) => b).length) / (train.length+2) {
    for (int i=1;i<train.length;i++) {
      final k = train[i-1] ? 1 : 0;
      counts[k]++;
      if (train[i]) fails[k]++;
      if (i > 1) {
        final j = (train[i-2] ? 2 : 0) + k;
        pairs[j]++;
        if (train[i]) pairFails[j]++;
      }
    }
  }
  double predict(bool older, bool recent) {
    final k = recent ? 1 : 0;
    final j = (older ? 2 : 0) + k;
    final first = (fails[k]+1)/(counts[k]+2);
    return (pairFails[j]+8*first)/(pairs[j]+8);
  }
}

String forecast(List<bool> y) => riskEstimate(y).message;

({String message, double? value}) riskEstimate(List<bool> y) {
  if (y.length < 60) return (message:'Learning • ${y.length}/60 checks',value:null);
  final cut = y.length * 2 ~/ 3;
  final model = BreachModel(y.sublist(0,cut));
  final n = y.length-cut;
  final recent = y.skip(cut).where((v)=>v).length;
  if (model.counts.any((k)=>k<5) || recent==0 || recent==n) {
    return (message:'Insufficient variation to validate a forecast',value:null);
  }
  if (recent<3 || n-recent<3) return (message:'Forecast withheld • need three passes and three breaches in validation',value:null);
  var loss = 0.0, base = 0.0, early = 0.0, recentGap = 0.0;
  for (int i=cut;i<y.length;i++) {
    final actual = y[i] ? 1 : 0;
    final error = model.predict(y[i-2],y[i-1])-actual;
    final priorError = model.prior-actual;
    loss += error*error;
    base += priorError*priorError;
    if (i >= y.length-10) recentGap += error*error - priorError*priorError;
    if (i == cut + n ~/ 2 - 1) early = loss-base;
  }
  if (loss > .9*base || early >= 0 || loss-base-early >= 0) {
    return (message:'Forecast withheld • require 10% lower Brier error overall and improvement in both validation halves',value:null);
  }
  if (recentGap >= 0) {
    return (message:"Forecast withheld • the model did not beat the baseline over the last 10 checks",value:null);
  }
  final older = y[y.length-2], latest = y.last;
  final j = (older ? 2 : 0) + (latest ? 1 : 0);
  final p = model.predict(older,latest);
  return (value:p,message:'Experimental • ${(p*100).round()}% next-check breach risk\n'
      'Last two: ${older ? "breach" : "pass"} → ${latest ? "breach" : "pass"}. '
      '${model.pairFails[j]} breaches after ${model.pairs[j]} similar training pairs. '
      'Smoothed toward the one-check estimate.\n'
      'Brier ${(loss/n).toStringAsFixed(3)} vs ${(base/n).toStringAsFixed(3)} baseline • $n validation checks');
}

String resourceScore(Map data) {
  if (data['low'] is! bool || data['disk'] is! num || data['free'] is! num ||
      data['cpu'] is! num || data['disk'] <= 0 || data['free'] < 0 ||
      data['free'] > data['disk'] || data['cpu'] < 0) return 'Snapshot incomplete. Refresh device readings.';
  final low = data['low'] == true;
  final full = data['free']/data['disk'] <= .1;
  final busy = data['cpu'] > 80;
  final score = 100 - (low ? 40 : 0) - (full ? 35 : 0) - (busy ? 25 : 0);
  return [
    '$score/100 • resource headroom',
    if (low) '−40  Android memory pressure. Review open apps.',
    if (full) '−35  At most 10% storage free. Review downloads.',
    if (busy) '−25  App CPU above 80%. Repeat after animations stop.',
    if (score==100) 'No memory, storage or app CPU threshold crossed.',
    'Rule-based snapshot. Hardware condition is unknown.',
  ].join('\n');
}

// Replay at most 40 decisions. Each prefix excludes its target.
typedef Audit = ({int eligible, int issued, double loss, double baseline});

Audit auditForecasts(List<bool> history) {
  final start = max(60, history.length - 40);
  var issued = 0;
  var loss = 0.0, baseline = 0.0;
  for (var i = start; i < history.length; i++) {
    final prefix = history.sublist(0, i);
    final p = riskEstimate(prefix).value;
    if (p == null) continue;
    final prior = BreachModel(prefix.sublist(0, i * 2 ~/ 3)).prior;
    final y = history[i] ? 1 : 0;
    loss += (p-y)*(p-y);
    baseline += (prior-y)*(prior-y);
    issued++;
  }
  return (eligible:max(0,history.length-start), issued:issued, loss:loss, baseline:baseline);
}

String auditSummary(Audit a) {
  if (a.eligible == 0) return 'Replay starts after 61 checks.';
  final coverage = 'Replay issued ${a.issued} of ${a.eligible} possible forecasts.';
  if (a.issued == 0) return '$coverage No predictions to score.';
  return '$coverage\nMean squared error on issued forecasts\n'
      'Model ${(a.loss/a.issued).toStringAsFixed(3)}  •  Baseline ${(a.baseline/a.issued).toStringAsFixed(3)}\n'
      '${a.issued < 10 ? "Small sample. " : ""}Each prediction uses only earlier saved outcomes. Lower is better.';
}
