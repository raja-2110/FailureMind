"""Real scheduling test against the original RC3 binary in a disposable emulator."""
import re
import subprocess
import time
from pathlib import Path
from xml.etree import ElementTree

APP = 'dev.failuremind.failuremind'
JOB = '84321'

def adb(*args):
    return subprocess.check_output(['adb',*args],timeout=60)

def shell(*args):
    return adb('shell',*args).decode().strip()

def capture(name):
    Path(name+'.png').write_bytes(adb('exec-out','screencap','-p'))

def locate(label, tap=False):
    for attempt in range(6):
        time.sleep(1)
        try:
            shell('uiautomator','dump','/sdcard/watch.xml')
            root = ElementTree.fromstring(adb('exec-out','cat','/sdcard/watch.xml'))
        except (ElementTree.ParseError,subprocess.CalledProcessError):
            continue
        for node in root.iter('node'):
            if label in (node.get('text','')+' '+node.get('content-desc','')):
                if tap:
                    x,y,r,b=map(int,re.findall(r'\d+',node.get('bounds')))
                    shell('input','tap',str((x+r)//2),str((y+b)//2))
                print('Found',label)
                return
    raise AssertionError(label)

def alert():
    return '|'+APP+'|'+JOB+'|' in shell('cmd','notification','list')

def run():
    adb('install','-r','apk/FailureMind-RC3.apk')
    shell('svc','power','stayon','true')
    shell('settings','put','system','screen_off_timeout','1800000')
    shell('pm','grant',APP,'android.permission.POST_NOTIFICATIONS')
    shell('appops','set',APP,'GET_USAGE_STATS','allow')
    shell('am','start','-W','-n',APP+'/.MainActivity')
    locate('Apps',True)
    locate('com.android.calendar',True)
    locate('Watch for repeated activity',True)
    locate('Periodic review enabled')
    start=time.monotonic()
    capture('watch')
    assert 'AppReviewJob' in shell('dumpsys','jobscheduler')
    assert not alert()
    component=shell('cmd','package','resolve-activity','--brief','-a','android.intent.action.MAIN',
                    '-c','android.intent.category.LAUNCHER','com.android.calendar').splitlines()[-1]
    assert component.startswith('com.android.calendar/')
    shell('input','keyevent','3')
    for _ in range(5):
        shell('am','start','-W','-n',component)
        time.sleep(1)
        shell('input','keyevent','3')
        time.sleep(1)
    print('Five calendar launches completed. Waiting for Android to dispatch the periodic job.')
    for tick in range(80):
        if alert():
            break
        if tick%8==0:
            print('Elapsed seconds',round(time.monotonic()-start),shell('cmd','jobscheduler','get-job-state',APP,JOB))
        time.sleep(15)
    else:
        print('No natural delivery within 20 minutes. Testing forced dispatch for diagnosis.')
        shell('cmd','jobscheduler','run','-f',APP,JOB)
        time.sleep(5)
        raise AssertionError('Natural delivery missing. Forced delivery: '+str(alert()))
    print('Android posted the app activity notification after',round(time.monotonic()-start),'seconds')
    shell('cmd','statusbar','expand-notifications')
    time.sleep(2)
    capture('notification')
    locate('Repeated short activity')
    shell('cmd','statusbar','collapse')
    time.sleep(1)
    shell('am','start','-W','-n',APP+'/.MainActivity')
    locate('Apps',True)
    locate('Stop',True)
    time.sleep(3)
    capture('stopped')
    assert not alert()
    jobs=shell('dumpsys','jobscheduler')
    assert not any('JOB #' in row and '/84321:' in row and 'AppReviewJob' in row for row in jobs.splitlines())
    print('Stop cleared the notification and removed the scheduled job.')

try:
    run()
except Exception:
    capture('failure')
    raise
