import 'brief.dart';
import 'prediction.dart';
import 'replay.dart';
import 'coach.dart';
import 'boundary.dart';
import 'analysis.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'monitor.dart';



extension Reliability on Service {
  Map<String,dynamic> get summary {
    final values = rows.where((r) => r.code > 0).map((r) => r.ms).toList()..sort();
    return {'checks':rows.length, 'breaches':breaches,
      'p95':values.isEmpty ? null : values[(values.length*.95).ceil()-1],
      'last':rows.first.code,'active':open};
  }

  String get drift {
    final ok = rows.where((r) => r.code >= 200 && r.code < 400).map((r) => r.ms).toList();
    if (ok.length < 8) return 'Need eight HTTP successes to assess drift.';
    final prior = ok.skip(3).toList()..sort();
    final median = prior[prior.length~/2];
    final deviations = prior.map((x) => (x-median).abs()).toList()..sort();
    final mad = deviations[deviations.length~/2];
    final boundary = median + (mad*4).clamp(150, double.infinity);
    return ok.take(3).every((v) => v > boundary)
      ? 'Sustained slowdown • last three successes above ${boundary.round()} ms. Earlier median $median ms.'
      : 'No sustained slowdown • earlier median $median ms.';
  }
}

String describe(Map m) {
  final n = m['checks'] as int;
  final failed = m['breaches'] as int;
  return '${(100*(n-failed)/n).toStringAsFixed(1)}% passed • $failed of $n breached\n'
    'P95 ${m["p95"] == null ? "unavailable" : "${m["p95"]} ms"} • ${m["active"] ? "Incident open" : "No open incident"}';
}

class Reports extends StatefulWidget {
  final List<Service> services;
  final Future<void> Function()? save;
  const Reports(this.services,{super.key,this.save});
  @override
  State<Reports> createState() => _ReportsState();
}

class _ReportsState extends State<Reports> {
  bool working = false;
  String result = '';
  final chat = <({String question,String answer,String engine,List<String> references,List<Map<String,dynamic>> evidence})>[];
  final question = TextEditingController();

  @override
  void dispose(){
    question.dispose();
    super.dispose();
  }

  Future<void> export({String? explanation, List<Map<String,dynamic>>? evidence}) async {
    setState(() => working=true);
    try {
      final bytes=await reliabilityPdf(evidence ?? summaries, explanation: explanation);
      if(!mounted) return;
      const channel=MethodChannel('failuremind/alerts');
      final ok=await channel.invokeMethod<bool>('exportPdf',bytes);
      local=ok==true?'PDF saved':'Export cancelled';
    } catch (_) {
      local='Unable to save. Choose a writable folder and retry.';
    } finally {
      if(mounted) setState(()=>working=false);
    }
  }

  Future<void> mapServices() async {
    await showDialog<void>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>
      AlertDialog(title:const Text('Service dependencies'),
        content: SizedBox(width:380,child:SingleChildScrollView(child:Column(
          mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('Choose the services each endpoint needs. Links are stored locally.'),
            for(final service in widget.services) ExpansionTile(
              title:Text(service.url.toString()),subtitle:Text('Depends on ${service.dependencies.length}'),
              children:[
                for(final other in widget.services.where((s)=>s!=service))
                  CheckboxListTile(title:Text(other.url.toString()),value:service.dependencies.contains(other.url.toString()),
                    onChanged:(v) async {
                      update((){
                        if(v==true){service.dependencies.add(other.url.toString());}
                        else {service.dependencies.remove(other.url.toString());}
                      });
                      await widget.save?.call();
                    }),
              ]),
          ]))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Done'))],
      )));
    if(mounted) setState((){});
  }
  String local = '';
  String? chatOrigin;
  List<Service> get measured => widget.services.where((s) => s.rows.isNotEmpty).toList();
  List<Map<String,dynamic>> get summaries => measured.map((s) => s.summary).toList();

  Future<void> exchange(String mode) async {
    final report = summaries;
    String server = '', token = '';
    final read = mode == 'Read';
    final ai = mode == 'Ask AI';
    final input = question.text.trim();
    final questions = [...chat.reversed.take(3).toList().reversed.map((item)=>item.question),
      input.isEmpty ? 'Which service needs attention first?' : input];
    final payload = {'services':report, if(ai) 'questions':questions};
    final accepted = await showDialog<bool>(context: context,builder:(ctx)=>AlertDialog(
      title: Text(mode),
      content: SingleChildScrollView(child: Column(mainAxisSize:MainAxisSize.min,children:[
        Text(read ? 'Read the latest shared summary. Local history stays unchanged.'
          : ai ? 'Your server receives numbered summaries and up to four questions. It may use Ollama or a paid cloud model. Check the server configuration and review the payload first.'
          : 'Replace the shared server report with these numbered summaries.'),
        if (!read) ExpansionTile(title:const Text('Review payload'),children:[SelectableText(jsonEncode(payload))]),
        TextField(decoration:const InputDecoration(labelText:'Trusted HTTPS origin'),onChanged:(v)=>server=v),
        TextField(obscureText:true,autocorrect:false,enableSuggestions:false,
          decoration:const InputDecoration(labelText:'Report token'),onChanged:(v)=>token=v.trim()),
      ])),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(mode)),
      ],
    ));
    if (!mounted || accepted != true) return;
    setState(() {working=true; result='';});
    final client = HttpClient();
    Future<String> request() async {
      final uri = endpoint(server);
      if (token.length < 32 || (uri.path.isNotEmpty && uri.path!='/')) throw const FormatException();
      if(ai && chat.isNotEmpty && !sameConversation(chatOrigin,uri)){
        return 'This chat belongs to another server. Clear chat before switching.';
      }
      final req = await client.openUrl(read?'GET':ai?'POST':'PUT',
        uri.replace(path:ai?'/api/v1/investigate':'/api/v1/report'));
      req.followRedirects=false;
      req.headers.set('Authorization','Bearer $token');
      if (!read) {
        req.headers.contentType=ContentType.json;
        req.write(jsonEncode(payload));
      }
      final response=await req.close();
      if (response.statusCode!=200) {
        return switch(response.statusCode) {
          401 => 'Report access denied. Verify the report token.',
          404 => 'No report or endpoint found.',
          502 => 'Model unavailable. Check the server and installed model. Local briefs still work.',
          503 => 'AI provider disabled. Use local investigation.',
          _ => 'Server returned HTTP ${response.statusCode}.',
        };
      }
      final data=await readServerJson(response);
      if (ai) {
        if(mounted){
          chatOrigin=uri.origin;
          chat.add((question:questions.last,answer:data['answer'] as String,
            engine:data['engine'] as String? ?? 'Configured provider',
            references:(data['references'] as List? ?? []).whereType<String>().take(12).toList(),
            evidence:report));
          if(chat.length>8) chat.removeAt(0);
          question.clear();
        }
        return '';
      }
      if (!read) return 'Shared snapshot updated at ${data["updated"]}';
      final items=data['services'] as List;
      return 'Server snapshot • ${data["updated"]}\n'+
        [for(int i=0;i<items.length;i++) 'Service ${i+1}\n${describe(items[i])}'].join('\n\n');
    }
    try {
      result=await request().timeout(Duration(seconds:ai?100:18));
    } on FormatException {
      result='Check the HTTPS origin, token and server response.';
    } catch (_) {
      result='Connection failed. Check the server and retry.';
    } finally {
      client.close(force:true);
      if(mounted) setState(() => working=false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list=measured;
    final data=summaries;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      OutlinedButton.icon(
        icon: const Icon(Icons.play_circle_outline),
        label: const Text('Replay a 32-second outage'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Replay())),
      ),
      OutlinedButton.icon(icon:const Icon(Icons.article_outlined),
        label:const Text('Incident brief'),
        onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>IncidentBrief(list)))),
      if (list.isNotEmpty) Coach(list),
          OutlinedButton.icon(icon:const Icon(Icons.insights),label:const Text('Prediction lab'),
            onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PredictionLab(widget.services)))),
      if(widget.services.length>1) OutlinedButton.icon(
        onPressed:mapServices,icon:const Icon(Icons.account_tree_outlined),label:const Text('Map dependencies')),
      const Text('Up to 20 checks per service. Pass rate measures sampled checks, not elapsed uptime. P95 excludes connections without a response.'),
      if(list.isEmpty) const Padding(padding:EdgeInsets.symmetric(vertical:20),child:Text('Run a service check to start a report.')),
      for(int i=0;i<list.length;i++) Card(child:Padding(padding:const EdgeInsets.all(16),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${i+1}  /  ${list[i].url.host}',style:Theme.of(context).textTheme.titleMedium),
          Text(list[i].url.path),
          const SizedBox(height:10),
          LinearProgressIndicator(value:1-list[i].breaches/list[i].rows.length,
            color:Colors.tealAccent,backgroundColor:Colors.orange),
          const SizedBox(height:8),
          Text(describe(data[i])),
          Text('Latest • ${list[i].rows.first.at.toString().split(".").first}'),
          Text(list[i].drift),
          TrendCard(list[i]),
          const SizedBox(height:10),
          if(list[i].dependencies.isNotEmpty) Text('Depends on → ${list[i].dependencies.join(", ")}'),
          Text(advice(list[i],widget.services)),
          TextButton.icon(icon:const Icon(Icons.search),label:const Text('Investigate'),
            onPressed:()=>showModalBottomSheet<void>(context:context,isScrollControlled:true,
              builder:(ctx)=>SafeArea(child:SingleChildScrollView(padding:const EdgeInsets.all(24),
                child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
                  Text('Local investigation',style:Theme.of(ctx).textTheme.headlineSmall),
                  Text(list[i].url.toString()),
                  const Divider(),
                  Text(list[i].investigation),
                  Text(list[i].drift),
                  const Divider(),
                  Text(forecast(list[i].outcomes)),
                  const SizedBox(height:14),
                  for(final r in list[i].rows.take(5)) Text('${r.at.toString().split(".").first}  •  ${r.code==0?"Failed":"HTTP ${r.code}"}  •  ${r.ms} ms'),
                ])))),
          ),
        ]))),
      if(list.isNotEmpty) OutlinedButton.icon(icon:const Icon(Icons.copy),label:const Text('Copy numbered report'),
        onPressed:()async{
          final report=[for(int i=0;i<data.length;i++) 'Service ${i+1}\n${describe(data[i])}'].join('\n\n');
          await Clipboard.setData(ClipboardData(text:report));
          if(mounted) setState(()=>local='Numbered report copied');
        }),
      if(list.isNotEmpty) FilledButton.icon(onPressed:working?null:()=>export(),
        icon:const Icon(Icons.picture_as_pdf_outlined),label:const Text('Save offline PDF')),
      if(local.isNotEmpty) Text(local),
      const Divider(height:32),
      Text('Optional server',style:Theme.of(context).textTheme.titleMedium),
      const Text('Publish or read a snapshot. Ask AI also shares your questions. Never enter credentials in a question.'),
      if(list.isNotEmpty) ...[
        const SizedBox(height:12),
        Text('Investigation chat',style:Theme.of(context).textTheme.titleMedium),
        for(final turn in chat) Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(turn.question,style:const TextStyle(color:Colors.tealAccent)),
            Text('${turn.engine} • AI hypothesis • verify against logs'),
            SelectableText(turn.answer),
            ExpansionTile(title:const Text('Evidence used'),children:[
              for(final (i,m) in turn.evidence.indexed)
                Text('Service ${i+1} • ${describe(m)}'),
              for(final ref in turn.references) ListTile(title:Text(ref)),
            ]),
            TextButton.icon(icon:const Icon(Icons.picture_as_pdf_outlined),
              onPressed:working?null:()=>export(evidence:turn.evidence,
                explanation:[turn.engine,turn.answer,...turn.references].join('\n')),
              label:const Text('Save AI report')),
          ]))),
        if(chat.isNotEmpty) Text('Conversation server • $chatOrigin'),
        if(chat.isNotEmpty) TextButton(onPressed:working?null:()=>setState((){chat.clear();chatOrigin=null;question.clear();result="";}),child:const Text('Clear chat')),
        Wrap(spacing: 6, children: [
          for (final prompt in ['Which service needs attention first?', 'What evidence is missing?', 'How can I verify recovery?'])
            ActionChip(label: Text(prompt), onPressed: working ? null : () {
              question.text = prompt;
            }),
        ]),
        TextField(controller:question,maxLength:400,enabled:!working,
          decoration:const InputDecoration(labelText:'Ask about the numbered services')),
      ],
      Wrap(spacing:6,children:[
        for(final mode in ['Publish','Read','Ask AI']) TextButton(
          onPressed:working || (mode!='Read' && list.isEmpty) ? null : ()=>exchange(mode),child:Text(mode)),
      ]),
      if(working) const LinearProgressIndicator(),
      if(result.isNotEmpty) SelectableText(result),
    ]);
  }
}
