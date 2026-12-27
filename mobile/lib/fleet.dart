import 'midnight.dart';
import 'prediction.dart';
import 'assistant.dart';
import 'overview.dart';
import 'shared_failure.dart';
import 'app_review.dart';
import 'phone_check.dart';
import 'history.dart';
import 'inbox.dart';
import 'device.dart';
import 'reports.dart';
import 'guide.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'monitor.dart';

class Fleet extends StatefulWidget {
  final Widget Function(String, String) dashboard;
  final Future<Result> Function(Uri) probe;
  const Fleet(this.dashboard, {super.key,this.probe=measure});
  @override
  State<Fleet> createState() => _FleetState();
}

class _FleetState extends State<Fleet> with WidgetsBindingObserver {
  static const channel = MethodChannel('failuremind/alerts');
  bool openOnly = false;
  final services = <Service>[];
  bool live = false, alerts = false, busy = false, ready = false, active = true;
  bool background = false;
  Timer? timer;

  Future<void> collect() async {
    if (prefs == null) return;
    try {
      final raw = await channel.invokeMethod<String>('collect').timeout(const Duration(seconds: 3));
      if (!mounted || raw == null || raw == '[]') return;
      for (final item in jsonDecode(raw)) {
        final service = services.where((s) => s.url.toString() == item[0]).firstOrNull;
        if (service == null) continue;
        final at = DateTime.fromMillisecondsSinceEpoch(item[3]);
        if (service.rows.isNotEmpty && !at.isAfter(service.rows.first.at)) continue;
        service.record((code:item[1] as int, ms:item[2] as int, at:at), sampledLimit:item.length>4 ? item[4] as int : 1500);
      }
      setState(() {});
      await save();
    } on MissingPluginException {
      return;
    } catch (_) {
      notify('Could not import background results.');
    }
  }

  Future<void> syncJob() async {
    if (services.isEmpty) background = false;
    try {
      final ok = await channel.invokeMethod<bool>('schedule', {
        'urls': background ? services.map((s) => s.url.toString()).toList() : <String>[],
        'alerts': alerts, 'criticalOnly':criticalOnly,
        'limits':{if(background) for(final s in services) s.url.toString():s.limit},
      });
      if (ok != true) throw StateError('unavailable');
      await prefs?.setBool('background',background);
      await prefs?.setBool('alerts',alerts);
    } catch (_) {
      background = prefs?.getBool('background') ?? false;
      notify('Android could not update the schedule. Check system settings.');
    }
    if (mounted) setState(() {});
  }

  SharedPreferences? prefs;
  int page = 0;
  int startTab = 0;
  final pinned=<String>{};
  Future<void> pin(Service s) async {
    final key=s.url.toString();
    setState((){if(!pinned.remove(key)) pinned.add(key);});
    if(await prefs?.setStringList('pinned',pinned.toList())!=true) notify('Could not save pins.');
  }
  DeviceHistory? historyLog;
  DateTime seen=DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> openInbox() async {
    final items=notices(services,historyLog);
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>Inbox(items,seen,(){
      seen=DateTime.now();
      prefs?.setInt('lastSeen',seen.millisecondsSinceEpoch);
    })));
    if(mounted) setState((){});
  }
  bool welcome = false;
  int interval = 30;
  bool criticalOnly = false;
  bool conserve = false;
  int get effectiveInterval => conserve && interval<120 ? 120 : interval;

  Widget guide() => Container(
    decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),
      border:Border.all(color:const Color(0xff304a73)),
      gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
        colors:[Color(0xff11384c),Color(0xff151f3b),Color(0xff29234e)])),
    child: Padding(padding:const EdgeInsets.all(20),child:Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Row(children:[Icon(Icons.radar,size:34,color:cyan),SizedBox(width:10),
        Expanded(child:Text('QUICK START',style:smallCaps))]),
      const SizedBox(height:16),
      Text('Your first check',style:Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height:10),
      const Text('Add a read-only HTTPS endpoint you control, or try a simulated outage without a server.'),
      const SizedBox(height:12),
      const Text('Background checks and alerts start off. You can enable them in Settings.',style:TextStyle(color:muted,fontSize:13)),
      const SizedBox(height:12),
      Wrap(spacing:8,runSpacing:6,children:[
      FilledButton(onPressed:() async {
        setState(()=>welcome=false);
        await prefs?.setBool('intro7',true);
      },child:const Text('Get started')),
      OutlinedButton.icon(icon:const Icon(Icons.play_arrow_rounded),label:const Text('Try demo'),
        onPressed:()=>setState(()=>page=3)),
      ]),
    ])));

  Future<void> editLimit(Service service) async {
    int next = service.limit;
    final selected = await showDialog<int>(context:context,builder:(ctx)=>StatefulBuilder(
      builder:(ctx,update)=>AlertDialog(
        title:const Text('Latency limit'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          Text('$next ms',style:Theme.of(context).textTheme.headlineMedium),
          Slider(min:250,max:7500,divisions:29,value:next.toDouble(),
            onChanged:(v)=>update(()=>next=v.round())),
          const Text('Applies to new checks. History stays intact. Changing the limit restarts forecast learning.'),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,next),child:const Text('Save limit')),
        ],
      )));
    if(selected==null || !mounted) return;
    setState(()=>service.limit=selected);
    await save();
    if(background) await syncJob();
  }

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
      startTab=prefs!.getInt('startTab')??0;
      if(![0,1,3,4,5].contains(startTab)) startTab=0;
      page=startTab;
      pinned.addAll(prefs!.getStringList('pinned')??[]);
      historyLog=DeviceHistory(prefs!);
      seen=DateTime.fromMillisecondsSinceEpoch(prefs!.getInt('lastSeen')??0);
      interval = prefs!.getInt('interval') ?? 30;
      conserve=prefs!.getBool('conserve')??false;
      criticalOnly = prefs!.getBool('criticalOnly') ?? false;
      background = prefs!.getBool('background') ?? false;
      alerts = prefs!.getBool('alerts') ?? false;
      final history = prefs!.getStringList('history4');
      final entries = history ?? prefs!.getStringList('services') ?? <String>[];
      final restored = restoreEntries(entries, legacy: history == null);
      services.addAll(restored);
      if (entries.length != restored.length) {
        notify('Skipped damaged service entries. Check your saved services.');
      }
      welcome = services.isEmpty && prefs!.getBool('intro7') != true;
      await collect();
    } catch (_) {
      notify('Could not restore all services.');
    } finally {
      if (mounted) setState(() => ready = true);
    }
  }

  Future<void> save() async {
    try {
      final saved = await prefs?.setStringList('history4', services.map((s) => s.encode()).toList());
      if (saved == true && prefs?.containsKey('services')==true) await prefs?.remove('services');
      if (saved != true) notify('Changes are available for this session only.');
    } catch (_) {
      notify('Could not save the list.');
    }
  }

  void schedule() {
    timer?.cancel();
    if (live && active) {
      timer = Timer.periodic(Duration(seconds: effectiveInterval), (_) => check());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active && ready) collect();
    schedule();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> check({Service? added}) async {
    if (busy || services.isEmpty || !active) return;
    setState(() => busy = true);
    try {
      final targets=added==null ? services.toList() : [added];
      await Future.wait(targets.map((s) async {
        final row = await widget.probe(s.url);
        if (!mounted || !services.contains(s)) return;
        final message = s.record(row);
        if (message != null && alerts && (!criticalOnly || s.priority==3)) {
          try {
            await channel.invokeMethod('show', {'host': s.url.host, 'message': s.open ? '${s.severity} • $message' : message, 'id': s.url.hashCode});
          } catch (_) {
            notify('Notification unavailable. See Incidents.');
          }
        }
      }));
      await save();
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
      )));
    if (!mounted || accepted != true) return;
    if (remote) {
      await connect(endpoint(raw).origin, secret);
    } else {
      final service=Service(endpoint(raw));
      setState((){ services.add(service); welcome=false; });
      await save();
      if (background) await syncJob();
      if (mounted) await check(added:service);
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
    final color = latest == null ? Colors.grey : s.priority==3 ? Colors.redAccent : s.open ? Colors.orange : Colors.tealAccent;
    return Card(key:ValueKey(s.url),child: ExpansionTile(
      leading: IconButton(tooltip:pinned.contains(s.url.toString())?'Unpin service':'Pin service',
        icon: Icon(pinned.contains(s.url.toString())?Icons.push_pin:Icons.push_pin_outlined,color:color),
        onPressed:()=>pin(s)),
      title: Text(s.url.authority, overflow: TextOverflow.ellipsis),
      subtitle: Text(latest == null ? 'Not checked' :
        '${s.open ? s.severity : "Last check OK"} • ${latest.code == 0 ? "Unreachable" : "HTTP ${latest.code}"}\n${latest.ms} ms • ${latest.at.toString().split(".").first}'),
      childrenPadding: const EdgeInsets.fromLTRB(18,0,18,12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.url.path.isEmpty ? '/' : s.url.path),
        OutlinedButton.icon(onPressed:()=>editLimit(s),icon:const Icon(Icons.timer_outlined),
          label:Text('Latency limit • ${s.limit} ms')),
        const SizedBox(height: 12),
        Text('Investigation', style: Theme.of(context).textTheme.titleMedium),
        Text(s.investigation),
        const SizedBox(height: 12),
        Text('Next check', style: Theme.of(context).textTheme.titleMedium),
        Text(forecast(s.forecastHistory)),
        if (s.signal != null) Text(s.signal!, style: const TextStyle(color: Colors.amber)),
        if (latest != null) ...[
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (index,r) in s.rows.reversed.indexed) Expanded(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Container(height: 4 + 48*r.ms/peak,
                color: s.outcomes[s.outcomes.length-s.rows.length+index] ? Colors.orange : Colors.tealAccent)))
          ]),
          Text('Last ${s.rows.length} checks • Peak ${peak} ms'),
          for (final r in s.rows.take(5)) Text('${r.at.toString().split(".").first}   ${r.code == 0 ? "Failed" : r.code}   ${r.ms} ms'),
        ],
        TextButton.icon(icon: const Icon(Icons.delete_outline), label: const Text('Remove service'),
          onPressed: () async {
            final remove=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
              title:const Text('Remove service?'),
              content:Text('Delete local checks, incidents and links for ${s.url}? Shared reports are unchanged.'),
              actions:[
                TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
                FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Remove')),
              ]));
            if(remove!=true || !mounted) return;
            if(pinned.contains(s.url.toString())) await pin(s);
            if(!mounted) return;
            setState(() { services.remove(s); for (final other in services) { other.dependencies.remove(s.url.toString()); } if (services.isEmpty) live = false; });
            schedule();
            if (background) await syncJob();
            await save();
          }),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final ordered = services.toList()..sort((a,b){
      final rank=b.priority.compareTo(a.priority);
      if(rank!=0) return rank;
      final aPin=pinned.contains(a.url.toString()), bPin=pinned.contains(b.url.toString());
      if(aPin!=bPin) return aPin?-1:1;
      return services.indexOf(a).compareTo(services.indexOf(b));
    });
    const tabs = [0,1,3,4,5,2];
    final count = services.where((s) => s.open).length;
    final diagnosis = page == 1 ? sharedFailure(services) : null;
    return Scaffold(
      appBar: AppBar(title: const FittedBox(fit:BoxFit.scaleDown,child:Text('FailureMind',style:TextStyle(fontWeight:FontWeight.bold,letterSpacing:-0.6))),
        leading: IconButton(tooltip:'Phone check',icon:const Icon(Icons.monitor_heart_outlined,color:cyan),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const PhoneCheck()))),
        actions:[
          IconButton(tooltip:'Offline assistant', icon:const Icon(Icons.auto_awesome_rounded,color:violet), onPressed:ready?()=>Navigator.push(context, MaterialPageRoute(builder:(_)=>OfflineAssistant(services))):null),
          IconButton(tooltip:'Open notifications',onPressed:ready?openInbox:null,
            icon:Badge(isLabelVisible:notices(services,historyLog).any((n)=>n.time.isAfter(seen)),
              child:const Icon(Icons.notifications_outlined))),
          IconButton(tooltip:'Quick start',icon:const Icon(Icons.help_outline),
          onPressed:()=>setState((){page=0;welcome=true;}))]),
      body: SafeArea(child: ListView(key:ValueKey(page),padding: const EdgeInsets.all(18), children: [
        Text(['Services','Incidents','Settings','Reports','Device health','App reliability'][page], style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 12),
        if (!ready || busy) const LinearProgressIndicator(),
        if (page == 0) ...[
          if(welcome) guide(),
          if (services.isEmpty && ready && !welcome) Card(child:Padding(
            padding:const EdgeInsets.all(22),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Icon(Icons.monitor_heart_outlined,size:38,color:Colors.tealAccent),
              const SizedBox(height:12),
              Text('Ready for your first check',style:Theme.of(context).textTheme.titleLarge),
              const SizedBox(height:8),
              const Text('Add an HTTPS health endpoint or explore this phone without a server.'),
              TextButton.icon(onPressed:()=>setState(()=>page=4),
                icon:const Icon(Icons.phone_android),label:const Text('Explore device health')),
            ]))),
          if (services.isNotEmpty) ...[
            ServiceOverview(services, live: live, background: background),
            SwitchListTile(title: const Text('Live checks'), subtitle: Text('Every $effectiveInterval seconds while open'),
              value: live, onChanged: (v) { setState(() => live = v); schedule(); if (v) check(); }),
            for (final s in ordered) tile(s),
          OutlinedButton.icon(icon:const Icon(Icons.insights),label:const Text('Prediction lab'),
            onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PredictionLab(services)))),
            OutlinedButton.icon(onPressed: busy ? null : check, icon: const Icon(Icons.refresh), label: const Text('Check all')),
          ],
          if (services.length < 8) FilledButton.icon(onPressed: ready && !busy ? () => configure() : null,
            icon: const Icon(Icons.add), label: const Text('Add service')),
          const SizedBox(height: 14),
          const Text('Direct HTTPS • No USB required. History saved on this device.'),
        ],
        if (page == 1) ...[
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('All events'), selected: !openOnly,
              onSelected: (_) => setState(() => openOnly = false)),
            ChoiceChip(label: Text('Open ($count)'), selected: openOnly,
              onSelected: (_) => setState(() => openOnly = true)),
          ]),
          const SizedBox(height: 8),
          if (diagnosis != null && !openOnly)
            Card(color: const Color(0xff123339), child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Possible shared connection issue',
                    style: TextStyle(color: Colors.tealAccent, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(diagnosis),
              ]),
            )),
          const Text('Connection failures, HTTP errors and slow responses open incidents. Two healthy checks close them.'),
          if (openOnly && count == 0)
            const ListTile(title: Text('No open incidents'))
          else if (services.every((s) => s.events.isEmpty))
            const ListTile(title: Text('No recorded incidents')),
          for (final s in ordered) if (s.events.isNotEmpty && (!openOnly || s.open)) ...[
            const SizedBox(height: 16),
            SelectableText(s.url.toString(), style: Theme.of(context).textTheme.titleMedium),
            Text('Now • ${s.severity}  /  ${s.limit} ms limit'),
            for (final event in (openOnly ? s.events.takeWhile((e) => !e.startsWith('Recovered')) : s.events))
              IncidentEntry(event),
          ],
        ],
        if(page==5 && ready) AppReview(historyLog),
        if(page==4 && ready) DevicePanel(history:historyLog),
        if (page == 3) Reports(services, save: save),
        if (page == 2) ...[
          const SectionLabel('Monitoring and alerts'),
          SwitchListTile(title: const Text('Background checks'),
            subtitle: const Text('All saved services • Android schedules about every 15 minutes or later. Uses network and battery.'),
            value: background, onChanged: services.isEmpty && !background ? null : (v) async {
              background = v;
              await syncJob();
            }),
          SwitchListTile(title: const Text('Device alerts'), subtitle: const Text('Local notifications for direct checks. Shows hostname and incident status.'),
            value: alerts, onChanged: (v) async {
              bool ok = false;
              try { ok = v && await channel.invokeMethod<bool>('enable') == true; } catch (_) { ok = false; }
              if (mounted) setState(() => alerts = ok);
              await syncJob();
              if (v && !ok) notify('Notifications unavailable. Check Android settings.');
            }),
          SwitchListTile(title:const Text('Critical alerts only'),
            subtitle:const Text('Connection failures and server errors. Silences warnings and recoveries.'),
            value:criticalOnly,onChanged:(v) async {
              setState(()=>criticalOnly=v);
              await prefs?.setBool('criticalOnly',v);
              if(background) await syncJob();
            }),
          ListTile(title:const Text('Start screen'),trailing:DropdownButton<int>(
            value:startTab,items:[for(final i in [0,1,3,4,5]) DropdownMenuItem(value:i,
              child:Text(['Services','Incidents','','Reports','Device','Apps'][i]))],
            onChanged:(v) async {
              if(v==null) return;
              setState(()=>startTab=v);
              if(await prefs?.setInt('startTab',v)!=true) notify('Could not save start screen.');
            })),
          SwitchListTile(title:const Text('Reduce network use'),
            subtitle:const Text('Limit foreground service polling to once every two minutes. Manual checks stay available.'),
            value:conserve,onChanged:(v) async {
              setState(()=>conserve=v);
              schedule();
              await prefs?.setBool('conserve',v);
            }),
          ListTile(title:const Text('Live check interval'),trailing:DropdownButton<int>(
            value:conserve?120:interval,items:[for(final n in [15,30,60,120]) DropdownMenuItem(value:n,child:Text('$n sec'))],
            onChanged:conserve?null:(v) async {
              if(v==null) return;
              setState(()=>interval=v);
              schedule();
              await prefs?.setInt('interval',v);
            })),
          const SectionLabel('Privacy'),
          ListTile(leading:const Icon(Icons.privacy_tip_outlined),
            title:const Text('Privacy and help'),subtitle:const Text('FailureMind 1.0 RC10'),
            onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const Guide()))),
          const SectionLabel('Connections'),
          ListTile(leading: const Icon(Icons.cloud_outlined), title: const Text('HTTPS server'),
            subtitle: const Text('Sign in with a viewer token'), onTap: () => configure(remote: true)),
          if(!kReleaseMode) ListTile(leading: const Icon(Icons.usb), title: const Text('USB development'),
            subtitle: const Text('Local FastAPI and demo service'), onTap: () => connect('http://127.0.0.1:8000','')),
          const Text('Opening a server pauses direct live checks. Return to Services to restart them.'),
        ],
      ])),
      bottomNavigationBar: NavigationBar(labelTextStyle: const WidgetStatePropertyAll(TextStyle(fontSize:11)),selectedIndex:tabs.indexOf(page), onDestinationSelected:(v)=>setState(()=>page=tabs[v]),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Services'),
          NavigationDestination(icon: Icon(Icons.warning_amber), label: 'Incidents'),
          NavigationDestination(icon: Icon(Icons.insights), label: 'Reports'),
          NavigationDestination(icon:Icon(Icons.phone_android), label:'Device'),
          NavigationDestination(icon:Icon(Icons.apps), label:'Apps'),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Settings'),
        ]),
    );
  }
}
