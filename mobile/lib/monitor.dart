import 'dart:convert';
import 'dart:io';

Uri endpoint(String input) {
  final uri = Uri.parse(input.trim());
  if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty ||
      uri.hasQuery || uri.hasFragment || uri.port < 1 || uri.port > 65535) {
    throw const FormatException('Use HTTPS without credentials, query or fragment.');
  }
  return uri;
}

typedef Result = ({int code, int ms, DateTime at});

Future<Result> measure(Uri uri) async {
  final client = HttpClient();
  final watch = Stopwatch()..start();
  Future<int> request() async {
    final req = await client.getUrl(uri);
    req.followRedirects = false;
    final response = await req.close();
    return response.statusCode;
  }
  var code = 0;
  try {
    code = await request().timeout(const Duration(seconds: 8));
  } catch (_) {
    // A transport failure is kept separate from a remote HTTP status.
  } finally {
    client.close(force: true);
  }
  return (code: code, ms: watch.elapsedMilliseconds, at: DateTime.now());
}

class Service {
  final Uri url;
  int limit = 1500;
  int get breaches => outcomes.reversed.take(rows.length).where((v)=>v).length;
  int get priority {
    if (!open || rows.isEmpty) return 0;
    if (good > 0) return 1;
    final code = rows.first.code;
    return code < 100 || code >= 500 ? 3 : 2;
  }
  String get severity => ['Clear','Recovering','Warning','Critical'][priority];
  final dependencies = <String>{};
  Service(this.url);
  final rows = <Result>[];
  final events = <String>[];
  final outcomes = <bool>[];
  bool open = false;
  int good = 0;
  String? signal;

  String? record(Result r, {int? sampledLimit}) {
    final previous = priority;
    final baseline = rows.where((x) => x.code >= 200 && x.code < 400)
        .map((x) => x.ms).toList()..sort();
    final median = baseline.isEmpty ? 0 : baseline[baseline.length ~/ 2];
    signal = baseline.length >= 5 && r.code != 0 && r.ms > median * 3 && r.ms > median + 200
        ? 'Unusual latency • baseline median ${median}ms' : null;
    rows.insert(0, r);
    if (rows.length > 20) rows.removeLast();
    final bad = r.code < 200 || r.code >= 400 || r.ms >= (sampledLimit ?? limit);
    outcomes.add(bad);
    if (outcomes.length > 240) outcomes.removeAt(0);
    good = bad ? 0 : good + 1;
    final escalated = open && previous < 3 && priority == 3;
    if ((bad && !open) || escalated || (open && good >= 2)) {
      open = bad;
      final reason = r.code == 0 ? 'Connection failed' : 'HTTP ${r.code} • ${r.ms}ms';
      final message = '${escalated ? "Escalated" : open ? "Incident opened" : "Recovered"} • $reason';
      events.insert(0, '$message\n${r.at.toString().split(".").first}');
      if (events.length > 20) events.removeLast();
      return message;
    }
    return null;
  }
}

extension Evidence on Service {
  String encode() => jsonEncode({
    'limit':limit, 'url':url.toString(), 'open':open, 'good':good, 'events':events,
    'dependencies':dependencies.toList(),
    'outcomes':outcomes, 'signal':signal,
    'rows':[for (final r in rows) [r.code,r.ms,r.at.microsecondsSinceEpoch]]
  });

  String get investigation {
    if (rows.isEmpty) return 'Run a check to collect evidence.';
    final r = rows.first;
    if (r.code == 0) return 'No HTTP response. Compare other services and check connectivity, DNS and certificate validity.';
    if (r.code >= 500) return 'HTTP ${r.code} from the server. Compare upstream logs and recent deployments.';
    if (r.code == 429) return 'HTTP 429 suggests rate limiting. Pause polling and review request quotas.';
    if (r.code >= 400) return 'HTTP ${r.code}. Verify the route and whether access requires authentication.';
    if (outcomes.last || signal != null) return '${r.ms} ms to response headers. Compare server timing with another network to isolate delay.';
    if (open) return 'One healthy response. Waiting for a second before resolving.';
    return 'No threshold breach in the latest check.';
  }
}

Service decodeService(String encoded) {
  final d = jsonDecode(encoded);
  final s = Service(endpoint(d['url']));
  s.limit = d['limit'] ?? 1500;
  s.open = d['open'];
  s.good = d['good'];
  s.dependencies.addAll(((d['dependencies'] ?? []) as List).cast<String>());
  s.events.addAll((d['events'] as List).cast<String>());
  s.outcomes.addAll((d['outcomes'] as List).cast<bool>());
  s.signal = d['signal'];
  for (final r in d['rows']) {
    s.rows.add((code:r[0] as int, ms:r[1] as int, at:DateTime.fromMicrosecondsSinceEpoch(r[2])));
  }
  return s;
}

// Laplace-smoothed two-state Markov model. Hold out the last third in time order.
String forecast(List<bool> y) {
  if (y.length < 60) return 'Learning • ${y.length}/60 checks';
  final cut = y.length * 2 ~/ 3;
  final counts = [0,0], fails = [0,0];
  for (int i=1;i<cut;i++) {
    final state = y[i-1] ? 1 : 0;
    counts[state]++;
    if (y[i]) fails[state]++;
  }
  final prior = (1 + y.take(cut).where((b) => b).length)/(cut+2);
  double predict(bool prev) {
    final k = prev ? 1 : 0;
    return (fails[k]+1)/(counts[k]+2);
  }
  final test = y.skip(cut).toSet();
  if (counts.any((n) => n < 5) || test.length != 2) return 'Insufficient variation to validate a forecast';
  double loss = 0, base = 0;
  for (int i=cut;i<y.length;i++) {
    final outcome = y[i] ? 1 : 0;
    final error = predict(y[i-1])-outcome;
    loss += error*error;
    base += (prior-outcome)*(prior-outcome);
  }
  final recent = y.skip(cut).where((v) => v).length;
  if (recent < 3 || y.length - cut - recent < 3) {
    return 'Forecast withheld • need at least three passes and three breaches in validation';
  }
  if (loss >= base) return 'Forecast withheld • no improvement over the base rate';
  final n = y.length-cut;
  return 'Experimental • ${(predict(y.last)*100).round()}% risk of a breach next check'
      '\nMarkov v2 • $n validation checks • Brier ${(loss/n).toStringAsFixed(3)} vs ${(base/n).toStringAsFixed(3)}';
}
