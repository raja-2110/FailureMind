# FailureMind 1.0 RC11 | Android guide

## Keep RC3 installed

The RC11 preview installs separately as FailureMind RC11 (dev.failuremind.rc11). Open that icon. RC3 through RC10 retain their own history, permissions and services. The new sandbox starts empty. Keep only one copy monitoring the same service to avoid duplicate alerts. Replay works before configuring services. Temporary signing can still affect updates between preview builds.

## Prediction lab

Open Reports → Prediction lab for a simulated 120-check example. Select a real service to compare a recent response with earlier responses and inspect a next-check forecast. The example never enters saved history. Tap Anomaly check in the offline assistant for local guidance. Device → View insights includes a resource score with explicit deductions.

## Offline assistant

Tap the sparkles in the top bar. On an empty installation, choose Try sample incident. Ask “What happened?” and compare the recorded 32 seconds with the historical pass rate. Tap bars to inspect individual checks. The assistant uses the latest saved snapshot for each service. Reopen it to refresh. It uses local rules and keeps up to eight turns in memory. Unsupported questions receive topic suggestions. Optional cloud questions remain separate in Reports.

## Background activity reviews

After opting in to watch one app, Android receives a request for an early review followed by periodic checks. Open Apps and refresh to see the last completed review. A check can complete without an alert. Three short sessions in ten minutes can trigger an alert even during normal navigation. Stop cancels both jobs. Timing depends on Android and power settings.

## First review walkthrough

Open Reports → Replay a 32-second outage. Each tap on Next stage advances an in-memory simulation. The two example services go from clear to critical to recovering to clear. The second healthy check closes each incident. Eighteen of the 22 checks passed (81.8%). The recorded interval is 32 seconds. The exact duration of network unavailability is unknown.

Select Shared failures for a possible common cause or Next check to see why a forecast is withheld. Restart replay resets the example. Back returns to real reports. The simulation never needs credentials and cannot trigger network checks or service notifications.

For real checks, compare Incidents → All events with Open. Shared failures are flagged when connection failures on distinct hosts overlap and begin within ten seconds in retained samples. Redirects only confirm that the first endpoint responded. AI is optional and requires a separate trusted server. Review any questions before sending.

## Application reliability

Open Apps to view FailureMind crashes, native failures, ANRs and low-memory exits retained by Android 11+. Force stops are excluded. After four or more recorded crashes in seven days, a consistent median interval can produce an experimental repeat estimate. It uses retained records only and does not account for usage time. Expand a record for suggestions and the closest preceding device sample within five minutes, if available. Read a crash report accepts one redacted Android report at a time. It recognizes common exception signatures locally without saving the text.

Choose a launcher app and optionally grant Usage Access. Android exposes broad usage metadata. FailureMind filters it locally for the selected package. An activity paused within five seconds counts as short. Three such events in ten minutes trigger a review flag, including normal navigation. This cannot establish termination, diagnose another app or predict a future crash. The dashboard reviews 24 hours and shows the latest 20 events.

Watch for repeated activity enables Android scheduled checks for one package. Notification permission is required. These alerts are independent of service alerts and may be delayed or suppressed by Android. Stop removes the package and time marker. Revoke Usage Access separately in Android settings. App activity stays out of service exports and AI requests.

Tap the heartbeat icon at the top left to open Phone check. Wait for seven results. Offline is a valid network status. If a reading is unavailable, tap Run again. Copy results lets you share a summary manually. The sample PDF stays in memory and the temporary settings entry is removed.

## Install

Download the ARM64 and x86-64 evaluation bundle on a compatible Android device. Extract the ZIP before installing. Keep SHA256SUMS with the files. On Windows run Get-FileHash .\FailureMind-RC11.apk -Algorithm SHA256 in PowerShell and compare the result with SHA256SUMS. On Linux run sha256sum -c SHA256SUMS. The checksum detects changed bytes. Use only artifacts from your private repository.

This evaluation APK uses temporary signing. Android may reject an update from a different signing key. Before removing an old installation, export any needed reports. Uninstalling erases app data and reports cannot restore monitoring history. A physical phone upgrade has not been verified.

## First five minutes

1. Open Device for a snapshot of battery, RAM, storage and FailureMind CPU usage. View insights shows Android network status and local recommendations. No computer or login is required.
2. Choose Save device history only if you want local trends. The device tab samples every five minutes while open. Leaving the tab stops periodic device sampling. A personal baseline needs 13 snapshots at least a minute apart.
3. In Services, add a read-only HTTPS endpoint you operate. The URL must not contain credentials, queries or fragments. Adding checks just that endpoint. Check all refreshes every service.
4. Expand a service to set its response threshold. Pin it to prioritize it within its severity group. Two consecutive healthy samples close an incident. Orange marks a breached check. Try another network if several services fail together.
5. Open Reports to investigate local evidence, map dependencies or save a PDF. Service numbers follow report order. A sampled pass rate is not time-based uptime.

## Control network traffic

- Live checks run in the foreground. Select Settings → Reduce network use for two-minute intervals. Manual checks remain available.
- Background checks use Android scheduling independently, normally at least 15 minutes apart. Battery saver and manufacturer restrictions can delay them. Disable them in Settings when no longer needed.
- Device alerts are optional. Hostnames may appear on the lock screen. Critical alerts only suppresses warning and recovery messages. Use the bell to view recent events.

## Privacy and deletion

Services, paths, pins, preferences and observations stay in Android app storage. Keep secrets out of health paths. Device readings are excluded from reports. Remove service clears local records and dependency links. Turning off device history removes local device readings. Clear chat drops the in-memory exchange. PDFs, copied text and server snapshots require separate cleanup.

## Optional integrations

Use your own trusted HTTPS server. Viewer access, telemetry ingestion and report access use separate credentials. Never enter an ingestion or provider key in the app. Publish replaces the shared summary. Ask AI sends the numbered summaries and up to four questions to your server and configured provider. Review the payload before sending. AI may incur fees and suggestions need verification. Server setup and limitations are in README.md.

## Troubleshooting

- No readings after waking the phone? Refresh Device. Check the last sample timestamp.
- No battery estimate? Collect three unplugged samples spanning at least 15 minutes with a decline of two percentage points.
- No risk estimate? The service model needs 60 checks and must pass its local comparison. A withheld estimate does not imply zero risk.
- Access denied? Check the selected HTTPS origin and token role. USB mode is only in the debug build.

## RC7 demonstration

Open Reports → Incident brief on a fresh phone for a labelled simulation. With measured services it shows a local rule-based brief instead. This remains available without a server.

For a generated explanation, configure a trusted HTTPS server following LOCAL_AI.md. Check a service you operate. Open Reports, choose a question and tap Ask AI. Review the payload and confirm the origin and report token. Evidence used shows exactly which numeric summary and matching notes accompanied the local model request. Save AI report exports that snapshot and the model response. The standard PDF font replaces unsupported characters with question marks. The report can contain model-generated text derived from your questions. Review before sharing.

## RC11 visual walkthrough

Choose Try demo on the welcome card, then Replay a 32-second outage. Compare the open incident count with the historical check pass rate. In Reports, tap a service trend bar to inspect its range. The service trend chart requires recorded checks. Amber indicates a group with breaches. Device gauges track the current snapshot. Settings is the final tab. The sparkles open the on-device assistant. Optional model-backed chat remains in Reports. The new app has a separate Android package and a fresh history.

## Forecast history

Open Reports and Prediction lab. Select a saved service or the recurring errors example.
After 61 outcomes, the app replays up to 40 recent decisions using only earlier outcomes retained on the phone. It compares each issued forecast with the smoothed breach rate from the same training prefix. Withheld forecasts count toward coverage only. The replay can differ from what was displayed earlier because only 240 outcomes are retained. A higher model error means the simple rate did better. Changes in traffic or polling can invalidate earlier patterns.

RC9 also requires lower error over the last ten checks. A sudden change can still fool the model before enough new evidence arrives. Use direct checks for incident decisions.

## Final phone acceptance

Install only FailureMind-RC11.apk. The AAB is a build artifact for packaging tests. Both use a temporary evaluation signature. A previous candidate can stay installed with monitoring disabled.

1. On the Oppo F19, open RC11 and run Device → Phone check. Record unavailable readings separately from app failures.
2. Open Reports and replay the sample outage. Expect 14 passes initially, two incidents while disconnected, then 18 passes in 22 checks with zero open incidents. Check the offline assistant and generate a sample PDF.
3. Add a read-only HTTPS endpoint you control and run a check. Change the latency limit. Old results should remain and Prediction lab should restart learning. A queued result from a previous limit also restarts learning.
4. Reopen the app. Check the saved service and limit. If testing scheduled checks, allow notifications and compare timestamps after several scheduling intervals with the screen locked. Record any ColorOS power restrictions. Turn off monitoring after testing.
5. Test optional server functions only against your own trusted HTTPS backend. Keep tokens out of reports. Confirm the service list and consent flow before sending any data.

Retain the Android version, app version, failed step and a redacted screenshot for each issue. Before public distribution, verify the permanent application ID, owner signing, upgrade behavior and real-world forecast quality.
