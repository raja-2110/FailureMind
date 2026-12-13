import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'monitor.dart';

class Fleet extends StatefulWidget {
  final Widget Function(String, String) dashboard;
  const Fleet(this.dashboard, {super.key});
  @override
  State<Fleet> createState() => _FleetState();
}

class _FleetState extends State<Fleet> with WidgetsBindingObserver {
  static const channel = MethodChannel('failuremind/alerts');
  final services = <Service>[];
  bool live = false, alerts = false, busy = false, ready = false, active = true;
  Timer? timer;
  SharedPreferences? prefs;
  int page = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    restore();
  }

  void notify(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> restore() async {
    try {
      prefs = await SharedPreferences.getInstance();
      for (final s in prefs!.getStringList('services') ?? <String>[]) {
        services.add(Service(endpoint(s)));
      }
    } catch (_) {
      notify('Could not restore all services.');
    } finally {
      if (mounted) setState(() => ready = true);
    }
  }

  Future<void> save() async {
    try {
      final saved = await prefs?.setStringList('services', services.map((s) => s.url.toString()).toList());
      if (saved != true) notify('Changes are available for this session only.');
    } catch (_) {
      notify('Could not save the list.');
    }
  }

  void schedule() {
    timer?.cancel();
    if (live && active) {
      timer = Timer.periodic(const Duration(seconds: 30), (_) => check());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    schedule();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> check() async {
    if (busy || services.isEmpty || !active) return;
    setState(() => busy = true);
    try {
      await Future.wait(services.toList().map((s) async {
        final row = await measure(s.url);
        if (!mounted || !services.contains(s)) return;
        final message = s.record(row);
        if (message != null && alerts) {
          try {
            await channel.invokeMethod('show', {'host': s.url.host, 'message': message, 'id': s.url.hashCode});
          } catch (_) {
            notify('Notification unavailable. See Incidents.');
          }
        }
      }));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> configure({bool remote = false}) async {
    String raw = '', secret = '';
    String? error;
    final accepted = await showDialog<bool>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, update) => AlertDialog(
        title: Text(remote ? 'Connect to FailureMind' : 'Monitor a service'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(remote ? 'Use your own trusted HTTPS server. The viewer token stays in memory.'
              : 'Use a health endpoint you control. The URL is saved on this phone. Keep secrets out of it.'),
          TextField(autofocus: true, keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: remote ? 'HTTPS origin' : 'HTTPS health URL',
              hintText: remote ? 'https://api.example.org' : 'https://example.org/health'),
            onChanged: (v) => raw = v),
          if (remote) TextField(obscureText: true, enableSuggestions: false, autocorrect: false,
            decoration: const InputDecoration(labelText: 'Viewer token'), onChanged: (v) => secret = v.trim()),
          if (error != null) Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            try {
              final uri = endpoint(raw);
              if (remote && (secret.length < 32 || (uri.path.isNotEmpty && uri.path != '/'))) {
                throw const FormatException('Enter a server origin and a valid viewer token.');
              }
              if (!remote && services.any((s) => s.url == uri)) throw const FormatException('Already monitored.');
              Navigator.pop(ctx, true);
            } catch (e) {
              update(() => error = e is FormatException ? e.message : 'Invalid HTTPS address');
            }
          }, child: Text(remote ? 'Connect' : 'Add')),
        ],
      ))));
    if (!mounted || accepted != true) return;
    if (remote) {
      await connect(endpoint(raw).origin, secret);
    } else {
      setState(() => services.add(Service(endpoint(raw))));
      await save();
      if (mounted) await check();
    }
  }

  Future<void> connect(String origin, String token) async {
    setState(() => live = false);
    schedule();
    await Navigator.push(context, MaterialPageRoute(builder: (_) => widget.dashboard(origin, token)));
  }

  Widget tile(Service s) {
    final latest = s.rows.firstOrNull;
    final peak = s.rows.fold<int>(1, (a,b) => a > b.ms ? a : b.ms);
    final color = latest == null ? Colors.grey : s.open ? Colors.orange : Colors.tealAccent;
    return Card(child: ExpansionTile(
      leading: Icon(s.open ? Icons.warning_amber : Icons.sensors, color: color),
      title: Text(s.url.authority, overflow: TextOverflow.ellipsis),
      subtitle: Text(latest == null ? 'Not checked' :
        '${s.open ? "Incident open" : "Last check OK"} • ${latest.code == 0 ? "Unreachable" : "HTTP ${latest.code}"}\n${latest.ms} ms • ${latest.at.toString().split(".").first}'),
      childrenPadding: const EdgeInsets.fromLTRB(18,0,18,12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.url.path.isEmpty ? '/' : s.url.path),
        if (s.signal != null) Text(s.signal!, style: const TextStyle(color: Colors.amber)),
        if (latest != null) ...[
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final r in s.rows.reversed) Expanded(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Container(height: 4 + 48*r.ms/peak,
                color: r.code < 200 || r.code >= 400 || r.ms >= 1500 ? Colors.orange : Colors.tealAccent)))
          ]),
          Text('Last ${s.rows.length} checks • Peak ${peak} ms'),
          for (final r in s.rows.take(5)) Text('${r.at.toString().split(".").first}   ${r.code == 0 ? "Failed" : r.code}   ${r.ms} ms'),
        ],
        TextButton.icon(icon: const Icon(Icons.delete_outline), label: const Text('Remove service'),
          onPressed: () async {
            setState(() { services.remove(s); if (services.isEmpty) live = false; });
            schedule();
            await save();
          }),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final count = services.where((s) => s.open).length;
    return Scaffold(
      appBar: AppBar(title: const Text('FailureMind'), leading: const Icon(Icons.monitor_heart_outlined)),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(18), children: [
        Text(['Services','Incidents','Connections'][page], style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 16),
        if (!ready || busy) const LinearProgressIndicator(),
        if (page == 0) ...[
          if (services.isEmpty && ready) const Card(child: Padding(padding: EdgeInsets.all(22),
            child: Text('Check an HTTPS service directly from your phone. Add a health URL to measure response time and track outages.'))),
          if (services.isNotEmpty) ...[
            Text('${services.length} monitored   •   $count open incidents'),
            SwitchListTile(title: const Text('Live checks'), subtitle: const Text('Every 30 seconds while open'),
              value: live, onChanged: (v) { setState(() => live = v); schedule(); if (v) check(); }),
            for (final s in services) tile(s),
            OutlinedButton.icon(onPressed: busy ? null : check, icon: const Icon(Icons.refresh), label: const Text('Check all')),
          ],
          if (services.length < 8) FilledButton.icon(onPressed: ready && !busy ? () => configure() : null,
            icon: const Icon(Icons.add), label: const Text('Add service')),
          const SizedBox(height: 14),
          const Text('Direct HTTPS • No USB required. History lasts for this session.'),
        ],
        if (page == 1) ...[
          const Text('A failed connection, HTTP 4xx/5xx or latency ≥1.5 seconds opens an incident. Two healthy checks close it.'),
          if (services.every((s) => s.events.isEmpty)) const ListTile(title: Text('No incidents this session')),
          for (final s in services) for (final event in s.events)
            Card(child: ListTile(title: Text(s.url.toString()), subtitle: Text(event))),
        ],
        if (page == 2) ...[
          SwitchListTile(title: const Text('Device alerts'), subtitle: const Text('Local notifications for direct checks this session. Shows hostname and incident status.'),
            value: alerts, onChanged: (v) async {
              bool ok = false;
              try { ok = v && await channel.invokeMethod<bool>('enable') == true; } catch (_) { ok = false; }
              if (mounted) setState(() => alerts = ok);
              if (v && !ok) notify('Notifications unavailable. Check Android settings.');
            }),
          const Divider(),
          ListTile(leading: const Icon(Icons.cloud_outlined), title: const Text('HTTPS server'),
            subtitle: const Text('Sign in with a viewer token'), onTap: () => configure(remote: true)),
          ListTile(leading: const Icon(Icons.usb), title: const Text('USB development'),
            subtitle: const Text('Local FastAPI and demo service'), onTap: () => connect('http://127.0.0.1:8000','')),
          const Text('Opening a server pauses direct live checks. Return to Services to restart them.'),
        ],
      ])),
      bottomNavigationBar: NavigationBar(selectedIndex: page, onDestinationSelected: (v) => setState(() => page = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Services'),
          NavigationDestination(icon: Icon(Icons.warning_amber), label: 'Incidents'),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Connections'),
        ]),
    );
  }
}
