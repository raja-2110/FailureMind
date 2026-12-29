import 'midnight.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'monitor.dart';

List<double> trend(List<bool> outcomes) {
  final size = (outcomes.length/12).ceil();
  return [
    for (int i=0; i<outcomes.length; i+=size)
      outcomes.skip(i).take(size).where((v)=>!v).length / outcomes.skip(i).take(size).length
  ];
}

Set<Service> upstream(Service start,List<Service> fleet) {
  final found=<Service>{start};
  final queue=[start];
  while(queue.isNotEmpty){
    final item=queue.removeLast();
    for(final s in fleet){
      if(item.dependencies.contains(s.url.toString()) && found.add(s)) queue.add(s);
    }
  }
  found.remove(start);
  return found;
}

String advice(Service s,List<Service> fleet) {
  final impacted=upstream(s,fleet).where((x)=>x.open).toList();
  if(impacted.isNotEmpty) {
    return 'Check upstream incidents first: ${impacted.map((x)=>x.url.authority).join(", ")}. Compare timestamps before attributing cause.';
  }
  if(s.rows.isEmpty) return 'Run a check to establish a baseline.';
  if(s.open) return 'Review the open incident before scheduling changes. Confirm recovery with two healthy checks.';
  if(s.signal!=null) return 'Compare recent response times against normal traffic before scaling.';
  if(s.outcomes.reversed.take(10).where((v)=>v).length>=3) {
    return 'Recurring breaches in the last ten checks. Review deploy times and capacity before the next traffic peak.';
  }
  return 'Continue sampling. No immediate maintenance signal.';
}

class TrendCard extends StatefulWidget {
  final Service service;
  const TrendCard(this.service,{super.key});
  @override
  State<TrendCard> createState()=>_TrendCardState();
}

class _TrendCardState extends State<TrendCard>{
  int? selected;
  @override
  void didUpdateWidget(TrendCard oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.service!=widget.service) selected=null;
  }
  @override
  Widget build(BuildContext context){
    final outcomes=widget.service.outcomes;
    final bars=trend(outcomes);
    if(bars.isEmpty) return const SizedBox.shrink();
    final size=(outcomes.length/12).ceil();
    final active=(selected??bars.length-1).clamp(0,bars.length-1).toInt();
    String details(int i) => 'Checks ${1+i*size}–${((i+1)*size).clamp(1,outcomes.length)} • ${(100*bars[i]).round()}% passed';
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const SizedBox(height:16),
      Text('Pass rate • ${outcomes.length} checks',style:Theme.of(context).textTheme.titleSmall),
      const SizedBox(height:8),
      SizedBox(height:70,child:Row(children:[
        for(int i=0;i<bars.length;i++) Expanded(child:Semantics(
          button:true,selected:i==active,label:details(i),
          child:InkWell(onTap:()=>setState(()=>selected=i),child:Container(
            margin:const EdgeInsets.symmetric(horizontal:2),
            decoration:BoxDecoration(color:edge,borderRadius:BorderRadius.circular(5)),
            alignment:Alignment.bottomCenter,
            child:TweenAnimationBuilder<double>(
              duration:MediaQuery.disableAnimationsOf(context)?Duration.zero:const Duration(milliseconds:360),
              curve:Curves.easeOut,tween:Tween(begin:0.0,end:bars[i]),
              builder:(_,v,child)=>FractionallySizedBox(widthFactor:1,heightFactor:v,
                child:DecoratedBox(decoration:BoxDecoration(
                  borderRadius:BorderRadius.circular(5),
                  color:bars[i]<1?amber:i==active?cyan:mint.withAlpha(175))))),
          )))),
      ])),
      const SizedBox(height:6),
      Text(details(active),style:const TextStyle(color:cyan,fontWeight:FontWeight.w600)),
      Text('Oldest → newest • tap a bar for details',style:Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

Future<Uint8List> reliabilityPdf(List<Map<String,dynamic>> summaries, {String? explanation}) async {
  final checks=summaries.fold<int>(0,(n,m)=>n+(m['checks'] as int));
  final failed=summaries.fold<int>(0,(n,m)=>n+(m['breaches'] as int));
  final open=summaries.where((m)=>m['active']==true).length;
  final doc=pw.Document(title:'FailureMind reliability report');
  final now=DateTime.now().toUtc().toIso8601String();
  doc.addPage(pw.MultiPage(pageFormat:PdfPageFormat.a4,margin:const pw.EdgeInsets.all(38),
    footer:(context)=>pw.Text('FailureMind 1.0 RC11    /    ${context.pageNumber}',style:const pw.TextStyle(fontSize:9)),
    build:(context)=>[
      pw.Container(width:double.infinity,color:PdfColor.fromHex('#111D34'),padding:const pw.EdgeInsets.all(18),
        child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
          pw.Text('FAILUREMIND     /     RC11',style:pw.TextStyle(color:PdfColor.fromHex('#53DEFF'),fontWeight:pw.FontWeight.bold)),
          pw.SizedBox(height:8),
          pw.Text(explanation==null?'Service reliability':'Incident investigation',
            style:pw.TextStyle(fontSize:24,color:PdfColors.white,fontWeight:pw.FontWeight.bold)),
          pw.SizedBox(height:6),
          pw.Text('Generated $now',style:const pw.TextStyle(fontSize:10,color:PdfColors.white)),
        ])),
      pw.SizedBox(height:14),
      pw.Text('${summaries.length} services     /     ${checks-failed} of $checks passed     /     $open open',
        style:pw.TextStyle(fontSize:13,fontWeight:pw.FontWeight.bold,color:PdfColors.teal900)),
      pw.SizedBox(height:10),
      pw.Text('Up to 20 observations per service. Pass rate describes samples, not elapsed uptime. P95 excludes transport failures. Service numbers match the report screen at export.'),
      pw.SizedBox(height:12),
      for(int i=0;i<summaries.length;i++) pdfRow(i+1,summaries[i]),
      pw.SizedBox(height:16),
      if(explanation!=null)...[
        pw.Text('AI assessment and retrieved guidance',style:pw.TextStyle(fontWeight:pw.FontWeight.bold)),
        pw.Text('Verify hypotheses against logs. Measurements reflect the snapshot submitted for this answer.'),
        for(final part in RegExp(r'.{1,320}',dotAll:true).allMatches(
            explanation.replaceAll(RegExp(r'[^ -~\n]'),'?').replaceAllMapped(RegExp(r'\S{60}'),(m)=>'${m[0]} ')))
          pw.Text(part[0]!),
        pw.SizedBox(height:12),
      ],
      pw.Text('Breach criteria: no response, HTTP error, or latency reaching the configured limit at check time. Two consecutive healthy results resolve an incident.'),
    ]));
  return doc.save();
}

pw.Widget pdfRow(int index,Map<String,dynamic> m){
  final pass=100*(1-m['breaches']/m['checks']);
  return pw.Container(margin:const pw.EdgeInsets.only(top:8),padding:const pw.EdgeInsets.all(12),
    color:PdfColors.blueGrey50,child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
      pw.Text('SERVICE $index     /     ${m["active"]?"OPEN INCIDENT":"NO OPEN INCIDENT"}',
        style:pw.TextStyle(fontWeight:pw.FontWeight.bold,color:PdfColors.teal900)),
      pw.SizedBox(height:5),
      pw.Text('${pass.toStringAsFixed(1)}% passed     ${m["breaches"]} breaches in ${m["checks"]} checks     P95: ${m["p95"]==null?"N/A":"${m["p95"]} ms"}'),
      pw.SizedBox(height:6),
      pw.Container(width:420,height:5,color:PdfColors.orange200,alignment:pw.Alignment.centerLeft,
        child:pw.Container(width:4.2*pass,height:5,color:PdfColors.teal600)),
      pw.SizedBox(height:6),
      pw.Text('Latest result: ${m["last"]==0?"No response":"HTTP ${m["last"]}"}'),
    ]));
}
