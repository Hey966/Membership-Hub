import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/main.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The app downloads the merchant catalog at startup and on request. These
// tests replace the network and check what is shown and what is cached.

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds:50)));
    await tester.pump(const Duration(milliseconds:50));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        find.byType(LinearProgressIndicator).evaluate().isEmpty) {
      return;
    }
  }
  fail('the screen did not finish loading');
}

late List<Map<String,dynamic>> bundled;

/// The bundled catalog plus one merchant that only the download has.
String withNewMerchant() => jsonEncode([
  ...bundled,
  {...bundled.first,'id':'catalog-test-new','name':'目錄測試新商家','keywords':['目錄測試']},
]);

Future<void> start(WidgetTester tester,http.Client client,[Map<String,Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = const Size(1080,2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const HubApp());
  await settle(tester);
}

Future<SharedPreferences> stored(WidgetTester tester) async =>
  (await tester.runAsync(SharedPreferences.getInstance))!;

Future<bool> showsNewMerchant(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).first,'目錄測試');
  await tester.pump();
  final found = find.text('目錄測試新商家').evaluate().isNotEmpty;
  await tester.enterText(find.byType(TextField).first,'');
  await tester.pump();
  return found;
}

void main() {
  late int requests;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    bundled = (jsonDecode(await rootBundle.loadString('assets/merchants.json')) as List)
      .map((m) => Map<String,dynamic>.from(m as Map)).toList();
  });
  tearDown(() => rootBundle.clear());
  setUp(() {
    requests = 0;
    hubLanguage.value = 'zh-TW';
    PackageInfo.setMockInitialValues(appName:'Membership Hub',packageName:'com.hey966.membership_hub',
      version:'2.0.0',buildNumber:'25',buildSignature:'',installerStore:'com.android.vending');
  });

  MockClient serving(http.Response Function() response) => MockClient((request) async {
    requests++;
    expect(request.url.host,'raw.githubusercontent.com');
    expect(request.url.path,'/Hey966/Membership-Hub/main/assets/merchants.json');
    return response();
  });

  testWidgets('a downloaded catalog is shown and cached for this version',(tester) async {
    final client = serving(() => http.Response.bytes(utf8.encode(withNewMerchant()),200));
    await http.runWithClient(() async {
      await start(tester,client);
      expect(requests,1);
      expect(find.text('${bundled.length + 1}'),findsOneWidget);
      expect(await showsNewMerchant(tester),isTrue);
      final prefs = await stored(tester);
      expect(prefs.getString('catalog'),withNewMerchant());
      expect(prefs.getString('catalogBuild'),'2.0.0');
      expect(prefs.getString('updated'),isNotNull);
    },() => client);
  });

  for (final bad in <String,http.Response Function()>{
    'a server error':() => http.Response('oops',500),
    'a body that is not JSON':() => http.Response('<html>not json</html>',200),
    'an empty list':() => http.Response('[]',200),
    'a local merchant ID':() => http.Response.bytes(utf8.encode(jsonEncode([...bundled,{...bundled.first,'id':'local-123','name':'本機'}])),200),
    'duplicate IDs':() => http.Response.bytes(utf8.encode(jsonEncode([...bundled,bundled.first])),200),
    'more than 2 MB':() => http.Response.bytes(utf8.encode(withNewMerchant().padRight(2000001)),200),
  }.entries) {
    testWidgets('${bad.key} keeps the bundled catalog and caches nothing',(tester) async {
      final client = serving(bad.value);
      await http.runWithClient(() async {
        await start(tester,client);
        expect(requests,1);
        expect(find.text('${bundled.length}'),findsOneWidget);
        expect(await showsNewMerchant(tester),isFalse);
        final prefs = await stored(tester);
        expect(prefs.getString('catalog'),isNull);
        expect(prefs.getString('catalogBuild'),isNull);
        expect(prefs.getString('updated'),isNull);
      },() => client);
    });
  }

  testWidgets('offline, the catalog cached by this version is used',(tester) async {
    final client = serving(() => http.Response('offline',503));
    await http.runWithClient(() async {
      await start(tester,client,{'catalog':withNewMerchant(),'catalogBuild':'2.0.0','updated':'2026-12-08 09:00'});
      expect(find.text('${bundled.length + 1}'),findsOneWidget);
      expect(await showsNewMerchant(tester),isTrue);
    },() => client);
  });

  testWidgets('after an app update the older cached catalog is ignored',(tester) async {
    final client = serving(() => http.Response('offline',503));
    await http.runWithClient(() async {
      await start(tester,client,{'catalog':withNewMerchant(),'catalogBuild':'1.9.0'});
      expect(find.text('${bundled.length}'),findsOneWidget);
      expect(await showsNewMerchant(tester),isFalse);
    },() => client);
  });

  testWidgets('a damaged cached catalog falls back to the bundled one',(tester) async {
    final client = serving(() => http.Response('offline',503));
    await http.runWithClient(() async {
      await start(tester,client,{'catalog':'{broken','catalogBuild':'2.0.0'});
      expect(find.text('你的會員入口'),findsOneWidget);
      expect(find.text('${bundled.length}'),findsOneWidget);
    },() => client);
  });

  testWidgets('a manual update reports success or keeps the offline data',(tester) async {
    var online = false;
    final client = serving(() => online
      ? http.Response.bytes(utf8.encode(withNewMerchant()),200)
      : http.Response('offline',503));
    await http.runWithClient(() async {
      await start(tester,client);
      Future<void> update() async {
        await tester.tap(find.byTooltip('更多操作'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('更新商家資料').last);
        await settle(tester);
        await tester.pump();
      }

      await update();
      expect(find.text('更新失敗，保留離線資料'),findsOneWidget);
      expect(await showsNewMerchant(tester),isFalse);
      // Let the snack bar finish appearing, run its timer and leave.
      await tester.pump(const Duration(seconds:1));
      await tester.pump(const Duration(seconds:5));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar),findsNothing);

      online = true;
      await update();
      expect(find.text('商家資料更新完成'),findsOneWidget);
      expect(await showsNewMerchant(tester),isTrue);
      expect(requests,3);
    },() => client);
  });
}
