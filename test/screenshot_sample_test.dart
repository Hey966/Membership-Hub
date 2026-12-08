import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/app_backup.dart';
import 'package:membership_hub/merchant.dart';
import 'package:membership_hub/smart_data.dart';
import 'package:membership_hub/smart_pages.dart' show remindersKey;

import 'support/screenshot_sample.dart';

/// Checks the screenshot sample. With SAMPLE_BACKUP_OUT set, also writes the
/// encrypted full backup there (see docs/play-screenshots.md).
void main() {
  final today = DateTime(2026, 12, 8);

  test('the sample matches the screenshot plan', () {
    final sample = screenshotSample(today);
    expect(sample.summary, (cards: 4, customEntries: 6, favorites: 3, reminders: 3));
    final custom = Merchant.decode(sample.preferences['custom'] as String);
    expect(custom.map((m) => m.name), ['晨光咖啡', '小森烘焙', '橘子茶屋', '星河百貨', '綠葉藥妝', '海風餐酒']);
    expect(custom.every((m) => Uri.parse(m.web).host == 'example.com'), isTrue);
    expect(decodeGroups(sample.preferences['smart_groups_v1'] as String).values.toSet(), {screenshotSampleGroup});
    final reminders = decodeReminders(sample.preferences[remindersKey] as String);
    expect(reminders.map((r) => calendarDays(r.expiry, today)), [5, 20, 90]);
    expect(reminders.map((r) => r.lead), [3, 7, 14]);
    expect(sample.cards.map((c) => c.data), ['2001234567893', 'GM-2026-0001', '2900000123458', '20123451']);
  });

  test('the sample uses no real merchant from the catalog', () async {
    final catalog = Merchant.decode(await File('assets/merchants.json').readAsString());
    final names = catalog.map((m) => Merchant.normalize(m.name)).toSet();
    final ids = catalog.map((m) => m.id).toSet();
    final sample = screenshotSample(today);
    for (final m in Merchant.decode(sample.preferences['custom'] as String)) {
      expect(names, isNot(contains(Merchant.normalize(m.name))), reason: m.name);
      expect(ids, isNot(contains(m.id)));
    }
    for (final card in sample.cards) {
      if (card.format.startsWith('EAN')) expect(int.parse(card.data.substring(0, 2)), inInclusiveRange(20, 29));
    }
  });

  test('the sample survives encryption and restores in the app format', () async {
    final out = Platform.environment['SAMPLE_BACKUP_OUT'];
    final sample = screenshotSample(out == null ? today : DateTime.now());
    final bytes = await sample.encrypt(screenshotSamplePassword);
    expect(bytes.length, lessThan(appBackupMaxBytes));
    final restored = await AppBackup.decrypt(bytes, screenshotSamplePassword);
    expect(restored.summary, sample.summary);
    expect(jsonEncode(restored.preferences), jsonEncode(sample.preferences));
    expect(restored.cards.map((c) => c.toJson()), sample.cards.map((c) => c.toJson()));
    if (out != null) await File(out).writeAsBytes(bytes);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
