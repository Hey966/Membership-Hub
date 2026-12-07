import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'hub_ui.dart';
import 'merchant.dart';
import 'smart_data.dart';

const smartChannel=MethodChannel('membership_hub/smart');
const remindersKey='expiry_reminders_v1';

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
    }catch(_){if(mounted)setState((){_loading=false;_status='無法讀取提醒資料。未覆寫原資料。';});}
  }
  Future<void> _permission() async {
    try{
      final allowed=await smartChannel.invokeMethod<bool>('notificationStatus')??false;
      if(mounted)setState(()=>_allowed=allowed);
    }catch(_){if(mounted)setState(()=>_allowed=false);}
  }
  Future<void> _schedule() async {
    final times=pendingReminderTimes(_rows,DateTime.now());
    final allowed=await smartChannel.invokeMethod<bool>('notificationStatus')??false;
    final scheduled=await smartChannel.invokeMethod<bool>('syncReminders',times)??false;
    if(!mounted)return;
    setState((){
      _allowed=allowed;_scheduleKnown=scheduled;
      _status=!allowed?'提醒已儲存在本機；通知未開啟。':scheduled?'已更新 '+times.length.toString()+' 個待發送的系統通知時段。':'提醒已儲存，但系統通知排程未確認。請重新同步。';
    });
  }
  Future<void> _enable() async {
    if(_busy||_prefs==null)return;
    setState(()=>_busy=true);
    try{
      await smartChannel.invokeMethod<bool>('requestNotifications');
      await _schedule();
    }catch(_){if(mounted)setState(()=>_status='通知設定失敗，請至手機設定確認 APP 通知權限。');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _sync() async {
    if(_busy||_prefs==null)return;
    setState(()=>_busy=true);
    try{await _schedule();}
    catch(_){if(mounted)setState((){_scheduleKnown=false;_status='系統通知同步失敗；本機提醒仍保留。';});}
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
      catch(_){if(mounted)setState((){_scheduleKnown=false;_status='提醒已儲存，但通知未同步。請重新同步。';});}
    }catch(_){if(mounted)setState(()=>_status='無法儲存提醒；請確認裝置儲存空間。');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _edit([ExpiryReminder? existing]) async {
    if(_busy||_prefs==null)return;
    if(existing==null&&_rows.length>=maxReminders){setState(()=>_status='最多保存 50 筆提醒。');return;}
    String label=existing?.label??'';
    DateTime date=existing?.expiry??calendarDate(DateTime.now().add(const Duration(days:7)));
    int lead=existing?.lead??3;
    final form=GlobalKey<FormState>();
    final result=await showDialog<ExpiryReminder>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      title:Text(existing==null?'新增到期提醒':'編輯到期提醒'),
      content:Form(key:form,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        TextFormField(initialValue:label,maxLength:80,decoration:const InputDecoration(labelText:'提醒名稱',hintText:'例如：會員優惠到期'),onChanged:(v)=>label=v,validator:(v)=>(v??'').trim().isEmpty?'請輸入名稱':null),
        const SizedBox(height:10),
        OutlinedButton.icon(onPressed:() async {
          final picked=await showDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100,12,31));
          if(picked!=null&&ctx.mounted)change(()=>date=picked);
        },icon:const Icon(Icons.calendar_today),label:Text('到期：'+dateLabel(date))),
        const SizedBox(height:10),
        DropdownButtonFormField<int>(initialValue:lead,decoration:const InputDecoration(labelText:'提前提醒'),items:reminderLeads.map((v)=>DropdownMenuItem(value:v,child:Text(v==0?'到期當天':'提前 '+v.toString()+' 天'))).toList(),onChanged:(v)=>change(()=>lead=v??3)),
        const SizedBox(height:10),
        Text('通知時間：'+dateLabel(DateTime(date.year,date.month,date.day-lead))+' 09:00'),
        const Text('請勿輸入會員條碼、電話、帳密等個資。已過通知時間的項目仍可在清單查看。')
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('取消')),FilledButton(onPressed:(){
        if(!form.currentState!.validate())return;
        try{
          final row=ExpiryReminder.fromJson({'id':existing?.id??DateTime.now().microsecondsSinceEpoch.toString(),'label':label,'expiry':dateLabel(date),'lead':lead});
          Navigator.pop(ctx,row);
        }catch(_){}
      },child:const Text('儲存'))]
    )));
    if(result!=null&&mounted){
      await _save([..._rows.where((r)=>r.id!=result.id),result]);
    }
  }
  Future<void> _delete(ExpiryReminder row) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('刪除提醒？'),content:Text(row.label),actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('取消')),
      FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('刪除'))
    ]));
    if(ok==true&&mounted)await _save(_rows.where((r)=>r.id!=row.id).toList());
  }
  @override Widget build(BuildContext context){
    final now=DateTime.now();
    final rows=[..._rows]..sort((a,b)=>a.expiry.compareTo(b.expiry));
    final upcoming=rows.where((r){final d=calendarDays(r.expiry,now);return d>=0&&d<=7;}).length;
    final expired=rows.where((r)=>calendarDays(r.expiry,now)<0).length;
    return Scaffold(appBar:AppBar(title:const Text('到期提醒')),body:SafeArea(child:_loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(16),children:[
      HubHero(title:'會員與優惠提醒',subtitle:'手動設定到期日，通知不含會員資料。',icon:Icons.event_available,footer:Row(children:[
        Expanded(child:HubStat(value:upcoming.toString(),label:'7 天內到期')),const SizedBox(width:8),Expanded(child:HubStat(value:expired.toString(),label:'已到期'))
      ])),
      const SizedBox(height:12),
      if(_busy)const LinearProgressIndicator(),
      HubPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(_allowed?'通知權限已開啟':'通知權限尚未開啟',style:Theme.of(context).textTheme.titleMedium),
        const SizedBox(height:6),
        Text(_scheduleKnown?'本次排程已確認；實際送達受系統省電限制。':'新增或修改提醒後會同步排程；也可手動重新同步。'),
        Wrap(spacing:8,children:[
          OutlinedButton(onPressed:_busy||_prefs==null?null:_enable,child:const Text('開啟通知')),
          OutlinedButton(onPressed:_busy||_prefs==null?null:_sync,child:const Text('重新同步'))
        ]),
        if(_status.isNotEmpty)Text(_status)
      ])),
      const SizedBox(height:12),
      FilledButton.icon(onPressed:_busy||_prefs==null?null:()=>_edit(),icon:const Icon(Icons.add),label:const Text('新增提醒')),
      HubSection('我的提醒',subtitle:rows.length.toString()+' / '+maxReminders.toString()+' 筆'),
      if(rows.isEmpty)const HubPanel(child:Text('目前沒有提醒。你可以加入會員期限、優惠券或點數到期日。')),
      for(final row in rows)Padding(padding:const EdgeInsets.only(bottom:8),child:Card(child:ListTile(
        leading:Icon(calendarDays(row.expiry,now)<0?Icons.event_busy:Icons.event_outlined),
        title:Text(row.label),
        subtitle:Text(dateLabel(row.expiry)+' · '+(calendarDays(row.expiry,now)<0?'已到期':calendarDays(row.expiry,now)==0?'今天到期':'剩 '+calendarDays(row.expiry,now).toString()+' 天')+'\n提醒：'+dateLabel(row.notifyAt)+' 09:00'),
        isThreeLine:true,onTap:_busy?null:()=>_edit(row),trailing:IconButton(tooltip:'刪除提醒',onPressed:_busy?null:()=>_delete(row),icon:const Icon(Icons.delete_outline))
      )))
    ])));
  }
}

class UsagePage extends StatelessWidget {
  final List<Merchant> merchants;
  final Map<String,int> counts;
  final Set<String> favorites;
  const UsagePage({super.key,required this.merchants,required this.counts,required this.favorites});
  @override Widget build(BuildContext context){
    final ranking=rankedMerchants(merchants,counts);
    final total=ranking.fold<int>(0,(sum,m)=>sum+(counts[m.id]??0));
    final max=ranking.isEmpty?1:counts[ranking.first.id]!;
    final saved=merchants.where((m)=>favorites.contains(m.id)).length;
    return Scaffold(appBar:AppBar(title:const Text('使用統計')),body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
      HubHero(title:'我的會員使用情況',subtitle:'統計本機已記錄的入口開啟次數，不代表消費或會員點數。',icon:Icons.bar_chart,footer:Row(children:[
        Expanded(child:HubStat(value:total.toString(),label:'開啟次數')),const SizedBox(width:8),
        Expanded(child:HubStat(value:ranking.length.toString(),label:'使用過')),const SizedBox(width:8),
        Expanded(child:HubStat(value:saved.toString(),label:'收藏'))
      ])),
      const HubSection('常用入口排行',subtitle:'累計最多 10 筆，資料不會上傳。'),
      if(ranking.isEmpty)const HubPanel(child:Text('尚未記錄開啟次數。使用會員入口後就會累積。')),
      for(final merchant in ranking.take(10))Padding(padding:const EdgeInsets.only(bottom:8),child:HubPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Expanded(child:Text(merchant.name,style:const TextStyle(fontWeight:FontWeight.w700))),Text((counts[merchant.id]??0).toString()+' 次')]),
        const SizedBox(height:10),LinearProgressIndicator(value:(counts[merchant.id]??0)/max)
      ])))
    ])));
  }
}
