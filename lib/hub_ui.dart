
import 'package:flutter/material.dart';

/// Shared visual tokens. All foreground colours come from the active scheme.
class HubDesign {
  static const seed=Color(0xff176b72);
  static ThemeData theme(Brightness brightness){
    final dark=brightness==Brightness.dark;
    final scheme=ColorScheme.fromSeed(seedColor:seed,brightness:brightness).copyWith(
      surface:dark?const Color(0xff101b20):const Color(0xfff4f7f8),
      surfaceContainerLow:dark?const Color(0xff17252b):const Color(0xffffffff),
      surfaceContainer:dark?const Color(0xff1c2d33):const Color(0xffedf2f3),
      surfaceContainerHigh:dark?const Color(0xff23353c):const Color(0xffe5edef),
      surfaceContainerHighest:dark?const Color(0xff2b3e46):const Color(0xffdce6e8));
    final base=ThemeData(useMaterial3:true,colorScheme:scheme,brightness:brightness);
    final radius=BorderRadius.circular(18);
    final border=OutlineInputBorder(borderRadius:radius,borderSide:BorderSide(color:scheme.outlineVariant));
    return base.copyWith(
      scaffoldBackgroundColor:scheme.surface,
      appBarTheme:AppBarTheme(backgroundColor:scheme.surface,foregroundColor:scheme.onSurface,surfaceTintColor:Colors.transparent,elevation:0,scrolledUnderElevation:0,titleTextStyle:base.textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w700,color:scheme.onSurface)),
      cardTheme:CardThemeData(color:scheme.surfaceContainerLow,elevation:0,margin:EdgeInsets.zero,shape:RoundedRectangleBorder(borderRadius:radius,side:BorderSide(color:scheme.outlineVariant.withValues(alpha:.65)))),
      inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:scheme.surfaceContainerLow,border:border,enabledBorder:border,focusedBorder:OutlineInputBorder(borderRadius:radius,borderSide:BorderSide(color:scheme.primary,width:2)),contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:16)),
      navigationBarTheme:NavigationBarThemeData(backgroundColor:scheme.surfaceContainerLow,surfaceTintColor:Colors.transparent,elevation:0,indicatorColor:scheme.secondaryContainer,height:68,labelBehavior:NavigationDestinationLabelBehavior.alwaysShow),
      chipTheme:base.chipTheme.copyWith(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)),side:BorderSide(color:scheme.outlineVariant),selectedColor:scheme.secondaryContainer,backgroundColor:scheme.surfaceContainerLow),
      filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(minimumSize:const Size(0,48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)))),
      outlinedButtonTheme:OutlinedButtonThemeData(style:OutlinedButton.styleFrom(minimumSize:const Size(0,46),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)),side:BorderSide(color:scheme.outlineVariant))),
      bottomSheetTheme:BottomSheetThemeData(backgroundColor:scheme.surfaceContainerLow,surfaceTintColor:Colors.transparent,showDragHandle:true,shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(28)))),
      snackBarTheme:const SnackBarThemeData(behavior:SnackBarBehavior.floating),
      dividerTheme:DividerThemeData(color:scheme.outlineVariant,space:1,thickness:1),
    );
  }
}

class HubPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const HubPanel({super.key,required this.child,this.padding=const EdgeInsets.all(16)});
  @override Widget build(BuildContext context)=>Card(child:Padding(padding:padding,child:child));
}

class HubSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  const HubSection(this.title,{super.key,this.subtitle});
  @override Widget build(BuildContext context)=>Padding(
    padding:const EdgeInsets.fromLTRB(2,18,2,10),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title,style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w800)),
      if(subtitle!=null)...[const SizedBox(height:3),Text(subtitle!,style:Theme.of(context).textTheme.bodySmall?.copyWith(color:Theme.of(context).colorScheme.onSurfaceVariant))]
    ]));
}

class HubHero extends StatelessWidget {
  final String title,subtitle;
  final IconData icon;
  final Widget? footer;
  const HubHero({super.key,required this.title,required this.subtitle,required this.icon,this.footer});
  @override Widget build(BuildContext context){
    final cs=Theme.of(context).colorScheme;
    return Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(
      borderRadius:BorderRadius.circular(24),
      gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[cs.primaryContainer,cs.secondaryContainer])),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(title,style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800,color:cs.onPrimaryContainer)),
            const SizedBox(height:5),Text(subtitle,style:TextStyle(color:cs.onPrimaryContainer,height:1.5))
          ])),const SizedBox(width:12),Icon(icon,size:32,color:cs.onPrimaryContainer)
        ]),
        if(footer!=null)...[const SizedBox(height:16),footer!]
      ]));
  }
}

class HubStat extends StatelessWidget {
  final String value,label;
  const HubStat({super.key,required this.value,required this.label});
  /// One line of [text]: on a narrow screen with a large system font the text
  /// shrinks instead of breaking a short label such as 會員入口 over two lines,
  /// and the line keeps its full height so stats side by side line up.
  static Widget one(BuildContext context,String text,TextStyle style){
    final line=style.copyWith(height:1.25);
    return SizedBox(height:MediaQuery.textScalerOf(context).scale(line.fontSize??14)*1.25,
      child:FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,child:Text(text,maxLines:1,style:line)));
  }
  @override Widget build(BuildContext context){
    final cs=Theme.of(context).colorScheme;
    return Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:9),
      decoration:BoxDecoration(color:cs.surface.withValues(alpha:.58),borderRadius:BorderRadius.circular(12)),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        one(context,value,Theme.of(context).textTheme.titleLarge!.copyWith(fontWeight:FontWeight.w800)),
        one(context,label,Theme.of(context).textTheme.bodySmall!)
      ]));
  }
}
