import pathlib, sys, xml.etree.ElementTree as ET

path=pathlib.Path(sys.argv[1])
root=ET.parse(path).getroot()
ns='{http://schemas.android.com/apk/res/android}'
for node in root.iter():
    name=node.get(ns+'name','')
    permission=node.get(ns+'permission','')
    authorities=node.get(ns+'authorities','')
    if name in ('android.permission.REQUEST_INSTALL_PACKAGES','android.permission.BIND_ACCESSIBILITY_SERVICE') or 'OcardNavigationService' in name or permission=='android.permission.BIND_ACCESSIBILITY_SERVICE' or authorities.endswith('.updates'):
        raise SystemExit('Forbidden store component: '+name+' '+permission+' '+authorities)
print('Store manifest verified: no external installer or accessibility service.')
