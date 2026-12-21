import 'package:flutter/material.dart';
import 'monitor.dart';

class ServiceOverview extends StatelessWidget {
  const ServiceOverview(this.services, {super.key, required this.live, required this.background});
  final List<Service> services;
  final bool live;
  final bool background;

  @override
  Widget build(BuildContext context) {
    final total = services.fold<int>(0, (n, s) => n + s.rows.length);
    final failed = services.fold<int>(0, (n, s) => n + s.breaches);
    final passed = total - failed;
    final open = services.where((s) => s.open).length;
    final critical = services.where((s) => s.priority == 3).length;
    final pending = services.where((s) => s.rows.isEmpty).length;
    final color = critical > 0 ? const Color(0xffff978c)
        : open > 0 ? Colors.amberAccent
        : pending > 0 ? Colors.lightBlueAccent : Colors.tealAccent;
    final state = open > 0 ? '$open open • $critical critical'
        : pending > 0 ? '$pending awaiting checks' : 'No open incidents';
    final mode = [if (live) 'Live', if (background) 'Background'].join(' + ');
    final ratio = total == 0 ? 0.0 : passed / total;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xff13383e), Color(0xff142339)]),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xff30505a)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 10, runSpacing: 4, children: [
            Text('${services.length} monitored', style: const TextStyle(color: Colors.white70)),
            Text(mode.isEmpty ? 'Manual checks' : mode),
          ]),
          const SizedBox(height: 8),
          Text(state, style: TextStyle(color: color, fontSize: 21, fontWeight: FontWeight.w700)),
          if (open > 0 && pending > 0) Text('$pending awaiting checks'),
          if (total > 0) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 6, children: [
              for (final group in [
                (passed, 'passed', Colors.tealAccent),
                (failed, 'breached', Colors.orangeAccent),
              ])
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.circle, size: 8, color: group.$3),
                  const SizedBox(width: 5),
                  Flexible(child: Text('${group.$1} ${group.$2}', style: const TextStyle(fontSize: 12))),
                ]),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${(100 * ratio).toStringAsFixed(1)}% passed',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('$passed of $total checks'),
            ]),
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              duration: const Duration(milliseconds: 350),
              tween: Tween<double>(begin: 0, end: ratio),
              builder: (_, value, child) => LinearProgressIndicator(
                value: value, minHeight: 7, borderRadius: BorderRadius.circular(6),
                color: Colors.tealAccent, backgroundColor: Colors.orangeAccent,
                semanticsLabel: 'Sampled check pass rate',
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class IncidentEntry extends StatelessWidget {
  const IncidentEntry(this.event, {super.key});
  final String event;

  @override
  Widget build(BuildContext context) {
    final parts = event.split('\n');
    final recovered = event.startsWith('Recovered');
    final color = recovered ? Colors.tealAccent : Colors.amberAccent;
    return Card(child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(recovered ? Icons.check_circle_outline : Icons.warning_amber, color: color),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(parts.first, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          if (parts.length > 1) ...[
            const SizedBox(height: 4),
            Text(parts.last, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ],
        ])),
      ]),
    ));
  }
}
