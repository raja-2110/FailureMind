# FailureMind 1.0.0-rc.11

Android ARM64 and x86-64 evaluation build. Use the included guide to install and verify the APK.

- RC11 compresses Android native libraries for direct APK downloads. Installation extracts these libraries and requires additional device storage.
- RC10 separates forecasting history by latency limit, validates restored records and adds an Android App Bundle.
- RC9 adds a rolling forecast audit in Prediction lab and a reproducible synthetic benchmark.
- RC8 introduces the midnight theme, interactive pass-rate bars, new device gauges, revised navigation, chat bubbles and a redesigned report.
- RC7 adds local Ollama support, status-based playbook retrieval, incident briefs and per-answer PDF export. The model runs on a separate computer.
- RC6 adds Prediction lab, a local latency Isolation Forest, an order-two forecast and device resource scoring. Forecasts and anomaly flags are experimental.
- RC5 adds the dedicated offline assistant, interactive response history, median-based latency comparisons, and an early scheduled app review with a last-run indicator. The preview has its own Android package.
- RC4 adds an offline incident replay in Reports, live incident counts beside historical results, local triage, shared failure hints, recovery filtering and stricter forecast validation. Startup skips malformed service entries.
- Gemini is optional through a configured backend. Model calls may cost money. No key is bundled. Results require verification.
- RC3 adds Apps, Android exit records, local report classification, short activity review and opt-in periodic notifications. The emulator runs the same signed APK as the phone.
- RC2 adds seven local phone checks and a copyable summary without personal readings.
- Monitor up to eight HTTPS endpoints. Live and scheduled checks are separate.
- Review device trends, incident evidence, personal baselines and service dependency links locally.
- Save numbered PDF reports. Server snapshots and provider-backed investigation are optional.
- RC1 checks new endpoints individually, adds reduced polling, scopes chat to one server, limits incoming JSON, prunes the native queue on schedule updates and confirms local service deletion.

The RC11 evaluation APK uses Skia for rendering compatibility during Android emulator tests.

## Release gates

The bundle job depends on the backend suite, PostgreSQL demo and report checks, Flutter analysis and tests, APK verification, and an Android 13 release emulator smoke test. ARM64 hardware, long-duration background scheduling, live AI and push delivery, and signing continuity across upgrades still need validation. The device and service models are experimental. The temporary evaluation signing key is unsuitable for production use.
