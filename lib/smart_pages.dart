import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'hub_ui.dart';
import 'hub_language.dart';
import 'help_center.dart';
import 'merchant.dart';
import 'smart_data.dart';
import 'pro_access.dart';
import 'pro_data.dart';

const smartChannel=MethodChannel('membership_hub/smart');
const remindersKey='expiry_reminders_v1';

Future<void> syncNativeLanguage({bool resync=false}) async {
  try{
    await smartChannel.invokeMethod<bool>('setLanguage',english);
    if(resync&&(await smartChannel.invokeMethod<bool>('notificationStatus')??false)){
      final p=await SharedPreferences.getInstance();
      final rows=decodeReminders(p.getString(remindersKey)??'[]');
      await smartChannel.invokeMethod<bool>('syncReminders',pendingReminderTimes(rows,DateTime.now()));
    }
  }catch(_){/* Language preference still works if native integration is unavailable. */}
}

/// Keeps a date or time on one line: a narrow row then moves it to the next
/// line whole instead of splitting "上午" from "9:00". Chinese text may break
/// between any two characters, so a no-break space alone is not enough; a word
/// joiner (U+2060) goes between every character.
String keepTogether(String value)=>value.replaceAll(' ','\u00a0').split('').join('\u2060');

class ReminderPage extends StatefulWidget {
  const ReminderPage({super.key});
  @override State<ReminderPage> createState()=>_ReminderPageState();
}
class _ReminderPageState extends State<ReminderPage> with WidgetsBindingObserver {
  List<ExpiryReminder> _rows=[];
  SharedPreferences? _prefs;
  bool _loading=true,_busy=false,_allowed=false,_scheduleKnown=false;
  String _status='';
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);_load();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed&&!_busy)_permission();}
  Future<void> _load() async {
    try{
      final p=await SharedPreferences.getInstance();
      final rows=decodeReminders(p.getString(remindersKey)??'[]');
      if(!mounted)return;
      setState((){_prefs=p;_rows=rows;_loading=false;});
      await _permission();
    }catch(_){if(mounted)setState((){_loading=false;_status=t('無法讀取提醒資料。未覆寫原資料。');});}
  }
  Future<void> _permission() async {
    try{
      final allowed=await smartChannel.invokeMethod<bool>('notificationStatus')??false;
      if(mounted)setState(()=>_allowed=allowed);
    }catch(_){if(mounted)setState(()=>_allowed=false);}
  }
  Future<void> _schedule() async {
    await syncNativeLanguage();
    final times=pendingReminderTimes(_rows,DateTime.now());
    final allowed=await smartChannel.invokeMethod<bool>('notificationStatus')??false;
    final scheduled=await smartChannel.invokeMethod<bool>('syncReminders',times)??false;
    if(!mounted)return;
    setState((){
      _allowed=allowed;_scheduleKnown=scheduled;
      _status=!allowed?t('提醒已儲存在本機；通知未開啟。'):scheduled?t('已更新 ')+times.length.toString()+t(' 個待發送的系統通知時段。'):t('提醒已儲存，但系統通知排程未確認。請重新同步。');
    });
  }
  Future<void> _enable() async {
    if(_busy||_prefs==null)return;
    setState(()=>_busy=true);
    try{
      await smartChannel.invokeMethod<bool>('requestNotifications');
      await _schedule();
    }catch(_){if(mounted)setState(()=>_status=t('通知設定失敗，請至手機設定確認 APP 通知權限。'));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _sync() async {
    if(_busy||_prefs==null)return;
    setState(()=>_busy=true);
    try{await _schedule();}
    catch(_){if(mounted)setState((){_scheduleKnown=false;_status=t('系統通知同步失敗；本機提醒仍保留。');});}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _save(List<ExpiryReminder> next) async {
    if(_busy||_prefs==null)return;
    setState(()=>_busy=true);
    try{
      final raw=encodeReminders(next);decodeReminders(raw);
      if(!await _prefs!.setString(remindersKey,raw))throw StateError('storage');
      if(!mounted)return;
      setState(()=>_rows=next);
      try{await _schedule();}
      catch(_){if(mounted)setState((){_scheduleKnown=false;_status=t('提醒已儲存，但通知未同步。請重新同步。');});}
    }catch(_){if(mounted)setState(()=>_status=t('無法儲存提醒；請確認裝置儲存空間。'));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _edit([ExpiryReminder? existing]) async {
    if(_busy||_prefs==null)return;
    if(existing==null&&_rows.length>=maxReminders){setState(()=>_status=t('最多保存 50 筆提醒。'));return;}
    String label=existing?.label??'';
    DateTime date=existing?.expiry??calendarDate(DateTime.now().add(Duration(days:7)));
    int lead=existing?.lead??3;
    int minute=existing?.minuteOfDay??540;
    TimeOfDay clock()=>TimeOfDay(hour:minute~/60,minute:minute%60);
    final form=GlobalKey<FormState>();
    final result=await showDialog<ExpiryReminder>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      title:Text(existing==null?t('新增到期提醒'):t('編輯到期提醒')),
      content:Form(key:form,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        TextFormField(initialValue:label,maxLength:80,decoration:InputDecoration(labelText:t('提醒名稱'),hintText:t('例如：會員優惠到期')),onChanged:(v)=>label=v,validator:(v)=>(v??'').trim().isEmpty?t('請輸入名稱'):null),
        SizedBox(height:10),
        OutlinedButton.icon(onPressed:() async {
          final picked=await showDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100,12,31));
          if(picked!=null&&ctx.mounted)change(()=>date=picked);
        },icon:Icon(Icons.calendar_today),label:Text(t('到期：')+dateLabel(date))),
        SizedBox(height:10),
        DropdownButtonFormField<int>(initialValue:lead,decoration:InputDecoration(labelText:t('提前提醒')),items:reminderLeads.map((v)=>DropdownMenuItem(value:v,child:Text(v==0?t('到期當天'):t('提前 ')+v.toString()+t(' 天')))).toList(),onChanged:(v)=>change(()=>lead=v??3)),
        SizedBox(height:10),
        if(ProScope.of(ctx)?.enabled==true)OutlinedButton.icon(onPressed:() async{
          final value=await showTimePicker(context:ctx,initialTime:clock());
          if(value!=null&&ctx.mounted)change(()=>minute=value.hour*60+value.minute);
        },icon:const Icon(Icons.schedule),label:Text(bi('選擇提醒時間','Choose reminder time'))),
        Text(t('通知時間：')+dateLabel(DateTime(date.year,date.month,date.day-lead))+' '+keepTogether(clock().format(ctx))),
        Text(t('請勿輸入會員條碼、電話、帳密等個資。已過通知時間的項目仍可在清單查看。'))
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(t('取消'))),FilledButton(onPressed:(){
        if(!form.currentState!.validate())return;
        try{
          final row=ExpiryReminder.fromJson({'id':existing?.id??DateTime.now().microsecondsSinceEpoch.toString(),'label':label,'expiry':dateLabel(date),'lead':lead,
            'minute':ProScope.of(ctx)?.enabled==true?minute:existing?.minuteOfDay??540});
          Navigator.pop(ctx,row);
        }catch(_){}
      },child:Text(t('儲存')))]
    )));
    if(result!=null&&mounted){
      await _save([..._rows.where((r)=>r.id!=result.id),result]);
    }
  }
  Future<void> _delete(ExpiryReminder row) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('刪除提醒？')),content:Text(row.label),actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('取消'))),
      FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(t('刪除')))
    ]));
    if(ok==true&&mounted)await _save(_rows.where((r)=>r.id!=row.id).toList());
  }
  @override Widget build(BuildContext context){
    final now=DateTime.now();
    final rows=[..._rows]..sort((a,b)=>a.expiry.compareTo(b.expiry));
    final upcoming=rows.where((r){final d=calendarDays(r.expiry,now);return d>=0&&d<=7;}).length;
    final expired=rows.where((r)=>calendarDays(r.expiry,now)<0).length;
    return Scaffold(appBar:AppBar(title:Text(t('到期提醒')),actions:[helpAction(context,'reminders')]),body:SafeArea(child:_loading?Center(child:CircularProgressIndicator()):ListView(padding:EdgeInsets.all(16),children:[
      HubHero(title:t('會員與優惠提醒'),subtitle:t('手動設定到期日，通知不含會員資料。'),icon:Icons.event_available,footer:Row(children:[
        Expanded(child:HubStat(value:upcoming.toString(),label:t('7 天內到期'))),SizedBox(width:8),Expanded(child:HubStat(value:expired.toString(),label:t('已到期')))
      ])),
      SizedBox(height:12),
      if(_busy)LinearProgressIndicator(),
      HubPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(_allowed?t('通知權限已開啟'):t('通知權限尚未開啟'),style:Theme.of(context).textTheme.titleMedium),
        SizedBox(height:6),
        Text(_scheduleKnown?t('本次排程已確認；實際送達受系統省電限制。'):t('新增或修改提醒後會同步排程；也可手動重新同步。')),
        Wrap(spacing:8,children:[
          OutlinedButton(onPressed:_busy||_prefs==null?null:_enable,child:Text(t('開啟通知'))),
          OutlinedButton(onPressed:_busy||_prefs==null?null:_sync,child:Text(t('重新同步')))
        ]),
        if(_status.isNotEmpty)Text(_status)
      ])),
      SizedBox(height:12),
      FilledButton.icon(onPressed:_busy||_prefs==null?null:()=>_edit(),icon:Icon(Icons.add),label:Text(t('新增提醒'))),
      HubSection(t('我的提醒'),subtitle:rows.length.toString()+' / '+maxReminders.toString()+t(' 筆')),
      if(rows.isEmpty)HubPanel(child:Text(t('目前沒有提醒。你可以加入會員期限、優惠券或點數到期日。'))),
      for(final row in rows)Padding(padding:EdgeInsets.only(bottom:8),child:Card(child:ListTile(
        leading:Icon(calendarDays(row.expiry,now)<0?Icons.event_busy:Icons.event_outlined),
        title:Text(row.label),
        subtitle:Text(dateLabel(row.expiry)+' · '+(calendarDays(row.expiry,now)<0?t('已到期'):calendarDays(row.expiry,now)==0?t('今天到期'):t('剩 ')+calendarDays(row.expiry,now).toString()+t(' 天'))+t('\n提醒：')+dateLabel(row.notifyAt)+' '+keepTogether(TimeOfDay.fromDateTime(row.notifyAt).format(context))),
        isThreeLine:true,onTap:_busy?null:()=>_edit(row),trailing:IconButton(tooltip:t('刪除提醒'),onPressed:_busy?null:()=>_delete(row),icon:Icon(Icons.delete_outline))
      )))
    ])));
  }
}

class UsagePage extends StatelessWidget {
  final List<Merchant> merchants;
  final Map<String,int> counts;
  final Set<String> favorites;
  final Map<String,String> groups;
  const UsagePage({super.key,required this.merchants,required this.counts,required this.favorites,this.groups=const {}});
  @override Widget build(BuildContext context){
    final ranking=rankedMerchants(merchants,counts);
    final total=ranking.fold<int>(0,(sum,m)=>sum+(counts[m.id]??0));
    final max=ranking.isEmpty?1:counts[ranking.first.id]!;
    final saved=merchants.where((m)=>favorites.contains(m.id)).length;
    return Scaffold(appBar:AppBar(title:Text(t('使用統計')),actions:[helpAction(context,'usage')]),body:SafeArea(child:ListView(padding:EdgeInsets.all(16),children:[
      HubHero(title:t('我的會員使用情況'),subtitle:t('統計本機已記錄的入口開啟次數，不代表消費或會員點數。'),icon:Icons.bar_chart,footer:Row(children:[
        Expanded(child:HubStat(value:total.toString(),label:t('開啟次數'))),SizedBox(width:8),
        Expanded(child:HubStat(value:ranking.length.toString(),label:t('使用過'))),SizedBox(width:8),
        Expanded(child:HubStat(value:saved.toString(),label:t('收藏')))
      ])),
      if(ProScope.of(context)?.enabled==true&&total>0)_UsageBreakdown(merchants:merchants,counts:counts,groups:groups,total:total),
      HubSection(t('常用入口排行'),subtitle:t('累計最多 10 筆，資料不會上傳。')),
      if(ranking.isEmpty)HubPanel(child:Text(t('尚未記錄開啟次數。使用會員入口後就會累積。'))),
      for(final merchant in ranking.take(10))Padding(padding:EdgeInsets.only(bottom:8),child:HubPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Expanded(child:Text(merchant.name,style:TextStyle(fontWeight:FontWeight.w700))),Text((counts[merchant.id]??0).toString()+t(' 次'))]),
        SizedBox(height:10),LinearProgressIndicator(value:(counts[merchant.id]??0)/max)
      ])))
    ])));
  }
}

class _UsageBreakdown extends StatefulWidget {
  const _UsageBreakdown({required this.merchants,required this.counts,required this.groups,required this.total});
  final List<Merchant> merchants;
  final Map<String,int> counts;
  final Map<String,String> groups;
  final int total;
  @override State<_UsageBreakdown> createState()=>_UsageBreakdownState();
}
class _UsageBreakdownState extends State<_UsageBreakdown> {
  bool byGroup=false;
  @override Widget build(BuildContext context){
    final rows=usageBreakdown(widget.merchants,widget.counts,widget.groups,byGroup:byGroup);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      HubSection(bi('開啟次數分布','Share of launches')),
      Wrap(spacing:8,children:[
        ChoiceChip(label:Text(bi('官方分類','Merchant category')),selected:!byGroup,onSelected:(_)=>setState(()=>byGroup=false)),
        ChoiceChip(label:Text(bi('自訂群組','Custom group')),selected:byGroup,onSelected:(_)=>setState(()=>byGroup=true)),
      ]),
      for(final row in rows)ListTile(
        title:Text(byGroup?(row.key??bi('未分組','Ungrouped')):categoryLabel(row.key!)),
        subtitle:LinearProgressIndicator(value:row.value/widget.total),
        trailing:Text('${row.value} · ${(row.value*100/widget.total).toStringAsFixed(1)}%'),
      ),
    ]);
  }
}
