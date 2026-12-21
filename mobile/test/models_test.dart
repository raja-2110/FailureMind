import 'dart:math';
import 'package:failuremind/models.dart';
import 'package:failuremind/prediction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

void main(){
  test('insufficient evidence and tied values',(){
    expect(detectDelay([1],999),isNull);
    expect(isolationScore(List.filled(15,300)),.5);
    expect(detectDelay(List.filled(15,300),1500)!.flagged,isTrue);
    expect(detectDelay(List.filled(15,300),20)!.flagged,isFalse);
  });
  test('headroom deductions and missing metrics',(){
    expect(resourceScore({}),contains('incomplete'));
    expect(resourceScore({'low':true,'free':5,'disk':100,'cpu':10}),contains('25/100'));
  });
  testWidgets('demo loads without network or history',(tester)async{
    await tester.pumpWidget(const MaterialApp(home:PredictionLab([])));
    expect(find.text('SIMULATED DATA'),findsOneWidget);
    expect(find.textContaining('Unusual delay'),findsOneWidget);
    expect(find.textContaining('Brier'),findsOneWidget);
  });
  test('reproducible synthetic evaluation',(){
    for(final family in ['clustered','independent','shift']){
      var loss=0.0,base=0.0;
      var shown=0;
      var future=0.0, futureBase=0.0;
      for(var seed=0;seed<100;seed++){
        final r=Random(seed+601);
        final y=<bool>[];
        for(var i=0;i<240;i++){
          final previous=y.isNotEmpty && y.last;
          final probability=family=='independent' ? .2 : family=='shift' && i>=120
              ? (previous ? .05 : .65) : (previous ? .8 : .05);
          y.add(r.nextDouble()<probability);
        }
        final model=BreachModel(y.sublist(0,120));
        for(var i=120;i<240;i++){
          final actual=y[i]?1:0;
          final e=model.predict(y[i-2],y[i-1])-actual;
          final b=model.prior-actual;
          loss+=e*e;
          base+=b*b;
        }
        if(forecast(y.sublist(0,180)).startsWith('Experimental')){
          shown++;
          for(var i=180;i<240;i++){
            final truth=y[i]?1:0;
            final diff=model.predict(y[i-2],y[i-1])-truth;
            final b=model.prior-truth;
            future+=diff*diff;
            futureBase+=b*b;
          }
        }
      }
      print('RC6_METRIC $family model=${loss/6000} baseline=${base/6000} shown=$shown future=${shown==0?'NA':future/(60*shown)} futureBase=${shown==0?'NA':futureBase/(60*shown)}');
      if(family=='clustered'){expect(loss,lessThan(base));expect(shown,greaterThan(0));expect(future,lessThan(futureBase));}
      if(family=='shift') expect(loss,greaterThan(base));
    }
    var tp=0,fp=0;
    for(int i=0;i<400;i++){
      final r=Random(1000+i);
      final center=200+r.nextInt(400);
      int sample()=>max(10,center+r.nextInt(301)-150);
      final prior=List.generate(19,(_)=>sample());
      final spike=i.isEven;
      final value=sample()+(spike?100+r.nextInt(801):0);
      if(detectDelay(prior,value)!.flagged){
        if(spike){tp++;}else{fp++;}
      }
    }
    print('RC6_METRIC delays tp=$tp fp=$fp tn=${200-fp} fn=${200-tp}');
    expect(tp,greaterThan(fp));
  });
}
