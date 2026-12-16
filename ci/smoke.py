"""Exercise the built APK on an isolated CI emulator without real endpoints."""
import re
import subprocess
import time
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

adb("install","-r","apk/FailureMind-RC3.apk")
adb("shell","am","start","-W","-n","dev.failuremind.failuremind/.MainActivity")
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
adb("shell","am","force-stop","dev.failuremind.failuremind")
adb("shell","am","start","-W","-n","dev.failuremind.failuremind/.MainActivity")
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
tap("com.android.settings")
find("Open Usage Access")
capture("consent")
adb("shell","appops","set","dev.failuremind.failuremind","GET_USAGE_STATS","allow")
tap("Refresh activity")
find("short sessions")
capture("activity")
adb("shell","appops","set","dev.failuremind.failuremind","GET_USAGE_STATS","default")
tap("Refresh activity")
find("Open Usage Access")
