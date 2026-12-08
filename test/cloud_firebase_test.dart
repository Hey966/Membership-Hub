import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/app_backup.dart';
import 'package:membership_hub/cloud_backup.dart';
import 'package:membership_hub/cloud_firebase.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_firebase_server.dart';

const config = CloudConfig(projectId:'membership-hub-test',apiKey:'test-api-key',googleServerClientId:'web-client');
const cafe = WalletCard(id:'0123456789abcdef0123456789abcdef',name:'晨光咖啡 會員卡',format:'Code128',data:'CAFE-SECRET-0042');

Uint8List blob(int length,[int seed = 7]) =>
  Uint8List.fromList(List.generate(length,(i) => (i * 31 + seed) & 255));

Future<({FirebaseAccount account,FirestoreCloudRemote remote})> signedIn(FakeFirebaseServer server,
    {String token = 'google-token-a',DateTime Function()? clock}) async {
  FlutterSecureStorage.setMockInitialValues({});
  final account = FirebaseAccount(config,client:server.client,clock:clock);
  await account.signInWithGoogle(token);
  return (account:account,remote:FirestoreCloudRemote(account,client:server.client,clock:clock));
}

void main() {
  late FakeFirebaseServer server;
  setUp(() {
    server = FakeFirebaseServer()
      ..validGoogleTokens['google-token-a'] = (uid:'user-a',email:'a@example.com')
      ..validGoogleTokens['google-token-b'] = (uid:'user-b',email:'b@example.com');
  });

  test('the build is unavailable until the keys are passed in',() {
    expect(CloudConfig.fromEnvironment.projectId,'membership-hub-f2062');
    expect(CloudConfig.fromEnvironment.configured,isFalse);
    expect(config.configured,isTrue);
  });

  test('iOS also needs a well-formed iOS client ID',() {
    expect(config.configuredFor(ios:false),isTrue);
    expect(config.configuredFor(ios:true),isFalse);
    CloudConfig ios(String id) => CloudConfig(projectId:'p',apiKey:'k',googleServerClientId:'w',googleIosClientId:id);
    expect(ios('123456789-abc123def.apps.googleusercontent.com').configuredFor(ios:true),isTrue);
    for (final bad in ['123456789-ABC.apps.googleusercontent.com','abc.apps.googleusercontent.com',
        'com.googleusercontent.apps.123456789-abc',' 123456789-abc.apps.googleusercontent.com']) {
      expect(ios(bad).configuredFor(ios:true),isFalse,reason:bad);
    }
    const missing = CloudConfig(projectId:'p',apiKey:'',googleServerClientId:'w',
      googleIosClientId:'123456789-abc.apps.googleusercontent.com');
    expect(missing.configuredFor(ios:true),isFalse);
    expect(CloudConfig.fromEnvironment.googleIosClientId,isEmpty);
  });

  group('account',() {
    test('Google sign-in keeps only the refresh token, in secure storage',() async {
      final s = await signedIn(server);
      expect(await s.account.currentUser(),(uid:'user-a',email:'a@example.com'));
      final stored = await FlutterSecureStorage().read(key:FirebaseAccount.sessionKey);
      expect(jsonDecode(stored!),{'uid':'user-a','refresh':isA<String>(),'email':'a@example.com'});
      expect(stored,isNot(contains('id-')));
      final request = server.requests.single;
      expect(request.url.toString(),startsWith('https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=test-api-key'));
      expect((jsonDecode(request.body) as Map)['postBody'],'id_token=google-token-a&providerId=google.com');
    });

    test('a refused Google token asks to sign in again',() async {
      FlutterSecureStorage.setMockInitialValues({});
      final account = FirebaseAccount(config,client:server.client);
      await expectLater(account.signInWithGoogle('forged'),throwsA(isA<CloudSignInRequired>()));
      expect(await account.currentUser(),isNull);
    });

    test('an expired ID token is renewed with the refresh token',() async {
      var now = DateTime.utc(2026,12,8,9);
      final s = await signedIn(server,clock:() => now);
      final first = await s.account.idToken();
      expect(await s.account.idToken(),first);
      now = now.add(const Duration(minutes:59,seconds:30));
      final renewed = await s.account.idToken();
      expect(renewed,isNot(first));
      expect(server.requests.last.url.host,'securetoken.googleapis.com');
    });

    test('a revoked session signs out',() async {
      final s = await signedIn(server);
      server.refreshTokens.clear();
      await expectLater(s.account.idToken(forceRefresh:true),throwsA(isA<CloudSignInRequired>()));
      expect(await s.account.currentUser(),isNull);
    });

    test('a renewal that returns after sign-out does not sign back in',() async {
      final s = await signedIn(server);
      final reply = Completer<void>();
      server.hold = (r) async {if (r.url.host == 'securetoken.googleapis.com') await reply.future;};
      final renewal = s.account.idToken(forceRefresh:true);
      await pumpEventQueue();
      await s.account.signOut();
      reply.complete();
      await expectLater(renewal,throwsA(isA<CloudSignInRequired>()));
      expect(await s.account.currentUser(),isNull);
      await expectLater(s.account.idToken(),throwsA(isA<CloudSignInRequired>()));
    });

    test('a renewal that returns after switching accounts keeps the new account',() async {
      final s = await signedIn(server);
      final reply = Completer<void>();
      server.hold = (r) async {if (r.url.host == 'securetoken.googleapis.com') await reply.future;};
      final renewal = s.account.idToken(forceRefresh:true);
      await pumpEventQueue();
      await s.account.signOut();
      await s.account.signInWithGoogle('google-token-b');
      server.refreshTokens.clear(); // A stale rejection must not sign user b out either.
      reply.complete();
      await expectLater(renewal,throwsA(isA<CloudSignInRequired>()));
      expect(await s.account.currentUser(),(uid:'user-b',email:'b@example.com'));
    });

    test('a sign-in that returns after sign-out is dropped',() async {
      FlutterSecureStorage.setMockInitialValues({});
      final account = FirebaseAccount(config,client:server.client);
      final reply = Completer<void>();
      server.hold = (r) async => reply.future;
      final signIn = account.signInWithGoogle('google-token-a');
      await pumpEventQueue();
      await account.signOut();
      reply.complete();
      await expectLater(signIn,throwsA(isA<CloudSignInRequired>()));
      expect(await account.currentUser(),isNull);
    });

    test('deleting the account ends the session',() async {
      final s = await signedIn(server);
      await s.account.deleteAccount();
      expect(server.deletedUsers,{'user-a'});
      expect(await s.account.currentUser(),isNull);
    });
  });

  group('Firestore',() {
    test('round trip in chunks below the document limit',() async {
      final s = await signedIn(server,clock:() => DateTime.utc(2026,12,8,9));
      expect(await s.remote.fetch(),isNull);
      final bytes = blob(FirestoreCloudRemote.chunkBytes * 2 + 123);
      final revision = await s.remote.put(bytes,expectedRevision:null,deviceLabel:'Pixel 9');
      expect(revision,DateTime.utc(2026,12,8,9).millisecondsSinceEpoch);
      final meta = server.docs['projects/membership-hub-test/databases/(default)/documents/backups/user-a']!;
      expect(meta.fields['chunks'],{'integerValue':'3'});
      expect(meta.fields['updatedAt'],contains('timestampValue'));
      expect(server.docs.keys.where((k) => k.contains('/chunks/')),hasLength(3));
      for (final d in server.docs.values) {
        final data = d.fields['data'];
        if (data != null) expect(base64Decode((data as Map)['bytesValue'] as String).length,lessThanOrEqualTo(900000));
      }
      final got = (await s.remote.fetch())!;
      expect(got.bytes,bytes);
      expect(got.revision,revision);
      expect(got.deviceLabel,'Pixel 9');
    });

    test('a smaller upload removes the chunks it no longer needs',() async {
      final s = await signedIn(server);
      final r1 = await s.remote.put(blob(FirestoreCloudRemote.chunkBytes * 3),expectedRevision:null,deviceLabel:'A');
      final r2 = await s.remote.put(blob(10),expectedRevision:r1,deviceLabel:'A');
      expect(r2,r1 + 1);
      expect(server.docs.keys.where((k) => k.contains('/chunks/')),hasLength(1));
      expect((await s.remote.fetch())!.bytes,blob(10));
    });

    test('an outdated revision is a conflict and changes nothing',() async {
      final s = await signedIn(server);
      final r1 = await s.remote.put(blob(10),expectedRevision:null,deviceLabel:'A');
      await s.remote.put(blob(20),expectedRevision:r1,deviceLabel:'B');
      await expectLater(s.remote.put(blob(30),expectedRevision:r1,deviceLabel:'A'),
        throwsA(isA<CloudBackupConflict>().having((e) => e.remoteRevision,'remote',r1 + 1)));
      await expectLater(s.remote.put(blob(30),expectedRevision:null,deviceLabel:'A'),throwsA(isA<CloudBackupConflict>()));
      expect((await s.remote.fetch())!.bytes,blob(20));
    });

    test('a commit that loses a race is a conflict, not a partial write',() async {
      final s = await signedIn(server);
      final r1 = await s.remote.put(blob(10),expectedRevision:null,deviceLabel:'A');
      final snapshot = Map.of(server.docs);
      server.beforeNextCommit = () {
        // Another phone commits after this one read revision r1.
        final meta = snapshot.keys.firstWhere((k) => k.endsWith('/backups/user-a'));
        server.docs[meta] = (fields:{...snapshot[meta]!.fields,'revision':{'integerValue':'${r1 + 1}'}},updateTime:'other');
      };
      await expectLater(s.remote.put(blob(40),expectedRevision:r1,deviceLabel:'A'),
        throwsA(isA<CloudBackupConflict>().having((e) => e.remoteRevision,'remote',r1 + 1)));
      final chunk = server.docs.entries.firstWhere((e) => e.key.endsWith('/chunks/0')).value;
      expect(base64Decode((chunk.fields['data'] as Map)['bytesValue'] as String),blob(10));
    });

    test('mixed or missing chunks are rejected',() async {
      final s = await signedIn(server);
      final r1 = await s.remote.put(blob(FirestoreCloudRemote.chunkBytes + 5),expectedRevision:null,deviceLabel:'A');
      final key = server.docs.keys.firstWhere((k) => k.endsWith('/chunks/1'));
      server.docs[key] = (fields:{...server.docs[key]!.fields,'revision':{'integerValue':'${r1 - 1}'}},updateTime:'x');
      await expectLater(s.remote.fetch(),throwsFormatException);
      server.docs.remove(key);
      await expectLater(s.remote.fetch(),throwsFormatException);
    });

    test('an expired ID token is renewed once and the request repeated',() async {
      final s = await signedIn(server);
      await s.remote.put(blob(10),expectedRevision:null,deviceLabel:'A');
      server.expireIdTokens();
      expect((await s.remote.fetch())!.bytes,blob(10));
    });

    test('each user reaches only their own backup',() async {
      final a = await signedIn(server);
      await a.remote.put(blob(10),expectedRevision:null,deviceLabel:'A');
      final b = await signedIn(server,token:'google-token-b');
      expect(await b.remote.fetch(),isNull);
      expect(server.requests.last.body,isNot(contains('user-a')));
    });

    test('delete removes the metadata and every chunk',() async {
      final s = await signedIn(server);
      await s.remote.put(blob(FirestoreCloudRemote.chunkBytes * 2),expectedRevision:null,deviceLabel:'A');
      await s.remote.delete();
      expect(server.docs,isEmpty);
      expect(await s.remote.fetch(),isNull);
    });

    test('signed out, nothing is sent to Firestore',() async {
      FlutterSecureStorage.setMockInitialValues({});
      final remote = FirestoreCloudRemote(FirebaseAccount(config,client:server.client),client:server.client);
      await expectLater(remote.fetch(),throwsA(isA<CloudSignInRequired>()));
      expect(server.requests,isEmpty);
    });
  });

  test('the backup service works end to end over the REST backend',() async {
    SharedPreferences.setMockInitialValues({'favorites':<String>['family']});
    final s = await signedIn(server);
    final prefs = await SharedPreferences.getInstance();
    final service = CloudBackupService(remote:s.remote,prefs:prefs,deviceLabel:'Pixel 9',
      snapshot:() async => AppBackup.snapshot(prefs,const [cafe]));
    final code = await service.enable('correct horse battery');
    expect(await service.backupNow(),greaterThan(1));
    for (final d in server.docs.values) {
      expect(jsonEncode(d.fields),isNot(contains('CAFE')));
    }
    final download = await service.download(code:RecoveryCode.parse(code.text));
    expect(download!.backup.cards.single.data,'CAFE-SECRET-0042');
    await service.deleteCloudData();
    await s.account.deleteAccount();
    expect(server.docs,isEmpty);
  });
}
