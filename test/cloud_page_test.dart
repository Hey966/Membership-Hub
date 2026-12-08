import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/build_profile.dart';
import 'package:membership_hub/cloud_backup.dart';
import 'package:membership_hub/cloud_firebase.dart';
import 'package:membership_hub/cloud_page.dart';
import 'package:membership_hub/help_center.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_firebase_server.dart';

const config = CloudConfig(projectId:'membership-hub-test',apiKey:'test-api-key',googleServerClientId:'web-client');
const cafe = WalletCard(id:'0123456789abcdef0123456789abcdef',name:'晨光咖啡 會員卡',format:'Code128',data:'CAFE-SECRET-0042');
const mall = WalletCard(id:'fedcba9876543210fedcba9876543210',name:'星河百貨 VIP',format:'Code128',data:'MALL-SECRET-0099');
const password = 'correct horse battery';

class Phone {
  Phone(this.server,{this.allowAuth = true});
  final FakeFirebaseServer server;
  bool allowAuth;
  int authPrompts = 0;
  bool? popped;
  String googleToken = 'google-token-a';
  late final account = FirebaseAccount(config,client:server.client);
  late final deps = CloudBackupDeps(
    account:account,
    remote:FirestoreCloudRemote(account,client:server.client),
    googleIdToken:() async => googleToken,
    googleSignOut:() async {},
    authenticate:(_) async {authPrompts++;return allowAuth;},
    deviceLabel:'Pixel 9',
  );
}

/// Each phone has its own preferences and secure storage.
Future<Phone> open(WidgetTester tester,FakeFirebaseServer server,
    {Map<String,Object> prefs = const {},Map<String,String> secure = const {},List<WalletCard> cards = const [],
    bool preview = false}) async {
  SharedPreferences.setMockInitialValues(prefs);
  FlutterSecureStorage.setMockInitialValues({...secure,if (cards.isNotEmpty) WalletStore.key:encodeWallet(cards)});
  tester.view.physicalSize = const Size(1080,2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final phone = Phone(server);
  await tester.pumpWidget(MaterialApp(key:UniqueKey(),home:Builder(builder:(context) => Scaffold(body:Center(child:FilledButton(
    onPressed:() async {
      phone.popped = await Navigator.of(context).push<bool>(MaterialPageRoute(builder:(_) => CloudBackupPage(deps:phone.deps,preview:preview)));
    },
    child:const Text('open')))))));
  await tester.tap(find.text('open'));
  await settle(tester);
  return phone;
}

/// Encryption and the fake server run on real futures; let them finish.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 400; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds:20)));
    await tester.pump(const Duration(milliseconds:20));
    if (find.byType(LinearProgressIndicator).evaluate().isEmpty &&
        find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      await tester.pump(const Duration(milliseconds:300));
      return;
    }
  }
  fail('the cloud page stayed busy');
}

Future<void> tapAndSettle(WidgetTester tester,Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await settle(tester);
}

Future<void> enterNewPassword(WidgetTester tester,String value) async {
  await tester.enterText(find.byKey(const ValueKey('cloud-password')),value);
  await tester.enterText(find.byKey(const ValueKey('cloud-password-confirm')),value);
  await tapAndSettle(tester,find.text('確定'));
}

/// Turns cloud backup on and returns the recovery code that was shown.
Future<String> enable(WidgetTester tester) async {
  await tapAndSettle(tester,find.text('使用 Google 登入'));
  await tapAndSettle(tester,find.text('開啟雲端備份'));
  await enterNewPassword(tester,password);
  final code = tester.widget<SelectableText>(find.byKey(const ValueKey('recovery-code'))).data!;
  final done = find.widgetWithText(FilledButton,'完成');
  expect(tester.widget<FilledButton>(done).onPressed,isNull);
  await tester.tap(find.byType(CheckboxListTile));
  await tester.pump();
  await tapAndSettle(tester,done);
  return code;
}

String message(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('cloud-message'))).data!;

void main() {
  late FakeFirebaseServer server;
  setUp(() {
    hubLanguage.value = 'zh-TW';
    server = FakeFirebaseServer()..validGoogleTokens['google-token-a'] = (uid:'user-a',email:'a@example.com');
  });

  test('hidden in this build: no Firebase keys and not released for the store',() {
    expect(cloudBackupVisible,isFalse);
    expect(cloudBackupPreview,isFalse);
  });

  test('store builds show cloud backup only when released or in internal testing',() {
    bool shown({bool configured = true,bool store = true,bool released = false,bool preview = false}) =>
      cloudBackupShown(configured:configured,store:store,released:released,preview:preview);
    expect(shown(),isFalse);
    expect(shown(preview:true),isTrue);
    expect(shown(released:true),isTrue);
    expect(shown(store:false),isTrue);
    expect(shown(configured:false,preview:true),isFalse);
    expect(shown(configured:false,released:true),isFalse);
  });

  testWidgets('help and privacy describe cloud backup only when the build offers it',(tester) async {
    tester.view.physicalSize = const Size(1080,2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    Finder list() => find.byType(Scrollable).first;

    await tester.pumpWidget(const MaterialApp(home:HelpCenter()));
    expect(find.byKey(const ValueKey('cloud-backup')),findsNothing);
    await tester.pumpWidget(const MaterialApp(home:PrivacyPage()));
    expect(find.text('雲端備份（選用）'),findsNothing);

    await tester.pumpWidget(MaterialApp(key:UniqueKey(),home:const HelpCenter(cloud:true,initialTopic:'cloud-backup')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('28 字元的復原碼'),300,scrollable:list());
    expect(find.text('雲端備份與換手機'),findsOneWidget);
    expect(find.textContaining('28 字元的復原碼'),findsOneWidget);
    expect(find.textContaining('忘記同步密碼：改用復原碼還原'),findsOneWidget);
    expect(find.textContaining('「刪除雲端資料與帳號」會立即永久刪除'),findsOneWidget);
    await tester.enterText(find.byType(TextField),'復原碼');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cloud-backup')),findsOneWidget);

    await tester.pumpWidget(MaterialApp(key:UniqueKey(),home:const PrivacyPage(cloud:true)));
    await tester.scrollUntilVisible(find.text('雲端備份（選用）'),200,scrollable:list());
    expect(find.textContaining('Firebase Authentication'),findsOneWidget);
    expect(find.textContaining('我們與 Google 都無法讀取'),findsOneWidget);

    hubLanguage.value = 'en';
    await tester.pumpWidget(MaterialApp(key:UniqueKey(),home:const HelpCenter(cloud:true,initialTopic:'cloud-backup')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('28-character recovery code'),300,scrollable:list());
    expect(find.text('Cloud backup and new phones'),findsOneWidget);
    expect(find.textContaining('28-character recovery code'),findsOneWidget);
  });

  testWidgets('the cloud page opens its help topic',(tester) async {
    await open(tester,server);
    await tapAndSettle(tester,find.byTooltip('功能說明'));
    expect(find.byType(HelpCenter),findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('28 字元的復原碼'),300,scrollable:find.byType(Scrollable).first);
    expect(find.textContaining('28 字元的復原碼'),findsOneWidget);
  });

  testWidgets('internal testing builds mark cloud backup as a test feature',(tester) async {
    await open(tester,server,preview:true);
    expect(find.byKey(const ValueKey('cloud-preview')),findsOneWidget);
    expect(find.text('測試中的功能'),findsOneWidget);
    await open(tester,server);
    expect(find.byKey(const ValueKey('cloud-preview')),findsNothing);
  });

  testWidgets('sign in, turn on with a recovery code, then back up',(tester) async {
    final phone = await open(tester,server,prefs:{'favorites':<String>['family']},cards:const [cafe]);
    expect(find.text('使用 Google 登入'),findsOneWidget);
    await enable(tester);
    expect(find.text('立即備份'),findsOneWidget);
    expect(find.textContaining('已登入：a@example.com'),findsOneWidget);
    expect(find.textContaining('來自 Pixel 9'),findsOneWidget);
    expect(server.docs.keys.where((k) => k.endsWith('/backups/user-a')),hasLength(1));
    expect(phone.authPrompts,1);

    await tapAndSettle(tester,find.text('立即備份'));
    expect(message(tester),'已備份到雲端。');
    expect(phone.authPrompts,2);
  });

  testWidgets('the new password must be long enough and typed twice',(tester) async {
    await open(tester,server);
    await tapAndSettle(tester,find.text('使用 Google 登入'));
    await tapAndSettle(tester,find.text('開啟雲端備份'));
    await enterNewPassword(tester,'too short');
    expect(find.text('密碼至少 12 個字元。'),findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('cloud-password')),password);
    await tester.enterText(find.byKey(const ValueKey('cloud-password-confirm')),'$password!');
    await tapAndSettle(tester,find.text('確定'));
    expect(find.text('兩次輸入不一致。'),findsOneWidget);
    await tapAndSettle(tester,find.text('取消'));
    expect(server.docs,isEmpty);
  });

  testWidgets('without device authentication nothing is uploaded',(tester) async {
    final phone = await open(tester,server,cards:const [cafe]);
    phone.allowAuth = false;
    await tapAndSettle(tester,find.text('使用 Google 登入'));
    await tapAndSettle(tester,find.text('開啟雲端備份'));
    await enterNewPassword(tester,password);
    expect(message(tester),'裝置驗證未完成。');
    expect(server.docs,isEmpty);
    expect(find.text('開啟雲端備份'),findsOneWidget);
  });

  testWidgets('a new phone restores with the recovery code and sets a new password',(tester) async {
    await open(tester,server,prefs:{'favorites':<String>['family']},cards:const [cafe,mall]);
    final code = await enable(tester);

    final phone = await open(tester,server);
    await tapAndSettle(tester,find.text('使用 Google 登入'));
    expect(find.text('開啟雲端備份'),findsNothing);
    await tapAndSettle(tester,find.text('從雲端還原'));
    await tester.tap(find.text('復原碼'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('cloud-secret')),'${code.toLowerCase()}x');
    await tapAndSettle(tester,find.text('確定'));
    expect(find.text('復原碼格式不正確，請檢查是否打錯。'),findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('cloud-secret')),code.toLowerCase());
    await tapAndSettle(tester,find.text('確定'));
    expect(find.textContaining('會員卡 2 張'),findsOneWidget);
    await tapAndSettle(tester,find.text('套用'));
    await enterNewPassword(tester,'a brand new sync password');
    expect(message(tester),'已還原並設定新的同步密碼。');

    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getStringList('favorites'),['family']);
    expect((await tester.runAsync(() => WalletStore().read()))!.map((c) => c.data),['CAFE-SECRET-0042','MALL-SECRET-0099']);
    // The system back gesture reports the restore too.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(phone.popped,isTrue);
  });

  testWidgets('cancelling the restore keeps the phone as it was',(tester) async {
    await open(tester,server,cards:const [cafe]);
    await enable(tester);
    final phone = await open(tester,server);
    await tapAndSettle(tester,find.text('使用 Google 登入'));
    await tapAndSettle(tester,find.text('從雲端還原'));
    await tester.enterText(find.byKey(const ValueKey('cloud-secret')),password);
    await tapAndSettle(tester,find.text('確定'));
    await tapAndSettle(tester,find.text('取消'));
    expect(await tester.runAsync(() => WalletStore().read()),isEmpty);
    expect(find.text('從雲端還原'),findsOneWidget);
    expect(find.text('立即備份'),findsNothing);
    await tapAndSettle(tester,find.byType(BackButton));
    expect(phone.popped,isFalse);
  });

  testWidgets('a wrong password is reported and nothing changes',(tester) async {
    await open(tester,server,cards:const [cafe]);
    await enable(tester);
    await open(tester,server);
    await tapAndSettle(tester,find.text('使用 Google 登入'));
    await tapAndSettle(tester,find.text('從雲端還原'));
    await tester.enterText(find.byKey(const ValueKey('cloud-secret')),'not the right password');
    await tapAndSettle(tester,find.text('確定'));
    expect(message(tester),'密碼或復原碼不正確。');
    expect(await tester.runAsync(() => WalletStore().read()),isEmpty);
  });

  testWidgets('an outdated phone is asked before it replaces newer cloud data',(tester) async {
    await open(tester,server,cards:const [cafe]);
    await enable(tester);
    final aPrefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final aState = aPrefs.getString(cloudStateKey)!;
    final aSecure = (await tester.runAsync(() => const FlutterSecureStorage().readAll()))!;

    // Phone B restores and backs up, so the cloud moves ahead of phone A.
    await open(tester,server);
    await tapAndSettle(tester,find.text('使用 Google 登入'));
    await tapAndSettle(tester,find.text('從雲端還原'));
    await tester.enterText(find.byKey(const ValueKey('cloud-secret')),password);
    await tapAndSettle(tester,find.text('確定'));
    await tapAndSettle(tester,find.text('套用'));
    await tapAndSettle(tester,find.text('立即備份'));
    final meta = server.docs.entries.firstWhere((e) => e.key.endsWith('/backups/user-a')).value;
    final bRevision = meta.fields['revision'];

    await open(tester,server,prefs:{cloudStateKey:aState,cloudOwnerKey:aPrefs.getString(cloudOwnerKey)!},secure:aSecure,cards:const [cafe,mall]);
    await tapAndSettle(tester,find.text('立即備份'));
    expect(find.text('雲端有較新的備份'),findsOneWidget);
    await tapAndSettle(tester,find.text('取消'));
    expect(server.docs.entries.firstWhere((e) => e.key.endsWith('/backups/user-a')).value.fields['revision'],bRevision);

    await tapAndSettle(tester,find.text('立即備份'));
    await tapAndSettle(tester,find.text('用這台覆蓋'));
    expect(message(tester),'已用這台裝置的資料覆蓋雲端。');
  });

  testWidgets('deleting removes the cloud data and the account but not local data',(tester) async {
    await open(tester,server,prefs:{'favorites':<String>['family']},cards:const [cafe]);
    await enable(tester);
    await tapAndSettle(tester,find.text('刪除雲端資料與帳號'));
    await tapAndSettle(tester,find.text('永久刪除'));
    expect(server.docs,isEmpty);
    expect(server.deletedUsers,{'user-a'});
    expect(find.text('使用 Google 登入'),findsOneWidget);
    expect((await tester.runAsync(() => WalletStore().read()))!.single.id,cafe.id);
    expect((await tester.runAsync(SharedPreferences.getInstance))!.containsKey(cloudStateKey),isFalse);
  });

  testWidgets('a revoked sign-in returns to the sign-in step',(tester) async {
    await open(tester,server,cards:const [cafe]);
    await enable(tester);
    server.refreshTokens.clear();
    server.expireIdTokens();
    await tapAndSettle(tester,find.text('立即備份'));
    expect(message(tester),'登入已失效，請重新登入。');
    expect(find.text('使用 Google 登入'),findsOneWidget);
  });

  testWidgets('another account never reuses the previous account\'s keys',(tester) async {
    server.validGoogleTokens['google-token-b'] = (uid:'user-b',email:'b@example.com');
    final phone = await open(tester,server,cards:const [cafe]);
    await enable(tester);
    server.refreshTokens.clear();
    server.expireIdTokens();
    await tapAndSettle(tester,find.text('立即備份'));
    expect(find.text('使用 Google 登入'),findsOneWidget);

    phone.googleToken = 'google-token-b';
    await tapAndSettle(tester,find.text('使用 Google 登入'));
    expect(find.textContaining('已登入：b@example.com'),findsOneWidget);
    expect(find.text('開啟雲端備份'),findsOneWidget);
    expect(find.text('立即備份'),findsNothing);
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.containsKey(cloudStateKey),isFalse);
    expect(server.docs.keys.where((k) => k.contains('/backups/user-b')),isEmpty);
  });

  testWidgets('signing back in to the same account keeps cloud backup on',(tester) async {
    await open(tester,server,cards:const [cafe]);
    await enable(tester);
    server.refreshTokens.clear();
    server.expireIdTokens();
    await tapAndSettle(tester,find.text('立即備份'));
    await tapAndSettle(tester,find.text('使用 Google 登入'));
    await tapAndSettle(tester,find.text('立即備份'));
    expect(message(tester),'已備份到雲端。');
  });
}
