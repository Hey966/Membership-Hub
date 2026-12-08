// Phase 1 cloud backup: the full backup is encrypted on the device and only the
// ciphertext is uploaded. Nothing here talks to a server; the backend plugs in
// through [CloudBackupRemote]. See docs/cloud-sync-design.md.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_backup.dart';
import 'wallet_data.dart';

const cloudBackupFormat = 'membership-hub-cloud-v1';
const cloudStateKey = 'cloud_backup_state_v1';

List<int> _random(int length) {
  final r = Random.secure();
  return List.generate(length,(_) => r.nextInt(256));
}

bool _sameBytes(List<int> a,List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// A one-time code the user writes down. It unlocks the cloud backup when the
/// sync password is forgotten. 120 random bits in Crockford base32 plus a
/// 20-bit checksum that catches typing mistakes: 28 characters in 7 groups.
class RecoveryCode {
  RecoveryCode._(this.bytes);
  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const _secretBytes = 15;
  final List<int> bytes;

  factory RecoveryCode.generate() => RecoveryCode._(_random(_secretBytes));

  static String _encode(List<int> data,int chars) {
    var value = BigInt.zero;
    for (final b in data) {
      value = (value << 8) | BigInt.from(b);
    }
    final shift = data.length * 8 - chars * 5;
    if (shift > 0) value >>= shift;
    if (shift < 0) value <<= -shift;
    final out = List.filled(chars,'0');
    for (var i = chars - 1; i >= 0; i--) {
      out[i] = _alphabet[(value & BigInt.from(31)).toInt()];
      value >>= 5;
    }
    return out.join();
  }

  static String _checksum(List<int> secret) =>
    _encode(hash.sha256.convert([...utf8.encode(cloudBackupFormat),...secret]).bytes.sublist(0,3),4);

  /// Groups of four separated by dashes, e.g. `7K2M-...`.
  String get text {
    final raw = _encode(bytes,24) + _checksum(bytes);
    return [for (var i = 0; i < raw.length; i += 4) raw.substring(i,i + 4)].join('-');
  }

  /// Accepts lower case, spaces and dashes, and the letters people confuse
  /// with digits (O for 0, I and L for 1). Throws [FormatException] when the
  /// length or checksum is wrong.
  factory RecoveryCode.parse(String input) {
    final cleaned = input.toUpperCase().replaceAll(RegExp(r'[\s-]'),'')
      .replaceAll('O','0').replaceAll(RegExp('[IL]'),'1');
    if (cleaned.length != 28 || cleaned.split('').any((c) => !_alphabet.contains(c))) {
      throw const FormatException('recovery code');
    }
    var value = BigInt.zero;
    for (final c in cleaned.substring(0,24).split('')) {
      value = (value << 5) | BigInt.from(_alphabet.indexOf(c));
    }
    final secret = List<int>.filled(_secretBytes,0);
    for (var i = _secretBytes - 1; i >= 0; i--) {
      secret[i] = (value & BigInt.from(255)).toInt();
      value >>= 8;
    }
    if (_checksum(secret) != cleaned.substring(24)) throw const FormatException('recovery code');
    return RecoveryCode._(secret);
  }
}

class CloudBackupLocked implements Exception {
  const CloudBackupLocked();
}

/// The uploaded document. A random data key encrypts the backup; the data key
/// is stored twice, wrapped by the sync password and by the recovery code.
/// The server sees only ciphertext.
class CloudEnvelope {
  CloudEnvelope._(this.keyId,this.passwordSlot,this.recoverySlot,this.data);
  static const rounds = BackupEncryption.rounds;
  static final _cipher = AesGcm.with256bits();
  static final _pbkdf2 = Pbkdf2(macAlgorithm:Hmac.sha256(),iterations:rounds,bits:256);
  static final _hkdf = Hkdf(hmac:Hmac.sha256(),outputLength:32);

  final List<int> keyId;
  final Map<String,String> passwordSlot,recoverySlot,data;

  static void _password(String password) {
    if (password.length < 12 || password.length > 128) throw const FormatException('password');
  }

  static Future<SecretKey> _passwordKey(String password,List<int> salt) {
    _password(password);
    return _pbkdf2.deriveKeyFromPassword(password:password,nonce:salt);
  }

  static Future<SecretKey> _recoveryKey(RecoveryCode code,List<int> salt) =>
    _hkdf.deriveKey(secretKey:SecretKey(code.bytes),nonce:salt,info:utf8.encode('$cloudBackupFormat recovery'));

  static Future<Map<String,String>> _seal(List<int> plain,SecretKey key,String aad,{List<int>? salt}) async {
    final box = await _cipher.encrypt(plain,secretKey:key,nonce:_random(12),aad:utf8.encode(aad));
    return {
      if (salt != null) 'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  static List<int> _field(Map<String,String> slot,String name,int max,{int? exact}) {
    final s = slot[name];
    if (s == null || s.length > (max + 2) ~/ 3 * 4) throw const FormatException('field');
    final b = base64Decode(s);
    if (b.length > max || (exact != null && b.length != exact)) throw const FormatException('field');
    return b;
  }

  static Future<List<int>> _open(Map<String,String> slot,SecretKey key,String aad,int max) async {
    try {
      return await _cipher.decrypt(SecretBox(_field(slot,'ciphertext',max),
        nonce:_field(slot,'nonce',12,exact:12),mac:Mac(_field(slot,'mac',16,exact:16))),
        secretKey:key,aad:utf8.encode(aad));
    } on SecretBoxAuthenticationError {
      throw const CloudBackupLocked();
    }
  }

  String _aad(String part) => '$cloudBackupFormat $part ${base64Encode(keyId)}';

  /// Creates a new data key and both wrapped copies.
  static Future<({CloudEnvelope envelope,SecretKey dataKey,RecoveryCode code})> create(
      String password,AppBackup backup) async {
    _password(password);
    final code = RecoveryCode.generate();
    final raw = _random(32);
    final dataKey = SecretKey(raw);
    final keyId = _random(16);
    final shell = CloudEnvelope._(keyId,const {},const {},const {});
    final passwordSalt = _random(16), recoverySalt = _random(16);
    final envelope = CloudEnvelope._(keyId,
      await _seal(raw,await _passwordKey(password,passwordSalt),shell._aad('password'),salt:passwordSalt),
      await _seal(raw,await _recoveryKey(code,recoverySalt),shell._aad('recovery'),salt:recoverySalt),
      const {});
    return (envelope:await envelope.withBackup(dataKey,backup),dataKey:dataKey,code:code);
  }

  /// The same key slots with a newly encrypted backup.
  Future<CloudEnvelope> withBackup(SecretKey dataKey,AppBackup backup) async {
    final plain = utf8.encode(backup.encodePayload());
    if (plain.length > appBackupMaxBytes * 3 ~/ 4) throw const FormatException('size');
    return CloudEnvelope._(keyId,passwordSlot,recoverySlot,await _seal(plain,dataKey,_aad('data')));
  }

  Future<SecretKey> _unwrap(Map<String,String> slot,SecretKey key,String part) async {
    final raw = await _open(slot,key,_aad(part),32);
    if (raw.length != 32) throw const FormatException('data key');
    return SecretKey(raw);
  }

  Future<SecretKey> unlockWithPassword(String password) async =>
    _unwrap(passwordSlot,await _passwordKey(password,_field(passwordSlot,'salt',16,exact:16)),'password');

  Future<SecretKey> unlockWithRecoveryCode(RecoveryCode code) async =>
    _unwrap(recoverySlot,await _recoveryKey(code,_field(recoverySlot,'salt',16,exact:16)),'recovery');

  /// Rewraps the data key under a new sync password. The recovery code and the
  /// backup stay valid. Checks first that [dataKey] opens this backup.
  Future<CloudEnvelope> withNewPassword(SecretKey dataKey,String password) async {
    await open(dataKey);
    final salt = _random(16);
    return CloudEnvelope._(keyId,
      await _seal(await dataKey.extractBytes(),await _passwordKey(password,salt),_aad('password'),salt:salt),
      recoverySlot,data);
  }

  Future<AppBackup> open(SecretKey dataKey) async =>
    AppBackup.decodePayload(utf8.decode(await _open(data,dataKey,_aad('data'),appBackupMaxBytes)));

  Map<String,Object> _json({required bool withData}) => {
    'format': cloudBackupFormat,'rounds': rounds,'key': base64Encode(keyId),
    'password': passwordSlot,'recovery': recoverySlot,if (withData) 'data': data,
  };

  Uint8List encode() {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(_json(withData:true))));
    if (bytes.length > appBackupMaxBytes) throw const FormatException('size');
    return bytes;
  }

  /// The key slots without the backup, small enough to keep in preferences.
  String encodeKeys() => jsonEncode(_json(withData:false));

  static CloudEnvelope decodeKeys(String raw) => _fromJson(jsonDecode(raw),withData:false);

  static CloudEnvelope decode(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > appBackupMaxBytes) throw const FormatException('size');
    return _fromJson(jsonDecode(utf8.decode(bytes)),withData:true);
  }

  static CloudEnvelope _fromJson(Object? j,{required bool withData}) {
    if (j is! Map || j.length != (withData ? 6 : 5) || j['format'] != cloudBackupFormat || j['rounds'] != rounds) {
      throw const FormatException('format');
    }
    Map<String,String> slot(String name,{required bool salt}) {
      final v = j[name];
      final keys = {if (salt) 'salt','nonce','ciphertext','mac'};
      if (v is! Map || v.length != keys.length || !keys.every((k) => v[k] is String)) {
        throw const FormatException('slot');
      }
      return Map<String,String>.unmodifiable(v.cast<String,String>());
    }
    final key = j['key'];
    if (key is! String || key.length > 24) throw const FormatException('key');
    final keyId = base64Decode(key);
    if (keyId.length != 16) throw const FormatException('key');
    return CloudEnvelope._(keyId,slot('password',salt:true),slot('recovery',salt:true),
      withData ? slot('data',salt:false) : const {});
  }
}

/// What the server keeps for one user.
typedef RemoteBackup = ({Uint8List bytes,int revision,DateTime updatedAt,String deviceLabel});

/// A decrypted cloud backup that is not applied yet. See
/// [CloudBackupService.download].
class CloudDownload {
  CloudDownload._(this.backup,this.remote,this._envelope,this._dataKey);
  final AppBackup backup;
  final RemoteBackup remote;
  final CloudEnvelope _envelope;
  final SecretKey _dataKey;
}

/// Another device uploaded since this one last saw the backup.
class CloudBackupConflict implements Exception {
  const CloudBackupConflict(this.remoteRevision);
  final int remoteRevision;
}

/// The backend (Firebase in phase 1). [put] must be atomic: it stores the blob
/// only if the current revision equals [expectedRevision] (null: nothing
/// stored yet), otherwise it throws [CloudBackupConflict].
abstract interface class CloudBackupRemote {
  Future<RemoteBackup?> fetch();
  Future<int> put(Uint8List bytes,{required int? expectedRevision,required String deviceLabel});
  Future<void> delete();
}

/// The data key and slots this device keeps so it can back up without asking
/// for the password. The key lives in secure storage like the wallet.
class CloudKeyStore {
  CloudKeyStore([this.storage = WalletStore.storage]);
  final FlutterSecureStorage storage;
  static const key = 'membership_cloud_key_v1';

  Future<SecretKey?> read(List<int> keyId) async {
    final raw = await storage.read(key:key);
    if (raw == null) return null;
    final j = jsonDecode(raw);
    if (j is! Map || j['id'] is! String || j['key'] is! String) throw const FormatException('cloud key');
    if (!_sameBytes(base64Decode(j['id'] as String),keyId)) return null;
    final bytes = base64Decode(j['key'] as String);
    if (bytes.length != 32) throw const FormatException('cloud key');
    return SecretKey(bytes);
  }

  Future<void> write(List<int> keyId,SecretKey dataKey) async => storage.write(key:key,value:jsonEncode({
    'id': base64Encode(keyId),'key': base64Encode(await dataKey.extractBytes()),
  }));

  Future<void> clear() => storage.delete(key:key);
}

/// Local, non-secret state: the last revision this device uploaded or
/// restored, and the key slots (wrapped keys only) to reuse on upload.
class CloudBackupState {
  const CloudBackupState(this.revision,this.envelope);
  final int revision;
  final CloudEnvelope envelope;

  static CloudBackupState? read(SharedPreferences prefs) {
    final raw = prefs.getString(cloudStateKey);
    if (raw == null) return null;
    final j = jsonDecode(raw);
    if (j is! Map || j['revision'] is! int || j['keys'] is! String) throw const FormatException('cloud state');
    return CloudBackupState(j['revision'] as int,CloudEnvelope.decodeKeys(j['keys'] as String));
  }

  Future<void> write(SharedPreferences prefs) async {
    if (!await prefs.setString(cloudStateKey,jsonEncode({'revision':revision,'keys':envelope.encodeKeys()}))) {
      throw StateError('cloud state');
    }
  }
}

/// The phase 1 flows. The UI supplies the current data with [snapshot] and
/// applies a downloaded backup with restoreAppBackup.
class CloudBackupService {
  CloudBackupService({required this.remote,required this.prefs,required this.snapshot,
    required this.deviceLabel,CloudKeyStore? keys}) : keys = keys ?? CloudKeyStore();
  final CloudBackupRemote remote;
  final SharedPreferences prefs;
  final Future<AppBackup> Function() snapshot;
  final String deviceLabel;
  final CloudKeyStore keys;

  bool get enabled => prefs.containsKey(cloudStateKey);

  Future<void> _remember(int revision,CloudEnvelope envelope,SecretKey dataKey) async {
    await keys.write(envelope.keyId,dataKey);
    await CloudBackupState(revision,envelope).write(prefs);
  }

  /// First upload from this account. Returns the recovery code to show once.
  /// Throws [CloudBackupConflict] when the account already has a backup: the
  /// user restores it (or overwrites it) instead.
  Future<RecoveryCode> enable(String password) async {
    final created = await CloudEnvelope.create(password,await snapshot());
    final revision = await remote.put(created.envelope.encode(),expectedRevision:null,deviceLabel:deviceLabel);
    await _remember(revision,created.envelope,created.dataKey);
    return created.code;
  }

  Future<({CloudBackupState state,SecretKey dataKey})> _unlocked() async {
    final state = CloudBackupState.read(prefs);
    if (state == null) throw StateError('cloud backup is off');
    final dataKey = await keys.read(state.envelope.keyId);
    if (dataKey == null) throw const CloudBackupLocked();
    return (state:state,dataKey:dataKey);
  }

  /// Uploads the current data with the stored key. Throws
  /// [CloudBackupConflict] when another device uploaded (or deleted the cloud
  /// copy) since this device last saw it, and [CloudBackupLocked] when this
  /// device no longer holds the key.
  Future<int> backupNow() async {
    final (:state,:dataKey) = await _unlocked();
    final envelope = await state.envelope.withBackup(dataKey,await snapshot());
    final revision = await remote.put(envelope.encode(),expectedRevision:state.revision,deviceLabel:deviceLabel);
    await CloudBackupState(revision,envelope).write(prefs);
    return revision;
  }

  /// After a conflict the user chose to replace the cloud copy with this
  /// device's data. A password changed on another device is kept when the
  /// data key is the same. Throws [CloudBackupConflict] again if yet another
  /// upload happens in between.
  Future<int> overwrite() async {
    final (:state,:dataKey) = await _unlocked();
    final found = await remote.fetch();
    var slots = state.envelope;
    if (found != null) {
      try {
        final current = CloudEnvelope.decode(found.bytes);
        if (_sameBytes(current.keyId,slots.keyId)) slots = current;
      } on FormatException {
        // An unreadable cloud copy is replaced with this device's key slots.
      }
    }
    final envelope = await slots.withBackup(dataKey,await snapshot());
    final revision = await remote.put(envelope.encode(),expectedRevision:found?.revision,deviceLabel:deviceLabel);
    await CloudBackupState(revision,envelope).write(prefs);
    return revision;
  }

  /// Downloads and decrypts the backup with the sync password or the recovery
  /// code (exactly one). Nothing is recorded yet: the caller shows a summary,
  /// applies it with restoreAppBackup and only then calls [accept]. If the user
  /// cancels or the restore fails, the device stays as it was, so a later
  /// upload cannot replace the cloud copy with data that was never restored.
  Future<CloudDownload?> download({String? password,RecoveryCode? code}) async {
    if ((password == null) == (code == null)) throw ArgumentError('password or recovery code');
    final found = await remote.fetch();
    if (found == null) return null;
    final envelope = CloudEnvelope.decode(found.bytes);
    final dataKey = password != null
      ? await envelope.unlockWithPassword(password)
      : await envelope.unlockWithRecoveryCode(code!);
    return CloudDownload._(await envelope.open(dataKey),found,envelope,dataKey);
  }

  /// Records a download as this device's synced state. Call it after the
  /// backup was applied, or when the user explicitly chose to keep this
  /// device's data (the next [backupNow] then replaces the cloud copy).
  Future<void> accept(CloudDownload download) =>
    _remember(download.remote.revision,download._envelope,download._dataKey);

  /// After unlocking with the recovery code, sets a new sync password. Other
  /// devices keep working because the data key does not change.
  Future<int> changePassword(String password) async {
    final (:state,:dataKey) = await _unlocked();
    final found = await remote.fetch();
    if (found == null) throw const CloudBackupConflict(0);
    // Changing the password must not mark newer cloud data as synced here.
    if (found.revision != state.revision) throw CloudBackupConflict(found.revision);
    final current = CloudEnvelope.decode(found.bytes);
    if (!_sameBytes(current.keyId,state.envelope.keyId)) throw const CloudBackupLocked();
    final envelope = await current.withNewPassword(dataKey,password);
    final revision = await remote.put(envelope.encode(),expectedRevision:found.revision,deviceLabel:deviceLabel);
    await CloudBackupState(revision,envelope).write(prefs);
    return revision;
  }

  /// Turns cloud backup off on this device only.
  Future<void> forget() async {
    await keys.clear();
    if (!await prefs.remove(cloudStateKey)) throw StateError('cloud state');
  }

  /// Deletes the cloud copy, then forgets it here. Local data is untouched.
  Future<void> deleteCloudData() async {
    await remote.delete();
    await forget();
  }
}
