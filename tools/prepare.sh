#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:?Pass an empty build directory}"
mkdir -p "$TARGET"
flutter create --no-pub --platforms=android,ios --org com.hey966 --project-name membership_hub "$TARGET"
rm -rf "$TARGET/test"
# The source uses SDK analyzer defaults, not the template flutter_lints package.
rm -f "$TARGET/analysis_options.yaml"
cp -R "$ROOT/lib" "$ROOT/assets" "$ROOT/test" "$TARGET/"
cp "$ROOT/pubspec.yaml" "$TARGET/"
cp "$ROOT/platform/android/MainActivity.kt" "$TARGET/android/app/src/main/kotlin/com/hey966/membership_hub/MainActivity.kt"
cp "$ROOT/platform/android/OcardNavigationService.kt" "$TARGET/android/app/src/main/kotlin/com/hey966/membership_hub/OcardNavigationService.kt"
mkdir -p "$TARGET/android/app/src/main/res/xml"
cp "$ROOT/platform/android/ocard_navigation.xml" "$TARGET/android/app/src/main/res/xml/ocard_navigation.xml"
python3 - "$TARGET" "$ROOT/assets/merchants.json" <<'PY'
import json, pathlib, sys, xml.etree.ElementTree as ET, plistlib
target=pathlib.Path(sys.argv[1])
manifest=target/'android/app/src/main/AndroidManifest.xml'
ns='http://schemas.android.com/apk/res/android'
ET.register_namespace('android',ns)
tree=ET.parse(manifest); root=tree.getroot()
permission=ET.Element('uses-permission',{f'{{{ns}}}name':'android.permission.INTERNET'})
root.insert(0,permission)
root.insert(0,ET.Element('uses-permission',{f'{{{ns}}}name':'android.permission.REQUEST_INSTALL_PACKAGES'}))
app=root.find('application')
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
tree.write(manifest,encoding='utf-8',xml_declaration=True)
info=target/'ios/Runner/Info.plist'
with info.open('rb') as f: plist=plistlib.load(f)
plist['CFBundleDisplayName']='Membership Hub'
with info.open('wb') as f: plistlib.dump(plist,f)
PY
cd "$TARGET"
flutter pub get
