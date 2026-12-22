import 'midnight.dart';
import 'package:flutter/material.dart';
import 'monitor.dart';

class ServiceOverview extends StatelessWidget {
  const ServiceOverview(this.services, {super.key, required this.live, required this.background});
  final List<Service> services;
  final bool live;
  final bool background;

  @override
  Widget build(BuildContext context) {
    final total = services.fold<int>(0, (n, s) => n + s.rows.length);
    final failed = services.fold<int>(0, (n, s) => n + s.breaches);
    final passed = total - failed;
    final open = services.where((s) => s.open).length;
    final critical = services.where((s) => s.priority == 3).length;
    final pending = services.where((s) => s.rows.isEmpty).length;
    final color = critical > 0 ? const Color(0xffff978c)
        : open > 0 ? Colors.amberAccent
        : pending > 0 ? Colors.lightBlueAccent : Colors.tealAccent;
    final state = open > 0 ? '$open open • $critical critical'
        : pending > 0 ? '$pending awaiting checks' : 'No open incidents';
    final mode = [if (live) 'Live', if (background) 'Background'].join(' + ');
    final ratio = total == 0 ? 0.0 : passed / total;
    final rate = Text('${(100*ratio).toStringAsFixed(1)}% passed',
        style:const TextStyle(fontWeight:FontWeight.w700,fontSize:23,letterSpacing:-.6));
    return Container(
      padding:const EdgeInsets.all(17),
      decoration:BoxDecoration(borderRadius:BorderRadius.circular(24),
        gradient:const LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,
          colors:[Color(0xff0d3649),Color(0xff162347),Color(0xff251e4c)]),
        border:Border.all(color:const Color(0xff365878))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Wrap(alignment:WrapAlignment.spaceBetween,spacing:8,runSpacing:4,children:[
          Text('${services.length} monitored',style:const TextStyle(color:cyan,fontWeight:FontWeight.w600)),
          Text(mode.isEmpty?'Manual checks':mode,style:const TextStyle(color:muted)),
        ]),
        const SizedBox(height:10),
        Row(children:[
          if(MediaQuery.textScalerOf(context).scale(14)<21 && total>0)...[
            Dial(ratio,Icons.monitor_heart_outlined,cyan,size:68),const SizedBox(width:14)],
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            if(total>0)rate,
            Text(state,style:TextStyle(color:color,fontWeight:FontWeight.w600)),
            if(open>0 && pending>0) Text('$pending awaiting checks'),
          ])),
        ]),
        if(total>0)...[
          const SizedBox(height:8),
          LinearProgressIndicator(value:ratio,backgroundColor:amber,color:mint,
            minHeight:6,borderRadius:BorderRadius.circular(8),semanticsLabel:'Sampled check pass rate'),
          const SizedBox(height:7),
          Wrap(alignment:WrapAlignment.spaceBetween,spacing:8,children:[
            Text('$passed of $total checks'),
            Text('$failed breached',style:TextStyle(color:failed>0?amber:muted)),
          ]),
        ],
      ]));
  }
}

class IncidentEntry extends StatelessWidget {
  const IncidentEntry(this.event, {super.key});
  final String event;

  @override
  Widget build(BuildContext context) {
    final parts = event.split('\n');
    final recovered = event.startsWith('Recovered');
    final color = recovered ? mint : event.contains('Connection failed') || event.contains('HTTP 5') ? coral : amber;
    return Card(shape: RoundedRectangleBorder(borderRadius:BorderRadius.circular(16),
        side:BorderSide(color:color.withAlpha(100))),child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(recovered ? Icons.check_circle_outline : Icons.warning_amber, color: color),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(parts.first, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          if (parts.length > 1) ...[
            const SizedBox(height: 4),
            Text(parts.last, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ],
        ])),
      ]),
    ));
  }
}
