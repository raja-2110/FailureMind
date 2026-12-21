import 'models.dart' show resourceScore;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'history.dart';

double _distance(Sample a,Sample b){
  final ram=((a['RAM'] as num)-(b['RAM'] as num))/10;
  final cpu=((a['CPU'] as num)-(b['CPU'] as num))/25;
  return math.sqrt(ram*ram+cpu*cpu);
}

// Score the held-out latest point against a leave-one-out reference distribution.
String assessment(List<Sample> samples){
  final points=<Sample>[];
  for(final row in samples.reversed){
    if(points.isEmpty || points.last['time']-row['time']>=60000) points.add(row);
    if(points.length==41) break;
  }
  if(points.length<13) return 'Learning your baseline • ${points.length}/13 snapshots at least a minute apart. Enable saved history to build it.';
  final latest=points.removeAt(0);
  double score(Sample x){
    final distances=[for(final y in points) if(!identical(x,y)) _distance(x,y)]..sort();
    return (distances[0]+distances[1]+distances[2])/3;
  }
  final reference=points.map(score).toList()..sort();
  final cutoff=math.max(1.0,reference[(reference.length*.95).ceil()-1]);
  final value=score(latest);
  final evidence='3-neighbour distance ${value.toStringAsFixed(2)} • threshold ${cutoff.toStringAsFixed(2)} • ${points.length} prior readings';
  if(value<=cutoff) return 'Within your recent RAM and app CPU range.\n$evidence';
  double delta(String field){
    final sorted=points.map((x)=>x[field] as num).toList()..sort();
    return ((latest[field] as num)-sorted[sorted.length~/2]).toDouble();
  }
  final field=delta('RAM').abs()/10>=delta('CPU').abs()/25?'RAM':'CPU';
  final name=field=='CPU'?'FailureMind CPU':'System RAM';
  final diff=delta(field);
  return 'Unusual combination • $name is ${diff.abs().toStringAsFixed(1)} points ${diff>=0?"above":"below"} its recent median. Repeat at idle before acting.\n$evidence';
}

String connectivity(Map? net){
  if(net==null) return 'Connection details unavailable.';
  if(net['kind']=='Offline') return 'No active network. Check connectivity before treating service failures as outages.';
  final status=net['portal']==true?'Sign-in required. Complete network sign-in.':
    net['validated']==true?'Internet validated by Android.':'Internet unconfirmed. Compare another connection.';
  return '${net["kind"]} • ${net["metered"]==true?"Metered":"Unmetered"}\n$status';
}

String energy(Sample d,List<Sample> rows){
  final rate=drain(rows);
  final temperatures=rows.map((x)=>x['temperature']).whereType<num>().toList();
  final lines=<String>['${d["status"]??"Unknown"} • Battery saver ${d["powerSaver"]==true?"on":"off"}'];
  if(temperatures.isNotEmpty){
    final sorted=temperatures..sort();
    lines.add('Recorded temperature range ${sorted.first}–${sorted.last} °C');
  }
  if(rate!=null && d['battery']!=null && d['battery']>20 && d['plugged']==false){
    final minutes=(((d['battery'] as num)-20)*60/rate).round();
    lines.add('At the recent rate of ${rate.toStringAsFixed(1)} points/hour, 20% is ${minutes>1440?"over a day":"about $minutes minutes"} away. Workload changes affect this estimate.');
  } else if(d['plugged']==true){
    lines.add('Discharge projection paused while connected to power.');
  } else if((d['battery']??100)<=20){
    lines.add('Consider connecting power or using battery saver.');
  } else {
    lines.add('A discharge projection needs a sustained decline across saved, unplugged readings.');
  }
  return lines.join('\n');
}

String storage(Sample d,List<Sample> rows){
  final total=d['disk'] as num;
  final free=d['free'] as num;
  if(total<=0) return 'Data volume size unavailable.';
  String size(num bytes)=>'${(bytes/1073741824).toStringAsFixed(2)} GiB';
  final lines=['${size(total-free)} used • ${size(free)} available'];
  final comparable=rows.where((x)=>x['disk']==total && x['free'] is num).toList();
  if(comparable.length>=2){
    final change=(comparable.first['free'] as num)-free;
    lines.add('${(change.abs()/1048576).toStringAsFixed(1)} MiB ${change>=0?"consumed":"freed"} since ${DateTime.fromMillisecondsSinceEpoch(comparable.first["time"]).toString().split(".").first}.');
  }else{
    lines.add('Save two readings on this volume to measure changes.');
  }
  if(free/total<=.1) lines.add('Review large downloads in Android Storage before freeing space.');
  return lines.join('\n');
}

class Insights extends StatelessWidget {
  final Sample data;
  final List<Sample> history;
  const Insights(this.data,this.history,{super.key});

  Widget panel(IconData icon,String title,String body)=>Card(child:Padding(
    padding:const EdgeInsets.all(17),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[Icon(icon,color:Colors.tealAccent),const SizedBox(width:10),
        Expanded(child:Text(title,style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17)))]),
      const SizedBox(height:10),Text(body,style:const TextStyle(height:1.45)),
    ])));

  @override
  Widget build(BuildContext context){
    final net=data['network'] as Map?;
    return Scaffold(appBar:AppBar(title:const Text('Device insights')),body:SafeArea(
      child:ListView(padding:const EdgeInsets.all(16),children:[
        const Text('ON DEVICE   /   SNAPSHOT',style:TextStyle(letterSpacing:1.7,color:Colors.tealAccent)),
        const SizedBox(height:10),
        panel(Icons.auto_graph,'Personal baseline',assessment(history)),
        panel(Icons.wifi_tethering,'Network diagnostics',connectivity(net)),
        panel(Icons.battery_saver_outlined,'Battery outlook',energy(data,history)),
        panel(Icons.storage,'Storage change',storage(data,history)),
        panel(Icons.speed,'Device health',resourceScore(data)),
        panel(Icons.tune,'Performance tips',[
          if(data['low']==true) 'Android reports memory pressure. Review active apps.',
          if(net?['metered']==true || data['powerSaver']==true) 'Try a 120-second live interval to reduce network and battery use.',
          if((data['cpu'] as num)>80) 'App CPU was high during this short sample. Recheck after animations settle.',
          'Compare several snapshots under similar workloads. A single reading cannot diagnose a hardware fault.',
        ].join('\n')),
      ])));
  }
}
