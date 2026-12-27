import 'package:flutter/material.dart';
import 'monitor.dart';
import 'shared_failure.dart';

String localBrief(List<Service> services, int topic) {
  final checked = services.where((s) => s.rows.isNotEmpty).toList()
    ..sort((a,b) => b.priority.compareTo(a.priority));
  if (checked.isEmpty) return 'Check a service first.';
  if (topic == 1) {
    return sharedFailure(checked) ??
        'No overlapping connection failures found across different hosts in the latest retained episodes. Check individual response codes.';
  }
  if (topic == 2) {
    return checked.map((s) => '${s.url.authority}${s.url.path}\n${forecast(s.forecastHistory)}').join('\n\n');
  }
  return checked.map((s) {
    final row = s.rows.first;
    final status = row.code == 0 ? 'No response' : 'HTTP ${row.code} in ${row.ms} ms';
    final hint = row.code >= 300 && row.code < 400
        ? ' Redirect destination was not checked.'
        : s.priority == 1 ? ' Waiting for a second healthy response.'
        : s.open ? ' Open Investigate for verification steps.' : '';
    return '${s.url.authority}${s.url.path} • ${s.severity}\n$status • ${s.breaches}/${s.rows.length} breached.$hint';
  }).join('\n\n');
}

class Coach extends StatefulWidget {
  const Coach(this.services, {super.key});
  final List<Service> services;
  @override
  State<Coach> createState() => _CoachState();
}

class _CoachState extends State<Coach> {
  int topic = 0;
  @override
  Widget build(BuildContext context) => Card(child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Offline investigation', style: Theme.of(context).textTheme.titleLarge),
      const Text('Based on saved checks • stays on this phone'),
      const SizedBox(height: 8),
      Wrap(spacing: 6, children: [
        for (final (index, title) in ['Triage', 'Shared failures', 'Next check'].indexed)
          ChoiceChip(label: Text(title), selected: topic == index,
            onSelected: (_) => setState(() => topic = index)),
      ]),
      const SizedBox(height: 10),
      SelectableText(localBrief(widget.services, topic)),
    ]),
  ));
}
