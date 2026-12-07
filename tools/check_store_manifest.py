import argparse
import pathlib
import re
import xml.etree.ElementTree as ET

parser = argparse.ArgumentParser()
parser.add_argument('manifest', type=pathlib.Path)
parser.add_argument('--pubspec', type=pathlib.Path,
                    help='Check the compiled bundle version, application ID, and target API')
args = parser.parse_args()
root = ET.parse(args.manifest).getroot()
ns = '{http://schemas.android.com/apk/res/android}'
prohibited = {
    'android.permission.REQUEST_INSTALL_PACKAGES',
    'android.permission.INSTALL_PACKAGES',
    'android.accessibilityservice.AccessibilityService',
    'com.android.vending.BILLING',
    'android.permission.BIND_ACCESSIBILITY_SERVICE',
    'android.permission.QUERY_ALL_PACKAGES',
    'android.permission.READ_MEDIA_IMAGES',
    'android.permission.READ_MEDIA_VIDEO',
    'android.permission.READ_MEDIA_VISUAL_USER_SELECTED',
    'android.permission.READ_EXTERNAL_STORAGE',
    'android.permission.WRITE_EXTERNAL_STORAGE',
}
for node in root.iter():
    name = node.get(ns+'name', '')
    permission = node.get(ns+'permission', '')
    authorities = node.get(ns+'authorities', '')
    if (name in prohibited or permission in prohibited or
            'OcardNavigationService' in name or authorities.endswith('.updates')):
        raise SystemExit('Forbidden store component: ' + name + ' ' + permission + ' ' + authorities)

if args.pubspec:
    version, build = re.search(
        r'^version: (\d+\.\d+\.\d+)\+(\d+)$',
        args.pubspec.read_text(), re.M,
    ).groups()
    if (root.get('package') != 'com.hey966.membership_hub'
            or root.get(ns+'versionName') != version
            or root.get(ns+'versionCode') != build):
        raise SystemExit('The Android bundle package or version does not match the store release.')
    sdk = root.find('uses-sdk')
    if sdk is None or int(sdk.get(ns+'targetSdkVersion', '0')) < 36:
        raise SystemExit('The store bundle must target Android API 36 or higher.')

print('Store manifest verified.')
