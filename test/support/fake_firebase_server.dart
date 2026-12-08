import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A small stand-in for the Identity Toolkit, Secure Token and Firestore REST
/// endpoints used by lib/cloud_firebase.dart. Firestore commits are atomic
/// and honour `exists` and `updateTime` preconditions like the real service.
class FakeFirebaseServer {
  FakeFirebaseServer({this.apiKey = 'test-api-key'});
  final String apiKey;
  final docs = <String,({Map<String,dynamic> fields,String updateTime})>{};
  final requests = <http.Request>[];
  final validGoogleTokens = <String,({String uid,String email})>{};
  final refreshTokens = <String,String>{}; // refresh token → uid
  final idTokens = <String,String>{}; // id token → uid
  final deletedUsers = <String>{};
  int _tick = 0;
  int _tokens = 0;

  /// Runs once before the next commit is applied, to simulate another device
  /// committing between this device's read and write.
  void Function()? beforeNextCommit;

  /// Awaited before a request is answered, to hold a reply back while the
  /// test does something else.
  Future<void> Function(http.Request request)? hold;

  /// Expire every ID token, as after an hour.
  void expireIdTokens() => idTokens.clear();

  String _time() => '2026-12-08T09:00:${(_tick++).toString().padLeft(2,'0')}.000000Z';

  static http.Response _json(Object body,[int status = 200]) =>
    http.Response(jsonEncode(body),status,headers:{'content-type':'application/json'});

  static http.Response _error(int status,String code) =>
    _json({'error':{'code':status,'status':code,'message':code}},status);

  String _issue(String uid) {
    final id = 'id-${_tokens++}';
    idTokens[id] = uid;
    return id;
  }

  late final client = MockClient((request) async {
    requests.add(request);
    await hold?.call(request);
    final url = request.url;
    if (url.host == 'identitytoolkit.googleapis.com' || url.host == 'securetoken.googleapis.com') {
      if (url.queryParameters['key'] != apiKey) return _error(400,'API_KEY_INVALID');
    }
    if (url.host == 'identitytoolkit.googleapis.com' && url.path == '/v1/accounts:signInWithIdp') {
      final body = jsonDecode(request.body) as Map;
      final post = Uri.splitQueryString(body['postBody'] as String);
      final user = validGoogleTokens[post['id_token']];
      if (post['providerId'] != 'google.com' || user == null) return _error(400,'INVALID_IDP_RESPONSE');
      final refresh = 'refresh-${_tokens++}';
      refreshTokens[refresh] = user.uid;
      deletedUsers.remove(user.uid);
      return _json({'localId':user.uid,'email':user.email,'idToken':_issue(user.uid),'refreshToken':refresh,'expiresIn':'3600'});
    }
    if (url.host == 'securetoken.googleapis.com' && url.path == '/v1/token') {
      final form = Uri.splitQueryString(request.body);
      final uid = refreshTokens[form['refresh_token']];
      if (form['grant_type'] != 'refresh_token' || uid == null || deletedUsers.contains(uid)) {
        return _error(400,'TOKEN_EXPIRED');
      }
      return _json({'id_token':_issue(uid),'refresh_token':form['refresh_token'],'user_id':uid,'expires_in':'3600'});
    }
    if (url.host == 'identitytoolkit.googleapis.com' && url.path == '/v1/accounts:delete') {
      final uid = idTokens[(jsonDecode(request.body) as Map)['idToken']];
      if (uid == null) return _error(400,'INVALID_ID_TOKEN');
      deletedUsers.add(uid);
      refreshTokens.removeWhere((_,v) => v == uid);
      idTokens.removeWhere((_,v) => v == uid);
      return _json({});
    }
    if (url.host == 'firestore.googleapis.com') {
      final auth = request.headers['Authorization'] ?? '';
      final uid = idTokens[auth.replaceFirst('Bearer ','')];
      if (uid == null) return _error(401,'UNAUTHENTICATED');
      bool allowed(String name) => name.contains('/documents/backups/$uid') &&
        (name.endsWith('/backups/$uid') || name.contains('/backups/$uid/chunks/'));
      final body = jsonDecode(request.body) as Map;
      if (url.path.endsWith(':batchGet')) {
        final names = (body['documents'] as List).cast<String>();
        if (!names.every(allowed)) return _error(403,'PERMISSION_DENIED');
        return _json([
          for (final n in names)
            if (docs[n] case final d?) {'found':{'name':n,'fields':d.fields,'updateTime':d.updateTime},'readTime':'t'}
            else {'missing':n,'readTime':'t'},
        ]);
      }
      if (url.path.endsWith(':commit')) {
        final writes = (body['writes'] as List).cast<Map>();
        final names = [for (final w in writes) (w['delete'] ?? (w['update'] as Map)['name']) as String];
        if (!names.every(allowed)) return _error(403,'PERMISSION_DENIED');
        final hook = beforeNextCommit;
        beforeNextCommit = null;
        hook?.call();
        for (final w in writes) {
          final pre = w['currentDocument'] as Map?;
          if (pre == null) continue;
          final name = (w['update'] as Map)['name'] as String;
          final existing = docs[name];
          if (pre['exists'] == false && existing != null) return _error(409,'ALREADY_EXISTS');
          if (pre['updateTime'] != null && existing?.updateTime != pre['updateTime']) {
            return _error(400,'FAILED_PRECONDITION');
          }
        }
        final time = _time();
        for (final w in writes) {
          if (w['delete'] case final String name) {
            docs.remove(name);
            continue;
          }
          final update = w['update'] as Map;
          final fields = (update['fields'] as Map).cast<String,dynamic>();
          for (final t in (w['updateTransforms'] as List? ?? const [])) {
            fields[(t as Map)['fieldPath'] as String] = {'timestampValue':time};
          }
          docs[update['name'] as String] = (fields:fields,updateTime:time);
        }
        return _json({'writeResults':[for (final _ in writes) {'updateTime':time}],'commitTime':time});
      }
    }
    return http.Response('not found',404);
  });
}
