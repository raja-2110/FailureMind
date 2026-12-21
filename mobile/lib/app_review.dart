import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'history.dart';

bool clustered(List<int> times) {
  for (var i=2;i<times.length;i++) {
    if (times[i]-times[i-2]<=600000) return true;
  }
  return false;
}

// A repeat interval describes recorded events only. Never extrapolate from pauses.
String recurrence(List<Map> exits,int now) {
  final values=exits.where((e)=>e['reason']=='Crash' || e['reason']=='Native crash')
      .map((e)=>e['time'] as int).where((t)=>t<=now && now-t<=604800000).toSet().toList()..sort();
  final count=values.length;
  final summary='$count recorded crashes in the last 7 days.';
  if(count<4) return summary;
  final gaps=[for(int i=1;i<count;i++) values[i]-values[i-1]]..sort();
  final median=gaps[gaps.length~/2];
  final typical=gaps.where((g)=>(g-median).abs()<=median*0.25).length;
  if(typical*4<gaps.length*3 || median<60000 || values.last+median<=now) {
    return '$summary No current repeat estimate.';
  }
  final next=DateTime.fromMillisecondsSinceEpoch(values.last+median);
  return '$summary If the recent pattern continues, another crash could occur around ${next.toString().split(".").first}. Experimental median interval estimate. Usage may change.';
}

String contextAt(int time,List<Sample> rows) {
  for (final row in rows.reversed) {
    final gap=time-(row['time'] as int);
    if(gap<0 || gap>300000) continue;
    if(row['low']==true) return 'Android reported low memory shortly before this event. This is a correlation only.';
    if((row['Storage'] as num)>=90) return 'Storage was at least 90% full shortly beforehand. Review large files.';
    return 'No memory or storage warning in the preceding sample.';
  }
  return 'No device sample in the preceding five minutes.';
}

String advice(String kind) => switch(kind) {
  'Not responding' => 'Wait for pending work to finish. If it repeats, report the action that froze the screen. Developers should inspect main-thread I/O and locks.',
  'Low memory exit' || 'Memory allocation failure' => 'Save work and reduce simultaneous heavy tasks. Developers should profile allocations and retained objects.',
  'Native crash' => 'Update the app. If it repeats, send the developer the device model and steps to reproduce for native stack analysis.',
  'Null reference' => 'The app accessed a missing value. Record the last action and app version for the developer.',
  'Access error' => 'Review the denied operation with the developer. Grant only permissions needed for a feature you use.',
  'Crash' => 'Update the app and retry once. Report the exact steps if it repeats. Avoid clearing saved data.',
  _ => 'Look for an Android error dialog or crash report. Switching screens can produce this pattern.',
};

String? classifyReport(String raw) {
  if(RegExp(r'^\s*ANR in \S+',multiLine:true).hasMatch(raw)) return 'Not responding';
  if(raw.contains('Fatal signal ') && raw.contains('pid ')) return 'Native crash';
  if(!raw.contains('FATAL EXCEPTION:') || !raw.contains('Process:')) return null;
  if(raw.contains('java.lang.OutOfMemoryError')) return 'Memory allocation failure';
  if(raw.contains('java.lang.NullPointerException')) return 'Null reference';
  if(raw.contains('java.lang.SecurityException')) return 'Access error';
  return 'Crash';
}

class AppReview extends StatefulWidget {
  final DeviceHistory? history;
  const AppReview(this.history,{super.key});
  @override
  State<AppReview> createState()=>_AppReviewState();
}

class _AppReviewState extends State<AppReview> with WidgetsBindingObserver {
  static const channel=MethodChannel('failuremind/alerts');
  Map<String,String> apps={};
  String? selected,watch,error;
  int lastReview = 0;
  String filter='';
  bool access=false,loading=true;
  int generation=0;
  List<int>? times;
  List<Map>? exits;

  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }
  @override
  void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final id=++generation;
    final pkg=selected;
    setState((){loading=true;error=null;times=null;});
    try{
      final data=await channel.invokeMapMethod<String,dynamic>('appReview',{'package':pkg})
          .timeout(const Duration(seconds:12));
      if(!mounted || id!=generation) return;
      if(data==null) throw StateError('unavailable');
      if(pkg==null) apps=Map<String,String>.from(data['apps']);
      watch=data['watch'];
      lastReview = data['lastReview'] as int? ?? 0;
      exits=(data['exits'] as List?)?.cast<Map>();
      access=data['access']==true;
      times=(data['times'] as List?)?.cast<int>();
    }catch(_){
      if(mounted && id==generation) error='Android could not load activity. Unlock the phone and retry.';
    }finally{
      if(mounted && id==generation) setState(()=>loading=false);
    }
  }

  Future<void> action(String method,{String? pkg}) async {
    try{
      if(pkg!=null && await channel.invokeMethod<bool>('enable')!=true) {
        throw StateError('notifications');
      }
      if(!mounted) return;
      if(await channel.invokeMethod<bool>(method,{'package':pkg})!=true) throw StateError('settings');
      if(mounted) await load();
    }catch(_){
      if(mounted) setState(()=>error='Action unavailable. Check Android Usage Access and notification settings.');
    }
  }

  Future<void> analyze() async {
    String? result;
    await showDialog<void>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>
      AlertDialog(title:const Text('Read a crash report'),content:SingleChildScrollView(child:Column(
        mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Paste one redacted Android report. Analysis uses local rules. FailureMind does not save or upload the text.'),
          TextField(maxLines:4,maxLength:32000,autocorrect:false,enableSuggestions:false,
            decoration:const InputDecoration(hintText:'FATAL EXCEPTION or ANR in …'),
            onChanged:(v)=>update(()=>result=classifyReport(v))),
          Text(result==null?'No recognized report yet.':'$result\n${advice(result!)}'),
        ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))])));
  }

  Widget event(String label,int time) => ExpansionTile(
    title:Text(label),subtitle:Text(DateTime.fromMillisecondsSinceEpoch(time).toString().split('.').first),
    children:[Padding(padding:const EdgeInsets.all(12),child:Text(
      '${advice(label)}\n\n${contextAt(time,widget.history?.rows??[])}'))]);

  @override
  Widget build(BuildContext context){
    final matches=apps.entries.where((e)=>'${e.value} ${e.key}'.toLowerCase().contains(filter)).toList()
      ..sort((a,b)=>a.value.compareTo(b.value));
    final recent=times??[];
    final repeated=clustered(recent);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        Expanded(child:Text('FailureMind exits',style:Theme.of(context).textTheme.titleLarge)),
        IconButton(tooltip:'Refresh activity',onPressed:loading?null:load,icon:const Icon(Icons.refresh)),
      ]),
      if(loading) const LinearProgressIndicator(),
      if(error!=null) Text(error!,style:const TextStyle(color:Colors.amber)),
      if(!loading && error==null) ...[
        if(exits==null) const Text('Exit history unavailable. Requires Android 11 or later.')
        else if(exits!.isEmpty) const Text('No recorded crashes, freezes or low-memory exits.')
        else ...[
          Text(recurrence(exits!,DateTime.now().millisecondsSinceEpoch)),
          ExpansionTile(title:Text('${exits!.length} Android exit records'),children:[
          for(final row in exits!) event(row['reason'],row['time'])
          ]),
        ],
      ],
      OutlinedButton.icon(onPressed:analyze,icon:const Icon(Icons.article_outlined),label:const Text('Read a crash report')),
      if(watch!=null) Card(child:ListTile(title:Text('Watching ${apps[watch]??watch}'),
        subtitle:Text(!access ? 'Paused until Usage Access is restored'
          : lastReview == 0 ? 'Waiting for the first Android review'
          : 'Last review • ${DateTime.fromMillisecondsSinceEpoch(lastReview).toString().split(".").first}'),
        trailing:TextButton(onPressed:()=>action('watchApp'),child:const Text('Stop')))),
      const SizedBox(height:12),
      if(selected==null)...[
        Text('Choose an app',style:Theme.of(context).textTheme.titleLarge),
        const Text('Launcher apps on this profile. Select one to review short activity sessions. Android keeps other apps’ private crash logs separate.'),
        TextField(decoration:const InputDecoration(labelText:'Search apps',prefixIcon:Icon(Icons.search)),
          onChanged:(v)=>setState(()=>filter=v.trim().toLowerCase())),
        if(!loading) Text('${matches.length} matches · showing up to 30'),
        for(final item in matches.take(30)) ListTile(contentPadding:EdgeInsets.zero,
          title:Text(item.value),subtitle:Text(item.key),trailing:const Icon(Icons.chevron_right),
          onTap:(){selected=item.key;filter='';load();}),
      ] else ...[
        ListTile(contentPadding:EdgeInsets.zero,title:Text(apps[selected]??selected!),
          trailing:TextButton(onPressed:(){selected=null;load();},child:const Text('All apps'))),
        const Text('Usage Access lets FailureMind read app activity across the phone. It filters for this app locally. Short pauses can mean ordinary navigation. They cannot confirm crashes or freezes.'),
        OutlinedButton(onPressed:()=>action('usageSettings'),child:Text(access?'Manage Usage Access':'Open Usage Access')),
        if(access && !loading && error==null)...[
          if(times==null) const Text('Activity unavailable. Unlock the phone and refresh.')
          else ...[
            Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('${recent.length} short sessions · 24 hours',style:Theme.of(context).textTheme.titleMedium),
              Text(repeated?'Repeated activity detected. Check for an error message.':'No cluster of three short sessions in ten minutes.'),
              const Text('Counts activities paused within five seconds. This is a screening rule, not a crash prediction.'),
            ]))),
            if(watch==null) ...[
              const Text('Optional periodic alerts save this package name and a timestamp on your phone. One early check is requested. Android controls later checks at intervals of 15 minutes or longer. Stop removes the watch.'),
              FilledButton(onPressed:()=>action('watchApp',pkg:selected),child:const Text('Watch for repeated activity')),
            ],
            if(recent.isNotEmpty) const Text('Latest sessions · up to 20'),
            for(final time in recent.reversed.take(20)) event('Short activity',time),
          ],
        ],
      ],
    ]);
  }
}
