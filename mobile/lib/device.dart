import 'midnight.dart';
import 'insights.dart';
import 'dart:async';
import 'history.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class DevicePanel extends StatefulWidget {
  final DeviceHistory? history;
  const DevicePanel({super.key,this.history});
  @override
  State<DevicePanel> createState()=>_DevicePanelState();
}

class _DevicePanelState extends State<DevicePanel> with WidgetsBindingObserver {
  Timer? timer;
  bool active=true;
  void schedule(){
    timer?.cancel();
    if(active && widget.history?.enabled==true){
      timer=Timer.periodic(const Duration(minutes:5),(_)=>refresh());
    }
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    active=state==AppLifecycleState.resumed;
    schedule();
  }
  @override
  void dispose(){
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  Future<void> change(bool? value) async {
    final history=widget.history!;
    try{
      if(value==null || !value){
        final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('Clear device snapshots?'),
          content:const Text('This permanently removes saved device readings from this phone.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Clear'))]));
        if(yes!=true || !mounted) return;
      }
      if(value==null){await history.clear();}
      else {await history.toggle(value);}
      if(!mounted) return;
      schedule();
      if(value==true && !loading) await refresh();
    }catch(_){error='Could not change local history. Check storage.';}
    if(mounted) setState((){});
  }
  Map<String,dynamic>? data;
  String? error;
  bool loading=false;
  DateTime? sampled;
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    schedule();
    refresh();
  }

  Future<void> refresh() async {
    if(loading) return;
    setState((){loading=true;error=null;});
    try {
      const channel=MethodChannel('failuremind/alerts');
      final values=await channel.invokeMapMethod<String,dynamic>('health').timeout(const Duration(seconds:4));
      if(values==null) throw StateError('Missing readings');
      data=values;
      sampled=DateTime.now();
      if(mounted && widget.history?.enabled==true){
        try{await widget.history!.append(summarize(values,sampled!));}
        catch(_){error='Could not save snapshot.';}
      }
    } catch(_){
      error='Unable to read device health. Try again.';
    } finally {
      if(mounted) setState(()=>loading=false);
    }
  }

  Widget meter(IconData icon,String name,String value,String detail,double? fraction,{bool warn=false}){
    final color=warn?amber:name=='Battery'?mint:name=='System RAM'?violet:cyan;
    final gauge= fraction==null ? Icon(icon,color:color,size:30) : Dial(fraction,icon,color);
    return Card(child:Padding(padding:const EdgeInsets.all(14),child:Row(children:[
      gauge,const SizedBox(width:14),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Wrap(alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,
          spacing:10,children:[Text(name,style:const TextStyle(color:muted)),Text(value,
            style:TextStyle(fontSize:19,fontWeight:FontWeight.w700,color:color))]),
        const SizedBox(height:5),Text(detail,style:Theme.of(context).textTheme.bodySmall),
      ])),
    ])));
  }

  String gib(num bytes)=>'${(bytes/1073741824).toStringAsFixed(1)} GiB';
  Widget capacity(Map<String,dynamic> d,bool ram){
    final total=d[ram?'ram':'disk'] as num;
    final available=d[ram?'available':'free'] as num;
    final used=total>0?1-available/total:0.0;
    return meter(ram?Icons.memory:Icons.storage,ram?'System RAM':'Data storage',
      '${(used*100).round()}% used','${gib(available)} available of ${gib(total)}${ram && d["low"]==true?" • Low memory":""}',
      used,warn:ram?d['low']==true:used>.9);
  }

  @override
  Widget build(BuildContext context){
    final d=data;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      const Text('Local snapshot • Device readings stay on this phone.'),
      const SizedBox(height:12),
      if(d!=null) OutlinedButton.icon(icon:const Icon(Icons.auto_graph),
        label:const Text('View insights'),
        onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Insights(
          d,List<Sample>.of(widget.history?.rows??<Sample>[]))))),
      if(widget.history!=null) SwitchListTile(contentPadding:EdgeInsets.zero,
        title:const Text('Save device history'),value:widget.history!.enabled,
        subtitle:const Text('Every 5 minutes while this tab is open. Turning off clears saved snapshots.'),
        onChanged:loading?null:(v)=>change(v)),
      if(widget.history?.enabled==true) ...[
        HistoryChart(widget.history!.rows),
        if(widget.history!.rows.isNotEmpty) TextButton(onPressed:loading?null:()=>change(null),child:const Text('Clear history')),
      ],
      if(loading) const LinearProgressIndicator(),
      if(error!=null) Text(error!),
      if(d!=null) ...[
        meter(Icons.battery_std,'Battery',d['battery']==null?'Unknown':'${d["battery"]}%',
          '${d["plugged"]==true?"Connected to power":"On battery"} • ${d["temperature"]==null?"Temperature unavailable":"${d["temperature"]} °C"}',
          d['battery']==null ? null : (d['battery'] as num) / 100,warn:(d['battery']??100)<20),
        capacity(d,true),capacity(d,false),
        meter(Icons.speed,'App CPU','${(d["cpu"] as num).toStringAsFixed(1)}%',
          'FailureMind only • 100% represents one core. ${d["cores"]} available cores. Sampled over about 0.75 seconds.',null),
        Text('Measured ${sampled.toString().split(".").first}'),
      ],
      const SizedBox(height:16),
      FilledButton.icon(onPressed:loading?null:refresh,icon:const Icon(Icons.refresh),label:const Text('Refresh snapshot')),
    ]);
  }
}
