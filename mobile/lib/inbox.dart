import 'package:flutter/material.dart';
import 'history.dart';
import 'monitor.dart';

typedef Notice = ({DateTime time,String title,String detail,bool resolved});

List<Notice> notices(List<Service> services,DeviceHistory? history){
  final items=<Notice>[];
  for(final service in services){
    for(final event in service.events){
      final lines=event.split('\n');
      if(lines.length<2) continue;
      final time=DateTime.tryParse(lines.last);
      if(time==null) continue;
      items.add((time:time,title:service.url.toString(),detail:lines.first,resolved:event.startsWith('Recovered')));
    }
  }
  if(history!=null && history.rows.isNotEmpty){
    for(final message in warnings(history.rows)){
      items.add((time:DateTime.fromMillisecondsSinceEpoch(history.rows.last['time']),
        title:'Device • last snapshot',detail:message,resolved:false));
    }
  }
  items.sort((a,b)=>b.time.compareTo(a.time));
  return items;
}

class Inbox extends StatefulWidget{
  final List<Notice> items;
  final DateTime seen;
  final VoidCallback mark;
  const Inbox(this.items,this.seen,this.mark,{super.key});
  @override
  State<Inbox> createState()=>_InboxState();
}

class _InboxState extends State<Inbox>{
  bool unread=false;
  late DateTime seen=widget.seen;
  @override
  Widget build(BuildContext context){
    final items=widget.items.where((x)=>!unread || x.time.isAfter(seen));
    return Scaffold(appBar:AppBar(title:const Text('Notifications')),body:SafeArea(child:ListView(
      padding:const EdgeInsets.all(16),children:[
        const Text('Service events and warnings from the latest saved device snapshot.'),
        Wrap(alignment:WrapAlignment.spaceBetween,children:[
          FilterChip(label:const Text('Unread only'),selected:unread,onSelected:(value)=>setState(()=>unread=value)),
          TextButton(onPressed:(){
            widget.mark();
            setState(()=>seen=DateTime.now());
          },child:const Text('Mark all read')),
        ]),
        if(items.isEmpty) const Padding(padding:EdgeInsets.symmetric(vertical:36),
          child:Center(child:Text('No notifications here'))),
        for(final item in items) Card(child:ListTile(
          leading:Icon(item.resolved?Icons.check_circle_outline:Icons.notifications_active_outlined,
            color:item.resolved?Colors.tealAccent:Colors.amber),
          title:Text(item.title),
          subtitle:Text('${item.detail}\n${item.time.toString().split(".").first}'),
          trailing:item.time.isAfter(seen)?const Icon(Icons.circle,color:Colors.tealAccent,size:9):null,
        )),
      ])));
  }
}
