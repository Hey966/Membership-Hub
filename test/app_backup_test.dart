import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/app_backup.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeWallet extends WalletStore {
  String? marker;
  bool failBeforeCommit = false;
  bool failAfterCommit = false;
  List<WalletCard> cards = [];

  @override
  Future<String?> restoreId() async => marker;

  @override
  Future<void> write(List<WalletCard> value,{String? restoreId}) async {
    if (failBeforeCommit) throw StateError('write failed');
    marker=restoreId;
    cards=List.of(value);
    if (failAfterCommit) throw StateError('acknowledgement failed');
  }
}

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  const card=WalletCard(id:'1234567890abcdef1234567890abcdef',name:'Example',format:'Code128',data:'000042');
  const password='a backup password with spaces';

  setUp(()=>SharedPreferences.setMockInitialValues({
    'favorites':['original'], 'sortMode':'常用', 'pro_recheck_v1':true,
  }));

  test('encrypted snapshot preserves wallet data and excludes purchase verification preferences',() async {
    final prefs=await SharedPreferences.getInstance();
    final backup=AppBackup.snapshot(prefs,[card]);
    final bytes=await backup.encrypt(password);
    expect(utf8.decode(bytes),isNot(contains(card.data)));
    final decoded=await AppBackup.decrypt(bytes,password);
    expect(decoded.cards.single.data,card.data);
    expect(decoded.preferences['favorites'],['original']);
    expect(decoded.summary,(cards:1,customEntries:0,favorites:1,reminders:0));
    expect(decoded.preferences.containsKey('pro_recheck_v1'),isFalse);
    await expectLater(AppBackup.decrypt(bytes,'another wrong but long password'),throwsA(anything));
    final payload=jsonDecode(utf8.decode(bytes)) as Map;
    payload['format']='membership-hub-wallet-v1';
    await expectLater(AppBackup.decrypt(Uint8List.fromList(utf8.encode(jsonEncode(payload))),password),throwsFormatException);
  },timeout:const Timeout(Duration(minutes:3)));

  test('a failed wallet write restores previous settings and retains settings outside the backup',() async {
    final prefs=await SharedPreferences.getInstance();
    final source=AppBackup.snapshot(prefs,[card]);
    final backup=AppBackup({...source.preferences,'favorites':['refreshed'],'sortMode':'名稱'},[card]);
    final wallet=FakeWallet()..failBeforeCommit=true;
    await expectLater(restoreAppBackup(prefs,wallet,backup),throwsStateError);
    expect(prefs.getStringList('favorites'),['original']);
    expect(prefs.getString('sortMode'),'常用');
    expect(prefs.containsKey(appBackupJournal),isFalse);
    expect(prefs.getBool('pro_recheck_v1'),isTrue);
    expect(wallet.cards,isEmpty);
  });

  test('recovery is idempotent if the secure write committed before interruption',() async {
    final prefs=await SharedPreferences.getInstance();
    final before=AppBackup.snapshot(prefs,const []).preferences;
    final after={...before,'favorites':['restored']};
    await prefs.setString(appBackupJournal,jsonEncode({'id':'committed','before':before,'after':after}));
    final wallet=FakeWallet()..marker='committed';
    expect(await recoverAppRestore(prefs,wallet),'committed');
    expect(prefs.getStringList('favorites'),['restored']);
    expect(await recoverAppRestore(prefs,wallet),isNull);
    expect(prefs.getStringList('favorites'),['restored']);
  });

  test('a lost write acknowledgement does not undo a committed wallet',() async {
    final prefs=await SharedPreferences.getInstance();
    final source=AppBackup.snapshot(prefs,[card]);
    final backup=AppBackup({...source.preferences,'favorites':['new']},[card]);
    final wallet=FakeWallet()..failAfterCommit=true;
    await restoreAppBackup(prefs,wallet,backup);
    expect(wallet.cards.single.data,card.data);
    expect(prefs.getStringList('favorites'),['new']);
    expect(prefs.containsKey(appBackupJournal),isFalse);
  });
}
