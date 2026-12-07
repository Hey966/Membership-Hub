import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/merchant.dart';
import 'package:membership_hub/smart_data.dart';

void main(){
  const merchant=Merchant(id:'a',name:'A',category:'餐飲',provider:'Ocard');
  test('custom grouping does not change original category or Ocard filter',(){
    final groups=decodeGroups('{"a":"常用店家"}');
    expect(matchesGroup(merchant,'自訂：常用店家',groups),isTrue);
    expect(matchesGroup(merchant,'餐飲',groups),isTrue);
    expect(matchesGroup(merchant,'Ocard',groups),isTrue);
    expect(matchesGroup(merchant,'自訂：其他',groups),isFalse);
    expect(merchant.category,'餐飲');
    expect(validGroup('  '),isNull);
  });
  test('ranking counts successful recorded launches only',(){
    const b=Merchant(id:'b',name:'B',category:'購物');
    const c=Merchant(id:'c',name:'C',category:'其他');
    expect(rankedMerchants([merchant,b,c],{'a':2,'b':5,'c':0,'removed':100}).map((m)=>m.id),['b','a']);
  });
  test('date arithmetic and scheduling',(){
    final r=ExpiryReminder.fromJson({'id':'1','label':'優惠到期','expiry':'2027-01-02','lead':3});
    expect(dateLabel(r.notifyAt),'2026-12-30');
    expect(r.notifyAt.hour,9);
    expect(calendarDays(r.expiry,DateTime(2026,12,31,23)),2);
    expect(pendingReminderTimes([r],DateTime(2026,12,30,8)),[r.notifyAt.millisecondsSinceEpoch]);
    expect(pendingReminderTimes([r],DateTime(2026,12,30,10)),isEmpty);
    expect(decodeReminders(encodeReminders([r])).single.toJson(),r.toJson());
    expect(()=>decodeReminders(encodeReminders([r,r])),throwsFormatException);
    expect(()=>ExpiryReminder.fromJson({'id':'1','label':'bad','expiry':'2027-02-30','lead':3}),throwsFormatException);
  });
}
