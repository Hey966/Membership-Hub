// Data written by v1.9.0 (build 24) must survive the store update to v2.0.0.
// The fixtures were produced by running test/fixtures/v1.9.0/generate.dart.txt
// against the v1.9.0 tag, so they are real v1.9.0 output, not a re-encoding.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/app_backup.dart';
import 'package:membership_hub/entry_tools.dart';
import 'package:membership_hub/merchant.dart';
import 'package:membership_hub/pro_data.dart';
import 'package:membership_hub/smart_data.dart';
import 'package:membership_hub/smart_pages.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

const fixtures = 'test/fixtures/v1.9.0';
const password = 'fixture password v1.9.0';

Map<String, Object> v190Preferences() {
  final raw = jsonDecode(File('$fixtures/preferences.json').readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final entry in raw.entries)
      entry.key: entry.value is List ? List<String>.from(entry.value as List) : entry.value as Object,
  };
}

class MemoryWallet extends WalletStore {
  List<WalletCard> cards = [];
  String? marker;
  @override
  Future<String?> restoreId() async => marker;
  @override
  Future<void> write(List<WalletCard> value, {String? restoreId}) async {
    cards = List.of(value);
    marker = restoreId;
  }
}

void expectV190Cards(List<WalletCard> cards) {
  expect(cards, hasLength(2));
  final cafe = cards.first;
  expect(cafe.name, '晨光咖啡 會員卡');
  expect(cafe.format, 'EAN13');
  expect(cafe.data, '2001234567893');
  expect(cafe.color, 'teal');
  expect(cafe.symbol, 'cafe');
  expect(cards.last.data, 'GM-2026-0001');
  expect(cards.last.color, 'default');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('storage locations are unchanged since v1.9.0', () {
    // Renaming any of these would silently hide existing users' data after the update.
    expect(WalletStore.key, 'membership_wallet_v1');
    expect(remindersKey, 'expiry_reminders_v1');
    expect(manualOrderKey, 'manual_merchant_order_v1');
    expect(WalletStore.storage.iOptions.params['accessibility'], 'unlocked_this_device');
    expect(WalletStore.storage.aOptions.params['resetOnError'], 'false');
  });

  test('v1.9.0 preferences load, including data from Pro preview features', () async {
    SharedPreferences.setMockInitialValues(v190Preferences());
    final prefs = await SharedPreferences.getInstance();

    final custom = Merchant.decode(prefs.getString('custom')!);
    expect(custom.map((m) => m.name), ['晨光咖啡', '小森烘焙']);
    expect(custom.last.provider, 'Ocard');
    expect(prefs.getStringList('favorites'), ['starbucks', 'local-morning-cafe', 'ocard-sensen']);
    expect(jsonDecode(prefs.getString('counts')!), {'starbucks': 12, 'local-morning-cafe': 8, 'familymart': 3});
    expect(decodeGroups(prefs.getString('smart_groups_v1')!), {'starbucks': '咖啡', 'local-morning-cafe': '咖啡'});
    expect(decodeTags(prefs.getString('pro_tags_v1')!)['starbucks'], {'常去', '公司附近'});
    expect(prefs.getStringList(manualOrderKey), ['local-morning-cafe', 'starbucks', 'familymart']);

    final reminders = decodeReminders(prefs.getString(remindersKey)!);
    expect(reminders.map((r) => r.label), ['晨光咖啡 生日券', '星河百貨 點數']);
    expect(reminders.first.minuteOfDay, 540);
    expect(reminders.last.minuteOfDay, 20 * 60 + 30);
    expect(reminders.last.expiry, DateTime(2027, 3, 1));

    // A full backup taken right after the update must accept everything v1.9.0 left behind.
    final snapshot = AppBackup.snapshot(prefs, decodeWallet(File('$fixtures/wallet_storage.txt').readAsStringSync()));
    expect(snapshot.summary, (cards: 2, customEntries: 2, favorites: 3, reminders: 2));
    expect(snapshot.preferences['pro_preview_v1'], true);
    expect(snapshot.preferences['themeMode'], 'dark');
    expect(snapshot.preferences['sortMode'], '自訂');
  });

  test('v1.9.0 wallet in secure storage is read with card styles intact', () async {
    FlutterSecureStorage.setMockInitialValues({
      WalletStore.key: File('$fixtures/wallet_storage.txt').readAsStringSync(),
    });
    expectV190Cards(await WalletStore().read());
  });

  test('a full backup made by v1.9.0 restores in v2.0.0', () async {
    SharedPreferences.setMockInitialValues({'favorites': ['something-else']});
    final prefs = await SharedPreferences.getInstance();
    final wallet = MemoryWallet();

    final backup = await AppBackup.decrypt(File('$fixtures/app_backup.bin').readAsBytesSync(), password);
    expect(backup.summary, (cards: 2, customEntries: 2, favorites: 3, reminders: 2));
    await restoreAppBackup(prefs, wallet, backup);

    expectV190Cards(wallet.cards);
    expect(prefs.getStringList('favorites'), ['starbucks', 'local-morning-cafe', 'ocard-sensen']);
    expect(decodeReminders(prefs.getString(remindersKey)!).last.minuteOfDay, 20 * 60 + 30);
    expect(decodeTags(prefs.getString('pro_tags_v1')!)['familymart'], {'常去'});
    expect(prefs.containsKey(appBackupJournal), false);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a wallet backup made by v1.9.0 restores in v2.0.0', () async {
    expectV190Cards(await WalletBackup.decrypt(File('$fixtures/wallet_backup.bin').readAsBytesSync(), password));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
