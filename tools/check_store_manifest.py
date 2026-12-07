import pathlib
import sys
import xml.etree.ElementTree as ET

path = pathlib.Path(sys.argv[1])
allow_test_billing = len(sys.argv) == 3 and sys.argv[2] == 'store-test'
root = ET.parse(path).getroot()
ns = '{http://schemas.android.com/apk/res/android}'
prohibited = {
    'android.permission.REQUEST_INSTALL_PACKAGES',
    'android.permission.BIND_ACCESSIBILITY_SERVICE',
    'android.permission.QUERY_ALL_PACKAGES',
    'android.permission.READ_MEDIA_IMAGES',
    'android.permission.READ_MEDIA_VIDEO',
    'android.permission.READ_MEDIA_VISUAL_USER_SELECTED',
    'android.permission.READ_EXTERNAL_STORAGE',
    'android.permission.WRITE_EXTERNAL_STORAGE',
}
if not allow_test_billing:
    prohibited.add('com.android.vending.BILLING')

for node in root.iter():
    name = node.get(ns+'name', '')
    permission = node.get(ns+'permission', '')
    authorities = node.get(ns+'authorities', '')
    if (name in prohibited or permission in prohibited or
            'OcardNavigationService' in name or authorities.endswith('.updates')):
        raise SystemExit('Forbidden store component: ' + name + ' ' + permission + ' ' + authorities)

print('Store manifest verified.')
