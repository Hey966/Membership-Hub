#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:?Pass an empty build directory}"
PROFILE="${2:-github}"
[[ "$PROFILE" == github || "$PROFILE" == store || "$PROFILE" == store-test || "$PROFILE" == preview ]] || { echo "Unknown distribution profile"; exit 1; }
mkdir -p "$TARGET"
flutter create --no-pub --platforms=android,ios --org com.hey966 --project-name membership_hub "$TARGET"
rm -rf "$TARGET/test"
# The source uses SDK analyzer defaults, not the template flutter_lints package.
rm -f "$TARGET/analysis_options.yaml"
cp -R "$ROOT/lib" "$ROOT/assets" "$ROOT/test" "$TARGET/"
cp "$ROOT/pubspec.yaml" "$TARGET/"
cp "$ROOT/platform/android/MainActivity.kt" "$TARGET/android/app/src/main/kotlin/com/hey966/membership_hub/MainActivity.kt"
cp "$ROOT/platform/android/OcardNavigationService.kt" "$TARGET/android/app/src/main/kotlin/com/hey966/membership_hub/OcardNavigationService.kt"
cp "$ROOT/platform/android/HubSmart.kt" "$TARGET/android/app/src/main/kotlin/com/hey966/membership_hub/HubSmart.kt"
mkdir -p "$TARGET/android/app/src/main/res/layout" "$TARGET/android/app/src/main/res/drawable" "$TARGET/android/app/src/main/res/xml"
cp "$ROOT/platform/android/hub_widget.xml" "$TARGET/android/app/src/main/res/layout/"
cp "$ROOT/platform/android/hub_widget_info.xml" "$TARGET/android/app/src/main/res/xml/"
cp "$ROOT/platform/android/hub_widget_background.xml" "$ROOT/platform/android/hub_widget_button.xml" "$TARGET/android/app/src/main/res/drawable/"
cp "$ROOT/platform/ios/HubSmart.swift" "$TARGET/ios/Runner/AppDelegate.swift"
mkdir -p "$TARGET/android/app/src/main/res/xml"
cp "$ROOT/platform/android/ocard_navigation.xml" "$TARGET/android/app/src/main/res/xml/ocard_navigation.xml"
python3 - "$TARGET" "$ROOT/assets/merchants.json" "$PROFILE" <<'PY'
import json, os, pathlib, re, sys, xml.etree.ElementTree as ET, plistlib, shutil, urllib.parse
target=pathlib.Path(sys.argv[1])
preview=sys.argv[3]=='preview'
store=sys.argv[3] in ('store','store-test','preview')
store_test=sys.argv[3]=='store-test'
manifest=target/'android/app/src/main/AndroidManifest.xml'
ns='http://schemas.android.com/apk/res/android'
ET.register_namespace('android',ns)
tree=ET.parse(manifest); root=tree.getroot()
permission=ET.Element('uses-permission',{f'{{{ns}}}name':'android.permission.INTERNET'})
root.insert(0,permission)
root.insert(0,ET.Element('uses-permission',{f'{{{ns}}}name':'android.permission.REQUEST_INSTALL_PACKAGES'}))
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
service=ET.SubElement(app,'service',{f'{{{ns}}}name':'.OcardNavigationService',f'{{{ns}}}label':'Membership Hub — Ocard',f'{{{ns}}}exported':'true',f'{{{ns}}}permission':'android.permission.BIND_ACCESSIBILITY_SERVICE'})
intent_filter=ET.SubElement(service,'intent-filter')
ET.SubElement(intent_filter,'action',{f'{{{ns}}}name':'android.accessibilityservice.AccessibilityService'})
ET.SubElement(service,'meta-data',{f'{{{ns}}}name':'android.accessibilityservice',f'{{{ns}}}resource':'@xml/ocard_navigation'})
values=target/'android/app/src/main/res/values'
values.mkdir(parents=True,exist_ok=True)
(values/'ocard_navigation_strings.xml').write_text('<resources><string name="ocard_navigation_description">僅在手動點選 Ocard 商家後，協助進入 Ocard 會員卡。最多 18 秒，不儲存或傳輸畫面、帳密、點數及條碼。</string></resources>',encoding='utf-8')

provider=ET.SubElement(app,'provider',{f'{{{ns}}}name':'androidx.core.content.FileProvider',f'{{{ns}}}authorities':'\u0024{applicationId}.updates',f'{{{ns}}}exported':'false',f'{{{ns}}}grantUriPermissions':'true'})
ET.SubElement(provider,'meta-data',{f'{{{ns}}}name':'android.support.FILE_PROVIDER_PATHS',f'{{{ns}}}resource':'@xml/update_paths'})
xml=target/'android/app/src/main/res/xml'
xml.mkdir(parents=True,exist_ok=True)
(xml/'update_paths.xml').write_text('<paths><cache-path name="updates" path="." /></paths>')
root.find('application').set(f'{{{ns}}}label','Membership Hub')
queries=root.find('queries')
if queries is None: queries=ET.SubElement(root,'queries')
for m in json.loads(pathlib.Path(sys.argv[2]).read_text()):
    if m.get('androidPackage'): ET.SubElement(queries,'package',{f'{{{ns}}}name':m['androidPackage']})
if store:
    # Physically omit the Android accessibility and APK installer surfaces.
    for child in list(root):
        if child.tag=='uses-permission' and child.get(f'{{{ns}}}name')=='android.permission.REQUEST_INSTALL_PACKAGES':
            root.remove(child)
    app.remove(service)
    app.remove(provider)
    kotlin=target/'android/app/src/main/kotlin/com/hey966/membership_hub'
    activity=kotlin/'MainActivity.kt'
    source=activity.read_text()
    start=source.index('            if (call.method == "ocardNavigationDiagnostic")')
    end=source.index('            if (call.method == "openPlayStore")',start)
    source=source[:start]+source[end:]
    for line in ['import android.provider.Settings','import androidx.core.content.FileProvider','import java.io.File']:
        source=source.replace(line+'\n','')
    assert 'OcardNavigationService' not in source
    assert 'installUpdate' not in source and 'requestInstallPermission' not in source
    activity.write_text(source)
    if store_test:
        repo=pathlib.Path(sys.argv[2]).resolve().parent.parent
        shutil.copy(repo/'platform/android/StorePro.kt',kotlin/'StorePro.kt')
        hook='// Store profile registers its read-only billing channel here.'
        assert source.count(hook)==1
        activity.write_text(source.replace(hook,'StorePro.register(this,flutterEngine.dartExecutor.binaryMessenger)'))
        gradle=target/'android/app/build.gradle.kts'
        with gradle.open('a') as f:
            f.write('\ndependencies { implementation("com.android.billingclient:billing:8.2.1") }\n')
        endpoint=os.environ.get('PLAY_SANDBOX_VERIFIER','')
        if endpoint:
            u=urllib.parse.urlsplit(endpoint)
            if u.scheme!='https' or not u.hostname or u.username or u.password or u.port or u.query or u.fragment or u.path!='/api/verify-pro':
                raise ValueError('Invalid sandbox verifier HTTPS endpoint')
        resources=ET.Element('resources')
        ET.SubElement(resources,'string',{'name':'pro_test_verifier','translatable':'false'}).text=endpoint
        ET.ElementTree(resources).write(values/'pro_test_verifier.xml',encoding='utf-8')
        delegate=target/'ios/Runner/AppDelegate.swift'
        swift=delegate.read_text()
        hook='        smartChannel = channel'
        assert swift.count(hook)==1
        delegate.write_text(swift.replace(hook,hook+'\n        Self.registerProStore(registrar.messenger())')+'\n'+(repo/'platform/ios/StorePro.swift').read_text())
    (kotlin/'OcardNavigationService.kt').unlink()
    (xml/'ocard_navigation.xml').unlink()
    (xml/'update_paths.xml').unlink()
    (values/'ocard_navigation_strings.xml').unlink()
(target/'lib/build_profile.dart').write_text(
    f'bool get storeBuild => {str(store).lower()};\n'
    f'bool get storeTestBuild => {str(store_test).lower()};\n')

if preview:
    # Debug certificates can differ between CI runners. A unique ID lets the
    # preview install beside any previous build without modifying its storage.
    run_id=os.environ.get('PREVIEW_INSTALL_ID','')
    if not re.fullmatch(r'[0-9]{1,20}_[0-9]{1,4}',run_id):
        raise ValueError('PREVIEW_INSTALL_ID must be <run ID>_<attempt>')
    app.set(f'{{{ns}}}label','Membership Hub 預覽')
    widget.set(f'{{{ns}}}label','Membership Hub 預覽')
    name_attr=f'{{{ns}}}name'
    for component in app:
        name=component.get(name_attr,'')
        if component.tag in ('activity','receiver') and name.startswith('.'):
            component.set(name_attr,'com.hey966.membership_hub'+name)
    gradle=target/'android/app/build.gradle.kts'
    source=gradle.read_text()
    marker='applicationId = "com.hey966.membership_hub"'
    if source.count(marker)!=1:
        raise ValueError('Unexpected Android application ID template')
    gradle.write_text(source.replace(marker, f'applicationId = "com.hey966.membership_hub.preview.r{run_id}"'))

tree.write(manifest,encoding='utf-8',xml_declaration=True)
info=target/'ios/Runner/Info.plist'
with info.open('rb') as f: plist=plistlib.load(f)
plist['CFBundleDisplayName']='Membership Hub'
plist['NSFaceIDUsageDescription']='使用 Face ID 或裝置密碼解鎖本機會員錢包。'
plist['NSCameraUsageDescription']='掃描靜態會員條碼。 Scan static membership barcodes.'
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
