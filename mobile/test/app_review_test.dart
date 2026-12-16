import 'package:flutter_test/flutter_test.dart';
import 'package:failuremind/app_review.dart';

void main(){
  test("repeat estimate excludes pauses and expired patterns",(){
    final rows=[for(int i=0;i<4;i++) {"reason":"Crash","time":i*60000},{"reason":"Not responding","time":190000}];
    expect(recurrence(rows,200000),contains("could occur"));
    expect(recurrence(rows,300000),isNot(contains("could occur")));
    expect(recurrence(rows,900000000),contains("0 recorded"));
  });
  test('activity bursts include exact threshold and ignore isolated switches',(){
    expect(clustered([0,300000,600000]),isTrue);
    expect(clustered([0,300000,600001]),isFalse);
    expect(clustered([1,2]),isFalse);
  });
  test('recognize report types without echoing private content',(){
    expect(classifyReport('java.lang.NullPointerException'),isNull);
    expect(classifyReport('ANR in com.example'), 'Not responding');
    expect(classifyReport('Fatal signal 11 in pid 123'),'Native crash');
    expect(classifyReport('FATAL EXCEPTION: main\nProcess: private\njava.lang.OutOfMemoryError'),'Memory allocation failure');
    expect(classifyReport('FATAL EXCEPTION: main\nProcess: private\njava.lang.SecurityException'),'Access error');
  });
  test('never attribute later or stale samples to an event',(){
    final rows=[{'time':1,'low':true},{'time':500000,'low':true}];
    expect(contextAt(300001,rows),contains('low memory'));
    expect(contextAt(300002,rows),startsWith('No device'));
  });
}
