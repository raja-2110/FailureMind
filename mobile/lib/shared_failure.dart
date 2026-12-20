import 'monitor.dart';

// Only compare the latest incident per service. Use the original sampled
// outcomes so changing the latency threshold cannot rewrite history.
typedef Episode = ({String host, DateTime start, DateTime? end});

Episode? latestFailure(Service service) {
  DateTime? start, end;
  var healthy = 0;
  if (service.outcomes.length < service.rows.length) return null;
  final offset = service.outcomes.length - service.rows.length;
  for (var i = 0; i < service.rows.length; i++) {
    final row = service.rows[service.rows.length - i - 1];
    if (service.outcomes[offset + i]) {
      if (healthy >= 2) start = end = null;
      if (row.code == 0) start ??= row.at;
      healthy = 0;
    } else if (++healthy == 2 && start != null) {
      end = row.at;
    }
  }
  if (start == null) return null;
  return (host: service.url.host, start: start, end: end);
}

String? sharedFailure(List<Service> services) {
  final episodes = services.map(latestFailure).whereType<Episode>().toList()
    ..sort((a, b) => b.start.compareTo(a.start));
  for (final anchor in episodes) {
    final group = episodes.where((e) =>
        !e.start.isAfter(anchor.start) &&
        anchor.start.difference(e.start) <= const Duration(seconds: 10) &&
        (e.end == null || e.end!.isAfter(anchor.start))).toList();
    final hosts = group.map((e) => e.host).toSet();
    if (hosts.length < 2) continue;
    final first = group.last.start;
    final ends = group.map((e) => e.end).whereType<DateTime>().toList()..sort();
    final state = ends.length == group.length
        ? 'Recovered • ${ends.last.difference(first).inSeconds}s between first failure and last recovery'
        : 'Recovery pending';
    return '${hosts.join(", ")}\n$state\n'
        'No HTTP response from ${hosts.length} hosts within 10 seconds. '
        'A shared network or DNS issue is possible. Check connectivity and retry. '
        'These checks alone cannot confirm a server outage.';
  }
  return null;
}

List<Service> restoreEntries(List<String> entries, {required bool legacy}) {
  final valid = <Service>[];
  for (final entry in entries) {
    try {
      final service = legacy ? Service(endpoint(entry)) : decodeService(entry);
      if (service.outcomes.length >= service.rows.length) valid.add(service);
    } catch (_) {
      // Continue to the next record. Do not log private URLs.
    }
  }
  return valid;
}
