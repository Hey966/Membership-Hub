#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:?Pass an empty build directory}"
[[ "${2:-store}" == store && "$#" -le 2 ]] || {
    echo "Only the store build profile is supported." >&2
    exit 1
}
mkdir -p "$TARGET"
if [[ -n "$(find "$TARGET" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
    echo "Pass an empty build directory." >&2
    exit 1
fi
flutter create --no-pub --platforms=android,ios --org com.hey966 --project-name membership_hub "$TARGET"
rm -rf "$TARGET/test"
# The source uses SDK analyzer defaults, not the template flutter_lints package.
rm -f "$TARGET/analysis_options.yaml"
cp -R "$ROOT/lib" "$ROOT/assets" "$ROOT/test" "$TARGET/"
cp "$ROOT/pubspec.yaml" "$TARGET/"
cp "$ROOT/platform/android/MainActivity.kt" "$TARGET/android/app/src/main/kotlin/com/hey966/membership_hub/MainActivity.kt"
cp "$ROOT/platform/android/HubSmart.kt" "$TARGET/android/app/src/main/kotlin/com/hey966/membership_hub/HubSmart.kt"
mkdir -p "$TARGET/android/app/src/main/res/layout" "$TARGET/android/app/src/main/res/drawable" "$TARGET/android/app/src/main/res/xml"
cp "$ROOT/platform/android/hub_widget.xml" "$TARGET/android/app/src/main/res/layout/"
cp "$ROOT/platform/android/hub_widget_info.xml" "$TARGET/android/app/src/main/res/xml/"
cp "$ROOT/platform/android/hub_widget_background.xml" "$ROOT/platform/android/hub_widget_button.xml" "$TARGET/android/app/src/main/res/drawable/"
cp "$ROOT/platform/ios/HubSmart.swift" "$TARGET/ios/Runner/AppDelegate.swift"
# App icon (rendered from platform/icon/*.svg by tools/render_icons.py).
cp -R "$ROOT/platform/icon/android/." "$TARGET/android/app/src/main/res/"
ICONSET="$TARGET/ios/Runner/Assets.xcassets/AppIcon.appiconset"
for icon in "$ICONSET"/Icon-App-*.png; do
    cp "$ROOT/platform/icon/ios/$(basename "$icon")" "$icon"
done
python3 - "$TARGET" "$ROOT/assets/merchants.json" <<'PY'
import json, pathlib, sys, xml.etree.ElementTree as ET, plistlib
target=pathlib.Path(sys.argv[1])
manifest=target/'android/app/src/main/AndroidManifest.xml'
ns='http://schemas.android.com/apk/res/android'
ET.register_namespace('android',ns)
tree=ET.parse(manifest); root=tree.getroot()
permission=ET.Element('uses-permission',{f'{{{ns}}}name':'android.permission.INTERNET'})
root.insert(0,permission)
app=root.find('application')
app.set(f'{{{ns}}}allowBackup','false')
root.insert(0,ET.Element('uses-permission',{f'{{{ns}}}name':'android.permission.USE_BIOMETRIC'}))
root.insert(0,ET.Element('uses-permission',{f'{{{ns}}}name':'android.permission.POST_NOTIFICATIONS'}))
root.insert(0,ET.Element('uses-permission',{f'{{{ns}}}name':'android.permission.RECEIVE_BOOT_COMPLETED'}))
reminder=ET.SubElement(app,'receiver',{f'{{{ns}}}name':'.HubReminderReceiver',f'{{{ns}}}exported':'false'})
rf=ET.SubElement(reminder,'intent-filter')
ET.SubElement(rf,'action',{f'{{{ns}}}name':'android.intent.action.BOOT_COMPLETED'})
ET.SubElement(rf,'action',{f'{{{ns}}}name':'android.intent.action.MY_PACKAGE_REPLACED'})
widget=ET.SubElement(app,'receiver',{f'{{{ns}}}name':'.HubWidget',f'{{{ns}}}exported':'false',f'{{{ns}}}label':'Membership Hub'})
wf=ET.SubElement(widget,'intent-filter')
ET.SubElement(wf,'action',{f'{{{ns}}}name':'android.appwidget.action.APPWIDGET_UPDATE'})
ET.SubElement(widget,'meta-data',{f'{{{ns}}}name':'android.appwidget.provider',f'{{{ns}}}resource':'@xml/hub_widget_info'})
# AppCompat theme is required by AndroidX BiometricPrompt on older Android releases.
for stylefile in (target/'android/app/src/main/res').glob('values*/styles.xml'):
    styles=ET.parse(stylefile)
    for style in styles.getroot().findall('style'):
        if style.get('name') in ('LaunchTheme','NormalTheme'):
            style.set('parent','Theme.AppCompat.DayNight.NoActionBar')
    styles.write(stylefile,encoding='utf-8',xml_declaration=True)
root.find('application').set(f'{{{ns}}}label','Membership Hub')
queries=root.find('queries')
if queries is None: queries=ET.SubElement(root,'queries')
for m in json.loads(pathlib.Path(sys.argv[2]).read_text()):
    if m.get('androidPackage'): ET.SubElement(queries,'package',{f'{{{ns}}}name':m['androidPackage']})
# Omit legacy navigation and sideload bridge handlers from store builds.
activity=target/'android/app/src/main/kotlin/com/hey966/membership_hub/MainActivity.kt'
source=activity.read_text()
start=source.index('            if (call.method == "ocardNavigationDiagnostic")')
end=source.index('            if (call.method == "openPlayStore")',start)
source=source[:start]+source[end:]
for line in ['import android.provider.Settings','import androidx.core.content.FileProvider','import java.io.File']:
    source=source.replace(line+'\n','')
assert 'OcardNavigationService' not in source
assert 'installUpdate' not in source and 'requestInstallPermission' not in source
activity.write_text(source)

gradle=target/'android/app/build.gradle.kts'
source=gradle.read_text()
debug_signing='signingConfig = signingConfigs.getByName("debug")'
target_sdk='targetSdk = flutter.targetSdkVersion'
if source.count(debug_signing)!=1 or source.count(target_sdk)!=1:
    raise ValueError('Unexpected Flutter Android Gradle template')
gradle.write_text(source.replace(
    debug_signing, '// The store upload key signs the bundle in the release workflow.'
).replace(target_sdk,'targetSdk = maxOf(36, flutter.targetSdkVersion)'))

tree.write(manifest,encoding='utf-8',xml_declaration=True)
info=target/'ios/Runner/Info.plist'
with info.open('rb') as f: plist=plistlib.load(f)
plist['CFBundleDisplayName']='Membership Hub'
plist['NSFaceIDUsageDescription']='使用 Face ID 或裝置密碼解鎖本機會員錢包。'
plist['NSCameraUsageDescription']='掃描靜態會員條碼。 Scan static membership barcodes.'
# Google Sign-In for cloud backup returns to the app through the reversed iOS
# client ID. The same value is passed to Dart with
# --dart-define=GOOGLE_IOS_CLIENT_ID; without it iOS hides cloud backup.
import os, re
ios_client=os.environ.get('GOOGLE_IOS_CLIENT_ID','').strip()
if ios_client:
    suffix='.apps.googleusercontent.com'
    if not re.fullmatch(r'[0-9]+-[a-z0-9]+'+re.escape(suffix),ios_client):
        sys.exit('GOOGLE_IOS_CLIENT_ID must look like 123-abc.apps.googleusercontent.com')
    plist['GIDClientID']=ios_client
    plist['CFBundleURLTypes']=[{'CFBundleTypeRole':'Editor',
        'CFBundleURLSchemes':['com.googleusercontent.apps.'+ios_client[:-len(suffix)]]}]
with info.open('wb') as f: plistlib.dump(plist,f)
# Keychain sharing entitlement for signed iOS builds; unsigned CI remains unchanged.
entitlements=target/'ios/Runner/Wallet.entitlements'
with entitlements.open('wb') as f: plistlib.dump({'keychain-access-groups':['$(AppIdentifierPrefix)$(CFBundleIdentifier)']},f)
pbx=target/'ios/Runner.xcodeproj/project.pbxproj'
project=pbx.read_text()
project=project.replace('PRODUCT_BUNDLE_IDENTIFIER = com.hey966.membershipHub;', 'CODE_SIGN_ENTITLEMENTS = Runner/Wallet.entitlements;\n\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.hey966.membershipHub;')
pbx.write_text(project)
PY
cd "$TARGET"
flutter pub get
