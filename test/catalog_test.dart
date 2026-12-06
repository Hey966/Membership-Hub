import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/merchant.dart';
void main(){
  test('bundled catalog is valid and includes diverse providers',(){
    final rows=Merchant.decode(File('assets/merchants.json').readAsStringSync());
    expect(rows.length,94);
    expect(rows.where((m)=>m.provider=='Ocard').length,greaterThan(20));
    expect(rows.where((m)=>m.line.isNotEmpty).length,greaterThan(5));
    expect(rows.where((m)=>m.androidPackage.isNotEmpty).every((m)=>m.iosStore.isNotEmpty),true);
    expect(rows.firstWhere((m)=>m.id=='familymart').androidStore,contains('grasea.familife'));
    expect(rows.firstWhere((m)=>m.id=='ocard-yakiniku').matches('燒肉LIKE'),true);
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
