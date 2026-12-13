# FailureMind 0.2 • Android developer preview

The dashboard shows database checks and a single local HTTP demo service. Enable Live updates to poll every five seconds in the foreground. A sample at or above 500 ms or HTTP 5xx opens one incident. Two consecutive non-5xx responses below 500 ms close it. A 20-second gap is marked stale on the next refresh. The chart shows up to 20 samples with the newest at right. Orange marks a threshold breach. Server storage keeps 200 samples and 100 incidents. This is rule-based monitoring.

## Try an incident on Windows

Use the environment below. Before launching the API or Docker Compose, generate a token in PowerShell. Keep it in this terminal only.

~~~powershell
$env:FM_INGEST_TOKEN = python -c "import secrets; print(secrets.token_hex(32))"
~~~

After installing the dependencies below, start the API in a separate process from that same terminal so it inherits the token. Skip the foreground uvicorn command below if you use this method.

~~~powershell
$api = Start-Process .\.venv\Scripts\python.exe -ArgumentList '-m uvicorn main:app --app-dir backend --host 127.0.0.1 --port 8000' -PassThru
~~~

Connect Android as below. With Live updates on, run the next command in the original terminal. Watch Overview, then Incidents. The demo intentionally introduces a slow request and a 503 over about 35 seconds.

~~~powershell
python backend/demo.py
~~~

Stop the background API with Stop-Process -Id $api.Id when finished. Only ingestion requires a token. Reads are local and unauthenticated. Keep ports bound to loopback. No phone data, production credentials or cloud access are needed.

## Windows quick start

Extract the archive. Open PowerShell in the folder containing setup.py. Install Python 3.12, Git, Flutter 3.38.5, Android Studio with SDK and platform tools. Put flutter and adb on PATH. Run flutter doctor and resolve Android toolchain issues.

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

## Build

Check Actions for the FailureMind workflow. A successful Android job provides a debug APK under Artifacts. It still requires the local API and USB tunnel. No redistribution license selected.

## Next milestones

1. Verify on physical Android and automate reconnect and timeout tests. Pin the validated Flutter version and dependency lockfile.
2. Add HTTPS, authentication, scoped roles and per-project isolation before remote access.
3. Expand beyond the local demo with scoped service identities and per-service baselines.
4. Add opt-in notifications with incident deep links. Test permission denial and offline recovery.
5. Evaluate forecast accuracy on held-out data before showing scores. Link investigations to evidence. Keep production changes disabled until approval and audit controls are tested.
