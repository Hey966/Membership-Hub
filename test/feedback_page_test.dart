import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:membership_hub/build_profile.dart';
import 'package:membership_hub/help_center.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/main.dart';
import 'package:membership_hub/maintenance.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> openFeedback(WidgetTester tester) async {
  tester.view.physicalSize=const Size(1080,2400);
  tester.view.devicePixelRatio=2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home:FeedbackPage(version:'2.0.0')));
  await tester.pump();
}

Future<void> fillReport(WidgetTester tester) async {
  await tester.enterText(find.widgetWithText(TextFormField,'商家名稱（選填）'),'範例咖啡');
  await tester.enterText(find.widgetWithText(TextFormField,'問題描述'),'點開會員入口後沒有跳到會員卡頁面');
  await tester.tap(find.byType(CheckboxListTile));
  await tester.pump();
}

FilledButton submitButton(WidgetTester tester)=>tester.widget<FilledButton>(find.widgetWithText(FilledButton,'送出問題回報'));

void main(){
  setUp(()=>hubLanguage.value='zh-TW');

  test('this is the store build',()=>expect(storeBuild,isTrue));

  testWidgets('a consented report is posted to the feedback service and shows its number',(tester) async {
    final requests=<http.Request>[];
    final client=MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode({'id':42}),201,headers:{'content-type':'application/json'});
    });
    await http.runWithClient(() async {
      await openFeedback(tester);
      expect(find.text('私人回報後端尚未啟用，目前無法送出。'),findsNothing);
      expect(submitButton(tester).onPressed,isNull);
      await fillReport(tester);
      expect(submitButton(tester).onPressed,isNotNull);
      await tester.tap(find.text('送出問題回報'));
      await tester.pumpAndSettle();
    },()=>client);

    expect(requests,hasLength(1));
    final request=requests.single;
    expect(request.method,'POST');
    expect(request.url.toString(),'https://membership-hub-feedback.netlify.app/api/feedback');
    expect(request.headers['content-type'],startsWith('application/json'));
    expect(jsonDecode(request.body),{
      'category':'會員跳轉錯誤','merchant':'範例咖啡','description':'點開會員入口後沒有跳到會員卡頁面',
      'version':'2.0.0','platform':Platform.operatingSystem,
    });
    expect(find.text('回報成功'),findsOneWidget);
    expect(find.text('回報編號 #42'),findsOneWidget);
  });

  testWidgets('nothing is sent without consent or with a short description',(tester) async {
    var calls=0;
    final client=MockClient((_) async {calls++;return http.Response('{"id":1}',201);});
    await http.runWithClient(() async {
      await openFeedback(tester);
      await tester.enterText(find.widgetWithText(TextFormField,'問題描述'),'太短');
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.text('送出問題回報'));
      await tester.pumpAndSettle();
      expect(find.text('請至少輸入10個字'),findsOneWidget);

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(submitButton(tester).onPressed,isNull);
    },()=>client);
    expect(calls,0);
  });

  testWidgets('rate limits and failures are not reported as delivered',(tester) async {
    final responses=[http.Response('{}',429),http.Response('{"error":"delivery"}',502),http.Response('{"id":"x"}',201)];
    final client=MockClient((_) async=>responses.removeAt(0));
    await http.runWithClient(() async {
      await openFeedback(tester);
      await fillReport(tester);
      await tester.tap(find.text('送出問題回報'));
      await tester.pump();
      expect(find.text('回報過於頻繁，請稍後再試。'),findsOneWidget);
      for(var i=0;i<2;i++){
        for(var j=0;j<3;j++){await tester.pump(const Duration(seconds:5));}
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar),findsNothing);
        await tester.tap(find.text('送出問題回報'));
        await tester.pump();
        expect(find.text('未確認送達，請稍後重試。'),findsOneWidget);
      }
    },()=>client);
    expect(responses,isEmpty);
    expect(find.text('回報成功'),findsNothing);
  });

  testWidgets('help and the privacy page describe feedback in the store build',(tester) async {
    tester.view.physicalSize=const Size(1080,2400);
    tester.view.devicePixelRatio=2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home:HelpCenter()));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('feedback')),200,scrollable:find.byType(Scrollable).first);
    expect(find.text('問題回報與隱私'),findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home:PrivacyPage()));
    await tester.scrollUntilVisible(find.text('問題回報'),200,scrollable:find.byType(Scrollable).first);
    expect(find.text('問題回報'),findsOneWidget);
    expect(find.textContaining('私人回報服務'),findsOneWidget);
  });

  testWidgets('settings opens the feedback form',(tester) async {
    PackageInfo.setMockInitialValues(appName:'Membership Hub',packageName:'com.hey966.membership_hub',
      version:'2.0.0',buildNumber:'25',buildSignature:'',installerStore:'com.android.vending');
    SharedPreferences.setMockInitialValues({});
    addTearDown(rootBundle.clear);
    tester.view.physicalSize=const Size(1080,2400);
    tester.view.devicePixelRatio=2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const HubApp());
    for(var i=0;i<100&&find.byType(CircularProgressIndicator).evaluate().isNotEmpty;i++){
      await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));
      await tester.pump(const Duration(milliseconds:50));
    }
    await tester.tap(find.text('設定'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('問題回報'),200,scrollable:find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first,const Offset(0,-300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('問題回報'));
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackPage),findsOneWidget);
    expect(find.textContaining('APP v2.0.0'),findsOneWidget);
  });
}
