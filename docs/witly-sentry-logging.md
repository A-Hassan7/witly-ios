# Witly iOS Sentry runbook

**Status:** Sentry Cloud first. The DSN-only pilot uses the existing Element X telemetry on an internal build. Crash-only changes are parked and are **not** on `witly`. This document does not enable reporting or authorize a release.

## Decisions and source of truth

The [AGChat Technical & Operational Decision Log](https://docs.google.com/document/d/1SokBAzkf3cMD_CxKQ98fciJHlo9lP03ljFUcCdRbtf4/edit) is the durable decision record. [Trello #37](https://trello.com/c/sdCFYnC4/37-error-logging-on-witly) tracks the work and consent review.

| Decision | What maintainers should do |
|---|---|
| **D-014: internal DSN-only smoke test first** | Keep inherited telemetry intact. Use a consenting tester and test data. Check whether an existing trace reaches Witly's Sentry Cloud project. Leave the symbol upload token unset. |
| **D-013: opt-in crash-only reporting after the pilot** | Use the existing native SDK. Keep opt-in, but disable performance telemetry, profiling, replay, session reporting, and log forwarding in the crash-only phase. Do not add handled-error reporting yet. |
| **Hosting** | Start in Sentry Cloud. Keep the app's ingest DSN and CI's symbol-upload destination configurable separately. Revisit self-hosting when actual volume or cost justifies the operational work. |

For public rollout, the recommended design is two optional, default-off controls: **Share crash diagnostics** and **Share usage analytics**. This is not the current UI or a decision to enable default-on reporting. Declining either must not block normal app use.

## What the release branch does today

- [`Secrets.pkl`](../Components/Secrets/Secrets.pkl) reads the case-sensitive `SENTRY_DSN` variable. [Xcode Cloud post-clone](../ci_scripts/ci_post_clone.sh) runs [`configure-production`](../Tools/Sources/Commands/CI/ConfigureProduction.swift), which generates `Secrets.swift` and the Xcode project. Set the variable on the intended workflow and create a new build; it cannot alter an installed app.
- [`AppSettings`](../ElementX/Sources/Application/Settings/AppSettings.swift) exposes the configured DSN to [`AppCoordinator.setupSentry`](../ElementX/Sources/Application/AppCoordinator.swift). A missing DSN skips native Sentry setup. Debug reporting is disabled. In non-Debug builds, including internal TestFlight, reporting requires the existing analytics opt-in; changing that setting reconfigures Sentry.
- The inherited native SDK enables crash reports and samples tracing and profiling at 100% when enabled. [`Signposter`](../ElementX/Sources/Services/Analytics/Signposter.swift) creates transactions, including **Open a room**. Those show up in **Traces**, not **Issues**. Ordinary `WitlyLog` and `MXLog` calls are not an upload of all app logs to Sentry. The inherited `beforeSend` hook mirrors crash text into local logs; it is not a privacy scrubber. The separate PostHog integration is not needed to test Sentry. Leave `SENTRY_RUST_DSN` unset for this pilot.
- [Xcode Cloud post-build](../ci_scripts/ci_post_xcodebuild.sh) calls [`upload-dsyms`](../Tools/Sources/Commands/CI/UploadDSYMs.swift) to upload the archive's debug symbols. It skips if `SENTRY_AUTH_TOKEN` is unset. On the current branch, when a token is set, the uploader defaults to **Element's** server, organisation and project and includes the token in an argument logged by [the CI helper](../Tools/Sources/Commands/CI/CI.swift). **Do not add the token to this workflow until the uploader is fixed.** A DSN does not authenticate symbol uploads.

## Run the DSN-only internal smoke test

1. Confirm the **Internal TestFlight Build** workflow for **Witly Demo** has the public ingest key for the correct Witly iOS project as `SENTRY_DSN`. Leave `SENTRY_AUTH_TOKEN` and `SENTRY_RUST_DSN` unset. Never put an upload token in the app, repository, issue, or chat.
2. Manually start a fresh build of `witly` on that workflow in App Store Connect. Verify the resulting build number in internal TestFlight. No app code change or production push is needed to pick up the environment variable.
3. On an iPhone using a test account, enable **Settings → Analytics → Share analytics data**. Open a test chat and look in the Witly project under **Traces** for **Open a room**. Filter by the time and build/release of the test and check that no real message content or secrets were sent. The inherited code labels non-nightly release builds `RELEASE`, even for internal TestFlight; use the build number to distinguish them.
4. Record the tested commit, build number, and result without pasting raw events. This checks opt-in ingestion only. It does not establish native crash capture, dSYM upload, readable crash frames, or consent compliance for a public rollout. If no trace appears, check the new build number, exact variable name, workflow, local opt-in, project, and Traces filters before changing code. There is no known built-in deliberate crash trigger in the current app.

## Resume the deferred crash-only work

A draft implementation is parked on agchat-dev, local branch `feature/witly-sentry-crash-only`, commit `a98b307`. It is not merged or deployed. Its mocked CI script checks passed; the iOS build, native filter tests and actual Sentry payload have **not** been verified. Review and reconcile it with current `witly` before any promotion.

- **Client:** verify that the native SDK keeps the consent gate, only sends native fatal crashes, and preserves stack frames and matching build/debug metadata. Strip free text, user context, network context, breadcrumbs, account identifiers, messages, tokens, and pairing and recovery codes before upload. Do not enable handled errors, tracing, profiling, replay, Rust reporting, or raw log forwarding as part of this change.
- **Symbols:** review the uploader fix separately if needed. It must require an explicit HTTPS `SENTRY_URL`, `SENTRY_ORG`, and `SENTRY_PROJECT` with no fallback to Element. Use a scoped `SENTRY_AUTH_TOKEN` marked **Secret** in Xcode Cloud and pass it to the CLI through the environment, never a command argument or log. Keep the upload destination independent of the client DSN. Verify the archive's dSYMs match the exact build.
- **Acceptance:** obtain separate beta approval and use a test-only crash trigger in an internal build. An opted-out device should not send it; an opted-in device should send a report after relaunch with readable frames and no sensitive fields. Remove the trigger before wider distribution. Check diagnostics disclosures against actual payloads and launch markets before changing consent or distribution.
- **Later self-hosting:** change the app's `SENTRY_DSN` and rebuild. Separately change the symbol-upload URL, organisation, project, and token. Verify a new crash and matching symbols at the new destination. Existing app builds and historical events do not move automatically.

## References

- [Apple: Xcode Cloud environment variables](https://developer.apple.com/documentation/xcode/environment-variable-reference)
- [Sentry: iOS data scrubbing](https://docs.sentry.io/platforms/apple/guides/ios/data-management/sensitive-data/)
- [UK ICO: storage and access exceptions](https://ico.org.uk/for-organisations/direct-marketing-and-privacy-and-electronic-communications/guidance-on-the-use-of-storage-and-access-technologies/what-are-the-exceptions/)
- [Irish DPC: consent for analytics tracking](https://www.dataprotection.ie/en/faqs/cookies/do-i-need-consent-analytics-cookies)
- [Apple: App Store privacy details](https://developer.apple.com/app-store/app-privacy-details/)
