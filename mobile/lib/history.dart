import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Sample = Map<String,dynamic>;

Sample summarize(Sample d, DateTime time) {
  double used(String total,String free) => (d[total] as num)>0 ?
    (100*(1-(d[free] as num)/(d[total] as num))).clamp(0,100).toDouble():0;
  return {'time':time.millisecondsSinceEpoch,'Battery':d['battery'],'plugged':d['plugged'],
    'RAM':used('ram','available'),'Storage':used('disk','free'),'CPU':d['cpu'],
    'free':d['free'],'disk':d['disk'],'temperature':d['temperature'],'low':d['low']==true};
}

double? drain(List<Sample> history) {
  if(history.length<3) return null;
  final end=history.last;
  if(end['plugged']!=false || end['Battery']==null) return null;
  var next=end;
  double? estimate;
  for(int i=history.length-2;i>=0;i--){
    final x=history[i];
    final gap=next['time']-x['time'];
    if(gap<=0 || gap>1200000 || x['plugged']!=false || x['Battery']==null ||
       x['Battery']<next['Battery']) break;
    final elapsed=end['time']-x['time'];
    if(elapsed>7200000) break;
    final drop=x['Battery']-end['Battery'];
    if(i<=history.length-3 && elapsed>=900000 && drop>=2){
      estimate=drop*3600000/elapsed;
    }
    next=x;
  }
  return estimate;
}

List<String> warnings(List<Sample> history) {
  if(history.isEmpty) return [];
  final d=history.last;
  final rate=drain(history);
  final battery=d['Battery'];
  return [
    if(d['low']==true) 'Android reports low memory. Review active apps.',
    if(d['Storage']>=90) 'Storage is at least 90% used. Review large files.',
    if(battery!=null && d['plugged']==false && battery<=20)
      'Battery at $battery%. Consider connecting power.'
    else if(rate!=null && battery-rate<=20)
      'Battery may reach 20% within an hour if the recent drain continues.',
  ];
}

class DeviceHistory {
  final SharedPreferences prefs;
  final List<Sample> rows=[];
  bool enabled=false;
  DeviceHistory(this.prefs){
    enabled=prefs.getBool('keepDevice')??false;
    if(enabled){
      for(final raw in prefs.getStringList('deviceSamples')??<String>[]){
        try {
          final d=jsonDecode(raw) as Sample;
          if(d['time'] is int && d['Storage'] is num && d['RAM'] is num && d['CPU'] is num) rows.add(d);
        } catch (_) { continue; }
      }
    }
  }
  Future<void> toggle(bool value) async {
    if(!await prefs.setBool('keepDevice',value)) throw StateError('Storage failed');
    enabled=value;
    if(!enabled) await clear();
  }
  Future<void> clear() async {
    rows.clear();
    if(!await prefs.remove('deviceSamples')) throw StateError('Storage failed');
  }
  Future<void> append(Sample row) async {
    if(!enabled) return;
    if(rows.isNotEmpty && row['time']<=rows.last['time']) return;
    rows.add(row);
    if(rows.length>120) rows.removeAt(0);
    if(!await prefs.setStringList('deviceSamples',rows.map((s)=>jsonEncode(s)).toList())){
      throw StateError('Storage failed');
    }
  }
}

class HistoryChart extends StatefulWidget{
  final List<Sample> rows;
  const HistoryChart(this.rows,{super.key});
  @override
  State<HistoryChart> createState()=>_HistoryChartState();
}

class _HistoryChartState extends State<HistoryChart>{
  String metric='Battery';
  @override
  Widget build(BuildContext context){
    final rows=widget.rows.reversed.take(24).toList().reversed.toList();
    final values=rows.map((r)=>(r[metric] as num?)?.toDouble()).toList();
    final peak=values.whereType<double>().fold<double>(100,(a,b)=>a>b?a:b);
    final rate=drain(widget.rows);
    String stamp(Sample r)=>DateTime.fromMillisecondsSinceEpoch(r['time']).toString().substring(5,16);
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Device trends',style:Theme.of(context).textTheme.titleLarge),
        Text('${widget.rows.length} of 120 snapshots saved'),
        Wrap(spacing:5,children:[for(final key in ['Battery','RAM','Storage','CPU'])
          ChoiceChip(label:Text(key),showCheckmark:false,selected:metric==key,
            onSelected:(_)=>setState(()=>metric=key))]),
        if(rows.isNotEmpty)...[
          const SizedBox(height:12),
          SizedBox(height:92,child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
            for(int i=0;i<rows.length;i++) Expanded(child:Tooltip(
              message:'${stamp(rows[i])} • ${values[i]?.toStringAsFixed(1)??"Unavailable"}${values[i]==null?"":"%"}',
              child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),
                child:TweenAnimationBuilder<double>(key:ValueKey('${rows[i]["time"]}-$metric'),
                  tween:Tween(begin:0.0,end:(values[i]??0)/peak),
                  duration:const Duration(milliseconds:380),curve:Curves.easeOut,
                  builder:(_,v,child)=>Container(height:3+88*v,
                    decoration:BoxDecoration(color:values[i]==null?Colors.grey:Colors.tealAccent,
                      borderRadius:BorderRadius.circular(4))))))),
          ])),
          Text('${stamp(rows.first)} → ${stamp(rows.last)}'),
          Text('Last ${rows.length} samples • 0–${peak.ceil()}% • ordered by check'),
          const Divider(),
          Text(rate==null?'Drain estimate needs 3+ unplugged readings over 15 minutes, with a drop of at least 2 percentage points.':
            'Recent drain • ${rate.toStringAsFixed(1)} percentage points per hour'),
          for(final w in warnings(widget.rows)) Text(w,style:const TextStyle(color:Colors.amber)),
        ],
      ])));
  }
}
