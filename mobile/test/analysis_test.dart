import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:failuremind/analysis.dart';
import 'package:failuremind/monitor.dart';

void main(){
  test('bounded buckets include partial tail and preserve order',(){
    expect(trend([]),isEmpty);
    expect(trend([false,true]),[1.0,0.0]);
    final bars=trend([...List.filled(12,false),true]);
    expect(bars.length,7);
    expect(bars.last,0);
    expect(trend(List.filled(240,false)).length,12);
  });
  test('cyclic dependencies and recovery evidence',(){
    final a=Service(endpoint('https://a.example'));
    final b=Service(endpoint('https://b.example'));
    final c=Service(endpoint('https://c.example'));
    a.dependencies.add(b.url.toString());
    b.dependencies.add(c.url.toString());
    c.dependencies.add(a.url.toString());
    c.record((code:503,ms:80,at:DateTime.now()));
    expect(upstream(a,[a,b,c]),{b,c});
    expect(advice(a,[a,b,c]),contains('c.example'));
    expect(decodeService(a.encode()).dependencies,a.dependencies);
  });
  test('offline PDF covers eight services and null latency',()async{
    final bytes=await reliabilityPdf(List.generate(8,(i)=>
      {'checks':1,'breaches':1,'last':0,'active':true,'p95':null}));
    expect(ascii.decode(bytes.take(5).toList()),'%PDF-');
    expect(latin1.decode(bytes),contains('%%EOF'));
  });
}
