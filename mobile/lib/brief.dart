import 'package:flutter/material.dart';
import 'monitor.dart';
import 'prediction.dart';
import 'replay.dart';
import 'shared_failure.dart';

class IncidentBrief extends StatelessWidget {
  final List<Service> snapshot;
  final bool demo;
  IncidentBrief(List<Service> checked,{super.key})
      : demo=checked.isEmpty,
        snapshot=checked.isEmpty ? replayServices(3) :
          checked.map((s)=>decodeService(s.encode())).toList();

  @override
  Widget build(BuildContext context){
    final common=sharedFailure(snapshot);
    return Scaffold(appBar:AppBar(title:const Text('Incident brief')),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text(demo?'SIMULATED INCIDENT':'ON THIS DEVICE',
          style:const TextStyle(color:Colors.tealAccent,letterSpacing:1.5)),
        const SizedBox(height:8),
        const Text('Local rules • no model request. For generated reports use Ask AI with measured services.'),
        if(common!=null) Card(child:Padding(padding:const EdgeInsets.all(16),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Shared evidence',style:Theme.of(context).textTheme.titleLarge),
            const SizedBox(height:8),Text(common),
          ]))),
        for(final (i,s) in snapshot.indexed) Card(child:Padding(
          padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Service ${i+1} • ${s.severity}',style:Theme.of(context).textTheme.titleMedium),
            Text(s.url.host),
            const SizedBox(height:8),
            Text('${s.breaches} of ${s.rows.length} breached • ${s.rows.first.code==0?"No response":"HTTP ${s.rows.first.code}"}'),
            const Divider(),
            Text(verification(s)),
            if(s.rows.first.code>=300 && s.rows.first.code<400)
              const Text('Only the redirect responded. Verify the destination separately.'),
          ]))),
      ])));
  }
}
