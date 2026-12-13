"""Generate Android host files without modifying application sources."""
import subprocess
import tempfile
import shutil
from pathlib import Path

root = Path(__file__).resolve().parent / "mobile"
android = root / "android"
if not android.exists():
    with tempfile.TemporaryDirectory() as folder:
        project = Path(folder) / "failuremind"
        subprocess.run(["flutter", "create", "--org", "dev.failuremind", "--platforms=android",
                        "--no-pub", str(project)], check=True, shell=__import__('os').name == 'nt')
        source = project / "android"
        debug = source / "app/src/debug/AndroidManifest.xml"
        debug.write_text("""<manifest xmlns:android="http://schemas.android.com/apk/res/android">
<uses-permission android:name="android.permission.INTERNET"/>
<application android:usesCleartextTraffic="true"/>
</manifest>""", encoding="utf8")
        main = source / "app/src/main/AndroidManifest.xml"
        main.write_text(main.read_text(encoding="utf8").replace('android:label="failuremind"', 'android:label="FailureMind"'), encoding="utf8")
        shutil.copytree(source, android)

activity = android / "app/src/main/kotlin/dev/failuremind/failuremind/MainActivity.kt"
shutil.copyfile(root / "Alerts.kt", activity)
manifest = android / "app/src/main/AndroidManifest.xml"
text = manifest.read_text(encoding="utf8")
if "android.permission.POST_NOTIFICATIONS" not in text:
    text = text.replace("<application", '''<uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <application android:allowBackup="false"''', 1)
manifest.write_text(text, encoding="utf8")
if "MonitorJob" not in text:
    text = text.replace("<application", '''<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
    <application''', 1).replace("</application>", '''<service android:name=".MonitorJob"
        android:permission="android.permission.BIND_JOB_SERVICE" android:exported="false"/>
    </application>''')
    manifest.write_text(text, encoding="utf8")
