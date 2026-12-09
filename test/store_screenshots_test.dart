// Renders the Play Store screenshots planned in docs/play-screenshots.md from
// the real screens and the fictional sample data. Skipped in normal runs:
// tools/store_screenshots.sh sets STORE_SCREENSHOTS_FONT to a CJK font and
// runs this with --update-goldens, then frames the images with captions.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/main.dart';
import 'package:membership_hub/smart_pages.dart' show smartChannel;
import 'package:membership_hub/wallet_data.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen_test.dart' as home show settle;
import 'support/screenshot_sample.dart';
import 'wallet_page_test.dart' show FakeAuth;
import 'wallet_page_test.dart' as wallet show settle;

final font = Platform.environment['STORE_SCREENSHOTS_FONT'];
final icons = Platform.environment['STORE_SCREENSHOTS_ICONS'];

Future<void> load(String family, String path) async {
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
  await loader.load();
}

Future<void> shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp).first, matchesGoldenFile('store_screenshots/$name.png'));
}

Future<void> openSetting(WidgetTester tester, String row) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('設定')));
  await tester.pumpAndSettle();
  final settings = find.byType(Scrollable).first;
  await tester.scrollUntilVisible(find.text(row), 200, scrollable: settings);
  await Scrollable.ensureVisible(tester.element(find.text(row).last), alignment: .4);
  await tester.pumpAndSettle();
  await tester.tap(find.text(row).last);
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).last).pop();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    if (font == null) return;
    await load('Roboto', font!);
    if (icons != null) await load('MaterialIcons', icons!);
  });
  tearDown(() => rootBundle.clear());

  for (final brightness in Brightness.values) {
    testWidgets('store screenshots, ${brightness.name}', (tester) async {
      hubLanguage.value = 'zh-TW';
      PackageInfo.setMockInitialValues(appName: 'Membership Hub', packageName: 'com.hey966.membership_hub',
        version: '2.0.0', buildNumber: '25', buildSignature: '', installerStore: 'com.android.vending');
      final sample = screenshotSample(DateTime.now());
      SharedPreferences.setMockInitialValues(sample.preferences);
      FlutterSecureStorage.setMockInitialValues({WalletStore.key: encodeWallet(sample.cards)});
      LocalAuthPlatform.instance = FakeAuth();
      // As on a phone where reminder notifications are allowed.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(smartChannel, (call) async => true);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(smartChannel, null));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      // A 1080-pixel-wide phone screen; the caption band goes above it.
      tester.view.physicalSize = const Size(1080, 1620);
      tester.view.devicePixelRatio = 2.625;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final prefix = brightness == Brightness.dark ? 'dark-' : '';

      await tester.pumpWidget(const HubApp());
      await home.settle(tester);

      // 1. Home, filtered to the sample group so no real store shows.
      // The page list: the tallest vertical scrollable (the search field has one too).
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
      for (var i = 0; i < 20 && find.byType(ChoiceChip).evaluate().isEmpty; i++) {
        await tester.drag(list, const Offset(0, -200));
        await tester.pumpAndSettle();
      }
      final chip = find.widgetWithText(ChoiceChip, '自訂：$screenshotSampleGroup');
      final row = find.ancestor(of: find.byType(ChoiceChip).first, matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(chip, 120, scrollable: row);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      // Show the sample stores rather than the filter chips above them.
      final position = tester.state<ScrollableState>(list).position;
      position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.textContaining('所有會員'), 100, scrollable: list);
      position.jumpTo(position.pixels + 40);
      await shot(tester, '${prefix}1-home');
      if (brightness == Brightness.dark) return;

      // 2. Search.
      await tester.enterText(find.byType(TextField).first, '晨光');
      await shot(tester, '2-search');

      // 3. Merchant details.
      await tester.tap(find.byTooltip('其他入口').first);
      await shot(tester, '3-details');
      await back(tester);

      // 4 and 5. Wallet and a barcode.
      await openSetting(tester, '會員錢包');
      await tester.tap(find.text('解鎖會員錢包'));
      await wallet.settle(tester);
      await shot(tester, '4-wallet');
      await tester.tap(find.text('晨光咖啡 會員卡'));
      await wallet.settle(tester);
      await shot(tester, '5-barcode');
      await back(tester);

      // 6. Reminders.
      await openSetting(tester, '到期提醒');
      final last = find.text('綠葉藥妝 年度會員');
      await tester.scrollUntilVisible(last, 200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last);
      await Scrollable.ensureVisible(tester.element(last), alignment: .95);
      await shot(tester, '6-reminders');
    }, skip: font == null);
  }
}
