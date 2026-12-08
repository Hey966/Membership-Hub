import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:membership_hub/cloud_page.dart';
import 'package:membership_hub/hub_language.dart';
import 'package:membership_hub/hub_ui.dart';
import 'package:membership_hub/main.dart';
import 'package:membership_hub/wallet.dart';
import 'package:membership_hub/wallet_data.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_page_test.dart' as cloud show Phone, settle, enable, cafe;
import 'home_screen_test.dart' as home show settle;
import 'support/fake_firebase_server.dart';
import 'wallet_page_test.dart' show FakeAuth, cafe, mall;
import 'wallet_page_test.dart' as wallet show settle;

/// Large system font, narrow phone, light and dark: every screen reachable
/// from the store build must lay out without overflow, label every button for
/// screen readers, keep tap targets at 48 dp and keep text contrast.
const scales = [1.0, 1.3, 2.0];
const width = 320.0;

void useScreen(WidgetTester tester, double scale, Brightness brightness) {
  tester.view.physicalSize = const Size(width * 3, 720 * 3);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

/// The visible part of the screen meets the guidelines.
Future<void> check(WidgetTester tester, String where, double scale) async {
  expect(tester.takeException(), isNull, reason: where);
  for (final guideline in [labeledTapTargetGuideline, androidTapTargetGuideline]) {
    await expectLater(tester, meetsGuideline(guideline), reason: where);
  }
  final contrast = await textContrastGuideline.evaluate(tester);
  if (!contrast.passed && !onlyCutOff(contrast.reason!, scale)) fail('$where: ${contrast.reason}');
}

/// Text cut in half by the edge of a scrolling list is measured against
/// whatever covers it, so its contrast is meaningless. Text counts as cut off
/// when less than one full line of it is on screen.
bool onlyCutOff(String reason, double scale) {
  final failures = RegExp(r'Rect\.fromLTRB\([-\d.]+, ([-\d.]+), [-\d.]+, ([-\d.]+)\)[\s\S]*?font size of (\d+(?:\.\d+)?)')
    .allMatches(reason).toList();
  return failures.isNotEmpty && failures.every((m) =>
    double.parse(m[2]!) - double.parse(m[1]!) < double.parse(m[3]!) * scale);
}

/// Checks a screen from the top to the very bottom.
Future<void> scan(WidgetTester tester, String where, double scale) async {
  // The page's own list: the tallest vertical scrollable on screen, not a
  // horizontal row of chips above it.
  ScrollPosition? vertical() {
    ScrollableState? best;
    for (final element in find.byType(Scrollable).hitTestable().evaluate()) {
      final state = (element as StatefulElement).state as ScrollableState;
      if (state.position.axis != Axis.vertical) continue;
      if (best == null || state.context.size!.height > best.context.size!.height) best = state;
    }
    return best?.position;
  }
  // A page that swaps its content keeps the old scroll offset: start at the top.
  vertical()?.jumpTo(0);
  await tester.pumpAndSettle();
  for (var i = 0; i < 300; i++) {
    await check(tester, '$where, screen ${i + 1}', scale);
    final position = vertical();
    if (position == null || position.pixels >= position.maxScrollExtent) return;
    position.jumpTo(position.pixels + position.viewportDimension * .8 > position.maxScrollExtent
      ? position.maxScrollExtent : position.pixels + position.viewportDimension * .8);
    await tester.pumpAndSettle();
  }
  fail('$where did not reach the bottom');
}

Future<void> back(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).last).pop();
  await tester.pumpAndSettle();
}

Widget themed(Brightness brightness, Widget home) =>
  MaterialApp(key: UniqueKey(), theme: HubDesign.theme(brightness), home: home);

void main() {
  tearDown(() => rootBundle.clear());
  setUp(() {
    hubLanguage.value = 'zh-TW';
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'Membership Hub', packageName: 'com.hey966.membership_hub',
      version: '2.0.0', buildNumber: '25', buildSignature: '', installerStore: 'com.android.vending');
  });

  for (final scale in scales) {
    for (final brightness in Brightness.values) {
      final label = 'font ×$scale, ${brightness.name}';

      testWidgets('main screens and settings pages, $label', (tester) async {
        final semantics = tester.ensureSemantics();
        useScreen(tester, scale, brightness);
        await tester.pumpWidget(const HubApp());
        await home.settle(tester);

        await tester.enterText(find.byType(TextField).first, '全家便利');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('其他入口').first);
        await tester.pumpAndSettle();
        await scan(tester, 'merchant details', scale);
        await back(tester);
        await tester.tap(find.byTooltip('清除搜尋'));
        await tester.pumpAndSettle();
        await scan(tester, 'home', scale);

        for (final tab in ['分類', '收藏', '設定']) {
          await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
          await tester.pumpAndSettle();
          await scan(tester, tab, scale);
        }
        for (final page in ['到期提醒', '使用統計', '新增自訂會員', '隱私與服務條款', '功能說明', '版本更新紀錄', '問題回報']) {
          final settings = find.byType(Scrollable).first;
          tester.state<ScrollableState>(settings).position.jumpTo(0);
          await tester.pumpAndSettle();
          final row = find.text(page);
          await tester.scrollUntilVisible(row, 200, scrollable: settings);
          await Scrollable.ensureVisible(tester.element(row.last), alignment: .4);
          await tester.pumpAndSettle();
          await tester.tap(row.last);
          await tester.pumpAndSettle();
          await scan(tester, page, scale);
          await back(tester);
        }
        semantics.dispose();
      });

      testWidgets('wallet, locked and unlocked, $label', (tester) async {
        final semantics = tester.ensureSemantics();
        LocalAuthPlatform.instance = FakeAuth();
        FlutterSecureStorage.setMockInitialValues({WalletStore.key: encodeWallet([cafe, mall])});
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        useScreen(tester, scale, brightness);
        await tester.pumpWidget(themed(brightness, const WalletPage()));
        await tester.pump();
        await scan(tester, 'locked wallet', scale);
        await tester.tap(find.text('解鎖會員錢包'));
        await wallet.settle(tester);
        await scan(tester, 'wallet', scale);
        await tester.tap(find.text(cafe.name));
        await wallet.settle(tester);
        await scan(tester, 'barcode', scale);
        semantics.dispose();
      });

      testWidgets('cloud backup, signed out and on, $label', (tester) async {
        final semantics = tester.ensureSemantics();
        final server = FakeFirebaseServer()
          ..validGoogleTokens['google-token-a'] = (uid: 'user-a', email: 'a@example.com');
        FlutterSecureStorage.setMockInitialValues({WalletStore.key: encodeWallet([cloud.cafe])});
        useScreen(tester, scale, brightness);
        final phone = cloud.Phone(server);
        await tester.pumpWidget(themed(brightness, CloudBackupPage(deps: phone.deps, preview: true)));
        await cloud.settle(tester);
        await scan(tester, 'cloud backup, signed out', scale);
        await cloud.enable(tester);
        await tester.pumpAndSettle();
        await scan(tester, 'cloud backup, on', scale);
        semantics.dispose();
      });
    }
  }
}
