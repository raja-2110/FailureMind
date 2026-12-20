import 'package:flutter/material.dart';

class Guide extends StatelessWidget {
  const Guide({super.key});
  @override
  Widget build(BuildContext context) {
    const sections = [
      ('On your phone', 'Saved endpoints include their paths. Keep credentials and personal information out of URLs. Removing a service deletes its local history and links.'),
      ('App activity', 'Apps can review short sessions with Usage Access. Stop removes the saved watch. Revoke Usage Access in Android settings. Reports are analyzed locally. Short sessions do not prove a crash.'),
      ('Device history', 'History starts off. Enabling it saves up to 120 readings on this device. Turn it off to delete them. Network details stay out of saved snapshots.'),
      ('Network and battery', 'Each direct check makes a GET request to your endpoint. Live checks pause in the background. Reduce network use spaces them two minutes apart. Android controls optional scheduled checks.'),
      ('Notifications', 'Alerts can show hostnames on the lock screen. Disable Device alerts in Settings to stop new alerts. The bell shows recent events even without permission.'),
      ('Sharing', 'Publishing replaces a numbered report on your configured server. Ask AI sends summaries and up to four questions. Review the payload first. Clearing local data does not remove server snapshots or exported files.'),
      ('Interpret results', 'An incident may reflect phone connectivity. Compare another connection before acting. Experimental estimates depend on sampling and cannot guarantee service availability.'),
    ];
    return Scaffold(appBar:AppBar(title:const Text('Privacy and help')),body:SafeArea(
      child:ListView(padding:const EdgeInsets.all(16),children:[
        const Text('FAILUREMIND   /   1.0 RC4 Preview 4',style:TextStyle(letterSpacing:1.4,color:Colors.tealAccent)),
        const SizedBox(height:12),
        for(final section in sections) Card(child:Padding(padding:const EdgeInsets.all(18),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(section.$1,style:Theme.of(context).textTheme.titleMedium),
            const SizedBox(height:6),Text(section.$2,style:const TextStyle(height:1.4)),
          ]))),
      ])));
  }
}
