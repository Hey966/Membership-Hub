import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/merchant.dart';
import 'package:membership_hub/smart_data.dart';
import 'package:membership_hub/smart_pages.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester tester) async {
  for(var i=0;i<60;i++){
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));
    await tester.pump(const Duration(milliseconds:20));
    if(find.byType(CircularProgressIndicator).evaluate().isEmpty&&
      find.byType(LinearProgressIndicator).evaluate().isEmpty)return;
  }
  fail('the page did not finish loading');
}

void main(){
  final calls=<String>[];
  var scheduled=<Object?>[];
  setUp((){
    hubLanguage.value='zh-TW';
    calls.clear();
    scheduled=[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(smartChannel,(call) async {
      calls.add(call.method);
      if(call.method=='notificationStatus')return true;
      if(call.method=='syncReminders'){scheduled=call.arguments as List<Object?>;return true;}
      return true;
    });
  });
  tearDown(()=>TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(smartChannel,null));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize=const Size(1080,2400);
    tester.view.devicePixelRatio=2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home:ReminderPage()));
    await settle(tester);
  }

  testWidgets('a new reminder is saved and scheduled',(tester) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester);
    expect(find.text('通知權限已開啟'),findsOneWidget);
    expect(find.text('目前沒有提醒。你可以加入會員期限、優惠券或點數到期日。'),findsOneWidget);

    await tester.tap(find.text('新增提醒'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField),'範例生日券');
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    await settle(tester);

    final prefs=(await tester.runAsync(SharedPreferences.getInstance))!;
    final rows=decodeReminders(prefs.getString(remindersKey)!);
    expect(rows.single.label,'範例生日券');
    expect(rows.single.lead,3);
    expect(rows.single.expiry,calendarDate(DateTime.now().add(const Duration(days:7))));
    expect(calls,contains('syncReminders'));
    expect(scheduled,hasLength(1));
    expect(find.text('範例生日券'),findsOneWidget);
    expect(find.textContaining('剩 7 天'),findsOneWidget);
    expect(find.text('已更新 1 個待發送的系統通知時段。'),findsOneWidget);
  });

  testWidgets('a reminder needs a name',(tester) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester);
    await tester.tap(find.text('新增提醒'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('儲存'));
    await tester.pump();
    expect(find.text('請輸入名稱'),findsOneWidget);
  });

  testWidgets('deleting asks first and then removes the reminder',(tester) async {
    final soon=dateLabel(calendarDate(DateTime.now().add(const Duration(days:2))));
    final past=dateLabel(calendarDate(DateTime.now().subtract(const Duration(days:3))));
    SharedPreferences.setMockInitialValues({remindersKey:jsonEncode([
      {'id':'1','label':'範例點數','expiry':soon,'lead':0},
      {'id':'2','label':'範例年度會員','expiry':past,'lead':7},
    ])});
    await open(tester);
    expect(find.text('範例點數'),findsOneWidget);
    expect(find.text('範例年度會員'),findsOneWidget);
    expect(find.textContaining('已到期'),findsWidgets);

    await tester.tap(find.byTooltip('刪除提醒').first);
    await tester.pumpAndSettle();
    expect(find.text('刪除提醒？'),findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('範例年度會員'),findsOneWidget);

    await tester.tap(find.byTooltip('刪除提醒').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除'));
    await tester.pumpAndSettle();
    await settle(tester);
    final prefs=(await tester.runAsync(SharedPreferences.getInstance))!;
    expect(decodeReminders(prefs.getString(remindersKey)!).map((r)=>r.label),['範例點數']);
    expect(find.text('範例年度會員'),findsNothing);
  });

  testWidgets('unreadable reminders are reported and left untouched',(tester) async {
    SharedPreferences.setMockInitialValues({remindersKey:'not json'});
    await open(tester);
    expect(find.text('無法讀取提醒資料。未覆寫原資料。'),findsOneWidget);
    expect(find.widgetWithText(FilledButton,'新增提醒'),findsOneWidget);
    expect(tester.widget<FilledButton>(find.ancestor(of:find.text('新增提醒'),matching:find.byWidgetPredicate((w)=>w is FilledButton))).onPressed,isNull);
    final prefs=(await tester.runAsync(SharedPreferences.getInstance))!;
    expect(prefs.getString(remindersKey),'not json');
  });

  testWidgets('the reminder time is not split across lines',(tester) async {
    SharedPreferences.setMockInitialValues({remindersKey:jsonEncode([
      {'id':'1','label':'晨光咖啡 生日券','expiry':dateLabel(calendarDate(DateTime.now().add(const Duration(days:5)))),'lead':3},
    ])});
    for(final width in [320.0,360.0,393.0,412.0]){
      tester.view.physicalSize=Size(width*3,2340);
      tester.view.devicePixelRatio=3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(locale:Locale('zh','TW'),supportedLocales:[Locale('zh','TW')],
        localizationsDelegates:GlobalMaterialLocalizations.delegates,home:ReminderPage()));
      await settle(tester);
      final text=find.textContaining('提醒：');
      expect(text,findsOneWidget);
      final paragraph=tester.renderObject<RenderParagraph>(find.descendant(of:text,matching:find.byType(RichText)));
      final value=paragraph.text.toPlainText();
      // The clock part after the date, for example "上午 9:00".
      final start=value.indexOf('提醒：')+3+11;
      final time=value.substring(start).replaceAll('\u2060','');
      expect(time,contains(':'));
      final lines={for(var i=start;i<value.length;i++)
        paragraph.getOffsetForCaret(TextPosition(offset:i),Rect.zero).dy};
      expect(lines,hasLength(1),reason:'"$time" wraps at width $width');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('usage ranks merchants by launches',(tester) async {
    Merchant m(String id,String name)=>Merchant.fromJson({'id':id,'name':name,'category':'飲料','web':'https://example.com/'+id});
    await tester.pumpWidget(MaterialApp(home:UsagePage(
      merchants:[m('a','晨光咖啡'),m('b','橘子茶屋'),m('c','小森烘焙')],
      counts:const {'a':12,'b':8,'c':0},favorites:const {'a','c'})));
    expect(find.text('20'),findsOneWidget);
    expect(find.text('2'),findsWidgets);
    expect(tester.getTopLeft(find.text('晨光咖啡')).dy,lessThan(tester.getTopLeft(find.text('橘子茶屋')).dy));
    expect(find.text('小森烘焙'),findsNothing);
    expect(find.text('12 次'),findsOneWidget);
  });
}
