"""Exercise the built APK on an isolated CI emulator without real endpoints."""
import re
import subprocess
import time
from visible_target import visible_target
from pathlib import Path
from xml.etree import ElementTree

def adb(*args):
    return subprocess.check_output(["adb", *args],timeout=60)

def capture(name):
    Path(name+".png").write_bytes(adb("exec-out","screencap","-p"))

def find(label):
    for _ in range(8):
        time.sleep(2)
        try:
            adb("shell","uiautomator","dump","/sdcard/window.xml")
            root=ElementTree.fromstring(adb("exec-out","cat","/sdcard/window.xml"))
        except (ElementTree.ParseError,subprocess.CalledProcessError):
            continue
        for node in root.iter("node"):
            text=node.get("content-desc","")+" "+node.get("text","")
            if label == "Device" and not text.strip().startswith("Device"):
                continue
            if label in text:
                return node
    capture("failure")
    raise AssertionError(f"Missing screen content: {label}")

adb("install","-r","apk/FailureMind-RC11.apk")
adb("shell","am","start","-W","-n","dev.failuremind.rc11/.MainActivity")
find("Your first check")
capture("onboarding")
target=find("Device")
x,y,right,bottom=map(int,re.findall(r"\d+",target.get("bounds")))
adb("shell","input","tap",str((x+right)//2),str((y+bottom)//2))
find("System RAM")
find("Data storage")
capture("device")
print("Android onboarding and native health smoke passed")

def tap(label):
    node=find(label)
    x,y,r,b=map(int,re.findall(r"\d+",node.get("bounds")))
    adb("shell","input","tap",str((x+r)//2),str((y+b)//2))

tap("View insights")
find("Personal baseline")
find("Network diagnostics")
find("Battery outlook")
capture("insights")
adb("shell","input","keyevent","4")
tap("Save device history")
find("Device trends")
find("1 of 120")
capture("trends")
adb("shell","am","force-stop","dev.failuremind.rc11")
adb("shell","am","start","-W","-n","dev.failuremind.rc11/.MainActivity")
tap("Device")
find("2 of 120")
capture("restored")
tap("Open notifications")
find("Unread only")
capture("notifications")
print("Device history survived process restart and inbox opened")
adb("shell","input","keyevent","4")
tap("Phone check")
find("checks passed")
find("Memory")
capture("phone-check")
adb("shell","input","keyevent","4")
tap("Apps")
find("FailureMind exits")
find("Choose an app")
capture("apps")
tap("Read a crash report")
find("Paste one redacted")
tap("Close")
target_app, _ = visible_target(adb)
tap(target_app)
find("Open Usage Access")
capture("consent")
adb("shell","appops","set","dev.failuremind.rc11","GET_USAGE_STATS","allow")
tap("Refresh activity")
find("short sessions")
capture("activity")
adb("shell","appops","set","dev.failuremind.rc11","GET_USAGE_STATS","default")
tap("Refresh activity")
find("Open Usage Access")

# Exercise a real OS-reported process crash, only inside this disposable emulator.
package="dev.failuremind.rc11"
adb("shell","settings","put","global","hide_error_dialogs","1")
pid=adb("shell","pidof",package).decode().strip()
assert pid
adb("shell","am","crash",pid)
time.sleep(6)
adb("shell","input","keyevent","3")
adb("shell","am","start","-W","-n",package+"/.MainActivity")
assert adb("shell","pidof",package).decode().strip()!=pid
tap("Apps")
tap("Android exit records")
tap("Crash")
find("Update the app")
capture("recovery")
print("Confirmed Android crash and recovery evidence after process restart")

tap("Reports")
tap("Incident brief")
find("SIMULATED INCIDENT")
find("Shared evidence")
capture("brief")
adb("shell","input","keyevent","4")
tap("Prediction lab")
find("SIMULATED DATA")
find("Unusual delay")
capture("prediction")
adb("shell","input","keyevent","4")
tap("Replay a 32-second outage")
find("14 of 14 checks")
capture("baseline")
tap("Next stage")
find("2 open")
capture("disconnected")
tap("Next stage")
find("2 open")
tap("Next stage")
find("18 of 22 checks")
find("No open incidents")
capture("recovered")
print("Offline recovery walkthrough passed")

adb("shell","input","keyevent","4")
tap("Offline assistant")
tap("Try sample incident")
find("SIMULATED CHECKS")
capture("assistant")
tap("What happened?")
find("Recorded interval")
capture("answer")
print("Offline assistant explained the simulated incident")
