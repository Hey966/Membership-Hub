import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/merchant.dart';
void main(){
  const m=Merchant(id:'7',name:'7-ELEVEN',category:'超商',keywords:['711','OPENPOINT','小七'],androidPackage:'tw.net.pic.m.openpoint');
  test('aliases and fuzzy search',(){expect(m.matches('7 eleven'),true);expect(m.matches('openpint'),true);expect(m.matches('小七'),true);expect(m.matches('全家'),false);});
  test('HTTPS only',(){expect(Merchant.validHttps('https://line.me/R/ti/p/@starbuckstw'),true);expect(Merchant.validHttps('javascript:alert(1)'),false);});
  test('reject invalid catalog',(){expect(()=>Merchant.decode('[{"id":"a","name":"x","category":"c"}]'),throwsFormatException);});
  test('roundtrip',(){expect(Merchant.fromJson(m.toJson()).androidPackage,m.androidPackage);});
}
