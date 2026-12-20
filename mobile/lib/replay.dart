import 'package:flutter/material.dart';
import 'coach.dart';
import 'monitor.dart';
import 'overview.dart';
import 'shared_failure.dart';

// Pure fixture. These services never enter Fleet, storage or an HTTP client.
List<Service> replayServices(int stage) {
  final start = DateTime.utc(2026, 12, 20, 21, 14, 45);
  return [
    for (final (name, code, latency) in [('portal', 200, 615), ('social', 301, 373)])
      buildExample(name, code, latency, start, stage),
  ];
}

Service buildExample(String name, int code, int latency, DateTime start, int stage) {
  final service = Service(endpoint('https://$name.example'));
  void record(int seconds, bool online) {
    service.record((code: online ? code : 0, ms: online ? latency : 0,
      at: start.add(Duration(seconds: seconds))));
  }
  for (var i = 7; i > 0; i--) {
    record(-10 * i, true);
  }
  if (stage >= 1) {
    record(0, false);
    record(8, false);
  }
  if (stage >= 2) record(20, true);
  if (stage >= 3) record(32, true);
  return service;
}

class Replay extends StatefulWidget {
  const Replay({super.key});
  @override
  State<Replay> createState() => _ReplayState();
}

class _ReplayState extends State<Replay> {
  int stage = 0;
  static const labels = ['Baseline', 'Offline', 'First response', 'Recovered'];
  static const notes = [
    '14 successful checks across two example services.',
    'Both services lose connectivity at 0s. A second failed check at 8s keeps both incidents open.',
    'At 20s each service responds once. Recovery needs two consecutive healthy checks.',
    'At 32s both incidents close. Four failed checks still count in the historical pass rate.',
  ];

  @override
  Widget build(BuildContext context) {
    final services = replayServices(stage);
    final diagnosis = sharedFailure(services);
    return Scaffold(
      appBar: AppBar(title: const Text('Incident replay')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('SIMULATION  /  OFFLINE', style: TextStyle(color: Colors.tealAccent, letterSpacing: 1.4)),
        const Text('Example data only. No network calls or saved changes.'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final (index, name) in labels.indexed)
            ChoiceChip(label: Text(name), selected: stage == index,
              onSelected: (_) => setState(() => stage = index)),
        ]),
        const SizedBox(height: 12),
        Text(notes[stage]),
        const SizedBox(height: 12),
        ServiceOverview(services, live: false, background: false),
        FilledButton(onPressed: () => setState(() => stage = (stage + 1) % labels.length),
          child: Text(stage == 3 ? 'Restart replay' : 'Next stage')),
        if (diagnosis != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(diagnosis)),
        Coach(services),
      ])),
    );
  }
}
