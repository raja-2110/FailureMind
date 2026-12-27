# FailureMind 1.0 RC10 • Android reliability monitor
[Run local AI](LOCAL_AI.md)

[Start here](USER_GUIDE.md) · [Release notes](RELEASE_NOTES.md)

Open Apps to review Android exit records, analyze redacted crash reports and optionally watch one app for repeated short activity. See the guide for privacy controls and detection limits.

The Android app can monitor HTTPS services and local device metrics without a laptop. Use the ARM64 and x86-64 evaluation bundle for phone testing. The debug build includes a USB demo. For optional server integrations, see the sections below.

## Release candidate

Run the GitHub Actions workflow for source checks, APK generation, Android 13 smoke testing and the checksummed evaluation bundle. Only a main-branch push with the explicit RC10 packaging commit message can create a draft. Distribution, deployment and owner signing remain separate.

## Version 0.9

- Device → View insights shows a local assessment of the last snapshot. No new permissions or third-party probes are used. Network type, validation, metering and captive portal flags come from Android. Validation cannot prove an individual service is reachable. Network details are excluded from history.
- With optional history enabled, the app compares RAM and FailureMind CPU with 12–40 earlier samples spaced at least a minute apart. It scales RAM by 10 percentage points and process CPU by 25. The score is the mean Euclidean distance to the three nearest neighbours. An alert requires a score greater than both 1 and the 95th percentile of leave-one-out reference scores. This experimental anomaly detector has no external device-fault validation. Startup activity and changing workloads can affect readings.
- Saved history now includes battery temperature and free/total bytes. Battery outlook extrapolates the recent drain to 20% charge only during a qualifying decline. Storage change compares free space across retained readings with matching volume capacity. Available space may change with Android reservations and caches. No personal files are inspected.
- Choose Settings → Start screen to set the startup tab. Pin services using the pin icon. Severity takes precedence, then pins, then original service order.
- Evaluation APK builds run signature and archive checks. The release manifest disables cleartext. Use the debug APK for USB. These checks do not establish a long-lived signing identity. Production distribution still needs owner-managed signing and physical-device validation.

## Version 0.8

- Device → Save device history is off by default. When enabled, a snapshot is taken on opening the tab, on manual refresh and every five minutes while that tab is active. Device health does not use the background service scheduler. The phone stores up to 120 local snapshots in app preferences. Clear history removes snapshots. Switching retention off also removes them after confirmation.
- Trends show up to 24 snapshots in observation order, with equal spacing even across time gaps. Tap Battery, RAM, Storage or CPU. Long-press a bar for the reading. Grey means unavailable. Battery is percentage remaining, RAM and storage are percentage used and CPU covers the app only.
- Drain uses the first and last battery level of a recent sequence of at least three unplugged observations covering 15 minutes to two hours. It requires at least two percentage points of decline. A rising level, connected power, missing level or gap over 20 minutes breaks the sequence. A linear projection warns if the observed rate would bring the battery to 20% within an hour. Battery rounding, unobserved charging and workload changes can affect estimates. This is not a battery health diagnosis.
- The bell combines retained service transitions and last-snapshot warnings for battery, storage and low memory. Mark all read stores a local timestamp. This inbox does not read other Android notifications. Device history is excluded from report sharing, AI prompts and exported PDFs.
- The custom launcher and splash use an Android vector resource. The Android 13 smoke test checks the device tab, persists readings across process restart and opens the notification centre.

## Version 0.7

- New installations show a short guide. Use the question mark to reopen it. The dashboard sorts connection failures and HTTP 5xx first, followed by warnings, recovering incidents and clear services. A warning that becomes critical generates a new alert. These are rules, not predictions.
- Expand an endpoint and choose Latency limit (250 to 7500 ms in 250 ms steps). Changes apply to future direct checks. Background results include the limit used at sampling time. The report, chart and prediction history preserve the original decisions. Forecasts may mix different policies until old samples expire. Server demo thresholds are separate.
- Settings allows 15, 30, 60 or 120 seconds between foreground polls. Background scheduling is separate. Critical alerts only suppresses warnings and recovery notifications. Device alerts and background checks remain opt-in.
- Device takes a local snapshot when opened or refreshed. CPU measures FailureMind process time divided by elapsed time, with one core at 100%. RAM uses system available memory. Storage measures space available to the app on its data volume. Battery percentage, power connection and battery temperature depend on Android reporting. Readings stay on the phone. Version 0.8 adds optional local history.
- Before distribution, test on the intended phone with notifications granted and denied, battery saver on and off, a scheduled check after reboot, and the same signing key across upgrades. Do not rely on evaluation builds for continuous production alerts.

## Version 0.6

- Reports → Map dependencies lets you record which monitored services each endpoint requires. Expand a service and select its upstream dependencies. The links persist locally. Recommendations walk the graph, including indirect links, and prioritize upstream incidents. Co-occurrence does not confirm a cause. Check timestamps before acting.
- The trend chart shows up to 240 outcomes, oldest first, in up to twelve groups. Long-press a bar to see its pass rate. Groups are based on sample count, not clock time. A minimum bar height makes zero-pass groups visible. The numbered report still uses the latest 20 detailed samples per service.
- Reports → Save offline PDF opens the Android document picker. Pick a local folder for offline storage. PDFs use service numbers in screen order without URLs, dependency links, questions or raw timestamps. No broad storage permission is required.
- Ask AI accepts a question of up to 400 characters and shares the latest summaries with up to three previous questions and the current one. Answers are not sent back. Review the payload before confirming each request. Never include private identifiers or secrets. The screen keeps up to eight turns in memory. Clear chat before changing servers or service order. Local investigation, history, PDF export and recommendations work without an AI account.
- The ARM64 and x86-64 evaluation package uses Flutter release optimizations and the generated template's temporary test signing key. It is intended for testing HTTPS services, not store distribution. The debug APK supports USB development. CI signing keys can change between builds. Preserve needed reports before uninstalling an older build because uninstalling deletes local history.

## Version 0.5

Services puts open incidents first. The ring uses the last 20 observations per service, weighted by number of samples. Reports shows per-service pass rates and nearest-rank P95 response time, excluding transport failures from latency. These are observed samples, not a time-based SLA. The drift detector flags three recent successful HTTP responses above the earlier median by more than four median absolute deviations or 150 ms, whichever is larger. It needs eight successes.

Choose Investigate for local guidance with recent observations. Copy numbered report omits hosts and paths. These features require no account or paid service.

### RC4 investigation

Reports → Replay a 32-second outage uses two fictional hosts and runs entirely in memory. The offline coach sorts current incidents, compares the latest retained connection failures, and shows the next-check model. The time between observations is an estimate of the recorded incident interval.

Markov v2 retains the earlier chronological split and baseline comparison. It also withholds a forecast unless the final third includes at least three breaches and three passes. This is an experimental service check model. It does not predict Android crashes.

### Optional report sharing and AI

For Gemini, set FM_AI_PROVIDER to gemini, set FM_AI_MODEL to a chat model available to your project and supply FM_AI_KEY through the server secret manager. The backend uses the [Gemini chat completions endpoint](https://ai.google.dev/gemini-api/docs/openai) and ignores FM_AI_ENDPOINT in this mode. Other compatible services use FM_AI_PROVIDER=compatible and require FM_AI_ENDPOINT. Keep the provider key off the phone. Leave the key unset to disable provider requests. Never use real credentials in screenshots or commits.


- Run the updated backend behind a trusted HTTPS proxy with request limits. Set a separate random FM_REPORT_TOKEN of at least 32 characters in the server secret manager. Limit access to trusted operators. Anyone with this token can read and replace the single shared report and request AI when enabled. Apply rate and cost limits before enabling AI.
- In Reports, Publish replaces the shared summary. Read displays it without importing endpoints. Ordering follows the measured services on the publishing phone and can change. This is manual snapshot sharing. Only the latest report is retained. Removing a local service does not erase the shared snapshot.
- Ask AI sends the displayed numeric summaries and incident flags through your server to an optional chat completions provider. Configure FM_AI_ENDPOINT with the full HTTPS chat completions URL, FM_AI_MODEL and FM_AI_KEY on the server only. A request can incur provider charges. Chat also sends up to four questions. No model runs by default. Check the suggested hypothesis against real logs before acting.
- The automatic summary includes no service names, raw URLs, individual timestamps or viewer tokens. Review the payload in the dialog. Keep credentials out of source control.

### Build verification

The Actions artifact includes FailureMind-RC10.apk and SHA256SUMS. Compare Get-FileHash .\\FailureMind-RC10.apk -Algorithm SHA256 to the included digest. This is a test build. Before distribution use an owner-controlled signing key, verify upgrade compatibility and test notification delivery, background timing and TLS on physical devices.

## Version 0.4

- Settings → Background checks opts in to Android JobScheduler for every saved HTTPS service. An internet connection is required. Android can delay the 15-minute interval, especially under battery restrictions. The schedule survives reboot. Turn it off before removing the app from active use. Foreground live checks are independent.
- Enable Device alerts separately. The job posts local failure notifications. On return to the app, queued observations are applied in time order, skipping older results. The device holds up to 160 pending checks across all services. Per service it saves 20 observations, 20 incident transitions and 240 binary outcomes. Remove a service to clear its dashboard history. Never put secrets in URLs.
- Expand a card to see what the latest HTTP result suggests checking. These are possible explanations. Service or network logs are needed to confirm a cause.
- Markov v1 estimates a threshold breach on the next observed check, regardless of the interval. With at least 60 outcomes it fits a two-state transition table on the earliest two thirds with Laplace smoothing. Both states need five training transitions. The last third must contain both outcomes. The displayed estimate must beat the training base rate on held-out Brier loss (lower is better). This experimental check is per service. It mixes handset network failures and service symptoms and has no independent production validation.
- Optional server push uses an operator-managed private ntfy-compatible HTTPS topic. Set FM_PUSH_TOPIC to the full HTTPS topic URL and FM_PUSH_TOKEN to a scoped publishing token through the server secret manager. Subscribe separately with an authorized ntfy client. Only generic open and recovery messages for the server demo are sent. No topic is enabled by default. Delivery is best effort, without retries. Direct phone checks never publish externally.
- Physical verification checklist: opt in, background the app for at least one scheduler cycle, check for newer timestamps on return, restart to verify history, disable checks and confirm timestamps stop advancing. Test notification denial and network recovery separately.

## Phone only

Build a debug APK locally for USB development. When upgrading between CI builds, Android may reject a different debug signing key. Uninstalling the old app clears its local settings. Use a test device or back up any needed information first.

1. Open Services and add a read-only HTTPS health URL you are authorized to monitor. Avoid paths containing secrets. The phone saves up to eight URLs in local preferences. Adding a service checks only that endpoint. Launching the app restores the last saved results.
2. Tap Check all or enable Live checks for 30-second foreground polling. Expand a card for the last five results and a 20-check chart. The phone times GET response headers, follows no redirects and discards the body. A redirect counts as reachable. Failures include device connectivity problems.
3. In Settings, enable Device alerts if desired. Android may request notification permission. Only the hostname and transition details appear in local notifications. Live checks pause outside the app. Results, alert preferences and incidents persist locally.
4. Direct checks open an incident on transport failure, HTTP 4xx/5xx or latency at the service limit or above (default 1500 ms). Two successful checks below that threshold resolve it. A separate statistical warning requires five prior HTTP 2xx/3xx results and a latency exceeding both 3x their median and the median plus 200 ms. This is an explanatory heuristic, with no trained model.

## Optional server

Settings also opens the previous USB dashboard or an HTTPS FailureMind server. Start with a private deployment behind a trusted TLS proxy. Provide FM_VIEW_TOKEN as a random 32-byte hex value through the host secret manager, set FM_OPERATOR to a display name and use a distinct FM_INGEST_TOKEN. Use a persistent PostgreSQL database. Never expose the local development Compose configuration or set FM_LOCAL_DOCKER on a public host. Configure the proxy to rate limit requests and avoid logging authorization headers. Keep the backend private unless access checks have been verified.

Enter only the trusted HTTPS origin and viewer token on the phone. The app keeps the token in memory for the route and disables redirects. Going back leaves the viewer session. Rotate the server token to revoke it. This is one operator per deployment with shared visibility, without multi-tenant accounts or managed hosting.

## USB dashboard and demo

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

Stop the background API with Stop-Process -Id $api.Id when finished. Ingestion requires a token. Local demo reads are unauthenticated by default. Keep ports bound to loopback. No phone data, production credentials or cloud access are needed.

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


## RC6 applied models

Reports → Prediction lab uses a separate simulated example when there are no saved services. Only the latest 20 checks and 240 binary outcomes are retained per service. The on-device, one-dimensional Isolation Forest scores the latest successful response in a batch including at least 12 earlier HTTP successes. Each of 64 seeded trees splits between the smallest and largest remaining latency and follows the candidate to an isolated or depth-limited leaf. The score uses mean normalized isolation depth. A slow flag also requires a value above the earlier median by more than max(150 ms, 4 median absolute deviations). This is a descriptive batch detector.

The current model supersedes the earlier Markov versions. An order-two estimate uses eight pseudo-observations at the smoothed order-one rate. Fit the first two thirds and score the final third one step ahead with fixed parameters. Only display forecasts that beat the smoothed training frequency in both validation halves, reduce total Brier error by at least 10%, and pass support checks. The validation score is used for selection. Do not treat it as an independent estimate of future accuracy.

After python setup.py and flutter pub get in mobile, run flutter test --reporter expanded test/models_test.dart from mobile. RC6_METRIC lines report all synthetic traces including withheld models. Each synthetic sequence uses 120 training samples, 60 validation samples and 60 further one-step checks for qualifying models. No real-world accuracy has been established.
