"""Observe scheduled reviews in an isolated API 33 emulator with no network probes."""
import re
import subprocess
import time
from pathlib import Path
from xml.etree import ElementTree

PACKAGE = 'dev.failuremind.rc4'
JOB = '84321'


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=60)


def shell(*args):
    return adb('shell', *args).decode().strip()


def tap(label):
    for _ in range(10):
        time.sleep(1)
        try:
            shell('uiautomator', 'dump', '/sdcard/preview.xml')
            root = ElementTree.fromstring(adb('exec-out', 'cat', '/sdcard/preview.xml'))
        except (ElementTree.ParseError, subprocess.CalledProcessError):
            continue
        for node in root.iter('node'):
            if label in (node.get('text','') + ' ' + node.get('content-desc','')):
                x, y, right, bottom = map(int, re.findall(r'\d+', node.get('bounds')))
                shell('input', 'tap', str((x + right)//2), str((y + bottom)//2))
                return
    raise AssertionError(label)


def notified():
    return '|' + PACKAGE + '|' + JOB + '|' in shell('cmd', 'notification', 'list')


def dispatch():
    assert 'Running job' in shell('cmd', 'jobscheduler', 'run', '-f', PACKAGE, JOB)
    time.sleep(5)


def burst():
    for _ in range(5):
        shell('am', 'start', '-W', '-n', component)
        time.sleep(1)
        shell('input', 'keyevent', '3')
        time.sleep(1)


def capture(name):
    Path(name + '.png').write_bytes(adb('exec-out', 'screencap', '-p'))


previous = Path('previous/FailureMind-RC3.apk')
if previous.exists():
    adb('install', '-r', str(previous))
adb('install', '-r', 'apk/FailureMind-RC4-Preview4.apk')
if previous.exists():
    for package in ('dev.failuremind.failuremind', PACKAGE):
        assert shell('pm', 'path', package).startswith('package:')
    print('Both RC3 and RC4 are installed')
shell('svc', 'power', 'stayon', 'true')
shell('settings', 'put', 'system', 'screen_off_timeout', '1800000')
shell('pm', 'grant', PACKAGE, 'android.permission.POST_NOTIFICATIONS')
shell('appops', 'set', PACKAGE, 'GET_USAGE_STATS', 'allow')
for target in ('com.android.documentsui', 'com.android.calendar', 'com.android.settings'):
    component = shell('cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN',
                      '-c', 'android.intent.category.LAUNCHER', target).splitlines()[-1]
    if component.startswith(target + '/'):
        break
else:
    raise AssertionError('No suitable launcher activity for the review test')
print('Watching', target)
shell('am', 'start', '-W', '-n', PACKAGE + '/.MainActivity')
tap('Apps')
tap(target)
tap('Watch for repeated activity')
start = time.monotonic()
time.sleep(3)
capture('watch')
assert 'AppReviewJob' in shell('dumpsys', 'jobscheduler')
assert not notified()
shell('input', 'keyevent', '3')
burst()
while not notified() and time.monotonic() - start < 1320:
    time.sleep(15)
natural = notified()
print('Natural notification observed:', natural, 'after', round(time.monotonic()-start), 'seconds')
if not natural:
    print('Testing controlled dispatch separately after observation window')
    dispatch()
assert notified()
shell('cmd', 'statusbar', 'expand-notifications')
time.sleep(2)
capture('review-alert')
tap('Repeated short activity')
time.sleep(3)
assert not notified()
shell('input', 'keyevent', '3')
dispatch()
assert not notified(), 'Duplicate alert'
burst()
dispatch()
assert notified(), 'Expected a new alert'
shell('am', 'start', '-W', '-n', PACKAGE + '/.MainActivity')
tap('Apps')
tap('Stop')
time.sleep(3)
capture('stopped')
assert not notified()
current = shell('dumpsys', 'jobscheduler').split('Job history:')[0]
assert not any('JOB #' in line and '/84321:' in line and 'AppReviewJob' in line for line in current.splitlines())
print('Controlled duplicate prevention, repeat activity and cancellation passed')
assert natural, 'No natural alert within 22 minutes'
