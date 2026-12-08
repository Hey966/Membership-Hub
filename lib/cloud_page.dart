// Settings → Cloud backup (phase 1). The page drives CloudBackupService with
// the Firebase backend. Dependencies are injected so every flow can be tested
// without Google, Firebase or device authentication.
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_backup.dart';
import 'build_profile.dart';
import 'cloud_backup.dart';
import 'cloud_firebase.dart';
import 'help_center.dart' show HelpCenter, bi;
import 'hub_language.dart';
import 'hub_ui.dart';
import 'wallet_data.dart';

/// The Firebase user the saved cloud state (cloud_backup_state_v1) belongs to.
const cloudOwnerKey = 'cloud_backup_owner_v1';

/// Shown in settings only when the build has Firebase keys and the feature is
/// released for this build profile or this is an internal testing build.
bool get cloudBackupVisible => cloudBackupShown(
  configured:CloudConfig.fromEnvironment.configuredFor(ios:Platform.isIOS),
  store:storeBuild,released:cloudBackupReleased,preview:cloudBackupPreview);

bool cloudBackupShown({required bool configured,required bool store,required bool released,required bool preview}) =>
  configured && (!store || released || preview);

class CloudBackupDeps {
  CloudBackupDeps({required this.account,required this.remote,required this.googleIdToken,
    required this.googleSignOut,required this.authenticate,required this.deviceLabel,WalletStore? wallet})
    : wallet = wallet ?? WalletStore();
  final FirebaseAccount account;
  final CloudBackupRemote remote;
  final Future<String> Function() googleIdToken;
  final Future<void> Function() googleSignOut;
  final Future<bool> Function(String reason) authenticate;
  final String deviceLabel;
  final WalletStore wallet;

  factory CloudBackupDeps.production() {
    final account = FirebaseAccount(CloudConfig.fromEnvironment);
    final auth = LocalAuthentication();
    return CloudBackupDeps(
      account:account,
      remote:FirestoreCloudRemote(account),
      googleIdToken:() => requestGoogleIdToken(CloudConfig.fromEnvironment),
      googleSignOut:() => GoogleSignIn.instance.signOut(),
      authenticate:(reason) => auth.authenticate(localizedReason:reason,biometricOnly:false,persistAcrossBackgrounding:false),
      deviceLabel:Platform.isIOS ? 'iPhone' : 'Android',
    );
  }
}

bool _googleReady = false;

/// Asks Google for an ID token for Firebase sign-in.
Future<String> requestGoogleIdToken(CloudConfig config) async {
  final google = GoogleSignIn.instance;
  if (!_googleReady) {
    await google.initialize(
      clientId:Platform.isIOS ? config.googleIosClientId : null,
      serverClientId:config.googleServerClientId);
    _googleReady = true;
  }
  try {
    final token = (await google.authenticate()).authentication.idToken;
    if (token == null) throw const CloudSignInRequired();
    return token;
  } on GoogleSignInException {
    throw const CloudSignInRequired();
  }
}

class CloudBackupPage extends StatefulWidget {
  CloudBackupPage({super.key,required this.deps,bool? preview}) : preview = preview ?? cloudBackupPreview && !cloudBackupReleased;
  final CloudBackupDeps deps;
  /// Marks the page as a test feature in internal testing builds.
  final bool preview;
  @override State<CloudBackupPage> createState() => _CloudBackupPageState();
}

enum _Step {loading,signedOut,setup,enabled}

class _CloudBackupPageState extends State<CloudBackupPage> {
  CloudBackupDeps get d => widget.deps;
  late SharedPreferences _prefs;
  late CloudBackupService _service;
  _Step _step = _Step.loading;
  CloudUser? _user;
  RemoteBackup? _remote;
  bool _busy = false, _restored = false;
  // Dialogs open while an action runs; the progress bar hides while the user
  // is being asked something.
  int _prompts = 0;

  Future<T?> _prompt<T>(Widget Function(BuildContext) builder,{bool dismissible = true}) async {
    setState(() => _prompts++);
    try {
      return await showDialog<T>(context:context,barrierDismissible:dismissible,builder:builder);
    } finally {
      if (mounted) setState(() => _prompts--);
    }
  }
  String _message = '';

  @override void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _prefs = await SharedPreferences.getInstance();
    _service = CloudBackupService(remote:d.remote,prefs:_prefs,deviceLabel:d.deviceLabel,
      snapshot:() async => AppBackup.snapshot(_prefs,await d.wallet.read()));
    await _refresh();
  }

  /// Records which account this device's cloud state belongs to.
  Future<void> _claim() async {
    final user = await d.account.currentUser();
    if (user != null && !await _prefs.setString(cloudOwnerKey,user.uid)) throw StateError('cloud owner');
  }

  Future<void> _refresh() async {
    try {
      final user = await d.account.currentUser();
      // Another account signed in: never reuse the previous account's keys.
      if (user != null && _service.enabled && _prefs.getString(cloudOwnerKey) != user.uid) {
        await _service.forget();
      }
      RemoteBackup? remote;
      if (user != null) remote = await d.remote.fetch();
      if (!mounted) return;
      setState(() {
        _user = user;
        _remote = remote;
        _step = user == null ? _Step.signedOut : _service.enabled ? _Step.enabled : _Step.setup;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _step = _user == null ? _Step.signedOut : _step == _Step.loading ? _Step.setup : _step);
      _show(_errorText(e));
    }
  }

  void _show(String message) {
    if (mounted) setState(() => _message = message);
  }

  String _errorText(Object e) => switch (e) {
    CloudSignInRequired() => bi('登入已失效，請重新登入。','Your sign-in expired. Please sign in again.'),
    CloudBackupLocked() => bi('密碼或復原碼不正確。','The password or recovery code is incorrect.'),
    CloudUnavailable() => bi('目前無法連線到雲端，請稍後再試。資料沒有變更。','Could not reach the cloud. Nothing was changed; try again later.'),
    FormatException() => bi('雲端資料無法讀取，沒有套用任何變更。','The cloud data could not be read. Nothing was changed.'),
    _ => bi('操作未完成，資料沒有變更。','The action did not complete. Nothing was changed.'),
  };

  /// Runs [action] with the page locked; sign-in errors return to the
  /// sign-in step.
  Future<void> _run(Future<void> Function() action,{String? reason}) async {
    if (_busy) return;
    setState(() {_busy = true;_message = '';});
    try {
      if (reason != null && !await d.authenticate(reason)) {
        _show(bi('裝置驗證未完成。','Device authentication was not completed.'));
        return;
      }
      await action();
    } on CloudSignInRequired catch (e) {
      await d.account.signOut();
      _show(_errorText(e));
      await _refresh();
    } catch (e) {
      _show(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() => _run(() async {
    await d.account.signInWithGoogle(await d.googleIdToken());
    await _refresh();
  });

  Future<void> _signOut() => _run(() async {
    await _service.forget();
    await d.account.signOut();
    await d.googleSignOut();
    await _refresh();
  });

  Future<void> _enable() async {
    final password = await _askNewPassword(bi('設定同步密碼','Set a sync password'));
    if (password == null) return;
    await _run(() async {
      try {
        final code = await _service.enable(password);
        await _claim();
        await _showRecoveryCode(code);
      } on CloudBackupConflict {
        _show(bi('這個帳號已經有雲端備份，請先還原。','This account already has a cloud backup. Restore it first.'));
      }
      await _refresh();
    },reason:bi('驗證後上傳加密備份','Authenticate to upload an encrypted backup'));
  }

  Future<void> _backupNow() async {
    var restore = false;
    await _run(() async {
    try {
      await _service.backupNow();
      _show(bi('已備份到雲端。','Backed up to the cloud.'));
    } on CloudBackupConflict {
      restore = await _resolveConflict();
    } on CloudBackupLocked {
      _show(bi('這台裝置需要重新輸入同步密碼，請按「從雲端還原」或「解鎖」。','Enter the sync password again: use Restore or Unlock.'));
    }
    await _refresh();
    },reason:bi('驗證後上傳加密備份','Authenticate to upload an encrypted backup'));
    if (restore) await _restore();
  }

  /// Returns true when the user chose to restore the newer cloud copy.
  Future<bool> _resolveConflict() async {
    final choice = await _prompt<String>((ctx) => AlertDialog(
      title:Text(bi('雲端有較新的備份','The cloud has a newer backup')),
      content:Text(bi('另一台裝置在這台之後上傳過。請選擇先還原雲端資料，或用這台的資料覆蓋雲端。',
        'Another device uploaded after this one. Restore the cloud data first, or replace it with this device’s data.')),
      actions:[
        TextButton(onPressed:() => Navigator.pop(ctx),child:Text(t('取消'))),
        TextButton(onPressed:() => Navigator.pop(ctx,'overwrite'),child:Text(bi('用這台覆蓋','Replace with this device'))),
        FilledButton(onPressed:() => Navigator.pop(ctx,'restore'),child:Text(bi('先還原','Restore first'))),
      ],
    ));
    if (choice == 'overwrite') {
      await _service.overwrite();
      _show(bi('已用這台裝置的資料覆蓋雲端。','The cloud backup now has this device’s data.'));
    }
    return choice == 'restore';
  }

  Future<void> _restore() async {
    final secret = await _askSecret();
    if (secret == null) return;
    await _run(() async {
      final download = await _service.download(
        password:secret.code == null ? secret.text : null,code:secret.code);
      if (download == null) {
        _show(bi('雲端沒有備份。','There is no cloud backup.'));
        return;
      }
      if (!mounted || !await _confirmRestore(download)) return;
      await restoreAppBackup(_prefs,d.wallet,download.backup);
      await _service.accept(download);
      await _claim();
      _restored = true;
      _show(bi('已從雲端還原。','Restored from the cloud.'));
      if (secret.code != null && mounted) {
        final password = await _askNewPassword(bi('設定新的同步密碼（建議）','Set a new sync password (recommended)'));
        if (password != null) {
          await _service.changePassword(password);
          _show(bi('已還原並設定新的同步密碼。','Restored and set a new sync password.'));
        }
      }
      await _refresh();
    },reason:bi('驗證後還原雲端備份','Authenticate to restore the cloud backup'));
  }

  Future<void> _unlockKeepLocal() async {
    final secret = await _askSecret();
    if (secret == null) return;
    await _run(() async {
      final download = await _service.download(password:secret.code == null ? secret.text : null,code:secret.code);
      if (download == null) return;
      // The user keeps this device's data; the next upload replaces the cloud copy.
      await _service.accept(download);
      await _claim();
      _show(bi('已解鎖，之後的備份會使用這台裝置的資料。','Unlocked. Later backups use this device’s data.'));
      await _refresh();
    },reason:bi('驗證後解鎖雲端備份','Authenticate to unlock the cloud backup'));
  }

  Future<void> _changePassword() async {
    final password = await _askNewPassword(bi('變更同步密碼','Change the sync password'));
    if (password == null) return;
    await _run(() async {
      try {
        await _service.changePassword(password);
        _show(bi('同步密碼已變更，復原碼仍然有效。','Sync password changed. Your recovery code still works.'));
      } on CloudBackupConflict {
        _show(bi('雲端有較新的備份，請先還原或備份後再變更密碼。','The cloud has a newer backup. Restore or back up first.'));
      } on CloudBackupLocked {
        _show(bi('請先解鎖這台裝置。','Unlock this device first.'));
      }
      await _refresh();
    },reason:bi('驗證後變更同步密碼','Authenticate to change the sync password'));
  }

  Future<void> _turnOff() async {
    if (!await _confirm(bi('關閉這台裝置的雲端備份？','Turn off cloud backup on this device?'),
      bi('雲端資料與本機資料都會保留，之後可用密碼或復原碼重新開啟。','Cloud and local data are kept. You can turn it back on with your password or recovery code.'),
      bi('關閉','Turn off'))) return;
    await _run(() async {
      await _service.forget();
      await _refresh();
    });
  }

  Future<void> _deleteEverything() async {
    if (!await _confirm(bi('刪除雲端資料與帳號？','Delete cloud data and account?'),
      bi('雲端備份與登入帳號會立即永久刪除，無法復原。這台手機上的資料不受影響。',
        'The cloud backup and account are deleted permanently right away. Data on this phone is not affected.'),
      bi('永久刪除','Delete permanently'))) return;
    await _run(() async {
      await d.remote.delete();
      await _service.forget();
      await d.account.deleteAccount();
      await d.googleSignOut();
      _show(bi('雲端資料與帳號已刪除。','Cloud data and account deleted.'));
      await _refresh();
    },reason:bi('驗證後刪除雲端資料','Authenticate to delete cloud data'));
  }

  Future<bool> _confirm(String title,String body,String action) async => await _prompt<bool>(
    (ctx) => AlertDialog(title:Text(title),content:Text(body),actions:[
      TextButton(onPressed:() => Navigator.pop(ctx,false),child:Text(t('取消'))),
      FilledButton(onPressed:() => Navigator.pop(ctx,true),child:Text(action)),
    ])) == true;

  Future<bool> _confirmRestore(CloudDownload download) {
    final s = download.backup.summary;
    return _confirm(bi('套用雲端備份？','Apply the cloud backup?'),[
      bi('來自：${download.remote.deviceLabel}','From: ${download.remote.deviceLabel}'),
      bi('會員卡 ${s.cards} 張、自訂入口 ${s.customEntries} 個、收藏 ${s.favorites} 個、提醒 ${s.reminders} 筆',
        'Cards ${s.cards}, custom entries ${s.customEntries}, favorites ${s.favorites}, reminders ${s.reminders}'),
      bi('會取代這台手機目前的資料。','This replaces the data on this phone.'),
    ].join('\n'),bi('套用','Apply'));
  }

  Future<String?> _askNewPassword(String title) =>
    _prompt<String>((_) => _NewPasswordDialog(title:title));

  Future<({String text,RecoveryCode? code})?> _askSecret() =>
    _prompt<({String text,RecoveryCode? code})>((_) => const _SecretDialog());

  Future<void> _showRecoveryCode(RecoveryCode code) async {
    var saved = false;
    await _prompt<void>(dismissible:false,(ctx) => StatefulBuilder(builder:(ctx,set) => PopScope(
      canPop:false,
      child:AlertDialog(
        title:Text(bi('請抄下復原碼','Write down your recovery code')),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(bi('忘記同步密碼時，只能用這組復原碼還原。它只會顯示這一次，我們也無法替你找回。',
            'If you forget the sync password, only this code can restore your backup. It is shown once and we cannot recover it.')),
          const SizedBox(height:12),
          SelectableText(code.text,key:const ValueKey('recovery-code'),textAlign:TextAlign.center,
            style:const TextStyle(fontFamily:'monospace',fontSize:18,fontWeight:FontWeight.w700,letterSpacing:1)),
          TextButton.icon(onPressed:() => Clipboard.setData(ClipboardData(text:code.text)),
            icon:const Icon(Icons.copy),label:Text(bi('複製','Copy'))),
          CheckboxListTile(value:saved,onChanged:(v) => set(() => saved = v ?? false),contentPadding:EdgeInsets.zero,
            title:Text(bi('我已把復原碼存放在安全的地方','I stored the recovery code somewhere safe'))),
        ])),
        actions:[FilledButton(onPressed:saved ? () => Navigator.pop(ctx) : null,child:Text(bi('完成','Done')))],
      ),
    )));
  }

  String _when(DateTime time) {
    final l = time.toLocal();
    String two(int v) => v.toString().padLeft(2,'0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  Widget _remoteInfo() {
    final r = _remote;
    return Text(r == null
      ? bi('雲端目前沒有備份。','There is no cloud backup yet.')
      : bi('雲端備份：${_when(r.updatedAt)}，來自 ${r.deviceLabel}','Cloud backup: ${_when(r.updatedAt)} from ${r.deviceLabel}'));
  }

  List<Widget> _body() => switch (_step) {
    _Step.loading => [const Center(child:Padding(padding:EdgeInsets.all(32),child:CircularProgressIndicator()))],
    _Step.signedOut => [
      HubPanel(child:Text(bi(
        '登入後可把完整備份（收藏、自訂入口、會員錢包、提醒與設定）加密後存到雲端，換手機時還原。資料在手機上用你的同步密碼加密，我們和雲端服務商都看不到內容。',
        'Sign in to keep an encrypted full backup (favorites, custom entries, wallet, reminders and settings) in the cloud and restore it on a new phone. Data is encrypted on this phone with your sync password; neither we nor the cloud provider can read it.'))),
      const SizedBox(height:16),
      FilledButton.icon(onPressed:_busy ? null : _signIn,icon:const Icon(Icons.login),label:Text(bi('使用 Google 登入','Sign in with Google'))),
    ],
    _Step.setup => [
      HubPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(bi('已登入：${_user?.email ?? ''}','Signed in: ${_user?.email ?? ''}')),
        const SizedBox(height:8),
        _remoteInfo(),
      ])),
      const SizedBox(height:16),
      if (_remote == null)
        FilledButton(onPressed:_busy ? null : _enable,child:Text(bi('開啟雲端備份','Turn on cloud backup')))
      else ...[
        FilledButton(onPressed:_busy ? null : _restore,child:Text(bi('從雲端還原','Restore from the cloud'))),
        const SizedBox(height:8),
        OutlinedButton(onPressed:_busy ? null : _unlockKeepLocal,child:Text(bi('解鎖並保留這台的資料','Unlock and keep this device’s data'))),
      ],
      const SizedBox(height:8),
      TextButton(onPressed:_busy ? null : _signOut,child:Text(bi('登出','Sign out'))),
      TextButton(onPressed:_busy ? null : _deleteEverything,child:Text(bi('刪除雲端資料與帳號','Delete cloud data and account'))),
    ],
    _Step.enabled => [
      HubPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(bi('已登入：${_user?.email ?? ''}','Signed in: ${_user?.email ?? ''}')),
        const SizedBox(height:8),
        _remoteInfo(),
      ])),
      const SizedBox(height:16),
      FilledButton.icon(onPressed:_busy ? null : _backupNow,icon:const Icon(Icons.cloud_upload_outlined),label:Text(bi('立即備份','Back up now'))),
      const SizedBox(height:8),
      OutlinedButton(onPressed:_busy ? null : _restore,child:Text(bi('從雲端還原','Restore from the cloud'))),
      const SizedBox(height:8),
      OutlinedButton(onPressed:_busy ? null : _changePassword,child:Text(bi('變更同步密碼','Change sync password'))),
      const SizedBox(height:8),
      TextButton(onPressed:_busy ? null : _turnOff,child:Text(bi('關閉這台裝置的雲端備份','Turn off on this device'))),
      TextButton(onPressed:_busy ? null : _signOut,child:Text(bi('登出','Sign out'))),
      TextButton(onPressed:_busy ? null : _deleteEverything,child:Text(bi('刪除雲端資料與帳號','Delete cloud data and account'))),
    ],
  };

  void _close() {
    if (!_busy) Navigator.pop(context,_restored);
  }

  // The system back gesture would pop with null; route every way out through
  // [_close] so the home page always learns about a restore.
  @override Widget build(BuildContext context) => PopScope(
    canPop:false,
    onPopInvokedWithResult:(didPop,_) {if (!didPop) _close();},
    child:Scaffold(
      appBar:AppBar(title:Text(bi('雲端備份','Cloud backup')),
        leading:BackButton(onPressed:_busy ? null : _close),
        // This page only exists in builds that offer cloud backup.
        actions:[IconButton(tooltip:t('功能說明'),icon:const Icon(Icons.help_outline),onPressed:_busy ? null : () =>
          Navigator.of(context).push(MaterialPageRoute<void>(builder:(_) => const HelpCenter(initialTopic:'cloud-backup',cloud:true))))]),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        HubHero(title:bi('雲端備份','Cloud backup'),
          subtitle:bi('端對端加密 · 換手機時還原','End-to-end encrypted · restore on a new phone'),icon:Icons.cloud_outlined),
        const SizedBox(height:12),
        if (widget.preview) Card(key:const ValueKey('cloud-preview'),child:ListTile(
          leading:const Icon(Icons.science_outlined),
          title:Text(bi('測試中的功能','Feature in testing')),
          subtitle:Text(bi('雲端備份目前只在內部測試版提供。請同時保留手機上的資料與匯出的加密備份。',
            'Cloud backup is only in internal testing builds for now. Keep your on-device data and an exported encrypted backup too.')))),
        if (_busy && _prompts == 0) const LinearProgressIndicator(),
        if (_message.isNotEmpty) Padding(padding:const EdgeInsets.symmetric(vertical:8),
          child:Text(_message,key:const ValueKey('cloud-message'))),
        ..._body(),
      ])),
    ),
  );
}

// The dialogs own their text controllers so the fields stay valid while the
// closing animation still builds them.
class _NewPasswordDialog extends StatefulWidget {
  const _NewPasswordDialog({required this.title});
  final String title;
  @override State<_NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<_NewPasswordDialog> {
  final _a = TextEditingController(), _b = TextEditingController();
  String? _error;
  @override void dispose() {_a.dispose();_b.dispose();super.dispose();}

  void _submit() {
    if (_a.text.length < 12) {
      setState(() => _error = bi('密碼至少 12 個字元。','Use at least 12 characters.'));
    } else if (_a.text != _b.text) {
      setState(() => _error = bi('兩次輸入不一致。','The passwords do not match.'));
    } else {
      Navigator.pop(context,_a.text);
    }
  }

  @override Widget build(BuildContext context) => AlertDialog(
    title:Text(widget.title),
    content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      Text(bi('至少 12 個字元。資料會用這組密碼在手機上加密後才上傳，我們無法替你找回。',
        'At least 12 characters. Data is encrypted with it on this phone before upload; we cannot recover it for you.')),
      const SizedBox(height:12),
      TextField(key:const ValueKey('cloud-password'),controller:_a,obscureText:true,autocorrect:false,enableSuggestions:false,maxLength:128,
        decoration:InputDecoration(labelText:bi('同步密碼','Sync password'))),
      TextField(key:const ValueKey('cloud-password-confirm'),controller:_b,obscureText:true,autocorrect:false,enableSuggestions:false,maxLength:128,
        decoration:InputDecoration(labelText:bi('再次輸入','Confirm'),errorText:_error)),
    ])),
    actions:[
      TextButton(onPressed:() => Navigator.pop(context),child:Text(t('取消'))),
      FilledButton(onPressed:_submit,child:Text(bi('確定','OK'))),
    ],
  );
}

class _SecretDialog extends StatefulWidget {
  const _SecretDialog();
  @override State<_SecretDialog> createState() => _SecretDialogState();
}

class _SecretDialogState extends State<_SecretDialog> {
  final _field = TextEditingController();
  bool _useCode = false;
  String? _error;
  @override void dispose() {_field.dispose();super.dispose();}

  void _submit() {
    if (!_useCode) {
      if (_field.text.length < 12) {
        setState(() => _error = bi('密碼至少 12 個字元。','Use at least 12 characters.'));
      } else {
        Navigator.pop(context,(text:_field.text,code:null));
      }
      return;
    }
    try {
      Navigator.pop(context,(text:'',code:RecoveryCode.parse(_field.text)));
    } on FormatException {
      setState(() => _error = bi('復原碼格式不正確，請檢查是否打錯。','That recovery code is not valid. Check for typos.'));
    }
  }

  @override Widget build(BuildContext context) => AlertDialog(
    title:Text(bi('解開雲端備份','Unlock the cloud backup')),
    content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      SegmentedButton<bool>(segments:[
        ButtonSegment(value:false,label:Text(bi('同步密碼','Password'))),
        ButtonSegment(value:true,label:Text(bi('復原碼','Recovery code'))),
      ],selected:{_useCode},onSelectionChanged:(v) => setState(() {_useCode = v.first;_error = null;})),
      const SizedBox(height:12),
      TextField(key:const ValueKey('cloud-secret'),controller:_field,obscureText:!_useCode,autocorrect:false,enableSuggestions:false,
        textCapitalization:_useCode ? TextCapitalization.characters : TextCapitalization.none,
        decoration:InputDecoration(labelText:_useCode ? 'XXXX-XXXX-…' : bi('同步密碼','Sync password'),errorText:_error)),
    ])),
    actions:[
      TextButton(onPressed:() => Navigator.pop(context),child:Text(t('取消'))),
      FilledButton(onPressed:_submit,child:Text(bi('確定','OK'))),
    ],
  );
}
