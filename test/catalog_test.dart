import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/merchant.dart';
void main(){
  test('bundled catalog is valid and includes diverse providers',(){
    final rows=Merchant.decode(File('assets/merchants.json').readAsStringSync());
    expect(rows.length,193);
    expect(rows.where((m)=>m.provider=='Ocard').length,equals(88));
    expect(rows.where((m)=>m.line.isNotEmpty).length,greaterThan(5));
    expect(rows.where((m)=>m.androidPackage.isNotEmpty).every((m)=>m.iosStore.isNotEmpty),true);
    expect(rows.firstWhere((m)=>m.id=='familymart').androidStore,contains('grasea.familife'));
    expect(rows.firstWhere((m)=>m.id=='familymart').iosStore,endsWith('id431477571'));
    expect(rows.firstWhere((m)=>m.id=='decathlon').hasApp,true);
    expect(rows.firstWhere((m)=>m.id=='ocard-sensen').provider,'Ocard');
    expect(rows.firstWhere((m)=>m.id=='ocard-relight').matches('睿亮'),true);
    expect(rows.firstWhere((m)=>m.id=='ocard-beingtop').matches('冰塔'),true);
    expect(rows.firstWhere((m)=>m.id=='ocard-yakiniku').matches('燒肉LIKE'),true);
  });
  test('all Ocard brands and locally imported members have navigation targets',(){
    final rows=Merchant.decode(File('assets/merchants.json').readAsStringSync());
    final ocard=rows.where((m)=>m.provider=='Ocard'&&m.id!='ocard');
    expect(ocard.every((m)=>m.supportsOcardNavigation&&m.navigationNames.isNotEmpty),true);
    expect(rows.firstWhere((m)=>m.id=='ocard').supportsOcardNavigation,false);
    expect(rows.firstWhere((m)=>m.id=='ocard-syabu').navigationNames.first,'雲雀國際');
    expect(rows.firstWhere((m)=>m.id=='ocard-relight').navigationNames,contains('睿亮手機配件'));
    final custom=Merchant.fromJson({'id':'local-ocard-example','name':'自訂品牌','category':'我的 Ocard','provider':'Ocard','androidPackage':'com.ocard'});
    expect(custom.navigationNames,['自訂品牌']);
    expect(Merchant.fromJson(custom.toJson()).navigationNames,['自訂品牌']);
    expect(rows.firstWhere((m)=>m.id=='familymart').navigationNames,isEmpty);
  });
  test('new catalog routes and search ordering',(){
    final rows=Merchant.decode(File('assets/merchants.json').readAsStringSync());
    final carrefour=rows.firstWhere((m)=>m.id=='carrefour');
    expect(carrefour.androidPackage,'com.uniprosperity.mobile.one');
    expect(carrefour.matches('家樂福'),true);
    expect(rows.firstWhere((m)=>m.id=='ocard-fridays').navigationNames.first,'開展餐飲集團');
    expect(rows.firstWhere((m)=>m.id=='milksha').matchesRoute('LINE'),true);
    expect(rows.firstWhere((m)=>m.id=='ocard-relight').matchesRoute('APP'),false);
    expect(rows.firstWhere((m)=>m.id=='hilife').searchScore('萊爾富'),1000);
    expect(rows.every((m)=>m.hasApp||m.line.isNotEmpty||m.web.isNotEmpty),true);
  });
  test('only official Ocard invitation URLs are eligible for fallback',(){
    final rows=Merchant.decode(File('assets/merchants.json').readAsStringSync());
    expect(rows.firstWhere((m)=>m.id=='ocard-kanpai').ocardJoinUrl,contains('/W/amD1Mx?m=invite_page'));
    expect(rows.firstWhere((m)=>m.id=='ocard-beardpapa').ocardJoinUrl,contains('/W/myKjQl?m=invite_page'));
    expect(rows.firstWhere((m)=>m.id=='ocard').ocardJoinUrl,isEmpty);
    expect(rows.firstWhere((m)=>m.id=='ocard-relight').ocardJoinUrl,isEmpty);
    for(final url in ['https://example.org/W/abc?m=invite_page','https://ocard.co/event/coupon/abc','https://ocard.co/W/abc?m=invite_page&m=other','https://ocard.co/W/abc?m=other']){
      final m=Merchant.fromJson({'id':'local-x','name':'X','category':'生活','provider':'Ocard','androidPackage':'com.ocard','web':url});
      expect(m.ocardJoinUrl,isEmpty);
    }
  });
  test('reject invalid App Store URL',(){
    expect(()=>Merchant.fromJson({'id':'a','name':'test','category':'生活','iosStore':'https://example.org/id123'}),throwsFormatException);
  });
  test('store-only iOS merchant roundtrip',(){
    final m=Merchant.fromJson({'id':'x','name':'X','category':'購物','iosStore':'https://apps.apple.com/tw/app/id123'});
    expect(m.hasApp,true);
    expect(Merchant.fromJson(m.toJson()).iosStore,m.iosStore);
  });
}
