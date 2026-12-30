# Witly onboarding diagnostics

An opt-in, one-shot report for unexpected failures during sign-up/sign-in and WhatsApp connect. Nothing is
sent unless the user taps **Share diagnostics** on a native alert for that specific failure.

## Behaviour

- After an actionable error, the screen shows an alert: **Share diagnostics** / **Not now**. The inline error
  and retry controls are unchanged.
- The failure is held as a single in-memory draft (`WitlyDiagnosticsReporter`). It is replaced by the next
  failure and cleared on: Not now, any new attempt or navigation, leaving onboarding, or a 10 minute TTL.
  There is no queue, no persistence and no background send.
- If the send fails (offline, non-2xx) the alert says it was **not sent**; **Try again** resends the same
  event ID, so Sentry can deduplicate repeat submissions.
- Every answer has one alert of its own, also when it comes at once and when a second try fails like the first.
  SwiftUI opens an alert only when it has seen the last one close, so `WitlyDiagnosticsAlertState` closes it and
  waits half a second before it opens the next. A new answer always counts as a new prompt (`step`).
  Leaving the page closes the alert.
- No alert for: invalid credentials/codes (4xx), form validation, user cancellation, or interim pairing
  responses (a refreshed `display_and_wait` code just updates the screen).
- Instrumented: email/password sign-up and sign-in, email/phone OTP send and verify, OAuth provider
  failures (not user cancellation), WhatsApp prepare, start and pairing (failure or long-poll timeout).
- Independent of analytics consent and of the global Sentry SDK (no `SentrySDK.start`, no shared scope, no
  breadcrumbs, no attachments). AppSettings and Supabase settings are untouched.

## Transport

Foundation-only POST to the Sentry envelope endpoint
(<https://develop.sentry.dev/sdk/foundations/envelopes/>), using the app's existing native DSN
(`AppSettings.bugReportSentryURL`, from `Secrets.sentryDSN`).

- DSN must be `https`, have a public key only (no secret), and a numeric project ID. Host, port and any path
  prefix (self-hosted sub-path) are preserved: `https://host:port/<prefix>/api/<id>/envelope/`.
- An invalid or missing DSN fails closed: the reporter is unavailable and no alert is shown. (The checked-in
  placeholder DSN is invalid on purpose.)
- Ephemeral `URLSession`: no cookies, credentials, cache or persistence; 10 s request timeout; redirects denied.
- Success is any 2xx. Content type `application/x-sentry-envelope`; only the public key is sent (`X-Sentry-Auth`).
- Sentry may still record the request's IP address server side; disable "store IP" in the project settings if
  before public rollout, and verify it using a test event.

## Payload (fixed vocabulary only)

One `error` event: `event_id` (32 hex, same on retry), timestamp, environment (`debug`/`production`), flow
(`sign_up`, `sign_in`, `whatsapp_connect`), stage, failure code (`timeout`, `network`, `server_error`,
`request_rejected`, `invalid_response`, `bridge_failed`, `unexpected`), app build, `elapsed_ms`, fingerprint
`[flow, stage, code]`. Never included: emails, phone numbers, passwords, codes, tokens, error messages, logs,
user/device info or Matrix IDs.

## Limits

- Witly gives the provider's web session five minutes, including MFA. If no callback returns, the app cancels
  that session, offers retry, and can share a fixed `timeout` report. User cancellations do not prompt.
- `AGChatAPIError` status -1 (client timeout or missing HTTP response) is classified as `timeout`.

## Release checklist

- [ ] Real DSN in `Secrets.sentryDSN` is HTTPS, public key only, numeric project.
- [ ] On internal TestFlight with analytics off and a fresh install, force a controlled failure on both screens.
      Confirm share creates one Issue and failed delivery while offline can be retried with the same event ID.
- [ ] Confirm Not now, going back and retrying a step send nothing.
- [ ] Confirm the outgoing event contains no user or secret fields; verify Sentry IP-retention settings.
- [ ] Verify VoiceOver, OAuth cancellation and timeout, invalid credentials, and repeated pairing polls.
- [ ] Review the privacy notice and App Store disclosures before public rollout.
- [ ] Run `swift run tools ci unit-tests` (`WitlyOnboardingDiagnosticsTests`).
- [ ] Run the UI tests below.

## UI tests

`WitlyOnboardingDiagnosticsUITests` run the real sign-up and WhatsApp connect screens in the existing `UITests`
scheme (DEBUG-only `UI_TESTS_SCREEN` fixtures `witlyDiagnosticsSignUp`, `witlyDiagnosticsWhatsAppConnect` and
`witlyDiagnosticsNotSent`, in `ElementX/Sources/UITests/WitlyOnboardingDiagnosticsFixture.swift`). Nothing reaches the network or Sentry:

- Sign-up: a `URLProtocol` returns a synthetic 503 to the auth service for the normal email/password form.
- Connect: the view model's injectable bridge-prepare closure throws a synthetic failure.
- The sender is a recorder that builds the real envelope and shows the count and fields (flow, stage, code,
  fingerprint, top-level keys, tag keys, event ID shape) as the label of `witlyDiagnosticsFixtureRecord` in the
  fixture host. The production views expose nothing.

Each test asserts: the failure keeps its inline error; **Not now** sends zero; a repeat failure and **Share
diagnostics** sends exactly one report with the allowlisted fields; and the screen stays usable afterwards.
A third test refuses the report twice at once and accepts it after two seconds: "not sent", "not sent" again, then
"sent", each once.
Not covered: native crashes, live Sentry delivery, or the other onboarding stages. The diagnostics unit suite
separately checks the HTTPS transport with mocked responses.

On a macOS runner with the repo's Xcode tooling and simulator runtime installed:

```bash
xcodegen generate
swift run tools ci ui-tests --device-type iPhone --test-name "WitlyOnboardingDiagnosticsUITests"
```

The existing **UI Tests** GitHub workflow regenerates the Xcode project before testing. To run just these
cases there, dispatch it with `test_name` set to `WitlyOnboardingDiagnosticsUITests`. No DSN or test credentials
are needed for these cases.
