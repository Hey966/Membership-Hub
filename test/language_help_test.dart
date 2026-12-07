import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/help_center.dart';
import 'package:membership_hub/store_links.dart';
import 'dart:io';

void main(){
  setUp(()=>hubLanguage.value='zh-TW');
  tearDown(()=>hubLanguage.value='zh-TW');
  test('valid preferences and stable category identifiers',(){
    expect(validLanguage('en'),'en');
    expect(validLanguage('unsupported'),'system');
    expect(translateFor('會員錢包','en'),'Member wallet');
    expect(translateFor('會員錢包','zh-TW'),'會員錢包');
    hubLanguage.value='en';
    expect(categoryLabel('自訂：我的店家'),'Custom: 我的店家');
    expect(categoryLabel('餐飲'),'Restaurants');
    expect(t('會員跳轉錯誤'),'Navigation issue');
    expect(t('會員卡 A'),'會員卡 A');
    expect(helpTopics.map((v)=>v.id).toSet().length,helpTopics.length);
    expect(helpTopics.every((v)=>v.zhBody.isNotEmpty&&v.enBody.isNotEmpty),isTrue);
  });
  test('public support links exclude repository and unsafe URLs',(){
    expect(publicSupportLink('https://example.com/support'),'https://example.com/support');
    for(final value in ['', 'http://example.com/privacy', 'https://user@example.com/support',
        'https://github.com/Hey966/Membership-Hub/issues', 'https://raw.githubusercontent.com/x',
        'https://hey966.github.io/privacy']){
      expect(publicSupportLink(value),isNull);
    }
  });
  test('user-facing guides and history do not mention the repository host',(){
    final copy=[for(final topic in helpTopics)...[topic.zh,topic.en,topic.zhBody,topic.enBody]].join(' ');
    expect(copy.toLowerCase(),isNot(contains('github')));
    expect(File('assets/version_history.json').readAsStringSync().toLowerCase(),isNot(contains('github')));
  });
  testWidgets('English help search opens the correct feature',(tester) async {
    hubLanguage.value='en';
    await tester.pumpWidget(const MaterialApp(home:HelpCenter(initialTopic:'wallet')));
    expect(find.text('Help center'),findsWidgets);
    await tester.enterText(find.byType(TextField),'barcodes');
    await tester.pumpAndSettle();
    expect(find.text('Member wallet and barcodes'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('traditional Chinese privacy draft is accessible',(tester) async {
    await tester.pumpWidget(const MaterialApp(home:PrivacyPage()));
    expect(find.text('隱私與服務條款'),findsOneWidget);
    expect(find.text('隱私告知與使用說明'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
