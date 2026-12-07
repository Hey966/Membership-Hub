import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/merchant.dart';
import 'package:membership_hub/pro_access.dart';
import 'package:membership_hub/pro_data.dart';
import 'package:membership_hub/smart_data.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('batch tags keep the original when one merchant exceeds its limit', () {
    final original = {'a': {'old'}, 'b': {for (var i = 0; i < maxTagsPerMerchant; i++) '$i'}};
    expect(() => changeTags(original, {'a', 'b'}, 'new', add: true), throwsFormatException);
    expect(original['a'], {'old'});
    final next = changeTags(original, {'a'}, 'new', add: true);
    expect(hasTags(decodeTags(encodeTags(next))['a'], {'old', 'new'}), isTrue);
    expect(hasTags(next['b'], {'old', 'new'}), isFalse);
  });

  test('old wallet cards and reminders open with defaults; custom values round-trip', () {
    final card = WalletCard.fromJson({'id': '0123456789abcdef0123456789abcdef',
      'name': 'A', 'format': 'Code128', 'data': '001'});
    expect(card.color, 'default');
    final styled = WalletCard.fromJson({...card.toJson(), 'color': 'plum', 'symbol': 'star'});
    expect(decodeWallet(encodeWallet([styled])).single.symbol, 'star');
    expect(() => WalletCard.fromJson({...card.toJson(), 'symbol': 'other'}), throwsFormatException);
    final reminder = ExpiryReminder.fromJson({'id': '1', 'label': 'A', 'expiry': '2027-01-02', 'lead': 3});
    expect(reminder.notifyAt, DateTime(2026, 12, 30, 9));
    final custom = ExpiryReminder.fromJson({...reminder.toJson(), 'minute': 1439});
    expect(decodeReminders(encodeReminders([custom])).single.notifyAt, DateTime(2026, 12, 30, 23, 59));
    expect(() => ExpiryReminder.fromJson({...reminder.toJson(), 'minute': 1440}), throwsFormatException);
  });

  test('usage breakdown retains ungrouped launches and ignores deleted merchants', () {
    const merchants = [Merchant(id: 'a', name: 'A', category: 'Food'), Merchant(id: 'b', name: 'B', category: 'Food')];
    final rows = usageBreakdown(merchants, {'a': 4, 'b': 2, 'deleted': 9}, {'a': 'Home'}, byGroup: true);
    expect(rows.map((row) => row.key), ['Home', null]);
    expect(rows.map((row) => row.value), [4, 2]);
  });

  test('store ignores local preview and only honors current verification', () async {
    SharedPreferences.setMockInitialValues({'pro_preview_v1': true, 'pro_recheck_v1': true});
    final prefs = await SharedPreferences.getInstance();
    var answer = StoreAccess.verified;
    final requests = <bool>[];
    final pro = ProAccess(prefs: prefs, isStore: true,
      updateWidget: (_) async {}, readStore: (restore) async { requests.add(restore); return answer; });
    addTearDown(pro.dispose);
    expect(pro.enabled, isFalse);
    await pro.refresh(restore: true);
    expect(pro.enabled, isTrue);
    answer = StoreAccess.absent;
    await pro.refresh(restore: false);
    expect(pro.enabled, isFalse);
    expect(requests, [true, false]);
  });
}
