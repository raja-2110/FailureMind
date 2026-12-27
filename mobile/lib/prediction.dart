import 'midnight.dart';
import 'package:flutter/material.dart';
import 'models.dart' show detectDelay, riskEstimate, auditSummary, auditForecasts;
import 'monitor.dart';
import 'shared_failure.dart';

String latencyEvidence(Service s) {
  if (s.rows.isEmpty) return 'Run a check first.';
  final latest = s.rows.first;
  if (latest.code < 200 || latest.code >= 400) {
    return 'Latency comparison paused. Resolve the failed check first.';
  }
  final prior = s.rows.skip(1).where((r)=>r.code>=200 && r.code<400).map((r)=>r.ms).toList();
  final d = detectDelay(prior, latest.ms);
  if (d == null) return 'Learning • ${prior.length}/12 earlier successful responses';
  return '${d.flagged ? "Unusual delay" : "No delay flag"} • ${latest.ms} ms vs ${d.median} ms median\n'
      'Isolation score ${d.score.toStringAsFixed(3)} • flag at 0.65 or higher and above ${d.median+d.margin} ms. '
      'This score is not a probability.\n'
      '${d.flagged ? "Retry on another network and compare response times." : "Keep collecting checks under similar conditions."}';
}

Service exampleTrace() {
  final s = Service(endpoint('https://demo.example/status'));
  for (int i=0;i<120;i++) {
    final breach = i%10 < 3;
    s.record((code: breach ? 503 : 200, ms: i==119 ? 1180 : 245+(i*13)%31,
        at: DateTime.utc(2026,1,1).add(Duration(minutes:i))));
  }
  return s;
}

String verification(Service s) {
  if (s.rows.isEmpty) return 'Run the first check to collect evidence.';
  final r = s.rows.first;
  if (r.code == 0) return 'No HTTP response. Compare another network. DNS, TLS or a local connection problem could prevent a response.';
  if (r.code == 429) return 'Rate limit response. Pause polling and review the allowed request rate.';
  if (r.code == 401 || r.code == 403) return 'The host responded but access was denied. Confirm the endpoint allows a public health check.';
  if (r.code >= 500) return 'HTTP ${r.code}. The server or an upstream dependency returned an error. Compare incident times with server logs.';
  if (r.code >= 400) return 'HTTP ${r.code}. Verify the requested route before treating this as a host outage.';
  if (s.outcomes.last) return 'The response breached the sampled latency limit. Compare another network before changing the limit.';
  if (s.open) return 'One healthy response. A second consecutive pass closes the incident.';
  if (s.outcomes.reversed.take(10).where((b)=>b).length >= 3) {
    return 'At least three breaches in ten checks. Compare the timings with deployments and upstream incidents.';
  }
  return 'No open incident. Review any unusual response times above before making changes.';
}

class PredictionLab extends StatefulWidget {
  final List<Service> services;
  const PredictionLab(this.services,{super.key});
  @override
  State<PredictionLab> createState()=>_PredictionLabState();
}

class _PredictionLabState extends State<PredictionLab> {
  late final services = [for(final s in widget.services) decodeService(s.encode()),exampleTrace()];
  int index = 0;
  Widget panel(String name, String detail, IconData icon, Color color) => Card(
    child: Padding(padding:const EdgeInsets.all(16),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Icon(icon,color:color),const SizedBox(width:10),
          Expanded(child:Text(name,style:TextStyle(fontSize:18,fontWeight:FontWeight.w600,color:color)))]),
        const SizedBox(height:8),Text(detail,style:const TextStyle(height:1.45)),
      ])));
  @override
  Widget build(BuildContext context) {
    final s=services[index];
    final demo=index==services.length-1;
    final risk=riskEstimate(s.forecastHistory);
    final rate=risk.value;
    final shared=demo ? null : sharedFailure(services.take(services.length-1).toList());
    return Scaffold(appBar:AppBar(title:const Text('Prediction lab')),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text(demo?'SIMULATED DATA':'SAVED SNAPSHOT',style:const TextStyle(color:Colors.tealAccent,letterSpacing:1.5)),
        DropdownButton<int>(value:index,isExpanded:true,items:[
          for(final (i,item) in services.indexed)
            DropdownMenuItem(value:i,child:Text(i==services.length-1?'Example • recurring errors':item.url.toString(),overflow:TextOverflow.ellipsis)),
        ],onChanged:(i){if(i!=null) setState(()=>index=i);}),
        Text(demo?'120 fictional checks. No requests are sent.':'${s.forecastHistory.length} checks at current limit • reopen for fresh readings'),
        const SizedBox(height:8),
        panel('Response time',latencyEvidence(s),Icons.timer_outlined,cyan),
        panel('Next check',risk.message,Icons.insights,violet),
        if(rate!=null) Padding(padding:const EdgeInsets.fromLTRB(8,0,8,10),
          child:LinearProgressIndicator(value:rate,semanticsLabel:'Estimated breach risk',
            minHeight:6,color:violet,backgroundColor:edge,borderRadius:BorderRadius.circular(6))),
        panel("Forecast history",auditSummary(auditForecasts(s.forecastHistory)),Icons.history,cyan),
        panel('What to verify',[
          verification(s),
          if(s.rows.isNotEmpty && s.rows.first.code>=300 && s.rows.first.code<400) 'Only the redirect response was checked.',
          if(shared!=null) 'Across monitored hosts\n$shared',
          if(demo) 'The last request passed its limit but was unusually slow. Earlier errors recur in clusters.',
        ].join('\n'),Icons.search,Colors.amberAccent),
        const Text('Risk covers the next service check only. Lower Brier scores indicate smaller probability errors. A forecast requires at least 60 checks and must beat a fixed baseline.'),
      ])));
  }
}
