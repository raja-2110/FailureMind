import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class DevicePanel extends StatefulWidget {
  const DevicePanel({super.key});
  @override
  State<DevicePanel> createState()=>_DevicePanelState();
}

class _DevicePanelState extends State<DevicePanel> {
  Map<String,dynamic>? data;
  String? error;
  bool loading=false;
  DateTime? sampled;
  @override
  void initState(){
    super.initState();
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
    } catch(_){
      error='Unable to read device health. Try again.';
    } finally {
      if(mounted) setState(()=>loading=false);
    }
  }

  Widget meter(IconData icon,String name,String value,String detail,double? fraction,{bool warn=false}){
    final color=warn?Colors.amber:const Color(0xff67e6cc);
    return Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Icon(icon,color:color),const SizedBox(width:10),
          Expanded(child:Text(name)),Text(value,style:Theme.of(context).textTheme.titleLarge)]),
        if(fraction!=null) ...[
          const SizedBox(height:16),
          LinearProgressIndicator(value:fraction.clamp(0.0,1.0).toDouble(),color:color,
            minHeight:7,borderRadius:BorderRadius.circular(6)),
        ],
        const SizedBox(height:10),Text(detail),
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
