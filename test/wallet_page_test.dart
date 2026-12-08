import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/wallet.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stands in for the system biometric or screen-lock prompt.
class FakeAuth extends LocalAuthPlatform {
  bool result=true;
  int calls=0;
  @override
  Future<bool> authenticate({required String localizedReason,required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options=const AuthenticationOptions()}) async {
    calls++;
    return result;
  }
}

// Sample codes only: GS1 in-store prefixes 20-29 with valid check digits.
const cafe=WalletCard(id:'0123456789abcdef0123456789abcdef',name:'晨光咖啡 會員卡',format:'EAN13',data:'2001234567893');
const mall=WalletCard(id:'fedcba9876543210fedcba9876543210',name:'星河百貨 VIP',format:'Code128',data:'GM-2026-0001');

Future<void> settle(WidgetTester tester) async {
  for(var i=0;i<60;i++){
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:20)));
    await tester.pump(const Duration(milliseconds:220));
    if(find.byType(LinearProgressIndicator).evaluate().isEmpty)return;
  }
  fail('the wallet did not finish');
}

Future<String?> stored(WidgetTester tester)=>
  tester.runAsync(()=>WalletStore.storage.read(key:WalletStore.key)).then((v)=>v);

void main(){
  late FakeAuth auth;
  setUp((){
    hubLanguage.value='zh-TW';
    auth=FakeAuth();
    LocalAuthPlatform.instance=auth;
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> open(WidgetTester tester,{List<WalletCard> cards=const [],String? raw}) async {
    FlutterSecureStorage.setMockInitialValues({if(raw!=null||cards.isNotEmpty)WalletStore.key:raw??encodeWallet(cards)});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize=const Size(1080,2400);
    tester.view.devicePixelRatio=2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home:WalletPage()));
    await tester.pump();
  }

  Future<void> unlock(WidgetTester tester) async {
    await tester.tap(find.text('解鎖會員錢包'));
    await settle(tester);
  }

  testWidgets('the wallet opens locked and shows no card data',(tester) async {
    await open(tester,cards:[cafe]);
    expect(find.text('會員錢包已鎖定'),findsOneWidget);
    expect(find.text(cafe.name),findsNothing);
    expect(find.text(cafe.data),findsNothing);
    expect(auth.calls,0);
  });

  testWidgets('a failed device check keeps the wallet locked',(tester) async {
    await open(tester,cards:[cafe]);
    auth.result=false;
    await unlock(tester);
    expect(auth.calls,1);
    expect(find.text('驗證未完成，請再次解鎖。'),findsOneWidget);
    expect(find.text('會員錢包已鎖定'),findsOneWidget);
    expect(find.text(cafe.name),findsNothing);
  });

  testWidgets('unlocking lists the cards and shows a barcode',(tester) async {
    await open(tester,cards:[cafe,mall]);
    await unlock(tester);
    expect(find.text('我的會員卡'),findsOneWidget);
    expect(find.text(cafe.name),findsOneWidget);
    expect(find.text(mall.name),findsOneWidget);
    expect(find.text(cafe.data),findsNothing);

    await tester.tap(find.text(cafe.name));
    await tester.pump();
    expect(find.text(cafe.data),findsOneWidget);
    expect(find.text('能否使用仍由商家規則與掃描設備決定。'),findsOneWidget);
  });

  testWidgets('lock now and leaving the app both lock the wallet',(tester) async {
    await open(tester,cards:[cafe]);
    await unlock(tester);
    await tester.tap(find.text(cafe.name));
    await tester.pump();
    await tester.tap(find.byTooltip('立即上鎖'));
    await tester.pump();
    expect(find.text('會員錢包已鎖定'),findsOneWidget);
    expect(find.text(cafe.data),findsNothing);

    await unlock(tester);
    expect(find.text(cafe.name),findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('會員錢包已鎖定'),findsOneWidget);
    expect(find.text(cafe.name),findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('a new card needs consent and a valid code before it is saved',(tester) async {
    await open(tester);
    await unlock(tester);
    expect(find.text('尚無會員卡。新增你合法持有且商家允許重複使用的靜態條碼。'),findsOneWidget);
    await tester.tap(find.text('新增會員卡'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField,'商家／會員卡名稱'),'橘子茶屋');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EAN8').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField,'完整條碼內容（含前導零）'),'20123452');
    final save=find.widgetWithText(FilledButton,'儲存會員卡');
    expect(tester.widget<FilledButton>(save).onPressed,isNull);

    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(save);
    await settle(tester);
    expect(find.text('請檢查名稱、條碼格式、長度、檢查碼與使用確認。最多保存 100 張。'),findsOneWidget);
    expect(await stored(tester),isNull);

    await tester.enterText(find.widgetWithText(TextField,'完整條碼內容（含前導零）'),'20123451');
    await tester.tap(save);
    await settle(tester);
    expect(find.text('我的會員卡'),findsOneWidget);
    expect(find.text('橘子茶屋'),findsOneWidget);
    final cards=decodeWallet((await stored(tester))!);
    expect(cards.single.name,'橘子茶屋');
    expect(cards.single.format,'EAN8');
    expect(cards.single.data,'20123451');
  });

  testWidgets('deleting a card asks first',(tester) async {
    await open(tester,cards:[cafe,mall]);
    await unlock(tester);
    await tester.tap(find.text(cafe.name));
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton,'刪除'));
    await tester.pump();
    expect(find.text('確定刪除此會員卡？此操作無法復原。'),findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton,'取消'));
    await tester.pump();
    expect(find.text(cafe.data),findsOneWidget);
    expect(decodeWallet((await stored(tester))!),hasLength(2));

    await tester.tap(find.widgetWithText(TextButton,'刪除'));
    await tester.pump();
    await tester.tap(find.text('確認刪除'));
    await settle(tester);
    expect(find.text(cafe.name),findsNothing);
    expect(find.text(mall.name),findsOneWidget);
    expect(decodeWallet((await stored(tester))!).map((c)=>c.id),[mall.id]);
  });

  testWidgets('unreadable secure storage stays locked and is not overwritten',(tester) async {
    await open(tester,raw:'{broken');
    await unlock(tester);
    expect(find.text('無法解鎖或讀取安全儲存。請確認手機已設定螢幕鎖；資料不會被自動清除。'),findsOneWidget);
    expect(find.text('會員錢包已鎖定'),findsOneWidget);
    expect(await stored(tester),'{broken');
  });

  testWidgets('a backup needs a long, matching password',(tester) async {
    await open(tester,cards:[cafe]);
    await unlock(tester);
    await tester.tap(find.text('加密備份'));
    await tester.pump();
    expect(find.text('建立加密備份'),findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField,'備份密碼'),'short');
    await tester.enterText(find.widgetWithText(TextField,'再次輸入密碼'),'short');
    await tester.tap(find.text('加密並儲存檔案'));
    await tester.pump();
    expect(find.text('請輸入相同的備份密碼（12 至 128 字元）。'),findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField,'備份密碼'),'sample password one');
    await tester.enterText(find.widgetWithText(TextField,'再次輸入密碼'),'sample password two');
    await tester.tap(find.text('加密並儲存檔案'));
    await tester.pump();
    expect(find.text('請輸入相同的備份密碼（12 至 128 字元）。'),findsOneWidget);
  });
}
