import 'fleet.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';

typedef Metric = ({int status, double ms, DateTime time});
typedef Incident = ({String reason, DateTime opened, DateTime? closed});
typedef Reading = ({List<Metric> samples, List<Incident> events, String engine, String operatorName, List<({DateTime time, double ms})> history});


Future<Reading> probe(String server, String token) async {
  final client = HttpClient();
  Future<Reading> fetch() async {
    final request = await client.postUrl(Uri.parse('$server/api/v1/check'));
    request.followRedirects = false;
    if (token.isNotEmpty) request.headers.set('Authorization', 'Bearer $token');
    final response = await request.close();
    if (response.statusCode == 401 || response.statusCode == 403) throw const AccessDenied();
    if (response.statusCode == 503) throw const HttpException('Database unavailable');
    if (response.statusCode != 200) throw const FormatException();
    final data = jsonDecode(await utf8.decoder.bind(response).join());
    final history = [
      for (final row in data['history'] as List)
        (time: DateTime.parse(row['time']).toLocal(), ms: (row['ms'] as num).toDouble())
    ];
    if (data['status'] != 'ok' || history.isEmpty) throw const FormatException();
    final monitor = data['monitoring'];
    final samples = <Metric>[
      for (final r in monitor['samples'] as List)
        (status: r['status'] as int, ms: (r['ms'] as num).toDouble(),
         time: DateTime.parse(r['time']).toLocal())
    ];
    final events = <Incident>[
      for (final r in monitor['incidents'] as List)
        (reason: r['reason'] as String, opened: DateTime.parse(r['opened']).toLocal(),
         closed: r['closed'] == null ? null : DateTime.parse(r['closed']).toLocal())
    ];
    return (operatorName: data["operator"] as String? ?? "Local", samples: samples, events: events, engine: data['engine'] as String, history: history);
  }
  try {
    return await fetch().timeout(const Duration(seconds: 7));
  } finally {
    client.close(force: true);
  }
}

class AccessDenied implements Exception { const AccessDenied(); }

void main() => runApp(const FailureMind());

class FailureMind extends StatelessWidget {
  final Future<Reading> Function()? load;
  const FailureMind({super.key, this.load});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      scaffoldBackgroundColor:const Color(0xff09131f),
      appBarTheme:const AppBarTheme(backgroundColor:Color(0xff09131f),scrolledUnderElevation:0),
      cardTheme:CardThemeData(color:const Color(0xff142332),elevation:0,
        margin:const EdgeInsets.symmetric(vertical:6),
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18),side:const BorderSide(color:Color(0xff23374a)))),
      navigationBarTheme:const NavigationBarThemeData(
        backgroundColor:Color(0xff111f2e),indicatorColor:Color(0xff1a504d),height:72),
      inputDecorationTheme:const InputDecorationTheme(filled:true,border:OutlineInputBorder()),
      colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xff52e1bd), brightness: Brightness.dark)),
    home: load != null ? Dashboard(load!) : Fleet((server,token) =>
      Dashboard(() => probe(server, token), origin: server)),
  );
}

class Dashboard extends StatefulWidget {
  final Future<Reading> Function() load;
  final String origin;
  const Dashboard(this.load, {super.key, this.origin = 'Local'});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> with WidgetsBindingObserver {
  Timer? timer;
  bool live = false;

  void schedule(bool active) {
    timer?.cancel();
    if (live && active) {
      timer = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    schedule(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String stamp(DateTime t) => t.toString().split('.').first;

  List<Widget> overview(Reading data) {
    final rows = data.samples;
    if (rows.isEmpty) {
      return [const ListTile(title: Text('Waiting for telemetry'),
        subtitle: Text('Waiting for the server to receive a sample.'))];
    }
    final last = rows.first;
    final stale = DateTime.now().difference(last.time).inSeconds > 20;
    final active = data.events.any((item) => item.closed == null);
    final errors = rows.where((r) => r.status >= 500).length;
    final peak = rows.map((r) => r.ms).reduce((a,b) => a > b ? a : b);
    return [
      const Text('DEMO SERVICE   /   HTTP'),
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(stale ? 'No recent data' : active ? 'Incident open' : 'Operational',
            style: Theme.of(context).textTheme.headlineSmall),
          Text('Last response   HTTP ${last.status}  •  ${last.ms.toStringAsFixed(1)} ms'),
          Text(stamp(last.time)),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final r in rows.reversed)
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 1),
                child: Container(height: 4 + 52 * r.ms / (peak > 0 ? peak : 1),
                  color: r.status >= 500 || r.ms >= 500 ? Colors.orange : Colors.tealAccent)))
          ]),
          const SizedBox(height: 10),
          Text('Last ${rows.length} requests  •  ${(100*errors/rows.length).toStringAsFixed(1)}% 5xx'),
          Text('Peak latency  ${peak.toStringAsFixed(1)} ms'),
        ]))),
    ];
  }

  int page = 0;
  Reading? reading;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() {busy = true; error = null;});
    try {
      reading = await widget.load().timeout(const Duration(seconds: 8));
     } on AccessDenied {
      error = 'Access denied. Go back and check the viewer token.';
    } on HttpException {
      error = 'Database unavailable. Check the database and try again.';
    } catch (_) {
      error = 'Check failed. Verify the server address and connection, then retry.';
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
      appBar: AppBar(title: const Text('FailureMind'), automaticallyImplyLeading: true),
      body: SafeArea(child: RefreshIndicator(onRefresh: refresh, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          Text(['Overview', 'Check history', 'Incidents'][page], style: theme.textTheme.headlineLarge),
          const SizedBox(height: 18),
          SwitchListTile(contentPadding: EdgeInsets.zero,
            title: const Text('Live updates'), subtitle: const Text('Every 5 seconds while open'),
            value: live, onChanged: (value) {
              setState(() => live = value);
              schedule(true);
              if (value) refresh();
            }),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!, style: TextStyle(color: accent)),
          if (data != null) ...[
            if (page == 0 && error == null) ...overview(data),
            if (page == 2) ...[
              const Text('Demo HTTP • Opens on 5xx or latency ≥500 ms. Two consecutive healthy requests resolve it.'),
              if (error != null) const Text('Last known results'),
              if (data.events.isEmpty) const Text('No recorded incidents'),
              for (final event in data.events)
                Card(child: ListTile(
                  leading: Icon(event.closed == null ? Icons.warning_amber : Icons.check_circle_outline),
                  title: Text(event.closed == null ? 'Open' : 'Resolved'),
                  subtitle: Text('${event.reason}\nOpened ${stamp(event.opened)}'
                    '${event.closed == null ? "" : "\nResolved ${stamp(event.closed!)}"}'),
                )),
            ],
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
          Text('${widget.origin} • ${data?.operatorName ?? "Disconnected"}'),
        ],
      ))),
      bottomNavigationBar: NavigationBar(selectedIndex: page, onDestinationSelected: (i) => setState(() => page = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.notifications_none), label: 'Incidents'),
        ]),
    );
  }
}
