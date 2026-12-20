"""Find a visible launcher row on either the minimal or full API 33 image."""
import subprocess
import time
from xml.etree import ElementTree


def visible_target(adb):
    candidates = ('com.android.calendar', 'com.android.documentsui', 'com.android.settings',
                  'com.android.deskclock', 'com.android.contacts')
    for _ in range(12):
        time.sleep(1)
        try:
            adb('shell', 'uiautomator', 'dump', '/sdcard/targets.xml')
            xml = adb('exec-out', 'cat', '/sdcard/targets.xml')
            root = ElementTree.fromstring(xml)
        except (ElementTree.ParseError, subprocess.CalledProcessError):
            continue
        for target in candidates:
            if any(target in (n.get('text','') + ' ' + n.get('content-desc',''))
                   for n in root.iter('node')):
                resolved = adb('shell','cmd','package','resolve-activity','--brief','-a',
                               'android.intent.action.MAIN','-c','android.intent.category.LAUNCHER',
                               target).decode().splitlines()
                if resolved and resolved[-1].startswith(target + '/'):
                    print('Selected visible test app', target)
                    return target, resolved[-1]
    raise AssertionError('No supported launcher app visible')
