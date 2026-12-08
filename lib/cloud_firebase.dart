// Firebase backend for the phase 1 cloud backup, over the public REST APIs:
// Firebase Authentication (Identity Toolkit) for the account and Cloud
// Firestore for one encrypted document per user. Using HTTP instead of the
// Firebase SDKs keeps the native footprint small and makes every request
// testable. Security rules: backend/firebase/firestore.rules.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'app_backup.dart' show appBackupMaxBytes;
import 'cloud_backup.dart';
import 'wallet_data.dart' show WalletStore;

/// Build settings. The project ID is public; the web API key and the OAuth
/// web client ID are passed with --dart-define when the Android app is
/// registered. Without them the cloud backup stays unavailable.
class CloudConfig {
  const CloudConfig({required this.projectId,required this.apiKey,required this.googleServerClientId,
    this.googleIosClientId = ''});
  final String projectId,apiKey,googleServerClientId;
  /// The iOS OAuth client. tools/prepare.sh writes its URL scheme into
  /// Info.plist from the same GOOGLE_IOS_CLIENT_ID value.
  final String googleIosClientId;

  static const fromEnvironment = CloudConfig(
    projectId:String.fromEnvironment('FIREBASE_PROJECT_ID',defaultValue:'membership-hub-f2062'),
    apiKey:String.fromEnvironment('FIREBASE_API_KEY'),
    googleServerClientId:String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
    googleIosClientId:String.fromEnvironment('GOOGLE_IOS_CLIENT_ID'),
  );

  static final _googleClient = RegExp(r'^[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com$');

  bool get configured => projectId.isNotEmpty && apiKey.isNotEmpty && googleServerClientId.isNotEmpty;

  /// Google Sign-In on iOS stops the app when the client ID or its URL scheme
  /// is missing, so iOS needs a well-formed iOS client as well.
  bool configuredFor({required bool ios}) => configured && (!ios || _googleClient.hasMatch(googleIosClientId));
}

/// The signed-in account is gone or the sign-in was refused: sign in again.
class CloudSignInRequired implements Exception {
  const CloudSignInRequired();
}

/// The service could not be reached or answered unexpectedly. Nothing is
/// known to have changed; the user can retry.
class CloudUnavailable implements Exception {
  const CloudUnavailable(this.reason);
  final String reason;
  @override String toString() => 'CloudUnavailable($reason)';
}

typedef CloudUser = ({String uid,String? email});

/// Firebase Authentication over REST. The refresh token is kept in secure
/// storage; the short-lived ID token only in memory.
class FirebaseAccount {
  FirebaseAccount(this.config,{http.Client? client,FlutterSecureStorage? storage,DateTime Function()? clock})
    : _client = client,_storage = storage ?? WalletStore.storage,_clock = clock ?? DateTime.now;
  final CloudConfig config;
  final http.Client? _client;
  final FlutterSecureStorage _storage;
  final DateTime Function() _clock;
  static const sessionKey = 'membership_cloud_session_v1';
  static const _timeout = Duration(seconds:20);

  String? _idToken;
  DateTime? _expires;
  // Bumped by every sign-in and sign-out. A token request that started under
  // an older session must not write its result back.
  int _generation = 0;

  Future<http.Response> _post(Uri uri,{Map<String,String>? headers,Object? body}) async {
    try {
      final client = _client;
      return await (client == null ? http.post(uri,headers:headers,body:body) : client.post(uri,headers:headers,body:body))
        .timeout(_timeout);
    } on TimeoutException {
      throw const CloudUnavailable('timeout');
    } on http.ClientException {
      throw const CloudUnavailable('network');
    }
  }

  Map<String,dynamic> _json(http.Response res) {
    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is Map<String,dynamic>) return j;
    } on FormatException {
      // Fall through.
    }
    throw CloudUnavailable('response ${res.statusCode}');
  }

  Future<CloudUser?> currentUser() async {
    final raw = await _storage.read(key:sessionKey);
    if (raw == null) return null;
    final j = jsonDecode(raw);
    if (j is! Map || j['uid'] is! String || j['refresh'] is! String) throw const FormatException('cloud session');
    return (uid:j['uid'] as String,email:j['email'] as String?);
  }

  Future<void> _save(String uid,String refresh,String? email) =>
    _storage.write(key:sessionKey,value:jsonEncode({'uid':uid,'refresh':refresh,if (email != null) 'email':email}));

  void _remember(String idToken,Object? expiresIn) {
    _idToken = idToken;
    final seconds = int.tryParse('$expiresIn') ?? 3600;
    // Renew a minute early so a request never carries an expired token.
    _expires = _clock().add(Duration(seconds:seconds - 60));
  }

  /// Exchanges a Google ID token for a Firebase session.
  Future<CloudUser> signInWithGoogle(String googleIdToken) async {
    final generation = ++_generation;
    final res = await _post(
      Uri.https('identitytoolkit.googleapis.com','/v1/accounts:signInWithIdp',{'key':config.apiKey}),
      headers:{'Content-Type':'application/json'},
      body:jsonEncode({
        'postBody':'id_token=${Uri.encodeQueryComponent(googleIdToken)}&providerId=google.com',
        'requestUri':'http://localhost','returnSecureToken':true,'returnIdpCredential':false,
      }),
    );
    if (res.statusCode == 400) throw const CloudSignInRequired();
    if (res.statusCode != 200) throw CloudUnavailable('sign in ${res.statusCode}');
    final j = _json(res);
    final uid = j['localId'], idToken = j['idToken'], refresh = j['refreshToken'];
    if (uid is! String || uid.isEmpty || idToken is! String || refresh is! String) {
      throw const CloudUnavailable('sign in response');
    }
    final email = j['email'] is String ? j['email'] as String : null;
    // Signed out, or signed in again, while this request was running.
    if (generation != _generation) throw const CloudSignInRequired();
    await _save(uid,refresh,email);
    _remember(idToken,j['expiresIn']);
    return (uid:uid,email:email);
  }

  /// A valid ID token, renewed with the stored refresh token when needed.
  Future<String> idToken({bool forceRefresh = false}) async {
    final token = _idToken, expires = _expires;
    if (!forceRefresh && token != null && expires != null && _clock().isBefore(expires)) return token;
    final generation = _generation;
    final raw = await _storage.read(key:sessionKey);
    if (raw == null) throw const CloudSignInRequired();
    final session = jsonDecode(raw) as Map;
    final res = await _post(
      Uri.https('securetoken.googleapis.com','/v1/token',{'key':config.apiKey}),
      headers:{'Content-Type':'application/x-www-form-urlencoded'},
      body:{'grant_type':'refresh_token','refresh_token':session['refresh'] as String},
    );
    // The session changed while the request ran: leave the new one alone.
    if (!await _current(generation,raw)) throw const CloudSignInRequired();
    if (res.statusCode == 400 || res.statusCode == 401 || res.statusCode == 403) {
      // Revoked, disabled or deleted account.
      await signOut();
      throw const CloudSignInRequired();
    }
    if (res.statusCode != 200) throw CloudUnavailable('token ${res.statusCode}');
    final j = _json(res);
    final idToken = j['id_token'], refresh = j['refresh_token'], uid = j['user_id'];
    if (idToken is! String || refresh is! String || uid != session['uid']) throw const CloudUnavailable('token response');
    if (!await _current(generation,raw)) throw const CloudSignInRequired();
    await _save(uid as String,refresh,session['email'] as String?);
    _remember(idToken,j['expires_in']);
    return idToken;
  }

  /// Whether the stored session is still the one a request started from.
  /// Another FirebaseAccount on the same storage may have replaced it too.
  Future<bool> _current(int generation,String raw) async =>
    generation == _generation && await _storage.read(key:sessionKey) == raw;

  /// Forgets the session on this device only.
  Future<void> signOut() async {
    _generation++;
    _idToken = null;
    _expires = null;
    await _storage.delete(key:sessionKey);
  }

  /// Deletes the Firebase account. Delete the user's data first: afterwards
  /// the rules no longer let anyone reach it.
  Future<void> deleteAccount() async {
    final res = await _post(
      Uri.https('identitytoolkit.googleapis.com','/v1/accounts:delete',{'key':config.apiKey}),
      headers:{'Content-Type':'application/json'},
      body:jsonEncode({'idToken':await idToken()}),
    );
    if (res.statusCode == 400) throw const CloudSignInRequired();
    if (res.statusCode != 200) throw CloudUnavailable('delete account ${res.statusCode}');
    await signOut();
  }
}

/// One encrypted backup per user in Cloud Firestore:
/// `backups/{uid}` holds the revision and `backups/{uid}/chunks/{0..4}` the
/// ciphertext in pieces below the 1 MiB document limit. Every upload is a
/// single atomic commit guarded by the metadata's update time, so two devices
/// cannot both win.
class FirestoreCloudRemote implements CloudBackupRemote {
  FirestoreCloudRemote(this.account,{http.Client? client,DateTime Function()? clock})
    : _client = client,_clock = clock ?? DateTime.now;
  final FirebaseAccount account;
  final http.Client? _client;
  final DateTime Function() _clock;
  static const chunkBytes = 900000;
  static const maxChunks = (appBackupMaxBytes + chunkBytes - 1) ~/ chunkBytes;
  static const _timeout = Duration(seconds:30);

  String get _root => 'projects/${account.config.projectId}/databases/(default)/documents';

  Future<String> _uid() async {
    final user = await account.currentUser();
    if (user == null) throw const CloudSignInRequired();
    return user.uid;
  }

  String _meta(String uid) => '$_root/backups/$uid';
  String _chunk(String uid,int i) => '$_root/backups/$uid/chunks/$i';

  Future<http.Response> _call(String method,Map<String,Object?> body) async {
    for (var attempt = 0; ; attempt++) {
      final token = await account.idToken(forceRefresh:attempt > 0);
      final uri = Uri.https('firestore.googleapis.com','/v1/$_root:$method');
      final headers = {'Authorization':'Bearer $token','Content-Type':'application/json'};
      final http.Response res;
      try {
        final client = _client;
        res = await (client == null
          ? http.post(uri,headers:headers,body:jsonEncode(body))
          : client.post(uri,headers:headers,body:jsonEncode(body))).timeout(_timeout);
      } on TimeoutException {
        throw const CloudUnavailable('timeout');
      } on http.ClientException {
        throw const CloudUnavailable('network');
      }
      if (res.statusCode == 401 && attempt == 0) continue;
      if (res.statusCode == 401) throw const CloudSignInRequired();
      return res;
    }
  }

  static String _status(http.Response res) {
    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      final error = (j is List ? (j.isEmpty ? null : j.first) : j);
      if (error is Map && error['error'] is Map) return '${(error['error'] as Map)['status']}';
    } on FormatException {
      // Fall through.
    }
    return '';
  }

  /// Reads the metadata and every chunk in one consistent snapshot.
  Future<({Map<String,dynamic> fields,String updateTime,List<Map<String,dynamic>?> chunks})?> _read(String uid) async {
    final names = [_meta(uid),for (var i = 0; i < maxChunks; i++) _chunk(uid,i)];
    final res = await _call('batchGet',{'documents':names});
    if (res.statusCode == 403) throw const CloudSignInRequired();
    if (res.statusCode != 200) throw CloudUnavailable('read ${res.statusCode}');
    final found = <String,Map<String,dynamic>>{};
    final List results;
    try {
      results = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    } on Object {
      throw const CloudUnavailable('read response');
    }
    for (final r in results) {
      if (r is Map && r['found'] is Map) {
        final doc = (r['found'] as Map).cast<String,dynamic>();
        found['${_suffix(doc['name'])}'] = doc;
      }
    }
    final meta = found[_suffix(names.first)];
    if (meta == null) return null;
    return (
      fields:((meta['fields'] as Map?) ?? const {}).cast<String,dynamic>(),
      updateTime:meta['updateTime'] as String,
      chunks:[for (final n in names.skip(1)) found[_suffix(n)]],
    );
  }

  // batchGet may answer with the full resource name; compare from "backups/".
  static String _suffix(Object? name) {
    final s = '$name';
    final i = s.indexOf('/documents/');
    return i < 0 ? s : s.substring(i + 11);
  }

  static int _int(Map<String,dynamic> fields,String name) {
    final v = fields[name];
    final n = v is Map ? int.tryParse('${v['integerValue']}') : null;
    if (n == null) throw const FormatException('cloud metadata');
    return n;
  }

  @override
  Future<RemoteBackup?> fetch() async {
    final current = await _read(await _uid());
    if (current == null) return null;
    final f = current.fields;
    final revision = _int(f,'revision'), count = _int(f,'chunks'), size = _int(f,'size');
    if (count < 1 || count > maxChunks || size < 1 || size > appBackupMaxBytes) {
      throw const FormatException('cloud metadata');
    }
    final bytes = BytesBuilder(copy:false);
    for (var i = 0; i < count; i++) {
      final chunk = current.chunks[i];
      final fields = (chunk?['fields'] as Map?)?.cast<String,dynamic>();
      // A chunk from another revision means a torn or tampered copy.
      if (fields == null || _int(fields,'revision') != revision) throw const FormatException('cloud chunk');
      final data = fields['data'];
      if (data is! Map || data['bytesValue'] is! String) throw const FormatException('cloud chunk');
      bytes.add(base64Decode(data['bytesValue'] as String));
    }
    final all = bytes.takeBytes();
    if (all.length != size) throw const FormatException('cloud size');
    final label = f['deviceLabel'];
    final updated = f['updatedAt'];
    return (
      bytes:all,revision:revision,
      updatedAt:DateTime.tryParse(updated is Map ? '${updated['timestampValue']}' : '') ?? DateTime.fromMillisecondsSinceEpoch(0,isUtc:true),
      deviceLabel:label is Map && label['stringValue'] is String ? label['stringValue'] as String : '',
    );
  }

  @override
  Future<int> put(Uint8List bytes,{required int? expectedRevision,required String deviceLabel}) async {
    if (bytes.isEmpty || bytes.length > appBackupMaxBytes) throw const FormatException('size');
    final uid = await _uid();
    final current = await _read(uid);
    final currentRevision = current == null ? null : _int(current.fields,'revision');
    if (currentRevision != expectedRevision) throw CloudBackupConflict(currentRevision ?? 0);
    // A new document starts from the clock so a backup created after a delete
    // never repeats a revision an old device still remembers.
    final revision = currentRevision == null ? _clock().millisecondsSinceEpoch : currentRevision + 1;
    final count = (bytes.length + chunkBytes - 1) ~/ chunkBytes;
    final label = deviceLabel.length > 80 ? deviceLabel.substring(0,80) : deviceLabel;
    final writes = <Map<String,Object?>>[
      {
        'update':{'name':_meta(uid),'fields':{
          'revision':{'integerValue':'$revision'},'chunks':{'integerValue':'$count'},
          'size':{'integerValue':'${bytes.length}'},'deviceLabel':{'stringValue':label},
        }},
        'updateTransforms':[{'fieldPath':'updatedAt','setToServerValue':'REQUEST_TIME'}],
        'currentDocument':current == null ? {'exists':false} : {'updateTime':current.updateTime},
      },
      for (var i = 0; i < count; i++) {
        'update':{'name':_chunk(uid,i),'fields':{
          'revision':{'integerValue':'$revision'},
          'data':{'bytesValue':base64Encode(bytes.sublist(i * chunkBytes,
            (i + 1) * chunkBytes < bytes.length ? (i + 1) * chunkBytes : bytes.length))},
        }},
      },
      for (var i = count; i < maxChunks; i++)
        if (current?.chunks[i] != null) {'delete':_chunk(uid,i)},
    ];
    final res = await _call('commit',{'writes':writes});
    if (res.statusCode == 200) return revision;
    final status = _status(res);
    if (status == 'FAILED_PRECONDITION' || status == 'ABORTED' || status == 'ALREADY_EXISTS' || status == 'NOT_FOUND') {
      // Another device committed in between.
      final now = await _read(uid);
      throw CloudBackupConflict(now == null ? 0 : _int(now.fields,'revision'));
    }
    if (res.statusCode == 403) throw const CloudSignInRequired();
    throw CloudUnavailable('write ${res.statusCode} $status');
  }

  @override
  Future<void> delete() async {
    final uid = await _uid();
    final res = await _call('commit',{'writes':[
      {'delete':_meta(uid)},
      for (var i = 0; i < maxChunks; i++) {'delete':_chunk(uid,i)},
    ]});
    if (res.statusCode == 403) throw const CloudSignInRequired();
    if (res.statusCode != 200) throw CloudUnavailable('delete ${res.statusCode}');
  }
}
