import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'entry_tools.dart' show manualOrderKey;
import 'hub_language.dart' show validLanguage;
import 'merchant.dart';
import 'pro_access.dart' show widgetChoices;
import 'pro_data.dart';
import 'smart_data.dart';
import 'smart_pages.dart' show remindersKey;
import 'wallet_data.dart';

const appBackupMaxBytes = 4 * 1024 * 1024;
const appBackupJournal = 'app_backup_restore_journal_v1';
const _backupTag = 'membership-hub-app-v1';
typedef AppBackupSummary = ({
  int cards,
  int customEntries,
  int favorites,
  int reminders,
});
const _preferences = <String, Object>{
  'custom': '[]',
  'favorites': <String>[],
  'counts': '{}',
  'smart_groups_v1': '{}',
  'pro_tags_v1': '{}',
  remindersKey: '[]',
  manualOrderKey: <String>[],
  'sortMode': '常用',
  'gridView': false,
  'hub_language': 'system',
  'themeMode': 'system',
  'pro_preview_v1': false,
  'pro_widget_v1': 'reminders',
};

Map<String,Object> validateBackupPreferences(Object? value) {
  if (value is! Map || value.length != _preferences.length ||
      !_preferences.keys.every(value.containsKey)) {
    throw const FormatException('preferences');
  }
  final result = <String,Object>{};
  for (final entry in _preferences.entries) {
    final field = value[entry.key];
    if (entry.value is List) {
      if (field is! List || field.length > 20000 ||
          field.any((id) => id is! String || id.isEmpty || id.length > 200) ||
          field.toSet().length != field.length) throw const FormatException('entry identifiers');
      result[entry.key] = List<String>.from(field);
    } else if (field is String && entry.value is String || field is bool && entry.value is bool) {
      result[entry.key] = field as Object;
    } else {
      throw const FormatException('preference type');
    }
  }
  String str(String key) => result[key] as String;
  if (Merchant.decode(str('custom')).any((entry) => !entry.id.startsWith('local-'))) {
    throw const FormatException('custom catalog');
  }
  final counts = jsonDecode(str('counts'));
  if (counts is! Map || counts.length > 20000 || counts.entries.any((entry) =>
      entry.key is! String || (entry.key as String).isEmpty ||
      (entry.key as String).length > 200 || entry.value is! int || (entry.value as int) < 0)) {
    throw const FormatException('usage counts');
  }
  decodeGroups(str('smart_groups_v1'));
  decodeTags(str('pro_tags_v1'));
  decodeReminders(str(remindersKey));
  if (!const {'常用','名稱','自訂'}.contains(str('sortMode')) ||
      validLanguage(str('hub_language')) != str('hub_language') ||
      !const {'system','light','dark'}.contains(str('themeMode')) ||
      !widgetChoices.contains(str('pro_widget_v1'))) throw const FormatException('options');
  return result;
}

class AppBackup {
  const AppBackup(this.preferences,this.cards);
  final Map<String,Object> preferences;
  final List<WalletCard> cards;

  AppBackupSummary get summary => (
    cards: cards.length,
    customEntries: Merchant.decode(preferences['custom'] as String).length,
    favorites: (preferences['favorites'] as List<String>).length,
    reminders: decodeReminders(preferences[remindersKey] as String).length,
  );

  factory AppBackup.snapshot(SharedPreferences prefs,List<WalletCard> cards) {
    return AppBackup(validateBackupPreferences({
      for (final entry in _preferences.entries) entry.key: prefs.get(entry.key) ?? entry.value,
    }),List.of(cards));
  }

  /// The validated plaintext shared by file and cloud backups.
  String encodePayload() => jsonEncode({
    'preferences': validateBackupPreferences(preferences),
    'cards': jsonDecode(encodeWallet(cards)),
  });

  static AppBackup decodePayload(String raw) {
    final payload = jsonDecode(raw);
    if (payload is! Map || payload.length != 2 || !payload.containsKey('cards')) {
      throw const FormatException('backup');
    }
    return AppBackup(validateBackupPreferences(payload['preferences']),decodeWallet(jsonEncode(payload['cards'])));
  }

  Future<Uint8List> encrypt(String password) =>
    BackupEncryption.encrypt(encodePayload(),password,tag:_backupTag,limit:appBackupMaxBytes);

  static Future<AppBackup> decrypt(Uint8List bytes,String password) async =>
    decodePayload(await BackupEncryption.decrypt(bytes,password,tag:_backupTag,limit:appBackupMaxBytes));
}

Future<void> _writePreferences(SharedPreferences prefs,Map<String,Object> values) async {
  for (final entry in values.entries) {
    final value = entry.value;
    final ok = switch(value) {
      bool value => await prefs.setBool(entry.key,value),
      String value => await prefs.setString(entry.key,value),
      List<String> value => await prefs.setStringList(entry.key,value),
      _ => false,
    };
    if (!ok) throw StateError('preferences');
  }
}

Future<String?> recoverAppRestore(SharedPreferences prefs,WalletStore wallet) async {
  final raw = prefs.getString(appBackupJournal);
  if (raw == null) return null;
  final journal = jsonDecode(raw);
  if (journal is! Map || journal['id'] is! String) throw const FormatException('restore journal');
  final id = journal['id'] as String;
  // The secure wallet update is the commit marker. A restart with the old wallet
  // restores the previous preferences. A restart after it commits reapplies the
  // new preferences. The journal contains no card data.
  final committed = await wallet.restoreId() == id;
  await _writePreferences(prefs,validateBackupPreferences(journal[committed?'after':'before']));
  if (!await prefs.remove(appBackupJournal)) {
    await prefs.reload();
    throw StateError('restore journal');
  }
  return committed ? id : null;
}

Future<void> restoreAppBackup(SharedPreferences prefs,WalletStore wallet,AppBackup backup) async {
  if (prefs.containsKey(appBackupJournal)) await recoverAppRestore(prefs,wallet);
  final before = AppBackup.snapshot(prefs,const []).preferences;
  final after = validateBackupPreferences(backup.preferences);
  final id = WalletCard.newId();
  final journal = jsonEncode({'id':id,'before':before,'after':after});
  if (!await prefs.setString(appBackupJournal,journal)) {
    await prefs.reload();
    throw StateError('restore journal');
  }
  try {
    await _writePreferences(prefs,after);
    await wallet.write(backup.cards,restoreId:id);
  } catch (_) {
    if (await recoverAppRestore(prefs,wallet) != id) rethrow;
    return;
  }
  await recoverAppRestore(prefs,wallet);
}
