import 'prediction.dart';
import 'package:flutter/material.dart';
import 'monitor.dart';
import 'replay.dart';
import 'shared_failure.dart';

String answer(List<Service> fleet, Service s, String input) {
  final q = input.trim().toLowerCase();
  if (s.rows.isEmpty) return 'Run a check on Services first.';
  final row = s.rows.first;
  if (RegExp(r'isolation|anomaly|unusual|maintenance').hasMatch(q)) {
    return '${latencyEvidence(s)}\n${verification(s)}';
  }
  if (RegExp(r'crash|battery|memory|phone|ram\b').hasMatch(q)) {
    return 'These checks cover HTTPS only. Open Apps for Android exit records or Device for phone readings.';
  }
  if (RegExp(r'shared|both|together|network|dns|common').hasMatch(q)) {
    return sharedFailure(fleet) ?? 'No overlapping connection failures on distinct hosts in the latest retained incidents. Compare another network before drawing conclusions.';
  }
  if (RegExp(r'risk|predict|forecast|next check|will it').hasMatch(q)) {
    return '${forecast(s.outcomes)}\nThis estimates a threshold breach on the next sample. It cannot predict exact downtime.';
  }
  if (RegExp(r'slow|latency|anomal|speed|trend').hasMatch(q)) {
    if (row.code == 0) return 'The last connection produced no HTTP response. There is no response latency to compare.';
    final previous = s.rows.skip(1).where((r) => r.code >= 200 && r.code < 400)
        .map((r) => r.ms).toList()..sort();
    if (previous.length >= 12 || row.code < 200 || row.code >= 400) return latencyEvidence(s);
    final latest = 'Latest response in ${row.ms} ms. Current limit ${s.limit} ms.';
    if (previous.length < 5) return '$latest Collect five earlier HTTP successes for a baseline.';
    final median = previous[previous.length ~/ 2];
    final spread = previous.map((v) => (v - median).abs()).toList()..sort();
    final margin = (4 * spread[spread.length ~/ 2]).clamp(150, double.infinity);
    final flag = row.ms > median + margin;
    return '$latest Earlier median ${median} ms across ${previous.length} checks. '
        '${flag ? "Unusual delay. Repeat on another network." : "No unusual delay against this baseline."}';
  }
  if (RegExp(r'pass|percent|rate|history|how many').hasMatch(q)) {
    final n = s.rows.length;
    return '${n-s.breaches} of $n checks passed (${(100*(n-s.breaches)/n).toStringAsFixed(1)}%). '
        'Failed samples remain after recovery. This measures checks, not elapsed uptime.';
  }
  if (RegExp(r'fail|why|cause|recover|status|fix|wrong|incident|verify|happen|down|error').hasMatch(q)) {
    final episode = latestFailure(s);
    final elapsed = episode?.end == null ? '' :
        ' Recorded interval: ${episode!.end!.difference(episode.start).inSeconds}s.';
    final last = row.code == 0 ? 'No HTTP response' : 'HTTP ${row.code} in ${row.ms} ms';
    final advice = s.open ? s.investigation : episode != null
        ? 'A connection failed earlier. Two healthy checks confirmed recovery.'
        : s.investigation;
    final redirect = row.code >= 300 && row.code < 400 ? ' The redirect destination was not checked.' : '';
    final shared = sharedFailure(fleet);
    return '${s.severity} • $last. $advice$elapsed$redirect'
        '${shared == null ? "" : "\n\nAcross monitored services\n$shared"}';
  }
  return 'I can explain status, shared failures, pass rate, latency and forecast risk. Try a suggestion below.';
}

class OfflineAssistant extends StatefulWidget {
  final List<Service> services;
  final bool simulation;
  const OfflineAssistant(this.services, {super.key, this.simulation = false});
  @override
  State<OfflineAssistant> createState() => _OfflineAssistantState();
}

class _OfflineAssistantState extends State<OfflineAssistant> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final turns = <(String,String)>[];
  late final fleet = widget.services.where((s) => s.rows.isNotEmpty)
      .map((s) => decodeService(s.encode())).toList();
  int index = 0;
  int point = 0;
  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void ask(String question) {
    if (question.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      turns.add((question.trim(), answer(fleet, fleet[index], question)));
      if (turns.length > 8) turns.removeAt(0);
      input.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = fleet.isEmpty ? null : fleet[index];
    final sample = service?.rows[point];
    return Scaffold(
      appBar: AppBar(title: const Text('Offline assistant'), actions: [
        IconButton(tooltip: 'Clear conversation', icon: const Icon(Icons.delete_outline),
          onPressed: () => setState(() { turns.clear(); input.clear(); })),
      ]),
      body: SafeArea(child: Column(children: [
        Expanded(child: SingleChildScrollView(controller: scroll, padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.simulation ? 'SIMULATED CHECKS' : 'LOCAL SNAPSHOT',
              style: const TextStyle(color: Colors.tealAccent, letterSpacing: 1.6)),
            const Text('Rule-based answers stay on this screen. Reopen to refresh.'),
            if (service == null) ...[
              const SizedBox(height: 24),
              const Text('Run a service check or explore an example.'),
              FilledButton(onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => OfflineAssistant(replayServices(3), simulation: true))),
                child: const Text('Try sample incident')),
            ] else if (sample != null) ...[
              DropdownButton<int>(value: index, isExpanded: true,
                items: [for (final (i,s) in fleet.indexed)
                  DropdownMenuItem(value: i, child: Text('${s.url.authority}${s.url.path}', overflow: TextOverflow.ellipsis))],
                onChanged: (i) { if (i != null) setState(() {
                  index = i; point = 0; turns.clear(); input.clear();
                }); }),
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Response history • ${service.severity}', style: Theme.of(context).textTheme.titleMedium),
                  const Text('Oldest to latest • tap a bar to inspect'),
                  SizedBox(height: 86, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (int i = service.rows.length - 1; i >= 0; i--)
                      Expanded(child: Semantics(button: true, selected: point == i,
                        label: 'Check ${service.rows.length-i}',
                        child: GestureDetector(behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => point = i),
                          child: Container(alignment: Alignment.bottomCenter, padding: const EdgeInsets.all(2),
                            color: point == i ? Colors.white12 : null,
                            child: Container(height: 9 + 65 * (service.rows[i].ms / service.limit).clamp(0.0,1.0).toDouble(),
                              color: service.outcomes[service.outcomes.length-1-i] ? Colors.orangeAccent : Colors.tealAccent))))),
                  ])),
                  Text('Check ${service.rows.length-point} • ${sample.code == 0 ? "No response" : "HTTP ${sample.code} • ${sample.ms} ms"}'),
                  Text(sample.at.toString().split('.').first),
                  const Text('Amber marks a breach. Bar height caps at the current limit. Answers use the latest check.', style: TextStyle(fontSize: 12)),
                ]))),
              Wrap(spacing: 6, children: [
                for (final q in ['What happened?', 'Shared failures', 'Latency', 'Pass rate', 'Forecast risk', 'Anomaly check'])
                  ActionChip(label: Text(q), onPressed: () => ask(q)),
              ]),
              for (final turn in turns) Card(child: Padding(padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(turn.$1, style: const TextStyle(color: Colors.tealAccent)),
                  const SizedBox(height: 8), SelectableText(turn.$2),
                ]))),
            ],
          ]))),
        if (service != null) Padding(padding: const EdgeInsets.all(12), child: TextField(
          controller: input, maxLength: 240, onSubmitted: ask, textInputAction: TextInputAction.send,
          decoration: InputDecoration(labelText: 'Ask about this service', counterText: '',
            border: const OutlineInputBorder(), suffixIcon: IconButton(icon: const Icon(Icons.send),
              tooltip: 'Ask offline', onPressed: () => ask(input.text))))),
      ])),
    );
  }
}
