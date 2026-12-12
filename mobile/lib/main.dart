import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';

typedef Reading = ({String engine, List<({DateTime time, double ms})> history});
const server = 'http://127.0.0.1:8000';

Future<Reading> probe() async {
  final client = HttpClient();
  Future<Reading> fetch() async {
    final request = await client.postUrl(Uri.parse('$server/api/v1/check'));
    final response = await request.close();
    if (response.statusCode == 503) throw const HttpException('Database unavailable');
    if (response.statusCode != 200) throw const FormatException();
    final data = jsonDecode(await utf8.decoder.bind(response).join());
    final history = [
      for (final row in data['history'] as List)
        (time: DateTime.parse(row['time']).toLocal(), ms: (row['ms'] as num).toDouble())
    ];
    if (data['status'] != 'ok' || history.isEmpty) throw const FormatException();
    return (engine: data['engine'] as String, history: history);
  }
  try {
    return await fetch().timeout(const Duration(seconds: 7));
  } finally {
    client.close(force: true);
  }
}

void main() => runApp(const FailureMind());

class FailureMind extends StatelessWidget {
  final Future<Reading> Function() load;
  const FailureMind({super.key, this.load = probe});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xff52e1bd), brightness: Brightness.dark)),
    home: Dashboard(load),
  );
}

class Dashboard extends StatefulWidget {
  final Future<Reading> Function() load;
  const Dashboard(this.load, {super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int page = 0;
  Reading? reading;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      reading = await widget.load().timeout(const Duration(seconds: 8));
    } on HttpException {
      error = 'Database unavailable. Check the database and try again.';
    } catch (_) {
      error = 'Check failed. Verify the API and USB connection, then retry.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = reading;
    final theme = Theme.of(context);
    final accent = error == null ? theme.colorScheme.primary : theme.colorScheme.error;
    return Scaffold(
      appBar: AppBar(title: const Text('FailureMind'), leading: Icon(Icons.monitor_heart_outlined, color: accent)),
      body: SafeArea(child: RefreshIndicator(onRefresh: refresh, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          Text(page == 0 ? 'Overview' : 'Check history', style: theme.textTheme.headlineLarge),
          const SizedBox(height: 18),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!, style: TextStyle(color: accent)),
          if (data != null) ...[
            if (page == 0) Card(child: Padding(padding: const EdgeInsets.all(22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LAST SUCCESSFUL CHECK', style: TextStyle(color: accent, letterSpacing: 1.4)),
                const SizedBox(height: 16),
                Text('${data.history.first.ms.toStringAsFixed(2)} ms', style: theme.textTheme.displaySmall),
                Text('${data.engine} • Connect and query'),
                const Divider(height: 34),
                Text('API and database responded at ${data.history.first.time.toString().split(".").first}'),
              ]))),
            if (page == 1) for (final row in data.history)
              ListTile(leading: const Icon(Icons.check_circle_outline), title: Text('${row.ms.toStringAsFixed(2)} ms'),
                subtitle: Text(row.time.toString().split('.').first)),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(onPressed: busy ? null : refresh, icon: const Icon(Icons.refresh),
            label: Text(busy ? 'Checking…' : error == null ? 'Run check' : 'Retry')),
          const SizedBox(height: 18),
          const Text('Local development • USB\nChecks run on launch and on request. History shows up to 10 successful checks.'),
        ],
      ))),
      bottomNavigationBar: NavigationBar(selectedIndex: page, onDestinationSelected: (i) => setState(() => page = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
        ]),
    );
  }
}
