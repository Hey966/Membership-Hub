import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/hub_ui.dart';
import 'package:membership_hub/maintenance.dart';
import 'package:membership_hub/hub_language.dart';

void main(){
  setUp(()=>hubLanguage.value='zh-TW');
  for(final brightness in Brightness.values){
    testWidgets('design renders at narrow width and large font '+brightness.name,(tester) async {
      tester.view.physicalSize=const Size(320,640);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(theme:HubDesign.theme(brightness),home:Scaffold(body:MediaQuery(
        data:const MediaQueryData(size:Size(320,640),textScaler:TextScaler.linear(1.4)),
        child:const SingleChildScrollView(padding:EdgeInsets.all(12),child:Column(children:[
          HubHero(title:'你的會員入口',subtitle:'快速搜尋，一鍵開啟會員服務。',icon:Icons.credit_card,footer:Row(children:[
            Expanded(child:HubStat(value:'193',label:'會員入口')),SizedBox(width:8),Expanded(child:HubStat(value:'12',label:'已收藏')),SizedBox(width:8),Expanded(child:HubStat(value:'88',label:'Ocard'))
          ])),HubSection('分類',subtitle:'選擇類別'),HubPanel(child:Text('測試'))
        ]))))));
      expect(find.text('你的會員入口'),findsOneWidget);
      // Labels stay on one line, so the three stats line up.
      final heights=tester.widgetList(find.byType(HubStat)).map((w)=>tester.getSize(find.byWidget(w)).height).toSet();
      expect(heights,hasLength(1));
      expect(tester.takeException(),isNull);
    });
    testWidgets('feedback form renders without sending '+brightness.name,(tester) async {
      await tester.pumpWidget(MaterialApp(theme:HubDesign.theme(brightness),home:const FeedbackPage(version:'1.3.0')));
      expect(find.text('問題回報'),findsOneWidget);
      expect(find.text('問題類型'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }
  testWidgets('history includes current and prior versions',(tester) async {
    // Read the actual bundled history rather than a hardcoded release.
    final entries=jsonDecode(File('assets/version_history.json').readAsStringSync()) as List;
    expect(entries.length,greaterThanOrEqualTo(2));
    final current=entries.first['version'] as String;
    final prior=entries[1]['version'] as String;
    final manifest=File('pubspec.yaml').readAsStringSync();
    final versionLine=manifest.split('\n').firstWhere((line)=>line.startsWith('version:'));
    final version=versionLine.substring('version:'.length).trim().split('+').first;
    expect(current,version);
    expect(prior,isNot(current));
    await tester.pumpWidget(MaterialApp(theme:HubDesign.theme(Brightness.light),home:HistoryPage(version:current)));
    await tester.pumpAndSettle();
    final currentCard=find.text('v$current · 目前版本');
    await tester.scrollUntilVisible(currentCard,160,scrollable:find.byType(Scrollable));
    expect(currentCard,findsOneWidget);
    final priorCard=find.text('v$prior');
    await tester.scrollUntilVisible(priorCard,160,scrollable:find.byType(Scrollable));
    expect(priorCard,findsOneWidget);
    expect(find.text('v$prior · 目前版本'),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
