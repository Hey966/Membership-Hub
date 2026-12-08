import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/main.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Startup reads assets, preferences and the network for real, so let real time
// pass until the screen has no progress indicator left.
Future<void> settle(WidgetTester tester) async {
  for(var i=0;i<100;i++){
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));
    await tester.pump(const Duration(milliseconds:50));
    if(find.byType(CircularProgressIndicator).evaluate().isEmpty&&
      find.byType(LinearProgressIndicator).evaluate().isEmpty)return;
  }
  fail('the screen did not finish loading');
}

Future<void> startApp(WidgetTester tester,[Map<String,Object> prefs=const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize=const Size(1080,2400);
  tester.view.devicePixelRatio=2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const HubApp());
  await settle(tester);
}

Future<void> searchFor(WidgetTester tester,String text) async {
  await tester.enterText(find.byType(TextField).first,text);
  await tester.pump();
}

Future<SharedPreferences> stored(WidgetTester tester) async =>
  (await tester.runAsync(SharedPreferences.getInstance))!;

void main(){
  tearDown(()=>rootBundle.clear());
  setUp((){
    hubLanguage.value='zh-TW';
    PackageInfo.setMockInitialValues(appName:'Membership Hub',packageName:'com.hey966.membership_hub',
      version:'2.0.0',buildNumber:'25',buildSignature:'',installerStore:'com.android.vending');
  });

  testWidgets('the home screen shows the bundled catalog',(tester) async {
    await startApp(tester);
    final count=(jsonDecode(await tester.runAsync(()=>rootBundle.loadString('assets/merchants.json')) as String) as List).length;
    expect(find.text('你的會員入口'),findsOneWidget);
    expect(find.text(count.toString()),findsOneWidget);
    expect(find.text('會員錢包'),findsOneWidget);
  });

  testWidgets('search narrows the list and clearing it restores the overview',(tester) async {
    await startApp(tester);
    await searchFor(tester,'全家便利');
    expect(find.text('全家便利商店'),findsOneWidget);
    expect(find.text('你的會員入口'),findsNothing);
    expect(find.textContaining('搜尋結果 · '),findsOneWidget);

    await tester.tap(find.byTooltip('清除搜尋'));
    await tester.pump();
    expect(find.text('你的會員入口'),findsOneWidget);
  });

  testWidgets('a search with no match offers to clear the filters',(tester) async {
    await startApp(tester);
    await searchFor(tester,'不存在的商家名稱xyz');
    expect(find.text('找不到符合的商家'),findsOneWidget);
    await tester.tap(find.text('清除搜尋及篩選'));
    await tester.pump();
    expect(find.text('你的會員入口'),findsOneWidget);
  });

  testWidgets('a favorite is saved and shown in the favorites tab',(tester) async {
    await startApp(tester);
    await searchFor(tester,'全家便利');
    await tester.tap(find.byTooltip('收藏').first);
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));
    await tester.pump();
    expect((await stored(tester)).getStringList('favorites'),['familymart']);

    await tester.tap(find.descendant(of:find.byType(NavigationBar),matching:find.text('收藏')));
    await tester.pump();
    expect(find.text('我的收藏'),findsOneWidget);
    expect(find.text('全家便利商店'),findsOneWidget);
    expect(find.textContaining('收藏 · 1'),findsOneWidget);
  });

  testWidgets('favorites and counts from an earlier session are restored',(tester) async {
    await startApp(tester,{'favorites':['familymart'],'counts':jsonEncode({'familymart':3})});
    expect(find.text('常用會員'),findsOneWidget);
    expect(find.text('全家便利商店'),findsWidgets);
  });

  testWidgets('a custom merchant is added, saved and removed with its data',(tester) async {
    await startApp(tester);
    await tester.tap(find.text('設定'));
    await tester.pump();
    await tester.tap(find.text('新增自訂會員'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField,'商家名稱'),'晨光咖啡');
    await tester.enterText(find.widgetWithText(TextFormField,'官方 HTTPS 網頁'),'https://example.com/morning-cafe');
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));

    final prefs=await stored(tester);
    final custom=jsonDecode(prefs.getString('custom')!) as List;
    expect(custom,hasLength(1));
    expect(custom.single['name'],'晨光咖啡');
    expect(custom.single['web'],'https://example.com/morning-cafe');
    final id=custom.single['id'] as String;
    expect(id,startsWith('local-'));

    await tester.tap(find.text('首頁'));
    await tester.pump();
    await searchFor(tester,'晨光');
    expect(find.text('晨光咖啡'),findsOneWidget);
    await tester.tap(find.byTooltip('收藏').first);
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));
    await tester.pump();
    expect(prefs.getStringList('favorites'),[id]);

    await tester.tap(find.byTooltip('其他入口').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('移除自訂商家'),200,scrollable:find.byType(Scrollable).last);
    await tester.tap(find.text('移除自訂商家'));
    await tester.pumpAndSettle();
    expect(find.text('移除自訂商家？'),findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(jsonDecode(prefs.getString('custom')!),hasLength(1));
    expect(find.text('晨光咖啡'),findsOneWidget);

    await tester.tap(find.byTooltip('其他入口').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('移除自訂商家'),200,scrollable:find.byType(Scrollable).last);
    await tester.tap(find.text('移除自訂商家'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton,'移除'));
    await tester.pumpAndSettle();
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));
    await tester.pump();
    expect(jsonDecode(prefs.getString('custom')!),isEmpty);
    expect(prefs.getStringList('favorites'),isEmpty);
    expect(find.text('晨光咖啡'),findsNothing);
  });

  testWidgets('removing a custom merchant also removes its favorite, count, group and order',(tester) async {
    await startApp(tester,{
      'custom':jsonEncode([{'id':'local-1','name':'晨光咖啡','category':'飲料','web':'https://example.com/morning-cafe'}]),
      'favorites':['local-1','familymart'],
      'counts':jsonEncode({'local-1':12,'familymart':2}),
      'smart_groups_v1':jsonEncode({'local-1':'範例店家','familymart':'超商'}),
      'manual_merchant_order_v1':['local-1','familymart'],
      'sortMode':'自訂',
    });
    await searchFor(tester,'晨光');
    await tester.tap(find.byTooltip('其他入口').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('移除自訂商家'),200,scrollable:find.byType(Scrollable).last);
    await tester.tap(find.text('移除自訂商家'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton,'移除'));
    await tester.pumpAndSettle();
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));
    await tester.pump();

    final prefs=await stored(tester);
    expect(jsonDecode(prefs.getString('custom')!),isEmpty);
    expect(prefs.getStringList('favorites'),['familymart']);
    expect(jsonDecode(prefs.getString('counts')!),{'familymart':2});
    expect(jsonDecode(prefs.getString('smart_groups_v1')!),{'familymart':'超商'});
    expect(prefs.getStringList('manual_merchant_order_v1'),['familymart']);
  });

  testWidgets('a custom merchant needs a name',(tester) async {
    await startApp(tester);
    await tester.tap(find.text('設定'));
    await tester.pump();
    await tester.tap(find.text('新增自訂會員'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('儲存'));
    await tester.pump();
    expect(find.text('必填'),findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect((await stored(tester)).getString('custom'),isNull);
  });

  testWidgets('switching to English is saved and relabels the app',(tester) async {
    await startApp(tester);
    await tester.tap(find.text('設定'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('English'),200,scrollable:find.byType(Scrollable).first);
    await tester.tap(find.text('English'));
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));
    await tester.pumpAndSettle();
    expect((await stored(tester)).getString('hub_language'),'en');
    expect(find.text('Settings'),findsWidgets);
    expect(find.text('Home'),findsOneWidget);
  });
}
