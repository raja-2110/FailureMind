# FailureMind • Android developer preview 0.1

Monitor the local API and its database from an Android phone. Each launch or manual check measures server-side connection, table setup and query time. It excludes the history write and phone network latency. The database retains 100 successful checks and returns the latest ten. Failures appear separately on screen. No prediction or continuous monitoring yet.

## Windows quick start

Extract the archive. Open PowerShell in the folder containing setup.py. Install Python 3.12, Git, stable Flutter with Dart 3.5+, Android Studio with SDK and platform tools. Put flutter and adb on PATH. Run flutter doctor and resolve Android toolchain issues.

### 1. Run the local API

~~~powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt httpx
.\.venv\Scripts\python.exe -m unittest discover -s backend -v
.\.venv\Scripts\python.exe -m uvicorn main:app --app-dir backend --host 127.0.0.1 --port 8000
~~~

Leave this window open. Visit http://127.0.0.1:8000/health and check for ok. This path uses SQLite. For PostgreSQL instead, stop uvicorn, start Docker Desktop, create a local .env file containing FM_PASSWORD= followed by a random alphanumeric password, then run docker compose up --build. Stop with docker compose down.

### 2. Run on your phone

Use your own trusted PC. Enable USB debugging in Developer options, connect a data cable and approve that PC on the phone. Use one Android device or emulator at a time. In a second PowerShell window at the same project root run

~~~powershell
python setup.py
adb devices
adb reverse tcp:8000 tcp:8000
cd mobile
flutter pub get
flutter analyze
flutter test
flutter run
~~~

The setup script generates the Android host from your installed Flutter template once. The debug build allows HTTP for local development. The app only calls loopback. It needs internet permission and does not read phone contents. Keep the unauthenticated API local. Do not deploy this debug configuration publicly.

Check that a timestamp appears. Tap Run check and open History. Stop the API and retry. The previous result should remain visible with an error. Restart the API and retry. Repeat adb reverse after reconnecting USB. When finished run adb reverse --remove tcp:8000 and turn off USB debugging.

## Publish privately

From the extracted root with Git and GitHub CLI installed, confirm gh auth status shows your intended account (run gh auth login if necessary). Before staging, keep personal files out of the project.

~~~powershell
git init -b main
git add .
git status --short
git commit -m "Start FailureMind Android dashboard and health API"
gh repo create FailureMind --private --source=. --remote=origin --push
~~~

Check Actions for the FailureMind workflow. A successful Android job provides a debug APK under Artifacts. It still requires the local API and USB tunnel. No redistribution license selected.

## Next milestones

1. Verify on physical Android and automate reconnect and timeout tests. Pin the validated Flutter version and dependency lockfile.
2. Add HTTPS, authentication, scoped roles and per-project isolation before remote access.
3. Instrument one real service with error rate and latency. Store incidents and reproducible anomaly evidence.
4. Add opt-in notifications with incident deep links. Test permission denial and offline recovery.
5. Evaluate forecast accuracy on held-out data before showing scores. Link investigations to evidence. Keep production changes disabled until approval and audit controls are tested.
