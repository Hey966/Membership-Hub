import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:membership_hub/entry_tools.dart';
import 'package:membership_hub/merchant.dart';

void main(){
  const a=Merchant(id:'a',name:'A',category:'其他');
  const b=Merchant(id:'b',name:'B',category:'其他');
  const c=Merchant(id:'c',name:'C',category:'其他');
  test('custom sort deduplicates ranks and appends new entries',(){
    final ranks=merchantRanks(['b','b','a','missing']);
    final order=[a,b,c]..sort((a,b)=>compareMerchantOrder(a,b,ranks));
    expect(order.map((m)=>m.id),['b','a','c']);
  });
  test('duplicate name check ignores the entry being edited',(){
    const copy=Merchant(id:'other',name:'a ',category:'生活');
    expect(hasDuplicateMerchant([a,b],copy),isTrue);
    expect(hasDuplicateMerchant([a,b],a),isFalse);
  });
  test('public link check does not follow redirects or treat blocks as missing',() async {
    final cases={200:RouteHealth.reachable,206:RouteHealth.reachable,302:RouteHealth.moved,
      403:RouteHealth.unknown,404:RouteHealth.unavailable,410:RouteHealth.unavailable,429:RouteHealth.unknown};
    for(final entry in cases.entries){
      final client=MockClient((request) async {
        expect(request.followRedirects,isFalse);
        expect(request.headers['Range'],'bytes=0-0');
        return http.Response('',entry.key);
      });
      expect(await checkPublicEntry('https://example.com/membership',client),entry.value);
      client.close();
    }
  });
}
