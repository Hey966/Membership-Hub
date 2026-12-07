import 'dart:convert';
import 'merchant.dart';

const maxReminders=50;
const reminderLeads=[0,1,3,7,14,30];
const groupPrefix='自訂：';

String? validGroup(String raw){
  final name=raw.trim();
  if(name.isEmpty||name.length>24||RegExp(r'[\x00-\x1f\x7f]').hasMatch(name))return null;
  return name;
}
Map<String,String> decodeGroups(String raw){
  final value=jsonDecode(raw);
  if(value is! Map||value.length>10000)throw const FormatException('groups');
  final result=<String,String>{};
  for(final entry in value.entries){
    if(entry.key is! String||entry.value is! String)throw const FormatException('group');
    final id=entry.key as String;
    final group=validGroup(entry.value as String);
    if(id.isEmpty||id.length>200||group==null)throw const FormatException('group');
    result[id]=group;
  }
  return result;
}
bool matchesGroup(Merchant merchant,String filter,Map<String,String> groups){
  if(filter=='全部')return true;
  if(filter.startsWith(groupPrefix))return groups[merchant.id]==filter.substring(groupPrefix.length);
  return merchant.category==filter||(filter=='Ocard'&&merchant.provider=='Ocard');
}
List<Merchant> rankedMerchants(List<Merchant> all,Map<String,int> counts){
  return all.where((m)=>(counts[m.id]??0)>0).toList()
    ..sort((a,b){
      final byCount=(counts[b.id]??0).compareTo(counts[a.id]??0);
      return byCount!=0?byCount:a.name.compareTo(b.name);
    });
}
DateTime calendarDate(DateTime date)=>DateTime(date.year,date.month,date.day);
String dateLabel(DateTime date)=>date.year.toString().padLeft(4,'0')+'-'+date.month.toString().padLeft(2,'0')+'-'+date.day.toString().padLeft(2,'0');
int calendarDays(DateTime target,DateTime now)=>DateTime.utc(target.year,target.month,target.day).difference(DateTime.utc(now.year,now.month,now.day)).inDays;

class ExpiryReminder {
  final String id,label;
  final DateTime expiry;
  final int lead,minuteOfDay;
  const ExpiryReminder({required this.id,required this.label,required this.expiry,required this.lead,this.minuteOfDay=540});
  DateTime get notifyAt=>DateTime(expiry.year,expiry.month,expiry.day-lead,minuteOfDay~/60,minuteOfDay%60);
  Map<String,Object> toJson()=>{'id':id,'label':label,'expiry':dateLabel(expiry),'lead':lead,if(minuteOfDay!=540)'minute':minuteOfDay};
  factory ExpiryReminder.fromJson(Object? value){
    if(value is! Map||value.keys.any((k)=>!const {'id','label','expiry','lead','minute'}.contains(k)))throw const FormatException('reminder');
    final minute=value.containsKey('minute')?value['minute']:540;
    if(minute is! int||minute<0||minute>=1440)throw const FormatException('time');
    final id=value['id'],label=value['label'],date=value['expiry'],lead=value['lead'];
    if(id is! String||!RegExp(r'^[0-9]{1,20}$').hasMatch(id)||label is! String||label.trim().isEmpty||label.length>80||RegExp(r'[\x00-\x1f\x7f]').hasMatch(label)||
      date is! String||date.length!=10||lead is! int||!reminderLeads.contains(lead))throw const FormatException('reminder');
    final parsed=DateTime.tryParse(date);
    if(parsed==null||parsed.year<2000||parsed.year>2100||dateLabel(parsed)!=date)throw const FormatException('date');
    return ExpiryReminder(id:id,label:label.trim(),expiry:calendarDate(parsed),lead:lead,minuteOfDay:minute);
  }
}
String encodeReminders(List<ExpiryReminder> rows)=>jsonEncode(rows.map((x)=>x.toJson()).toList());
List<ExpiryReminder> decodeReminders(String raw){
  if(raw.length>65536)throw const FormatException('size');
  final value=jsonDecode(raw);
  if(value is! List||value.length>maxReminders)throw const FormatException('reminders');
  final rows=value.map(ExpiryReminder.fromJson).toList();
  if(rows.map((r)=>r.id).toSet().length!=rows.length)throw const FormatException('duplicate');
  return rows;
}
List<int> pendingReminderTimes(List<ExpiryReminder> rows,DateTime now)=>
  (rows.map((r)=>r.notifyAt.millisecondsSinceEpoch).where((t)=>t>now.millisecondsSinceEpoch).toSet().toList()..sort());
