import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/main.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Startup reads assets, preferences and the network for real, so let real time
// pass until the home screen is ready and the catalog refresh has finished.
Future<void> settle(WidgetTester tester) async {
  for(var i=0;i<100;i++){
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:50)));
    await tester.pump(const Duration(milliseconds:50));
    if(find.byType(CircularProgressIndicator).evaluate().isEmpty&&
      find.byType(LinearProgressIndicator).evaluate().isEmpty)return;
  }
  fail('the app did not finish starting');
}

void main(){
  // rootBundle caches loaded assets across tests; a cached future from an
  // earlier test never completes inside the next test's fake clock.
  tearDown(()=>rootBundle.clear());
  setUp((){
    hubLanguage.value='zh-TW';
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName:'Membership Hub',packageName:'com.hey966.membership_hub',
      version:'2.0.0',buildNumber:'25',buildSignature:'',installerStore:'com.android.vending');
  });

  testWidgets('settings and version history show the installed version',(tester) async {
    await tester.pumpWidget(const HubApp());
    await settle(tester);
    await tester.tap(find.text('設定'));
    await tester.pumpAndSettle();
    expect(find.textContaining('v2.0.0'),findsWidgets);
    expect(find.textContaining('1.8.0'),findsNothing);

    await tester.tap(find.byTooltip('版本更新紀錄'));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(find.textContaining('目前 v2.0.0'),findsOneWidget);
  });

  testWidgets('a catalog cached by an older version is replaced by the bundled one',(tester) async {
    SharedPreferences.setMockInitialValues({
      'catalog':'[{"id":"old-only","name":"舊目錄商家","category":"生活","web":"https://example.com/"}]',
      'catalogBuild':'1.8.0',
    });
    await tester.pumpWidget(const HubApp());
    await settle(tester);
    await tester.enterText(find.byType(TextField),'舊目錄');
    await tester.pump();
    expect(find.text('舊目錄商家'),findsNothing);
    await tester.enterText(find.byType(TextField),'全家便利');
    await tester.pump();
    expect(find.text('全家便利商店'),findsOneWidget);
  });
}
