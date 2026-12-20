import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'analysis.dart';

typedef Results = Map<String, bool>;

Results validateReadings(Map<String, dynamic> data) {
  bool capacity(dynamic total, dynamic free) =>
      total is num && total.isFinite && total > 0 &&
      free is num && free >= 0 && free <= total;
  final battery = data['battery'];
  final cpu = data['cpu'];
  final network = data['network'];
  return {
    'Battery level': battery is num && battery >= 0 && battery <= 100,
    'Memory': capacity(data['ram'], data['available']),
    'Storage': capacity(data['disk'], data['free']),
    'App CPU': cpu is num && cpu.isFinite && cpu >= 0,
    'Network status': network is Map && network['kind'] is String &&
        network['kind'].isNotEmpty && network['validated'] is bool,
  };
}

Future<bool> checkPreferences() async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'diagnostic.${DateTime.now().microsecondsSinceEpoch}';
  bool read = false;
  bool removed = false;
  try {
    if (await prefs.setBool(key, true)) {
      await prefs.reload();
      read = prefs.getBool(key) == true;
    }
  } finally {
    removed = await prefs.remove(key);
  }
  return read && removed;
}

Future<Results> runChecks() async {
  const channel = MethodChannel('failuremind/alerts');
  Map<String, dynamic>? data;
  try {
    data = await channel.invokeMapMethod<String, dynamic>('health')
        .timeout(const Duration(seconds: 5));
  } catch (_) {
    // Independent checks can still run without Android readings.
  }
  final results = validateReadings(data ?? {});
  Future<bool> attempt(Future<bool> Function() test) async {
    try {
      return await test().timeout(const Duration(seconds: 8));
    } catch (_) {
      return false;
    }
  }
  results['Save and read settings'] = await attempt(checkPreferences);
  results['Create a sample PDF'] = await attempt(() async {
    final bytes = await reliabilityPdf([
      {'active': false, 'checks': 2, 'breaches': 0, 'p95': 50, 'last': 200}
    ]);
    return String.fromCharCodes(bytes.take(5)) == '%PDF-';
  });
  return results;
}

String reportText(Results results) => [
  'FailureMind RC4 Preview 4 phone check',
  for (final item in results.entries)
    '${item.key}: ${item.value ? "OK" : "Unavailable"}',
].join('\n');

class PhoneCheck extends StatefulWidget {
  const PhoneCheck({super.key});

  @override
  State<PhoneCheck> createState() => _PhoneCheckState();
}

class _PhoneCheckState extends State<PhoneCheck> {
  late Future<Results> checks = runChecks();

  Future<void> copy(Results results) async {
    String message = 'Results copied';
    try {
      await Clipboard.setData(ClipboardData(text: reportText(results)));
    } catch (_) {
      message = 'Could not copy results';
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Phone check')),
    body: SafeArea(child: FutureBuilder<Results>(
      future: checks,
      builder: (context, snapshot) {
        final done = snapshot.connectionState == ConnectionState.done;
        final results = done ? snapshot.data : null;
        final passed = results?.values.where((ok) => ok).length;
        return ListView(padding: const EdgeInsets.all(18), children: [
          Text(!done ? 'Checking…' : results == null ? 'Check interrupted' :
              '${passed} of ${results.length} checks passed',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          const Text('Tests app features on this phone. An unavailable reading can mean Android limits access. It does not indicate hardware damage.'),
          if (!done) const LinearProgressIndicator(),
          if (results != null) ...[
            for (final item in results.entries)
              ListTile(contentPadding: EdgeInsets.zero,
                leading: Icon(item.value ? Icons.check_circle_outline : Icons.info_outline,
                  color: item.value ? Colors.tealAccent : Colors.amber),
                title: Text(item.key),
                trailing: Text(item.value ? 'OK' : 'Unavailable')),
            const Text('Only check names, results and app version are copied.'),
            FilledButton(onPressed: () => copy(results), child: const Text('Copy results')),
          ],
          if (done) TextButton(onPressed: () => setState(() => checks = runChecks()),
            child: const Text('Run again')),
        ]);
      },
    )),
  );
}
