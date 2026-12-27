export 'models.dart' show forecast;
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
  int _limit = 1500;
  int _consistent = 0;
  int get limit => _limit;
  set limit(int value) {
    if (value <= 0) throw const FormatException('Invalid service limit');
    if (_limit != value) _consistent = 0;
    _limit = value;
  }

  List<bool> get forecastHistory => outcomes.sublist(outcomes.length - _consistent);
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
    if ((sampledLimit ?? limit) != limit) {
      _consistent = 0;
    } else if (_consistent < outcomes.length) {
      _consistent++;
    }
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
    'consistent':_consistent, 'outcomes':outcomes, 'signal':signal,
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
  // Older records lack per-limit provenance. Keep the history for reports.
  s._consistent = d['consistent'] ?? 0;
  if (s.outcomes.length > 240 || s.events.length > 20 || s.good < 0 ||
      s._consistent < 0 || s._consistent > s.outcomes.length ||
      d['rows'] is! List || d['rows'].length > 20 ||
      d['rows'].length > s.outcomes.length) {
    throw const FormatException('Inconsistent monitoring history');
  }
  s.signal = d['signal'];
  for (final r in d['rows']) {
    if (r is! List || r.length != 3 || r[0] is! int || r[1] is! int ||
        r[0] < 0 || r[0] > 599 || r[1] < 0) {
      throw const FormatException('Invalid check');
    }
    s.rows.add((code:r[0] as int, ms:r[1] as int, at:DateTime.fromMicrosecondsSinceEpoch(r[2])));
  }
  return s;
}
