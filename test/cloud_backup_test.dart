import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/app_backup.dart';
import 'package:membership_hub/cloud_backup.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_cloud_remote.dart';

const password = 'correct horse battery';
const cafe = WalletCard(id:'0123456789abcdef0123456789abcdef',name:'晨光咖啡 會員卡',format:'Code128',data:'CAFE-SECRET-0042');
const mall = WalletCard(id:'fedcba9876543210fedcba9876543210',name:'星河百貨 VIP',format:'Code128',data:'MALL-SECRET-0099');

/// One phone: its own preferences, secure storage and wallet.
Future<({CloudBackupService service,SharedPreferences prefs,WalletStore wallet})> device(
    FakeCloudRemote remote,String label,{Map<String,Object> prefs = const {},List<WalletCard> cards = const []}) async {
  SharedPreferences.setMockInitialValues(prefs);
  FlutterSecureStorage.setMockInitialValues({});
  final p = await SharedPreferences.getInstance();
  final wallet = WalletStore();
  await wallet.write(cards);
  return (
    service:CloudBackupService(remote:remote,prefs:p,deviceLabel:label,
      snapshot:() async => AppBackup.snapshot(p,await wallet.read())),
    prefs:p,wallet:wallet,
  );
}

AppBackup sample([List<WalletCard> cards = const [cafe]]) =>
  AppBackup(validateBackupPreferences({
    'custom':'[]','favorites':<String>['family'],'counts':'{"family":3}','smart_groups_v1':'{}',
    'pro_tags_v1':'{}','expiry_reminders_v1':'[]','manual_merchant_order_v1':<String>[],'sortMode':'常用','gridView':false,
    'hub_language':'system','themeMode':'system','pro_preview_v1':false,'pro_widget_v1':'reminders',
  }),cards);

void main() {
  group('recovery code',() {
    test('is 28 characters in groups of four and reads back',() {
      final code = RecoveryCode.generate();
      expect(code.text,matches(RegExp(r'^([0-9A-HJKMNP-TV-Z]{4}-){6}[0-9A-HJKMNP-TV-Z]{4}$')));
      expect(RecoveryCode.parse(code.text).bytes,code.bytes);
      final loose = code.text.toLowerCase().replaceAll('-',' ').replaceAll('0','o').replaceAll('1','l');
      expect(RecoveryCode.parse(' $loose ').bytes,code.bytes);
    });

    test('a mistyped character, a missing character or a foreign letter is rejected',() {
      final text = RecoveryCode.generate().text;
      const alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
      final first = alphabet[(alphabet.indexOf(text[0]) + 1) % alphabet.length];
      expect(() => RecoveryCode.parse(first + text.substring(1)),throwsFormatException);
      expect(() => RecoveryCode.parse(text.substring(1)),throwsFormatException);
      expect(() => RecoveryCode.parse('U${text.substring(1)}'),throwsFormatException);
    });

    test('codes are random',() {
      expect(RecoveryCode.generate().text,isNot(RecoveryCode.generate().text));
    });
  });

  group('envelope',() {
    test('opens with the password or the recovery code and hides the content',() async {
      final created = await CloudEnvelope.create(password,sample());
      final bytes = created.envelope.encode();
      expect(utf8.decode(bytes),isNot(contains('CAFE-SECRET')));
      expect(utf8.decode(bytes),isNot(contains('晨光')));
      final envelope = CloudEnvelope.decode(bytes);

      final byPassword = await envelope.open(await envelope.unlockWithPassword(password));
      expect(byPassword.encodePayload(),sample().encodePayload());
      final byCode = await envelope.open(await envelope.unlockWithRecoveryCode(RecoveryCode.parse(created.code.text)));
      expect(byCode.cards.single.data,'CAFE-SECRET-0042');
    });

    test('a wrong password or code, or changed ciphertext, does not open',() async {
      final created = await CloudEnvelope.create(password,sample());
      final envelope = CloudEnvelope.decode(created.envelope.encode());
      await expectLater(envelope.unlockWithPassword('wrong password!!'),throwsA(isA<CloudBackupLocked>()));
      await expectLater(envelope.unlockWithRecoveryCode(RecoveryCode.generate()),throwsA(isA<CloudBackupLocked>()));
      await expectLater(envelope.unlockWithPassword('short'),throwsFormatException);

      final json = jsonDecode(utf8.decode(created.envelope.encode())) as Map<String,dynamic>;
      final ct = base64Decode(json['data']['ciphertext'] as String)..[0] ^= 1;
      json['data']['ciphertext'] = base64Encode(ct);
      final tampered = CloudEnvelope.decode(Uint8List.fromList(utf8.encode(jsonEncode(json))));
      await expectLater(tampered.open(created.dataKey),throwsA(isA<CloudBackupLocked>()));
    });

    test('data from another backup cannot be swapped in',() async {
      final a = await CloudEnvelope.create(password,sample());
      final b = await CloudEnvelope.create(password,sample(const [mall]));
      final json = jsonDecode(utf8.decode(a.envelope.encode())) as Map<String,dynamic>;
      json['data'] = jsonDecode(utf8.decode(b.envelope.encode()))['data'];
      final mixed = CloudEnvelope.decode(Uint8List.fromList(utf8.encode(jsonEncode(json))));
      await expectLater(mixed.open(b.dataKey),throwsA(isA<CloudBackupLocked>()));
    });

    test('a new password replaces the old one and the recovery code still works',() async {
      final created = await CloudEnvelope.create(password,sample());
      final changed = CloudEnvelope.decode(
        (await created.envelope.withNewPassword(created.dataKey,'a brand new password')).encode());
      await expectLater(changed.unlockWithPassword(password),throwsA(isA<CloudBackupLocked>()));
      expect((await changed.open(await changed.unlockWithPassword('a brand new password'))).cards.single.id,cafe.id);
      expect((await changed.open(await changed.unlockWithRecoveryCode(created.code))).cards.single.id,cafe.id);
    });

    test('malformed documents are rejected',() {
      expect(() => CloudEnvelope.decode(Uint8List(0)),throwsFormatException);
      expect(() => CloudEnvelope.decode(Uint8List.fromList(utf8.encode('{"format":"other"}'))),throwsFormatException);
      expect(() => CloudEnvelope.decode(Uint8List(appBackupMaxBytes + 1)),throwsFormatException);
    });
  });

  group('service',() {
    test('a new phone restores with the recovery code and both phones keep backing up',() async {
      final remote = FakeCloudRemote();
      final a = await device(remote,'Pixel 9',prefs:{'favorites':<String>['family']},cards:const [cafe]);
      final code = await a.service.enable(password);
      expect(a.service.enabled,isTrue);
      expect(remote.stored!.revision,1);
      expect(remote.stored!.deviceLabel,'Pixel 9');
      expect(utf8.decode(remote.stored!.bytes),isNot(contains('CAFE-SECRET')));
      // Only wrapped keys are kept in preferences; the data key is in secure storage.
      final state = a.prefs.getString(cloudStateKey)!;
      expect(state.length,lessThan(2000));
      expect(state,isNot(contains('CAFE-SECRET')));

      await a.wallet.write(const [cafe,mall]);
      expect(await a.service.backupNow(),2);

      final b = await device(remote,'iPhone');
      final downloaded = await b.service.download(code:RecoveryCode.parse(code.text));
      expect(downloaded!.remote.revision,2);
      expect(downloaded.backup.cards.map((c) => c.data),['CAFE-SECRET-0042','MALL-SECRET-0099']);
      expect(b.service.enabled,isFalse);
      await restoreAppBackup(b.prefs,b.wallet,downloaded.backup);
      await b.service.accept(downloaded);
      expect(b.prefs.getStringList('favorites'),['family']);
      expect((await b.wallet.read()).length,2);
      expect(await b.service.backupNow(),3);
    });

    test('an upload from an outdated phone is refused until the user chooses',() async {
      final remote = FakeCloudRemote();
      final a = await device(remote,'A',cards:const [cafe]);
      await a.service.enable(password);
      final aPrefs = a.prefs;
      final aKeys = await FlutterSecureStorage().readAll();

      final b = await device(remote,'B');
      await b.service.accept((await b.service.download(password:password))!);
      expect(await b.service.backupNow(),2);

      // Back on phone A, which last saw revision 1.
      SharedPreferences.setMockInitialValues({for (final k in aPrefs.getKeys()) k: aPrefs.get(k)!});
      FlutterSecureStorage.setMockInitialValues(aKeys);
      final again = await SharedPreferences.getInstance();
      final service = CloudBackupService(remote:remote,prefs:again,deviceLabel:'A',
        snapshot:() async => AppBackup.snapshot(again,const [cafe]));
      await expectLater(service.backupNow(),throwsA(isA<CloudBackupConflict>()
        .having((e) => e.remoteRevision,'remote revision',2)));
      expect(remote.stored!.deviceLabel,'B');
      expect(await service.overwrite(),3);
      expect(remote.stored!.deviceLabel,'A');
      expect(await service.backupNow(),4);
    });

    test('a password changed after recovery keeps working on other phones',() async {
      final remote = FakeCloudRemote();
      final a = await device(remote,'A',cards:const [cafe]);
      final code = await a.service.enable(password);
      final aState = a.prefs.getString(cloudStateKey)!;
      final aKeys = await FlutterSecureStorage().readAll();

      final b = await device(remote,'B');
      await b.service.accept((await b.service.download(code:code))!);
      expect(await b.service.changePassword('my new sync password'),2);

      final c = await device(remote,'C');
      await expectLater(c.service.download(password:password),throwsA(isA<CloudBackupLocked>()));
      expect((await c.service.download(password:'my new sync password'))!.backup.cards.single.id,cafe.id);

      // Phone A still holds the same data key; after overwriting, the new
      // password from phone B is kept.
      SharedPreferences.setMockInitialValues({cloudStateKey:aState});
      FlutterSecureStorage.setMockInitialValues(aKeys);
      final prefs = await SharedPreferences.getInstance();
      final service = CloudBackupService(remote:remote,prefs:prefs,deviceLabel:'A',
        snapshot:() async => AppBackup.snapshot(prefs,const [cafe,mall]));
      await expectLater(service.backupNow(),throwsA(isA<CloudBackupConflict>()));
      await service.overwrite();
      final d = await device(remote,'D');
      expect((await d.service.download(password:'my new sync password'))!.backup.cards.length,2);
    });

    test('a download that is not applied leaves the phone unsynced',() async {
      final remote = FakeCloudRemote();
      await (await device(remote,'A',cards:const [cafe])).service.enable(password);
      final b = await device(remote,'B');
      final downloaded = await b.service.download(password:password);
      expect(downloaded!.backup.cards.single.id,cafe.id);
      // The user cancels the restore: nothing is recorded, so the empty
      // wallet on this phone cannot be uploaded over the cloud copy.
      expect(b.service.enabled,isFalse);
      expect(await FlutterSecureStorage().read(key:CloudKeyStore.key),isNull);
      await expectLater(b.service.backupNow(),throwsStateError);
      expect(remote.puts,1);
    });

    test('changing the password on an outdated phone asks to resolve the conflict first',() async {
      final remote = FakeCloudRemote();
      final a = await device(remote,'A',cards:const [cafe]);
      await a.service.enable(password);
      final aState = a.prefs.getString(cloudStateKey)!;
      final aKeys = await FlutterSecureStorage().readAll();

      final b = await device(remote,'B',cards:const [mall]);
      await b.service.accept((await b.service.download(password:password))!);
      expect(await b.service.backupNow(),2);

      SharedPreferences.setMockInitialValues({cloudStateKey:aState});
      FlutterSecureStorage.setMockInitialValues(aKeys);
      final prefs = await SharedPreferences.getInstance();
      final service = CloudBackupService(remote:remote,prefs:prefs,deviceLabel:'A',
        snapshot:() async => AppBackup.snapshot(prefs,const [cafe]));
      await expectLater(service.changePassword('another sync password'),
        throwsA(isA<CloudBackupConflict>().having((e) => e.remoteRevision,'remote revision',2)));
      await expectLater(service.backupNow(),throwsA(isA<CloudBackupConflict>()));
      expect(remote.stored!.deviceLabel,'B');
      expect(remote.puts,2);
    });

    test('enabling when the account already has a backup is refused',() async {
      final remote = FakeCloudRemote();
      await (await device(remote,'A',cards:const [cafe])).service.enable(password);
      final b = await device(remote,'B',cards:const [mall]);
      await expectLater(b.service.enable(password),throwsA(isA<CloudBackupConflict>()));
      expect(b.service.enabled,isFalse);
      expect(remote.puts,1);
    });

    test('a phone without the key must unlock again',() async {
      final remote = FakeCloudRemote();
      final a = await device(remote,'A',cards:const [cafe]);
      await a.service.enable(password);
      FlutterSecureStorage.setMockInitialValues({});
      await expectLater(a.service.backupNow(),throwsA(isA<CloudBackupLocked>()));
      // The user unlocks again and keeps this phone's data.
      await a.service.accept((await a.service.download(password:password))!);
      expect(await a.service.backupNow(),2);
    });

    test('deleting cloud data removes the cloud copy but not local data',() async {
      final remote = FakeCloudRemote();
      final a = await device(remote,'A',prefs:{'favorites':<String>['family']},cards:const [cafe]);
      await a.service.enable(password);
      await a.service.deleteCloudData();
      expect(remote.stored,isNull);
      expect(a.service.enabled,isFalse);
      expect(await FlutterSecureStorage().read(key:CloudKeyStore.key),isNull);
      expect((await a.wallet.read()).single.id,cafe.id);
      expect(a.prefs.getStringList('favorites'),['family']);
      expect(await a.service.download(password:password),isNull);
    });

    test('download needs exactly one of password and recovery code',() async {
      final a = await device(FakeCloudRemote(),'A');
      expect(() => a.service.download(),throwsArgumentError);
      expect(() => a.service.download(password:password,code:RecoveryCode.generate()),throwsArgumentError);
    });
  });
}
