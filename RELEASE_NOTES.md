# FailureMind 1.0.0-rc.3

Android ARM64 and x86-64 evaluation build. Use the included guide to install and verify the APK.

- RC3 adds Apps, Android exit records, local report classification, short activity review and opt-in periodic notifications. The emulator runs the same signed APK as the phone.
- RC2 adds seven local phone checks and a copyable summary without personal readings.
- Monitor up to eight HTTPS endpoints. Live and scheduled checks are separate.
- Review device trends, incident evidence, personal baselines and service dependency links locally.
- Save numbered PDF reports. Server snapshots and provider-backed investigation are optional.
- RC1 checks new endpoints individually, adds reduced polling, scopes chat to one server, limits incoming JSON, prunes the native queue on schedule updates and confirms local service deletion.

## Release gates

The bundle job depends on the backend suite, PostgreSQL demo and report checks, Flutter analysis and tests, APK verification, and an Android 13 release emulator smoke test. ARM64 hardware, long-duration background scheduling, live AI and push delivery, and signing continuity across upgrades still need validation. The device and service models are experimental. The temporary evaluation signing key is unsuitable for production use.
