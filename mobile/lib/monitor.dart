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
  Service(this.url);
  final rows = <Result>[];
  final events = <String>[];
  bool open = false;
  int good = 0;
  String? signal;

  String? record(Result r) {
    final baseline = rows.where((x) => x.code >= 200 && x.code < 400)
        .map((x) => x.ms).toList()..sort();
    final median = baseline.isEmpty ? 0 : baseline[baseline.length ~/ 2];
    signal = baseline.length >= 5 && r.code != 0 && r.ms > median * 3 && r.ms > median + 200
        ? 'Unusual latency • baseline median ${median}ms' : null;
    rows.insert(0, r);
    if (rows.length > 20) rows.removeLast();
    final bad = r.code < 200 || r.code >= 400 || r.ms >= 1500;
    good = bad ? 0 : good + 1;
    if ((bad && !open) || (open && good >= 2)) {
      open = bad;
      final reason = r.code == 0 ? 'Connection failed' : 'HTTP ${r.code} • ${r.ms}ms';
      final message = '${open ? "Incident opened" : "Recovered"} • $reason';
      events.insert(0, '$message\n${r.at.toString().split(".").first}');
      if (events.length > 20) events.removeLast();
      return message;
    }
    return null;
  }
}
