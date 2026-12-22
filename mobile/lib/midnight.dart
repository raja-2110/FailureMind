import 'dart:math' as math;
import 'package:flutter/material.dart';

const navy = Color(0xff080f20);
const surface = Color(0xff111d34);
const edge = Color(0xff263958);
const cyan = Color(0xff53deff);
const violet = Color(0xffb6a3ff);
const mint = Color(0xff54e6b4);
const amber = Color(0xffffc568);
const coral = Color(0xffff867f);
const muted = Color(0xffafbfdb);
const smallCaps = TextStyle(color: cyan,fontWeight:FontWeight.w700,fontSize:11,letterSpacing:1.5);

ThemeData midnightTheme() {
  final scheme=ColorScheme.fromSeed(seedColor:cyan,brightness:Brightness.dark).copyWith(
    primary:cyan,onPrimary:navy,secondary:violet,tertiary:mint,error:coral,
    surface:navy,onSurface:const Color(0xfff1f6ff),onSurfaceVariant:muted,
    secondaryContainer:const Color(0xff193d58),onSecondaryContainer:cyan,
    outline:const Color(0xff526987),outlineVariant:edge);
  final base=ThemeData(useMaterial3:true,colorScheme:scheme);
  final shape=RoundedRectangleBorder(borderRadius:BorderRadius.circular(15));
  return base.copyWith(
    scaffoldBackgroundColor:navy,
    textTheme:base.textTheme.copyWith(
      headlineLarge:const TextStyle(fontSize:29,fontWeight:FontWeight.w700,letterSpacing:-1),
      headlineSmall:const TextStyle(fontSize:23,fontWeight:FontWeight.w700,letterSpacing:-.5),
      titleLarge:const TextStyle(fontSize:20,fontWeight:FontWeight.w600),
      titleMedium:const TextStyle(fontSize:16,fontWeight:FontWeight.w600),
      bodyMedium:const TextStyle(fontSize:14,height:1.42,color:Color(0xffc6d4ec)),
      bodySmall:const TextStyle(fontSize:12,height:1.4,color:muted)),
    appBarTheme:const AppBarTheme(backgroundColor:navy,scrolledUnderElevation:0,
      titleSpacing:4,titleTextStyle:TextStyle(fontSize:20,fontWeight:FontWeight.w700,color:Colors.white)),
    cardTheme:CardThemeData(color:surface,elevation:0,margin:const EdgeInsets.symmetric(vertical:6),
      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(20),side:const BorderSide(color:edge))),
    navigationBarTheme:const NavigationBarThemeData(height:70,elevation:0,
      backgroundColor:Color(0xff0e192e),indicatorColor:Color(0xff143e57)),
    filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(
      shape:shape,minimumSize:const Size(44,48),textStyle:const TextStyle(fontWeight:FontWeight.w700,fontSize:15))),
    outlinedButtonTheme:OutlinedButtonThemeData(style:OutlinedButton.styleFrom(
      shape:shape,backgroundColor:const Color(0xff10223a),side:const BorderSide(color:Color(0xff2e4f6f)),
      minimumSize:const Size(44,46))),
    chipTheme:base.chipTheme.copyWith(backgroundColor:surface,selectedColor:const Color(0xff273966),
      side:const BorderSide(color:edge),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),
    inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:surface,
      enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:edge)),
      focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:cyan))),
    dividerColor:edge,
  );
}

class Dial extends StatelessWidget {
  final double fraction, size;
  final IconData icon;
  final Color color;
  const Dial(this.fraction,this.icon,this.color,{super.key,this.size=54});
  @override
  Widget build(BuildContext context)=>SizedBox.square(dimension:size,
    child:TweenAnimationBuilder<double>(duration:MediaQuery.disableAnimationsOf(context)?Duration.zero:const Duration(milliseconds:440),
      curve:Curves.easeOutCubic,tween:Tween(begin:0.0,end:fraction.clamp(0,1).toDouble()),
      builder:(_,v,child)=>CustomPaint(painter:_Arc(v,color),child:child),
      child:Icon(icon,size:size*.44,color:color)));
}

class _Arc extends CustomPainter {
  final double value;
  final Color color;
  _Arc(this.value,this.color);
  @override
  void paint(Canvas canvas,Size size){
    final r=(Offset.zero & size).deflate(4);
    final p=Paint()..style=PaintingStyle.stroke..strokeWidth=size.width*.09..strokeCap=StrokeCap.round;
    canvas.drawArc(r,.75*math.pi,1.5*math.pi,false,p..color=edge);
    if(value>0) canvas.drawArc(r,.75*math.pi,1.5*math.pi*value,false,p..color=color);
  }
  @override
  bool shouldRepaint(_Arc old)=>old.value!=value || old.color!=color;
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text,{super.key});
  @override
  Widget build(BuildContext context)=>Padding(padding:const EdgeInsets.fromLTRB(0,10,0,8),
    child:Text(text.toUpperCase(),style:smallCaps));
}

class Bubble extends StatelessWidget {
  final String text;
  final bool user;
  const Bubble(this.text,{super.key,this.user=false});
  @override
  Widget build(BuildContext context)=>Align(alignment:user?Alignment.centerRight:Alignment.centerLeft,
    child:FractionallySizedBox(widthFactor:user ? 0.84 : 0.96,child:Container(
      margin:const EdgeInsets.only(top:10),padding:const EdgeInsets.all(15),
      decoration:BoxDecoration(color:user?const Color(0xff322b61):surface,
        border:Border.all(color:user?const Color(0xff584883):edge),
        borderRadius:BorderRadius.only(topLeft:const Radius.circular(18),topRight:const Radius.circular(18),
          bottomLeft:Radius.circular(user?18:4),bottomRight:Radius.circular(user?4:18))),
      child:SelectableText(text,style:const TextStyle(height:1.48,fontSize:14)))));
}
