import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'hub_ui.dart';
import 'hub_language.dart';
import 'help_center.dart';
class HistoryPage extends StatelessWidget {
  final String version;
  const HistoryPage({super.key,required this.version});
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('版本更新紀錄')),actions:[helpAction(context,'updates')]),body:FutureBuilder<String>(
    future:rootBundle.loadString('assets/version_history.json'),
    builder:(context,snapshot){
      if(snapshot.hasError)return Center(child:Text(t('無法載入版本紀錄')));
      if(!snapshot.hasData)return Center(child:CircularProgressIndicator());
      final entries=jsonDecode(snapshot.data!) as List;
      return ListView.builder(padding:EdgeInsets.all(16),itemCount:entries.length+1,itemBuilder:(context,i){
        if(i==0)return Padding(padding:EdgeInsets.only(bottom:12),child:HubHero(title:t('版本更新紀錄'),subtitle:t('目前 v')+version+t(' · 逐版修正與改善'),icon:Icons.history));
        final e=entries[i-1] as Map;
        return Card(margin:EdgeInsets.only(bottom:10),child:Padding(padding:EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('v'+e['version'].toString()+(e['version']==version?t(' · 目前版本'):''),style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w800,color:Theme.of(context).colorScheme.primary)),
          HubSection(t('修正／新增')),Text((english?e['changesEn']??e['changes']:e['changes']).toString()),HubSection(t('修正方式')),Text((english?e['methodEn']??e['method']:e['method']).toString())
        ])));
      });
    }));
}
class FeedbackPage extends StatefulWidget {
  final String version;
  const FeedbackPage({super.key,required this.version});
  @override State<FeedbackPage> createState()=>_FeedbackPageState();
}
class _FeedbackPageState extends State<FeedbackPage> {
  static const endpoint=String.fromEnvironment('FEEDBACK_ENDPOINT',defaultValue:'https://membership-hub-feedback.netlify.app/api/feedback');
  final merchant=TextEditingController(),description=TextEditingController();
  final form=GlobalKey<FormState>();
  String category='會員跳轉錯誤';
  bool sending=false,consent=false;
  @override void dispose(){merchant.dispose();description.dispose();super.dispose();}
  Future<void> send() async {
    if(sending||!consent||!form.currentState!.validate())return;
    final uri=Uri.tryParse(endpoint);
    if(uri==null||uri.scheme!='https'||uri.host!='membership-hub-feedback.netlify.app'||uri.path!='/api/feedback'||uri.userInfo.isNotEmpty||uri.hasPort||uri.hasQuery||uri.hasFragment)return;
    setState(()=>sending=true);
    try{
      final res=await http.post(uri,headers:{'Content-Type':'application/json'},body:jsonEncode({
        'category':category,'merchant':merchant.text.trim(),'description':description.text.trim(),
        'version':widget.version,'platform':Platform.operatingSystem
      })).timeout(Duration(seconds:25));
      if(res.statusCode==429){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(t('回報過於頻繁，請稍後再試。'))));
        return;
      }
      if(res.statusCode!=201)throw Exception('send');
      final result=jsonDecode(res.body) as Map;
      if(result['id'] is! int)throw Exception('invalid receipt');
      if(!mounted)return;
      await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('回報成功')),content:Text(t('回報編號 #')+result['id'].toString()),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(t('完成')))]));
      if(mounted)Navigator.pop(context);
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(t('未確認送達，請稍後重試。'))));}
    finally{if(mounted)setState(()=>sending=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('問題回報')),actions:[helpAction(context,'feedback')]),body:Form(key:form,child:ListView(padding:EdgeInsets.all(20),children:[
    HubHero(title:t('協助我們改善'),subtitle:t('免登入回報 · APP v')+widget.version,icon:Icons.feedback_outlined),
    HubSection(t('問題資料'),subtitle:t('請描述發生情況與商家名稱。')),
    if(endpoint.isEmpty)Card(child:Padding(padding:EdgeInsets.all(12),child:Text(t('私人回報後端尚未啟用，目前無法送出。')))),
    DropdownButtonFormField<String>(value:category,decoration:InputDecoration(labelText:t('問題類型')),items:['會員跳轉錯誤','商家資料錯誤','權限問題','介面問題','功能建議','其他'].map((v)=>DropdownMenuItem(value:v,child:Text(t(v)))).toList(),onChanged:sending?null:(v)=>setState(()=>category=v!)),
    SizedBox(height:12),
    TextFormField(controller:merchant,maxLength:100,enabled:!sending,decoration:InputDecoration(labelText:t('商家名稱（選填）'))),
    SizedBox(height:8),
    TextFormField(controller:description,maxLength:2000,minLines:4,maxLines:8,enabled:!sending,decoration:InputDecoration(labelText:t('問題描述')),validator:(v)=>(v??'').trim().length<10?t('請至少輸入10個字'):null),
    HubSection(t('傳送與隱私')),
    HubPanel(padding:EdgeInsets.zero,child:CheckboxListTile(value:consent,onChanged:sending?null:(v)=>setState(()=>consent=v??false),title:Text(t('同意將上述文字、APP版本及平台傳至私人回報庫。不填寫帳密、電話、會員條碼或個資。')))),
    SizedBox(height:16),
    FilledButton(onPressed:sending||!consent||endpoint.isEmpty?null:send,child:Text(sending?t('送出中…'):t('送出問題回報')))
  ])));
}
