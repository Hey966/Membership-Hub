// Fictional data for the Play screenshots in docs/play-screenshots.md.
// Store names are made up, links use example.com, and barcodes use the GS1
// in-store prefixes 20-29, so nothing points at a real store or member.
import 'dart:convert';

import 'package:membership_hub/app_backup.dart';
import 'package:membership_hub/entry_tools.dart' show manualOrderKey;
import 'package:membership_hub/merchant.dart';
import 'package:membership_hub/smart_data.dart';
import 'package:membership_hub/smart_pages.dart' show remindersKey;
import 'package:membership_hub/wallet_data.dart';

/// Protects fictional data only. It is published in docs/play-screenshots.md
/// so the person taking screenshots can restore the file.
const screenshotSamplePassword = 'membership hub sample';
const screenshotSampleGroup = '範例店家';

const _shops = [
  ('morning-cafe', '晨光咖啡', '飲料', 12),
  ('forest-bakery', '小森烘焙', '餐飲', 5),
  ('orange-tea', '橘子茶屋', '飲料', 8),
  ('galaxy-mall', '星河百貨', '百貨', 2),
  ('green-leaf', '綠葉藥妝', '美妝', 1),
  ('sea-breeze', '海風餐酒', '餐飲', 1),
];
const _favorites = {'morning-cafe', 'forest-bakery', 'orange-tea'};

String _id(String slug) => 'local-sample-$slug';

/// The full backup to restore before taking screenshots. Reminder dates count
/// from [today], so build the file on the day of the shoot.
AppBackup screenshotSample(DateTime today) {
  final day = calendarDate(today);
  final custom = [
    for (final (slug, name, category, _) in _shops)
      Merchant.fromJson({
        'id': _id(slug),
        'name': name,
        'category': category,
        'keywords': [name.substring(0, 2)],
        'web': 'https://example.com/$slug',
      }),
  ];
  final reminders = [
    ExpiryReminder(id: '1', label: '晨光咖啡 生日券', expiry: day.add(const Duration(days: 5)), lead: 3),
    ExpiryReminder(id: '2', label: '星河百貨 點數到期', expiry: day.add(const Duration(days: 20)), lead: 7),
    ExpiryReminder(id: '3', label: '綠葉藥妝 年度會員', expiry: day.add(const Duration(days: 90)), lead: 14),
  ];
  final cards = [
    const WalletCard(id: '5a3c0e1f2b4d6a8c9e0f1a2b3c4d5e01', name: '晨光咖啡 會員卡', format: 'EAN13',
      data: '2001234567893', color: 'teal', symbol: 'cafe'),
    const WalletCard(id: '5a3c0e1f2b4d6a8c9e0f1a2b3c4d5e02', name: '星河百貨 VIP', format: 'Code128',
      data: 'GM-2026-0001', color: 'plum', symbol: 'shop'),
    const WalletCard(id: '5a3c0e1f2b4d6a8c9e0f1a2b3c4d5e03', name: '綠葉藥妝 集點卡', format: 'EAN13',
      data: '2900000123458', color: 'amber', symbol: 'star'),
    const WalletCard(id: '5a3c0e1f2b4d6a8c9e0f1a2b3c4d5e04', name: '橘子茶屋', format: 'EAN8',
      data: '20123451', symbol: 'cafe'),
  ];
  return AppBackup(validateBackupPreferences({
    'custom': jsonEncode(custom.map((m) => m.toJson()).toList()),
    'favorites': [for (final (slug, _, _, _) in _shops) if (_favorites.contains(slug)) _id(slug)],
    'counts': jsonEncode({for (final (slug, _, _, count) in _shops) _id(slug): count}),
    'smart_groups_v1': jsonEncode({for (final (slug, _, _, _) in _shops) _id(slug): screenshotSampleGroup}),
    'pro_tags_v1': '{}',
    remindersKey: encodeReminders(reminders),
    manualOrderKey: <String>[],
    'sortMode': '常用',
    'gridView': true,
    'hub_language': 'zh-TW',
    'themeMode': 'system',
    'pro_preview_v1': false,
    'pro_widget_v1': 'reminders',
  }), cards);
}
