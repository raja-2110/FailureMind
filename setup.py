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

# Original pulse mark, generated for both day and night Android themes.
res = android / "app/src/main/res"
def write_resource(folder, name, xml):
    directory = res / folder
    directory.mkdir(parents=True, exist_ok=True)
    (directory / name).write_text(xml, encoding="utf8")

mark = """<vector xmlns:android="http://schemas.android.com/apk/res/android"
 android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
 <path android:fillColor="#0B1927" android:pathData="M0,0H108V108H0Z"/>
 <path android:fillColor="#00000000" android:strokeColor="#5DE7C9" android:strokeWidth="6"
 android:strokeLineCap="round" android:strokeLineJoin="round"
 android:pathData="M35,73V34H72 M35,53H46L52,43L59,66L65,53H74"/>
 <path android:fillColor="#A5B4FC" android:pathData="M71,68h7v7h-7Z"/>
</vector>"""
write_resource("drawable","fm_mark.xml",mark)
write_resource("drawable","fm_launch.xml",'''<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
 <item android:drawable="@color/fm_night"/>
 <item android:width="144dp" android:height="144dp" android:gravity="center" android:drawable="@drawable/fm_mark"/>
</layer-list>''')
write_resource("values","fm_colors.xml",'<resources><color name="fm_night">#0B1927</color></resources>')
for folder in ("values","values-night"):
    styles = res / folder / "styles.xml"
    if styles.exists():
        styles.write_text(styles.read_text(encoding="utf8").replace("@drawable/launch_background","@drawable/fm_launch"), encoding="utf8")
    write_resource(folder+"-v31","fm_splash.xml",'''<resources>
 <style name="LaunchTheme" parent="@android:style/Theme.Material.NoActionBar">
 <item name="android:windowSplashScreenBackground">@color/fm_night</item>
 <item name="android:windowSplashScreenAnimatedIcon">@drawable/fm_mark</item>
 <item name="android:windowBackground">@drawable/fm_launch</item>
 </style></resources>''')
manifest.write_text(manifest.read_text(encoding="utf8").replace("@mipmap/ic_launcher","@drawable/fm_mark").replace('android:label="failuremind"','android:label="FailureMind"'), encoding="utf8")

# Restrict release traffic to TLS. Keep the debug USB workflow separate.
release = android / "app/src/release"
release.mkdir(parents=True, exist_ok=True)
(release / "AndroidManifest.xml").write_text("""<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:usesCleartextTraffic="false">
        <meta-data android:name="io.flutter.embedding.android.EnableImpeller" android:value="false"/>
    </application>
</manifest>""", encoding="utf8")

# Query only apps with a launcher entry. Android controls special usage access.
text = manifest.read_text(encoding="utf8")
if "AppReviewJob" not in text:
    text = text.replace("<application", '''<uses-permission android:name="android.permission.PACKAGE_USAGE_STATS"/>
    <queries><intent>
        <action android:name="android.intent.action.MAIN"/>
        <category android:name="android.intent.category.LAUNCHER"/>
    </intent></queries>
    <application''', 1).replace("</application>", '''<service android:name=".AppReviewJob"
        android:permission="android.permission.BIND_JOB_SERVICE" android:exported="false"/>
    </application>''')
    manifest.write_text(text, encoding="utf8")
shutil.copyfile(root / "AppReview.kt", activity.with_name("AppReview.kt"))

# Preview builds coexist with RC3 and have an independent Android sandbox.
gradle = android / "app/build.gradle.kts"
original_id = "dev.failuremind.failuremind"
preview_id = "dev.failuremind.rc11"
build = gradle.read_text(encoding="utf8").replace(original_id, preview_id)
if f'applicationId = "{preview_id}"' not in build or f'namespace = "{preview_id}"' not in build:
    raise RuntimeError("Unexpected Android template. Verify preview ID before packaging.")
gradle.write_text(build, encoding="utf8")
for kotlin in (activity, activity.with_name("AppReview.kt")):
    kotlin.write_text(kotlin.read_text(encoding="utf8").replace(
        "package " + original_id, "package " + preview_id), encoding="utf8")
manifest.write_text(manifest.read_text(encoding="utf8").replace(
    'android:label="FailureMind"', 'android:label="FailureMind RC11"'), encoding="utf8")

# Reduce transfer size while retaining one APK for ARM64 and emulator checks.
if "jniLibs.useLegacyPackaging" not in build:
    gradle.write_text(build + """
android {
    packaging {
        jniLibs.useLegacyPackaging = true
    }
}
""", encoding="utf8")
