# Witly Module — Agent Guide (iOS)

> **Status:** Active — describes the current `ElementX/Sources/Witly/` module on the branch you are reading it on. New work lands on `witly-dev` first (§11). **This file does not replace the repo root [`AGENTS.md`](../../../AGENTS.md)** (Element X's own upstream conventions: SwiftLint/SwiftFormat, `AppHooks`, Sourcery/SwiftGen, PR rules, localisation) — that file is untouched and still governs all non-Witly code, and its rules (comment style, member ordering, logging discipline, string localisation) apply to Witly code too unless noted otherwise below.
> **Scope:** `ElementX/Sources/Witly/**` (the additive Witly module) and the small set of Element-core seams that mount it (documented in `PATCHES.md`, root of this repo). Does not attempt to re-document Element X itself.
> **Owner / responsible area:** Witly product frontend (iOS).
> Where this file and the code disagree, trust the code and `PATCHES.md`, then fix this file in the same change.
> **Documents this supersedes:** None — this is the first Witly-module-scoped doc. `PATCHES.md` remains authoritative for the exact seam table; this file summarizes and adds module-tree/flow orientation `PATCHES.md` doesn't cover in narrative form.

---

## 1. What this module is

Witly iOS is a fork of [element-hq/element-x-ios](https://github.com/element-hq/element-x-ios), built the same way as the web fork: an **additive, thin-seams layer**. The large majority of Witly code is new files under `ElementX/Sources/Witly/`; Element's own source is touched at a small, documented set of seams (see the numbered table in `PATCHES.md` for the current list), each preferring the app's own `AppHooks` fork-extension point over a raw core edit where possible.

Remotes: `origin` → `A-Hassan7/witly-ios` · `upstream` → `element-hq/element-x-ios`. Branch `develop` mirrors `upstream/develop`; branch `witly` (branched from stable tag `release/26.09.1`) holds the released app, and `witly-dev` the Witly Dev app (§11) — **never commit Witly code to `develop`**.

## 2. Read `PATCHES.md` first

`PATCHES.md` (repo root) is the single source of truth for the exact seam table (numbered rows; each gives the file, the change, why it is needed and how to remove or re-apply it — Xcode 27 compatibility fixes, the `AppHooks` wiring, onboarding routing, crash fixes, the in-room suggestion bar, Settings / Connected platforms / account management, the single-tab inbox, platform badges and filters, customer terminology, logout and deleted-account handling), the `AppHooks` table (which Witly types implement which hook), the "new additive modules" table, and the fork-configuration notes (bundle IDs, entitlements removed, URL scheme). This file adds module-tree and flow-level orientation; treat `PATCHES.md` as authoritative when the two disagree.

## 3. Module tree (`ElementX/Sources/Witly/`)

| Folder | Purpose | Key files |
|---|---|---|
| `Brand/` | `WitlyColorScheme` (swappable theme value type: accent/gradient, bubble colours, room background — `.violet` default + `.midnight` alt, ported 1:1 from web's `--witly-*` tokens where applicable) + `WitlyThemeStore` (runtime theme switching/persistence) + `WitlyRoomBackground` (solid/gradient/procedural-pattern timeline background) + `WitlyCompoundHook` (the `CompoundHookProtocol` implementation that overrides Compound's action/accent/gradient/bubble tokens). For the redesign (§13): `WitlyTokens`, `WitlyLook` (the chosen mascot and colour), `WitlyMascotView` and `WitlyWallpaper`. **Accent colours:** accent-coloured text is `accentText`, never `accent` (too light to read); text on an accent fill is `onAccent`. The hook gives `textActionPrimary` the former and Compound's main button the latter (seam #56), and `WitlyThemeContrastTests` holds both at 4.5 to 1. A destructive button keeps Compound's red. **A colour that differs in light and dark** is made with `Color(light:dark:)`, never with a `UIColor { … }` of your own: SwiftUI may ask for it on a background thread, where a closure that belongs to the main thread stops the app (`WitlyBackgroundColorTests`). |
| `Config/` | `WitlyConfig.swift` — backend base URL + Supabase URL/anon key, read from Info.plist, which only the Witly Dev variant sets (§11). Otherwise production (`apiBase = https://api.agchat.uk`). |
| `Element/` | `WitlyAppHooks.swift` (`install(into:)` — the one call site seam #1 invokes), `WitlySessionRestorer.swift` (restores an AGChat-provisioned Matrix session into the Rust SDK via public `ClientFactory`/`UserSessionStore` APIs — no core edit), `WitlyCryptoIdentityStore.swift` (persists the local crypto identity/passphrase in Keychain keyed by device ID, so repeated onboarding runs for the same backend-issued device ID reuse the same Olm/crypto material instead of generating fresh keys each time — see §6 for why this matters), `WitlyInstallationCredentialStore.swift` (device-local, non-synchronizing installation secret scoped to the Supabase account; see §10). The inbox and platform layer lives here too: `WitlyInbox` (customer-visible inbox chrome flags, `PATCHES.md` #23–#31), `WitlyPlatformIdentity` / `WitlyPlatformIndex` / `WitlyClientRoomListing` / `WitlyInboxFilter` / `WitlyPlatformViews` (a locally proven bridge platform per room, its avatar badge and the inbox platform filter, #32–#35), the bridge-ghost filters (§8) and the recovery-code files. |
| `Services/` | `SupabaseAuthService.swift` + `SupabaseOAuthPresenter.swift` (Google OAuth via `ASWebAuthenticationSession`, email/phone OTP), `WitlySession.swift`, `AGChatAPIClient.swift` (typed control-plane client: provisioning, bridge CRUD/status, bridge login-flow steps; custom `Self.jsonDecoder` handles Python's naive-UTC timestamps that lack a timezone suffix), `WitlyProvisioning.swift` (homeserver provisioning poll), `WitlyBridgeConnectController.swift` (`ensureBridgeReady` — deploys/polls a bridge, deletes-and-recreates if found already `ERROR`), `WitlyLog.swift`, `WitlyInstagramLogin.swift` (the Instagram and Slack bridge logins, §4.1/§4.2) with `WitlyInstagramWebChallenge.swift`, `WitlyInstallationSessionProvisioning.swift`, `WitlyAIStreamClient.swift`, `WitlyOnboardingDiagnostics.swift`, `WitlyExplicitLogout.swift`, `WitlySignOutCleanup.swift` and `WitlyDeletedAccountWatcher.swift` (all §12), and `WitlyURLSession.swift`: **every request to Witly's own services uses `URLSession.witly`, which has no cache, or another ephemeral session without one, never `URLSession.shared`**, which keeps answers on disk. |
| `Onboarding/` | `WitlyOnboardingFlowCoordinator.swift` (drives intro → auth → account-setup (if provisioning not yet ready) → connect → session restore; the flow launched by seam #7). Sub-flows: `Intro/` (value-prop + video placeholder, single screen — not a carousel), `Auth/` (Google and Apple OAuth, email and password, mobile number code via Supabase; Microsoft and Passkey are shown but unavailable, see `PATCHES.md` "Sign-up provider release checklist"), `AccountSetup/` (provisioning-wait screen — rotating emoji + witty line + indeterminate progress bar, shown only while `POST /provision`/`GET /provision/status` is still `PROVISIONING`), `Connect/` (WhatsApp bridge pairing and Instagram username/password login, see §4.1; the picker lists WhatsApp, Instagram and, where its sign-in is enabled, Slack, §4.2: platform picker → preparing/ready (single merged screen, user stays on the tutorial view until they tap Continue) → phone entry (country-code picker) → pairing code → connected). |
| `Common/` | `WitlyIndeterminateBar.swift` (progress bar driven by `SwiftUI.TimelineView(.animation)` — see §6 for why it isn't a `repeatForever` animation), `WitlySyncingBanner.swift` (neutral "catching up on older messages…" banner, mounted via the `RoomScreen.swift` seam). |
| `Suggestions/` | In-room AI suggestions (P4-equivalent — see §7): `WitlyRoomTimelineWatcher` (read-only timeline observation + Smart-timing burst debounce), `WitlySuggestionsService` (generation orchestration over `AGChatAPIClient.postSuggestions` + `WitlyAIStreamClient`), `WitlyRoomSuggestionsViewModel` (per-room `ObservableObject` state — also owns the Witly panel's presentation flag and style-controls metadata, see §7.5), `WitlySuggestionModels.swift` (shared types), `View/{WitlySuggestionsBarView,WitlySuggestionsBarContainer}.swift` (the compact bar mounted above the composer; the container also presents the panel sheet), and ideas as stickers (§7.4): `WitlyIdeasService`, `View/WitlyIdea*.swift`. `Services/WitlyAIStreamClient.swift` (SSE reader for `GET /ai/stream/{stream_key}`) lives alongside the other networking types. |
| `Ask/` | Ask Witly (§7.6): `WitlyAssistant` (session-wide conversations, creations and credits), `WitlyAssistantNavigator` (the ways into the app and back), `WitlyAskConversation`, `WitlyAskService`, `WitlyAskSourceLoader`, `WitlyAskWeb` (web sources, pictures and safe links), `WitlyAskThumbnails`, `WitlyAskArea` (the general area), `WitlyAskHistory` (past conversations), `WitlyCredits`, `View/`. |
| `Create/` | Images and videos (§7.7): `WitlyCreationStore`, `WitlyCreationDraft`, `WitlyCreationService`, `WitlyCreationMedia` (the "Made with AI" mark), `View/`. |
| `Knows/` | What Witly knows (§7.8): `WitlyKnowsLock`, `WitlyKnowsFlowCoordinator` (the way in, with `WitlyKnows`), `WitlyKnowsLoader`, `WitlyKnowsTopics` (topics, and which widgets a page shows), `WitlyKnowsEditor` (the user's own texts and drafts), `WitlyContextService` (`/context`), `WitlyKnowsDirectory` (names, pictures and people), `WitlyKnowsTrace` ("Why these replies?"), `WitlyKnowsSeen` (what is new), `WitlyKnowsForgetModel` (Forget, and the check before Off), `WitlyChatsOff` and `WitlyChatSwitch` (Off per chat), `View/`. |
| `Klipy/` | Popular memes and GIFs (§7.9): `WitlyKlipyClient` (search, trending, "shared", "report"), `WitlyKlipyModels`. |
| `Panel/` | The Witly bottom sheet (§7.5): `WitlyPanelTab.swift` + `WitlyPanelView.swift` (tab shell: Suggestions · Ask Witly · Wits · Settings; Wits is a `WitlyPanelPlaceholderView` shell), `Suggestions/WitlyPanelSuggestionsView.swift` (full suggestion list + regenerate + custom-intent field), `Settings/WitlyStyleControlsView.swift` + `WitlyStyleControlsStore.swift` (response-style controls: Boldness/Flirt/Bluntness/Dryness, global default + per-room override via Matrix account data). |
| `Redesign/` | What the redesign has ready but doesn't show yet (§13): `WitlyRedesign` (the switches), `WitlyBarView` (the bottom bar). |
| `InChat/` | "Witly in this chat", "Flirting" and ⋯ in a chat (§13.1): `WitlyInChatModel`, `WitlyInChatFlowCoordinator` (the way in), `WitlyInChatScreen`, `WitlyFlirtingScreen` with `WitlyFlirtingModel`, `WitlyChatMenu`, `WitlyRows` (groups, rows and switch of these pages). Off so far. |
| `You/` | The new page for settings, not shown yet (§13): `WitlyBoardCoordinator` (which page each setting opens), `WitlyBoardModel`, `WitlySetting` (every setting that the search finds), and the pages Find a setting, AI credits and Your rules. |
| `MadeUp/` | Invented chats, people, ideas and creations, to show a screen without a server (§13). Debug builds only. |
| `Inbox/` | The inbox without chats (§8.2): `WitlyEmptyInbox` (what it says, and when it asks the backend), `WitlyEmptyInboxView`. The inbox of the redesign (§8.3): `WitlyInboxScreen`, `WitlyInboxRow`, `WitlyInboxFilterBar` with the apps menu, `WitlyInboxModels` (its rules, without views). |
| `Settings/` | The native Settings destinations Witly adds (§12; seams #22, #38–#43 in `PATCHES.md`): `WitlyPlatformsCoordinator` / `WitlyPlatformsScreen` / `WitlyPlatformsViewModel` / `WitlyBridgeList` (Settings → Connected apps: WhatsApp, Instagram and Slack, status from `GET /bridges`, Connect / Reconnect / Try again, and a page per app with removal, §4.1), `WitlyAccountManagementScreen*` + `WitlyAccountModels` (AI credits, Log out, gated Delete account), `WitlyAccountDeletion*` (the verified, single-page deletion flow), `WitlyAppearanceScreen*` (display mode and Violet/Midnight theme, opened straight from Settings), `WitlyLookScreen*` (what takes its place, off so far, §13), `WitlyPrivacySecurityScreen*` (routes to Element's recovery, screen lock and analytics screens) and `WitlyProfileIdentitySection` (the verified sign-in method and email/phone, read-only, on the Profile screen). |

## 4. Onboarding flow, in order

```
Intro (single screen, video placeholder)
  → Auth (Google or Apple OAuth / email and password / mobile number code via Supabase)
  → [Account Setup screen, shown only if provisioning is still in flight]
  → Connect: picker → WhatsApp (preparing/ready → phone → pairing code) or
      Instagram (preparing → username/password → [verification] ) → connected
     — skipped entirely on re-login if `GET /bridges/whatsapp/status` or
       `/bridges/instagram/status` already reports `login_status == CONNECTED`
       (see `hasConnectedBridge()`)
  → WitlySessionRestorer hands the Matrix session to Element's own session flow
```

### 4.1 Instagram login (`Connect/` + `Services/WitlyInstagramLogin.swift`, `WitlyInstagramWebChallenge.swift`)

One user-facing method: Instagram username/password. `WitlyInstagramLogin` picks the bridge's flow itself — it reads `GET /bridges/instagram/login/flows`, uses `instagram-password` (the bridge's web username/password flow; `android` is deliberately ignored because Instagram rejects its approve-from-another-device step, and `instagram` is the manual cookie-paste flow), starts it, and only uses it if its first step really asks for a username and password; otherwise it fails with `passwordLoginUnavailable`. Field ids come from the step, not constants. Later steps are rendered by type: `user_input` → a form (2FA code etc.), `display_and_wait` → a waiting screen that long-polls, `cookies` → the in-app browser below; `select` and anything unknown are refused (`unsupportedStep`) rather than guessed. `complete` only counts once `GET /bridges/instagram/status` says `login_status == CONNECTED` — bridge readiness is not a login.

**CAPTCHA / checkpoint / fresh sign-in = in-app browser sheet (same mechanism as Beeper).** mautrix-meta (checked at v0.2611.0; the backend's image is now `ig-v26.12`) hands anything it can't drive itself to the client as a bridgev2 `cookies` step, which `WitlyWebChallenge` models in full: trusted `url` (https, host `instagram.com`/`facebook.com` family only), optional `user_agent`, `initial_cookies`, `init_js`, `extract_js`, `fields` (each from a `cookie` source, or from the `extract_js` result for `special`/other sources), and an optional `wait_for_url_pattern`; `hidden` steps are refused. Two variants arrive in practice: **`fi.mau.meta.instagram.web_captcha`** (`pkg/instameow/login_web_captcha.go`) — `url` is `instagram.com/accounts/login/`, no URL pattern, one field `captcha_token` whose `extract_js` draws Instagram's reCAPTCHA (an fbsbx.com iframe) over the page and resolves with the solved token; and **`fi.mau.meta.instagram.web_challenge`** (`pkg/igconnector/login_native.go`) — a challenge URL, the session cookies, and a logged-in URL pattern. `WitlyInstagramChallengeSheet` opens automatically as a bottom sheet around a `WKWebView` with a **non-persistent** data store and the bridge's user agent; it runs `init_js` at document start and `extract_js` after each trusted main-frame load (both only on instagram.com/facebook.com over https), restricts top-level navigation to the trusted hosts (subframes — the reCAPTCHA iframe — are allowed), and closes itself only once every required field has a value and the URL condition (if any) holds — then submits exactly those fields as `step_type: "cookies"` on the same `login_id`, which resumes the login (a rejected CAPTCHA comes back as a fresh CAPTCHA step and reopens the sheet). Cancel/swipe-down submits nothing; the screen behind it offers "Reopen verification" and "Start over". Values are passed straight to the backend: not stored in view state, logged or shown. If the app ever refuses a step it logs only its `type` and `step_id`.

Errors: the backend returns `{detail, code}` on a failed login call (`code` = the bridge's errcode, see `docs/mobile-integration.md`); `WitlyInstagramLoginError.classify` maps known codes to Witly's own wording. Raw codes, `detail`, flow ids, usernames, passwords, codes and cookies are never shown or logged (`AGChatAPIClient` logs only the status of failed `/login` calls). A wrong verification code can be retried on the same step; any other failure returns to the form and a retry starts a new bridge login — the bridge is never redeployed for a login failure. The password lives only in view-model state: cleared once the bridge has accepted it, on completion, on "Skip"/"Start over".


Known limits (deliberate, not omissions):
- **Terminal checkpoint errors still exist.** Some Instagram checks the bridge can't hand to a browser (`FI.MAU.META_WEB_CHECKPOINT_CAPTCHA` "cannot display that check yet", `..._UNSUPPORTED_WEB_CHECKPOINT`, `..._RISKY_CONTACT_POINT`, `..._NO_CHALLENGE`, consent/recovery/password-reset) end the login; the user sees a plain "try again later" message. There is deliberately no "open Instagram" fallback — it doesn't complete a bridge login.
- **Password AutoFill:** the app's own form uses `.textContentType(.username)` / `.password` (and `.oneTimeCode` for codes); Witly can't claim `instagram.com` through Associated Domains, so credentials saved for Instagram's own domain aren't offered there. Inside the browser sheet the page really is on `instagram.com`, so iOS Password AutoFill and third-party password managers can offer credentials saved for Instagram there. No workaround is attempted for the native form.
- **Connected apps live in Settings → Connected apps** (`Witly/Settings/`, seam #22 in `PATCHES.md`), and open as a sheet with a close button from an inbox without chats (§8.2, `WitlyPlatformsFlowCoordinator.startAsRoot`): one list of WhatsApp, Instagram and Slack (§4.2) with a dot, a status word and a button only when there is something to do, driven by `GET /bridges` (only fresh `status_stale == false` answers are trusted). `WitlyPlatformPresentation` is the one place that words each state. A connected app opens its own page: who is logged in (`GET /bridges/{service}/login`, held only while the page is open, never stored or logged) and removal (permanent, confirmed, `202` is never shown as success). Syncing shows as a spinner and "Bringing in your chats…", for every app, when the row's `backfilling` flag is set, or for 2 minutes after connecting on this phone (`WitlyRecentConnections`, in memory only; never hides a disconnect or failure). While something is in progress the screen re-reads the list every 10 s; a failed background check keeps the last answer. The connect screen's success step says the chats take a few minutes. Its "Take me to my chats" closes the whole sheet when that lies over the inbox, and goes back to Connected apps in Settings; "Skip for now" always goes back to Connected apps. Connect/Reconnect reuse `WitlyOnboardingConnectCoordinator`; Reconnect never re-creates the bridge. "Try again" after a failed setup deletes and redeploys **only** a WhatsApp/Instagram bridge the server shows was never linked (`LOGGED_OUT` + `NOT_PROVISIONED`); never Slack. Network services are injected so tests use synthetic ones.
- Instagram connect failures are not wired into the optional diagnostics reporter (it has no Instagram flow).
- A real Instagram account was connected on the dev server on v26.11. A new sign-in on **v26.12 hasn't been tried**: check that its login steps still have a shape this app shows, since a step with a `select` field is refused. The CAPTCHA/checkpoint handoff is only verified against scripted fakes and the bridge's source (including how Instagram behaves inside a `WKWebView`, and whether `rur`/`sessionid` etc. appear as the bridge expects) still needs a manual pass.

**Onboarding order (encryption first).** As soon as auth succeeds, `WitlyOnboardingSessionGate` provisions the installation session, restores the Matrix session once (`WitlyMatrixSessionPreparer`), starts sync and waits for the first sync response and the device's identity keys (`WitlyEncryptionReadiness`), retrying until all of that succeeds. Connect is only presented after `readySession()` returns, and the hand-off to `AppCoordinator` awaits the same session — never a second restore. Bridge login start sends this device's ID (`X-Matrix-Device-Id`) and retries while the backend answers `409 client_encryption_not_ready` / `503 encryption_check_failed` (`WitlyEncryptionGateRetry`). Why: the bridge backfills straight after login and mautrix only shares a room's history keys with devices that have keys at that moment — when Connect ran before restore, every backfilled room was permanently "Waiting for this message". Because the session is now persisted before Connect, quitting the app on the Connect screen relaunches signed in (connect later from the app).

`isSessionLikelyReady()` in `WitlyOnboardingFlowCoordinator` gates whether the Account Setup screen is shown at all — it is skipped if the session is ready within 300ms. **Do not reintroduce a `withTaskGroup` race here**: an earlier version raced a 300ms sleep against `await provisioningTask.value` inside `withTaskGroup`, but `withTaskGroup` blocks until ALL child tasks finish (an `await task.value` child has no cancellation checkpoint), so the race silently blocked for the full real provisioning duration instead of returning after 300ms. The current implementation reads the gate's `isReady` flag after a bare `Task.sleep`.

`hasConnectedBridge()` (same file) makes re-login skip the connect step too: re-provisioning returns the user's *existing* homeserver and any bridge they already connected is left untouched server-side, so re-showing the platform picker after a sign-out/sign-in would make them redo setup for no reason. Checked before the account-setup/connect branch above (not inside `WitlyOnboardingConnectCoordinator`) so a positive result skips presenting that flow at all. Any failure (404 for a first-time user, network error, bridge mid-login) is treated as "not connected" and falls through to the normal connect step — this can only skip a redundant setup, never mask a real failure.

### 4.2 Slack email sign-in (flag `WitlySlackLoginEnabled`)

Witly builds enable this flag by default in `ElementX/SupportingFiles/target.yml` and the generated `Info.plist`. An explicit false or missing key disables the sign-in entry point.

`WitlySlackLogin` (in `Services/WitlyInstagramLogin.swift`) is stateless like the Instagram one. Only the advertised `email` flow is started (never another platform's/flow), and only with a non-empty Matrix device ID. Steps are the closed set `WitlySlackStepID.all` (type must match the ID; one field; `select` options are opaque, non-empty, unique); anything else → unavailable. The one browser-like step it performs is the **pre-code** `fi.mau.slack.login.email_captcha` (mautrix/slack v0.2611.0 `slackCaptchaStep`): `WitlySlackCaptchaChallenge` accepts only that exact `cookies` shape — `url` exactly `https://slack.com/signin`, not hidden, no user agent/hints, initial cookies, `init_js` or URL pattern, one required `captcha_token` field with one `special` source, and an `extract_js` whose first 1738 bytes hash (SHA-256) to the pinned bridge template, followed by exactly `{"siteKey":"<[A-Za-z0-9_-]{20,80}>"})`. The bridge script is **never executed**: only the key is read as plain data. Anything else (including a wrong or missing `login_id`) → unavailable. `WitlySlackCaptchaSheet` (in `WitlyInstagramChallengeSheet.swift`, Instagram code untouched) draws Google's reCAPTCHA with app-owned script in a non-persistent `WKWebView`: Slack's own sign-in page is **not fetched** (Slack redirects mobile browsers from `/signin` to `/download`, which blanked the sheet); the app loads an empty app-owned page with base URL exactly `https://slack.com/signin` (so the origin matches the widget's site key), that one main-frame load is the only one allowed (anything else shows the retry state), subframes only Google/reCAPTCHA `/recaptcha/` https frames, no new windows, no cookie reads or writes, one script evaluation per load only while the page URL is exact. Nothing loads until the user taps "Start Slack check"; the widget's token (validated as plain base64url-ish text) is submitted once, as `step_type: "cookies"` / `captcha_token` on the same `login_id` and step, only while the sheet is open for the current phase. Cancel, scene change, teardown or account change submit nothing; a same-step response or 400 keeps the CAPTCHA screen with a message, and a new check needs another tap (never auto-retried or auto-reopened). **`fi.mau.slack.login.workspace_browser` (post-code) stays unsupported**: a screen saying provider sign-in can't finish in the app, with no cookies, scripts or URLs submitted or opened. The Connect view model holds one typed phase per step, ties every request to its attempt (stale results are dropped), clears code/MFA values at submit and on any accepted step, error, scene change or teardown, rate-limits code submits (`WitlySlackCodeThrottle`), never retries or resends silently, and requires the user to confirm Start over. First connect = one `POST /bridges/slack` then status reads (`ensureNewBridgeReadyWithoutRecreate`); Reconnect only reads status; nothing here issues `DELETE` or logout. `complete` needs a fresh `login_status == CONNECTED`; Slack `BACKFILLING` while connected shows as "importing history". Only synthetic tests so far; whether slack.com's own page accepts the widget in a `WKWebView` and whether the bridge accepts the token is unverified live.

## 5. What iOS has and hasn't

The web client was built first and is no longer developed, so iOS is the active client. Compared with the web build, iOS has no Wits: no Wit Library, wit mix, custom Wits or Wildcard, so every suggestion comes from the one "Me + Wittier" prompt, and the panel's Wits tab is a placeholder. It has things the web build never had: Ask Witly across all chats (§7.6), images and videos (§7.7), and suggestions for one chosen message (§7).

AGChat's `docs/witly/parity-ledger.md` lists this row by row. Update its iOS column when behaviour here changes, and mark what is only in Witly Dev.

## 6. Fixes worth knowing before touching adjacent code

- **Crypto identity reuse (`WitlyCryptoIdentityStore`):** the backend hands out the *same* Matrix device ID on every re-provision of the same user (sign-out doesn't invalidate it server-side). Generating a fresh local `SessionDirectories()`/crypto identity on every onboarding run desyncs client and server crypto state, producing "Our own device might have been deleted" SDK warnings and an app hang on entering a room. Fixed by persisting the crypto identity + passphrase in Keychain keyed by device ID and reusing it. If its files are gone, the install asks for a new device ID instead (§10).
- **`RoomScreenViewModel.updateVerificationBadge()` (seam #8):** bridge-puppet users (e.g. WhatsApp ghosts) legitimately have no cross-signing identity — the code already falls back to `.notVerified`, but the old `MXLog.failure(...)` call traps via `assertionFailure` in DEBUG builds outside a debugger. Downgraded to `.error`. **Extended (seams #17/#18, implemented):** the same crash-risk `MXLog.failure` also existed, unaddressed, in `ThreadTimelineScreenViewModel.updateVerificationBadge()` — fixed there too. Plus a full suppression pass for bridge-ghost crypto/verification noise — see §8 below.
- **`RoomSummaryProvider.buildDiff` — `.remove(index)` bounds check (`PATCHES.md` #13):** a genuine, reproducible `EXC_BREAKPOINT` crash — a burst of rapid room-list diffs (e.g. right after connecting a bridge) can desync the SDK's reported remove-index from the local `rooms` snapshot. Fixed with a `rooms.indices.contains(Int(index))` guard before the subscript access.
- **Never `return try await (id, .success(load()))` in a task group's child (`WitlyKnowsLoader.loadBriefs`):** inside `do`/`catch`, Swift 6.4 gets this wrong in optimised builds and the app aborts with "Pure virtual function called", so TestFlight crashes while Debug passes. Await into a `let` first, then build the pair. `WitlyKnowsSettingsRouteTests` only catches it when run in Release (the command is at the top of the file).
- **`WitlyIndeterminateBar`:** a `repeatForever` SwiftUI animation driven by `@State` is silently interrupted whenever any sibling view in the same hierarchy re-renders (here, a parent's rotating text every 4s) — it stops after one cycle. Fixed by computing the bar's offset as a pure function of wall-clock time via `SwiftUI.TimelineView(.animation)` (must be fully qualified — Element X has its own unrelated `TimelineView` type for the chat timeline).

## 7. In-room AI suggestions (`Suggestions/`)

Seams #9/#10 in `PATCHES.md` mount a compact suggestion bar between the timeline and Element's own composer (`RoomScreen.swift`'s bottom `safeAreaInset`). Split by concern, per the task spec this was built against:

- **Room/timeline observation** — `WitlyRoomTimelineWatcher` consumes the *existing* `TimelineControllerProtocol` already passed to `RoomScreenCoordinator` (the same one `TimelineViewModel` uses) rather than touching the raw Rust SDK or Element's `RoomTimelineItemFactory` — no new coupling to `matrix-rust-sdk` was needed. It tracks new items by `TimelineItemIdentifier` plus a newest-seen-timestamp watermark (so a backward pagination loading *older* history — unseen IDs, but older timestamps — is never misread as new activity) to detect genuinely new inbound vs. own messages, debounces (5s) with a 30s cooldown, and never looks at composer/typing state (typing must never suppress generation — see `docs/witly/product-spec.md` §7.2 / `DRIVE-C3`, and the stale `docs/witly/architecture.md` "suppress-on-typing" line this task corrected).
- **Generation + streaming** — `WitlySuggestionsService` calls `AGChatAPIClient.postSuggestions(feature: "suggestions/me_wittier", ...)` (the zero-config "Me + Wittier" prompt — no Wit selection required, matching `DRIVE-C2`; the backend's separate `suggestions/mix` handler is not used on iOS) then reads `WitlyAIStreamClient.stream(streamKey:)`, a minimal `URLSession.bytes(for:)`-based SSE parser for `GET /ai/stream/{stream_key}` (intentionally unauthenticated — the `stream_key` UUID is the capability token, see `docs/project/BACKEND_CONTEXT.md` §7.1).
- **Cards in the stream** — each `suggestion` event is one card (contract in AGChat's `docs/mobile-integration.md`). `WitlyAIStreamClient` reads it into a `WitlySuggestion`:
  - `id` is the card's own and never changes. The views use it, so cards stay where they are when more arrive, and a card that comes again is ignored. An older server sends none: then `index` is used, which repeats from round to round.
  - `format` says what the card holds (`WitlySuggestionFormat`). Only `text` is known: ideas have a stream of their own (§7.4). Any other is skipped and only logged. A round with nothing but such cards goes back to `idle` and not to `failed`, as trying again would cost credits for the same result. No format means text.
  - `expires_at` (`expiresAt`) is when a card stops being offered, 24 hours after it was written. `WitlyRoomSuggestionsViewModel.hideEndedCards` takes ended cards away when that time comes and when the app returns from the background. After the last one the bar is back at the button. It shows no error and never asks for new ones by itself, as that would cost credits. A reopened chat starts without cards anyway. A card without an end stays, as from an older server.
- **Per-room state** — `WitlyRoomSuggestionsViewModel` (one instance per `RoomScreenCoordinator`, torn down with it) orchestrates both of the above into `idle → generating → streaming → ready` (or `failed` / `outOfCredits`), and is the *only* place a generation is cancelled/invalidated (on a new inbound message) or retried (regenerate). `outOfCredits` follows the shared `WitlyCredits`: the bar says until when before the user taps, also when the credits were used up elsewhere, and offers its button again once they are back. They are loaded again when the app returns from the background.
- **UI** — `View/WitlySuggestionsBarView.swift` is a pure, state-in/callbacks-out view (a `TestablePreview` for each state) that keeps its height in every state with no networking or timeline dependency; `WitlySuggestionsBarContainer` is the thin `@ObservedObject` binding so `RoomScreen.swift`'s own diff stays a single mount line.
- **Composer insertion** — reuses `RoomScreenCoordinator.shareText(_:)` verbatim (already sets mode `.default`, replaces the composer's text, and focuses it) rather than adding a new composer-write seam — tapping a suggestion is functionally identical to the existing share-extension hand-off. If the composer had text, the bar offers to undo for 8 seconds, or until the text is edited or sent.
- **Replies to one message** — while the composer replies to someone else's message, the bar and the panel are about that message only (`WitlyRoomSuggestionsState.replyTo`, sent as `variables.reply_to`). "Suggest a reply" in the message's menu starts the reply and makes suggestions. After a plain Reply or swipe, the bar only offers a button, so no credits are used without a tap. Inserting a suggestion keeps the reply, so it is sent quoting the message.
- **Slack chats get suggestions like any other chat.** Slack rooms were blocked from AI during the pilot (`WitlyAIPolicy`, room availability gating); the owner decided on 2026-12-18 that there is no issue with enabling them, and the gate was removed. Suggestion content from Slack chats therefore goes to the AI backend and its model provider like WhatsApp and Instagram content does.
- **Telling the server a chat was opened:** `presentRoom` in `RoomFlowCoordinator` (seam #57) calls `WitlyAssistant.chatOpened(roomID:)`, which sends `POST /context/opened` with the room ID only (`WitlyContextService`, contract in AGChat's `docs/mobile-integration.md`). That is once per opening: not again while the chat is already on the screen, or for a thread or a sheet over it. Nothing waits for it or shows it, it is not retried (not even after a 401), and nothing is sent without a Witly backend sign-in.
- **Layout:** Element's "not encrypted" composer notice is anchored to `ComposerToolbar`'s own top safe-area inset, so it always renders directly above the composer — which put it *between* the carousel and the composer once the carousel was mounted above it. Moved to `Suggestions/View/WitlyMessageFieldArea.swift` (seam #11 in `PATCHES.md`), rendered above the carousel instead, so the carousel stays adjacent to the composer either way.
- **Deliberately v1-scoped:** single suggestion source (no wit-mix/Wildcard fan-out — iOS has no wit-mix storage yet, see §5), no background/multi-room generation. The ✨ button opens the Witly panel (§7.5).

### 7.4 Ideas as stickers (`Suggestions/`)

Up to two ideas for a meme, image or video, beside the text replies. **They are not cards in the bar**, which stays text only: they are stickers that
peek out from behind its top edge, and one tap fans them out over the chat. A tap on a fanned sticker does nothing yet, so **don't release this to
people before ideas can be made**. The contract is "Ideas for memes, images and videos" in AGChat's `docs/mobile-integration.md`.

- **Asking** (`WitlyIdeasService`): once `POST /suggestions` has answered, `WitlyRoomSuggestionsViewModel` sends `POST /ideas` and reads its stream in
  a task of its own. Replies never wait for it. `refresh` is true for every round but the automatic ones (`generate(isAutomatic:)`). `204`, any error
  and no idea all show nothing. The server is silent until it has looked, so this stream may idle for 5 minutes.
- **What is shown** (`WitlyIdea`): a meme's lettering, or the short description of an image or video, and its scene when it has none.
  **Never cut or shortened:** one with more than 70 characters isn't shown, and neither is a format this build doesn't know, such as popular ones.
  The next idea takes its place. An emoji may be missing.
- **Until when:** `ideas` is part of `WitlyRoomSuggestionsState`, so they go with their round. They also go when they end, when Witly is switched off,
  and when something was forgotten in this chat (`WitlyKnowsLoader.forgottenRooms`), as the server doesn't say which ideas that took.
- **Never logged:** the words. Only the format and the number of characters are.
- **Where** (`WitlyIdeaStickersContainer`, seam #67): one overlay over the whole screen of the chat. It draws nothing below the edge the stickers come
  up from, which is the first view with `witlyIdeasEdge()` in `WitlyMessageFieldArea`: the "not encrypted" line, or else the bar.
- **How they peek** (`WitlyIdeaStickersView.Peek`): the words of the newest message are never covered. Each bubble that is the newest one reports how
  far it reaches (`witlyNewestBubble`).

  | Newest message | Stickers |
  |---|---|
  | From someone else, and not under them | `full` |
  | The user's own | `sunk`: lower, over its "sent" mark only |
  | From someone else, with at least 61 points free beside it | `small`: one behind the other in that strip, with only the emoji, or the icon of its kind when it has none |
  | From someone else with less than that, or a row without a bubble (a call, someone who joined) | `raised`: the chat moves up by 48 points (`WitlyIdeasRoom`) and they peek out over the empty space |

  The chat only moves up while it is at its newest message, and only back once the ideas are gone and it is there again: it never moves what
  someone is reading further up.

- **Hidden** while the user types, records, selects messages or is scrolled up, and while a warning about someone's identity shows: a joke beside one
  makes it look like a joke. Each pops up and wiggles once, also when it came while hidden.
- **Accessibility:** one button while peeking ("Witly has 2 ideas"). Fanned out, the focus goes to the first, and escape goes back. At the
  accessibility text sizes the stickers are straight, one under the other, scroll and grow with their words. With Reduce Motion they only fade.
- **Previews:** `WitlyIdeaStickersPreviews.swift`, with invented words. The server sends no ideas until a model is set.

### 7.5 The Witly panel (`Panel/`)

The ✨ button presents `WitlyPanelView` as a plain SwiftUI `.sheet` (`.presentationDetents([.medium, .large])`), attached in `WitlySuggestionsBarContainer` and driven by `WitlyRoomSuggestionsViewModel.isPanelPresented` — no `RoomFlowCoordinator`/state-machine changes were needed (contrast with Element's own screens, which route sheet presentation through `RoomFlowCoordinator`'s state machine; the panel is entirely Witly-owned SwiftUI state instead, a deliberately simpler pattern for a self-contained additive surface). Four tabs (product-spec §7.3), and three with `WITLY_IN_CHAT`, where the page of §13.1 takes the place of Settings (`WitlyPanelTab.shown`):

- **Suggestions** (`WitlyPanelSuggestionsView`) — the same `WitlyRoomSuggestionsViewModel.state` the carousel renders (text replies only, no ideas, §7.4), plus a free-form "what do you want to say" field. Submitting it calls `generate(customIntent:)`, which sends the text as the *existing* `draft_text` variable (the Me + Wittier prompt already treats that as "additional evidence of what I intend to say" — no backend change needed). Tapping a suggestion inserts it into the composer and dismisses the sheet.
- **Ask Witly** — the chat's own conversation (§7.6).
- **Wits** — a `WitlyPanelPlaceholderView` shell (icon + "coming soon" copy).
- **Settings** (`WitlyStyleControlsView`) — renders **response-style controls** (Boldness/Flirt/Bluntness/Dryness) entirely from backend metadata (`GET /ai/catalog`'s active `suggestions/me_wittier` prompt's `style_controls` — id/name/description/default/options only; the prompt-injection text behind each option is never sent to the client, see `backend/app/ai/style_controls.py`). A single "Custom for this chat" toggle switches every control between editing the **global default** and a **per-room override**; turning it off calls `resetRoomStyleOverrides()`, restoring "Me + Wittier by default, tuned for this person when the user wants it."
- **Persistence** (`WitlyStyleControlsStore`): one global account data event for all chats, `witly.style_controls` (`{global: {...}, rooms: {roomId: {...}}, revision: "<UUID>"}`), through `witlyAccountDataEvent`/`setWitlyAccountDataEvent` of `ClientProxyProtocol` (`PATCHES.md` #14). There is one store per session, `WitlyAssistant.styleControls`.
  - It is read again before every use. That doesn't go to the server, and it is how another device's change arrives, as `Client.observeAccountDataEvent` doesn't know `witly.*` events.
  - Reading returns the old content until the next sync, so what was there before a save counts as outdated. Every save writes a new `revision`: without it, a change back on another device would look like that old content. Versions of the app from before the redesign don't write one.
  - Saves go one after the other, each on what is saved by then. If reading fails, or what is there has another shape, nothing is written: that would delete the settings of every other chat.
- **What goes with a request:** the room's values over the global ones, as `style_controls: {control_id: option_id}` on `POST /suggestions`, never prompt text. `generate` reads them first, so the first replies of a chat follow them too. It waits a second at most: if reading fails or hangs, the replies are asked for with what was read before, or with the server's defaults. With `WITLY_IN_CHAT` only the room's own `on` and `off` go (§13.1).

### 7.6 Ask Witly (`Ask/`)

`POST /ask`, then `step` (`searching`, `reading`, `searching_web`; others are ignored), `answer`, `done` or `error` over the same stream as suggestions (AGChat's `docs/witly/ask-witly.md`).

- **One conversation per place.** `WitlyAssistant` keeps one `WitlyAskConversation` for the inbox and one for each chat, in memory for the session, so an answer still arrives after its screen was closed. Never log anything of it.
- **A general assistant that also knows the chats.** An answer with no sources and `found: true` shows "Not from your chats. Check anything important." `found: false` (looked for in the chats and not there) shows only the text. The response doesn't tell general knowledge from an answer the backend couldn't check.
- **Answers are untrusted text.** A model that read other people's messages wrote them. Show them as plain text: no Markdown, no links, no images that load by themselves. They mix chats, so never put them in the composer or send them to suggestions. Links and pictures come only from the answer's `web_sources` and `images`, never from its text (`WitlyAskLink`: pages are http(s), thumbnails https).
- **The one exception: thumbnails of `images` load by themselves**, as a picture can't be chosen from a row of blank squares. Their addresses are the search provider's (the model never sees or writes an address, AGChat's `docs/witly/ask-witly.md` §3), and `WitlyAskThumbnailLoader` sends no cookies, follows no redirect off https, limits the size and writes nothing to disk. The host of a thumbnail still sees the device's IP address.
- **From the web:** the quiet line reads "2 messages, 3 websites"; open, it lists the websites under the messages with "Searched for: …". Such an answer has no "Not from your chats" note. A saved conversation keeps a website's number, address and site only, as the provider's terms don't let titles, pictures or searches be kept.
- **General area** (`WitlyAskArea`): off until the user says yes under an answer with `wants_area`, or in Settings → Privacy & Security. It is asked at most once per conversation, and the iPhone's permission for sharing a location in a chat is not a yes. While on, each question takes the area when it is sent (reduced accuracy, two decimals, the region's country, never a town, 3 seconds at most), never in the background. Never store or log it. Yes asks the question again in the answer's place.
- **An `error` in the stream can be a refusal too**, as the server may accept a question before it knows. `credit_exceeded` is shown like a 402 (credits used up, and the balance is loaded again) and `not_ready` like a 503. Any other code is "Witly couldn't answer this".
- **Without credits the field stays open.** Questions about Witly itself are free where the server answers them, and only the server can tell them apart, so it decides what is refused. The card with the date stays, and the example questions, which all need credits, are hidden.
- **A refusal (503 or `not_ready`) isn't kept.** The server doesn't say why (still being set up, or the "Witly AI" session was removed), so the card under the question claims neither, and offers "Try again". The field is off until the user taps it, starts a new question or opens the screen again (`screenOpened()`); nothing is sent by itself. UI tests find `witlyAskRefusal` and `witlyAskRefusalTryAgain`.
- **Never log the stream key.** It alone gives access to the answer for 5 minutes. If the connection drops, `WitlyAskService` opens the stream again with the same key, which sends every event from the start.
- **Sources** are only IDs. `WitlyAskSourceLoader` reads each message from the user's own chats on the device. They stay hidden in an answer's bubble: a number in the text shows its message, the quiet "2 messages" line shows them all (`WitlyAskReferences`), and tapping a message opens the chat. An answer is copied with a long press or its VoiceOver action; only the latest one has a copy icon below it.
- **Leaving Witly's screens** goes through `WitlyAssistant.actions`: `WitlyAssistantNavigator` closes the sheets and then opens the route. `openedSource` drives "Back to answer".
- **What is sent along** (`history(from:)`) has at most 20 turns, always with text, and leaves out questions without an answer.
- **Past conversations** live on the backend, encrypted, until the user deletes them; nothing is kept on the device. `WitlyAskConversation` saves itself as a whole after every change through `WitlyAskHistory`, one save at a time. Photos aren't saved. Status 410 means it was deleted, so it stops saving. `WitlyAskHistoryButton` lists all of them over the inbox and only a chat's own in its panel.

### 7.7 Images and videos (`Create/`)

`/create` and its files (AGChat's `docs/witly/creations.md`). There is no section of its own: the ways in are Ask Witly (card, small Create button, a photo in the field, or just asking) and "Make something" on a photo in a chat.

- **Photos are optional.** A description alone is enough, except after "Make something" on a photo (`WitlyCreationDraft.needsPhoto`). Without a photo an image is square and a video 9:16, unless the user or Ask Witly chose a shape. The backend asks that everyone in the photos agrees, so `people_agreed` only matters when there are photos.
- **Photos are uploaded only when the user presses Make**, one at a time, as a JPEG without metadata. `WitlyCreationStore` remembers the upload, so a second try doesn't send them again.
- **`GET /create` says what can be made** (`kinds`). While it is empty, every way in is hidden.
- **One creation the app can't read never hides the others.** `WitlyCreationList` leaves out one with a kind or status it doesn't know, and logs only its kind.
- **A meme is an image with lettering in it** (`WitlyCreationKind.medium`), so it is shown, saved and sent like one, and a video can be made of it. `WitlyCreation.lettering` keeps what is written in it. **The app can't ask for one yet** (`askable`): `kinds` leaves it out, and a meme has no Change or Try again, as the tool would lose the lettering.
- **Changing** an image starts from the original photos while this device has them, since faces lose detail with every change. A video starts from the finished image.
- **It belongs to the chat it was made for.** `POST /create` gets the chat (`room_id`), the answer of Ask Witly that led to it (`request_id`) and the newest message when the user pressed Make (`after_event_id`, only while the chat shows its live timeline). The backend returns them, so this also holds after a restart:
  - "Your creations" opened in a chat shows what was made for that chat, and what wasn't made for any. Over the inbox it shows everything (`WitlyCreationStore.creations(offeredIn:)`).
  - "Send to Sam" goes to its own chat wherever it is opened (`WitlyAssistant.destination(of:shownIn:)`). "Send to another chat" next to it opens Element's chat picker (`offersAnotherChat(for:shownIn:)`). Without a chat, or once the user has left it, there is only "Send", with the same picker. Without a chat but opened in one, it is "Send to" that chat.
  - A past conversation about a chat that is opened over the inbox makes things for that chat (`WitlyAskConversation.creationScope`).
  - An older backend returns none of the ids. Then only this device knows the chat, until the app restarts.
  - `404 unknown_request`: started once more without the request. `404 unknown_chat`: shown as a failure with everything still filled in, and never made without the chat, as it could turn up in any other then.
- **The "Made with AI" mark** is drawn into the copy that is saved or sent (`WitlyCreationMedia.markedCopy`).
- **Files** are downloaded into the temporary folder (`WitlyCreationFiles`) and removed at every sign-out. One that arrives after that isn't kept.
- **Sending** opens Element's media preview. Nothing is sent until the user presses send there.
- A refusal reason the app doesn't know gets the general text.
- **Credits** (`WitlyCreationProblemCard`): with none left, the forms say so as soon as they open and Make is off. With too few for this kind, the card says when there are more, and only a video is told that an image costs less.
- **Your creations** shows what was loaded before when loading again fails. With nothing to show it follows `WitlyCreationStore.loadState`: loading, "Couldn't load your creations" with Try again, and "Nothing here yet" only after a load that worked.

### 7.8 What Witly knows (`Knows/`)

Reads and saves `/context/notes`, reads `/context/brief` and `/context/summary`, asks `/context/describe` for a draft (AGChat's `docs/witly/context-manager.md`), makes Witly forget with `/context/forget/check` and `/context/forget`, and switches it off in a chat with `/context/off` and `/context/on` ("Make Witly forget" and "Switch Witly off in a chat" in AGChat's `docs/mobile-integration.md`). The user has a page, and so has each person and group. Seam #54.

- **Everything is behind the lock.** Open a screen only with `WitlyKnowsFlowCoordinator.open(_:)` (pushes onto a stack) or `WitlyAssistant.openKnows(_:)` (from anywhere else, as a sheet). Both ask for Face ID, Touch ID or the passcode, else for the Witly PIN, else to set one. Every new screen also needs `.witlyKnowsPrivacy(lock)`, which covers it while the lock is closed and in the app switcher. A screen loads nothing before the lock is open.
- **The padlock** (`WitlyKnowsPadlock`) is that cover. `open(_:)` pushes the covered screen first and takes it away again when the user is refused, so the padlock shows while the system asks. The cover goes up without an animation, because the app switcher takes its picture at once. It stays 0.6 seconds after the lock opened, for the padlock to open too, but not with Reduce Motion.
- **The lock closes in the background.** Coming back asks again over covered screens, and closes them if that fails. Face ID makes the app inactive too, so inactive only covers.
- **`WitlyKnowsLoader` is the one place that loads this**, for the list, the pages and a group's people. It forgets everything when the lock closes. Never log, store or put in analytics a line, a name or an error from decoding. `WitlyContextService` has a URL session without a cache for the same reason. `loadBriefs` waits for each answer before building its result; keep it so (§6).
- **The backend can't list the chats it knows something about**, so the list asks for the 200 most recent ones, 10 at a time. Those that fail are left out and tried again with every load. A reload first shows what is in memory without waiting for them, so a change of the user's is there at once. The list only says it failed when it has nothing to show.
- **Topics** (`WitlyKnowsTopic`) group the backend's sections. `open` ("possibly open") is with what happened. A section this version doesn't know goes under "Other things", so no line is ever hidden. `basis: inferred` shows as a "guess".
- **Lines can miss `title` and `date`**, as notes from before those have neither. Always fall back to the text, cut to two lines in a widget. Without any dates "What's happened" shows the end of the history, which the backend writes oldest first.
- **Widgets** (`WitlyKnowsWidget.widgets`): at most three, and "In your words" is the fourth. Its place counts also when it is empty, so that writing something moves nothing else. Which ones show depends only on which topics there are, never on what is new or recent, so a page looks the same on every visit. A guess is only picked when there is nothing certain, and is marked. The line under a name is never a guess.
- **"Everything Witly knows"** shows when there are more lines than the widgets show. It opens the topics, and a topic its lines. All of them share the model of the page, so the marks for what is new stay.
- **In your words is one text** (`chat` or `about_me` note), shown and edited whole. The user's page also has their `instructions` note, "When replying for you". A chat has no such note.
- **Saving** (`WitlyKnowsEditor`, `WitlyKnowsLoader.save`): nothing is saved before Save. It compares with the note on the backend first. Rows that another device added go into the box for the user to see, and the next Save takes them along. Undo for 5 seconds. A note takes 2,000 characters.
- **Generate** puts a draft below what is in the box and never replaces what the user typed. "Try again" replaces the last draft as long as the user left it alone, and "Start blank" takes it out. A 409 means Witly knows too little, or nothing to add to what is saved. A 503 means briefs are off or the user has no Witly AI device, and a 404 that the backend has no drafts yet.
- **"Why?"** shows up to 5 messages behind a line, read on this device with `WitlyAskSourceLoader`.
- **Forget** has two ways in, both only on a person's or group's page: "Forget this" on a line (under "Why?", or by swiping it) and the red row "Forget everything from this chat", last on the page. There is no Undo. Only a line with an `id` can be forgotten on its own (`WitlyContextLine.memoryID`, read from `/context/brief` only). Lines from a brief have none, and nor do those on the user's own page.
  - `WitlyKnowsForgetModel` checks what goes, shows it (`WitlyKnowsForgetScreen`) and sends the confirmed `code`, never one the user hasn't seen. A 409 checks again and waits for another tap, a 404 loads the page again (see below for after no answer), and a 429 is retried every 2 s, 10 times at most. After any other failure "Try again" repeats the call that failed, with the same `code` for a Forget.
  - A Forget with no answer (timeout, connection lost after sending, 502, 504) may have happened. The screen says "Couldn't confirm this" / "Witly may or may not have forgotten it. Try again to make sure." with "Try again" and "Close" (not "Keep", which would promise it is still there). Every later failure says the same, offline too, until a check shows something to forget. What was loaded and every open Ask conversation go as after a Forget, without "Forgotten.". A 404 after it ends as a Forget that worked.
  - After a 204 the lines leave the page at once, also when loading again fails. `WitlyKnowsLoader.forgot` drops the chat's brief, loads the summary again, and tells `WitlyAssistant`, which **closes every open Ask Witly conversation** (the next question would send a forgotten answer back) and loads the list again. Text typed there but not sent goes with them.
  - After a whole chat the page shows the user's own words and "Nothing else here now" until it is left. It can fill again later, so never say that Witly learns only from new messages.
  - There is no linking of one person across apps in the app, so nothing asks which chat first.
- **Off per chat** is kept by the backend, for the account. `WitlyChatsOff` loads `GET /context/off` at app start and on every return to the app, and keeps the last answer (room IDs, `UserDefaults` per user) for offline. A change of the user's counts over a list that was already on its way.
  - *The switch* "Witly in this chat" (`WitlyChatSwitch`) is at the top of the panel's Settings and in the chat's info. A person's or group's page has the row "Turn Witly off in this chat" under "Nothing else here now", and "Turn on" while off.
  - *Turning off* is the check of Forget (`WitlyKnowsForgetModel` with `isTurningOff`) with its own words. Only a 409 `changed` checks again. The button is "Turn off" when nothing would be deleted, else "Turn off and delete". With no answer it may have happened, as for Forget. After a 204 it does what a Forget does, so Ask Witly conversations close. From the panel the panel closes too.
  - *Turning on* needs no check. With no answer it shows what `GET /context/off` says, and only if that fails too "Couldn't confirm this".
  - *While off* the chat has a note instead of the sparkle bar, the message menu has no "Suggest a reply" or "Make something", the chat's brief is not asked for, a group's page leaves out a person whose own chat is off, and What Witly knows lists it under "Witly is off" (only chats the inbox knows). A 409 `witly_off` (suggestions, their stream, or a draft) marks the chat off and is never shown as an error.
  - The message menu is built outside SwiftUI's observation, from `WitlyChatsOff.current`.
  - Never try the Off calls on a real account: they delete what Witly knows.
- **Saving an `about_me` or chat note makes the backend write the summary of the user again**, about a minute later. When lines were only added, the old summary stays until then. When one was removed or reworded, it is deleted at once, so Witly's lines on the user's own page are gone until then.
- **"You talk most with"** in a group is its two people with the most recent chats, as there is no count.
- **The new look** (§13) is behind `WitlyRedesign.showsKnows`, which is off: start a debug build with `WITLY_KNOWS=1`. It changes looks and words only.
  - *A screen* (`WitlyKnowsListScreen`, `…CardScreen`, `…TopicsScreen`, `…TopicScreen`, `…EditorScreen`) keeps what it does in both looks: loading, the lock's cover, the sheets and the checks before Forget and Off. It shows either today's form or a page of `View/WitlyKnowsPages.swift`. Never put one of these into a page. `…EditorScreen` shows the user's rules in today's form in both looks: their new page comes with the Board.
  - *Save and Cancel* are below the box. With the largest text they start behind the keyboard, so `WitlyKnowsWordsUITests` checks that they can be scrolled clear of it, and that dragging down closes it. It isn't among the tests CI runs on a pull request.
  - *Smaller parts* take their colours and words from `@Environment(\.witlyKnowsLook)`. Its words are the `screen_witly_knows_page_` keys, only where they differ from today's.
  - *Forget and Off:* the pages only open the checks. The check itself (`WitlyKnowsForgetScreen`) takes the new colours and buttons, and keeps today's words. When it doesn't fit, it fades above its buttons, so that nobody deletes without seeing that there is more to read. The notice when Off fails and "Why these replies?" still look like today. The last one switches the new look off for the parts it shares with the pages.
  - *With the largest text* nothing is cut: previews take the lines they need, and a subtitle has no dot between its parts but a line for each.
  - *Turning Witly off* is `.witlyChatSwitch(_:)` with `WitlyChatSwitch`, for every screen that offers it. Don't build another check. A new screen with a switch of its own sets `witlyShowsNewKnows` to true outside it.
  - *The dot* for something new is only on the way in, not on the pages. A new line still has its mark.
  - *On made-up data* (`WITLY_SCREEN=`): `knows`, `knowsEmpty`, `knowsLocked`, `knowsPerson`, `knowsGroup`, `knowsYou`, `knowsOff`, `knowsEverything`, `knowsTopic`, `knowsPeople`, `knowsWords`, `knowsForget`, `knowsForgetChat`, `knowsTurnOff`. The first ones are the real flow, so taps work. The last three have invented answers and delete nothing.
- **"Why these replies?"** (`WitlyKnowsTrace`) opens from the info icon under the replies and under an answer of Ask Witly. Its sentence is built from counts and names only what was used. It mirrors what the backend gives the model, so change both together:
  - *Replies* (`context/suggestions.py`), also in a group: the chat's note, its whole brief and the user's `instructions`. Never `about_me`, the summary or another chat.
  - *Ask Witly* (`context/ask.py`): also `about_me` and the summary, but only some sections of the brief (`askSections`). Other chats show when a reference comes from them ("From your chat with …"). It can read more chats than it refers to, and the backend doesn't say which. The icon shows only in a chat, on an answer with references that isn't from the history.
  - It loads what is known *now*. The backend doesn't keep what a reply was made from, so something changed since then shows as it is now. After a change on a page it loads again (`WitlyKnowsLoader.changeCount`), as the list does.
- **New** (`WitlyKnowsSeen`): a line is new when its `last_seen` is later than the newest one that was on the page the last time, not later than that visit: briefs are written some time after the messages. Global account data `witly.knows_seen`, `{"seen": {"<room ID>" or "you": <epoch ms>}}`, dates only. A page that was never opened is all new. A dot leads from the page through its topics to the new lines. The dot in a chat's info loads the brief outside the lock, keeps only whether there is something new, and never shows on an error.

### 7.9 Popular memes and GIFs (`Klipy/`)

`WitlyKlipyClient` asks [KLIPY](https://docs.klipy.com/) from the phone: `search`, `trending`, `shared` and `report`. **Nothing uses it yet.** The
screens to come share one per signed-in user, not one each. What KLIPY gets, and its rules: `docs/witly/gifs.md` in AGChat.

- **The key** comes from our server (`GET /klipy`), once per start and again when KLIPY refuses it (a `404`). It stays in memory. The session has no
  cache and no cookies.
- **It throws one of three `WitlyKlipyError`s:** `.unavailable` (switched off, or the key was refused and our server has no other: KLIPY isn't asked
  again until the next start, so hide everything that needs it), `.limitReached` and `.failed` (worth another try). Nothing found is an empty page.
- **Never log a KLIPY address, a search word or an error from `URLSession`:** the address holds the key and the words, and the error holds the
  address. The log says only `klipy: 200 for gifs/search`.
- **Every call has the filter our server gave.** Without one KLIPY isn't asked. `customer_id` is never sent, and advertisements are left out.
- **For the screens:** the search field says "Search KLIPY", results keep their order, and pictures load from KLIPY's own addresses, unchanged.

## 8. Bridge-ghost crypto/verification noise suppression (`Element/Witly{BridgeIdentity,EncryptionAuthenticity,VerificationState}.swift`)

Mautrix bridges (WhatsApp, Instagram and Slack today) put remote contacts in Matrix as ghost users, and route their messages through the bridge bot's own device rather than a genuine per-contact Matrix device/cross-signing identity. This is expected bridge topology, but Element X's crypto/verification UI doesn't know that and surfaces two kinds of Matrix-implementation-detail noise for it:

- **`mismatchedSender` shield** ("The sender of the event does not match the owner of the device that sent it") on every bridged message.
- **Verification badges/actions** treating a bridge ghost as if it were a normal Matrix user that should be cross-signing-verified — "verify this user" prompts, pin/verification-violation footer banners, even a potential composer send-block in `ComposerToolbarViewModel`.

`WitlyBridgeIdentity.isBridgeGhost(userID:)` / `.isBridgeBot(userID:)` / `.isBridgeIdentity(userID:)` recognise mautrix-owned Matrix IDs (ghost localpart-prefix match, `whatsapp_`, `instagram_` and `slack_` today; bot match through `WitlyPlatformIdentity.isBotLocalpart` — `<service>bot` for bridges created before per-bridge bots, `<service>bot-<8 lowercase hex>` after (`bridges.bot_localpart` in the backend), so never compare bot IDs exactly — extend `ghostLocalpartPrefixes` and `WitlyPlatformIdentity` for Messenger/Discord/Telegram) everything else reads from — no scattered `hasPrefix("@whatsapp_")` checks. `.isBridgedRoom(memberIDs:)` checks whether any room member is a recognised bridge identity, meant to be computed once per room (from the room's member list) rather than per timeline item. Two thin filters build on these:

- `EncryptionAuthenticity.witlyFiltered(senderID:)` / `EventBasedTimelineItemProtocol.witlyVisibleEncryptionAuthenticity` (ghost-only, zero-arg — used only where room context isn't cheaply available, e.g. pure text-layout sizing) and `.witlyFiltered(senderID:ownUserID:isBridgedRoom:)` / `.witlyVisibleEncryptionAuthenticity(ownUserID:isBridgedRoom:)` (the full version) — hide `mismatchedSender` for (a) bridge ghosts, and (b) the logged-in Witly user's own double-puppeted messages *inside a bridged room* (every event the bridge relays, including ones sent on the user's own behalf, is actually encrypted by the bridge bot's device — confirmed via live `/keys/query` inspection and documented mautrix behaviour: mau.fi/bridges/general/troubleshooting.html#why-are-messages-showing-up-as-encrypted-by-a-deleted-session). Condition (b) is deliberately scoped to `isBridgedRoom` — a genuine second device of the same account can never trigger `mismatchedSender`, so suppressing "sender is self" unconditionally would risk hiding a real impersonation attempt outside a bridge-managed room. Every other authenticity state is untouched, and the raw `properties.encryptionAuthenticity` is never mutated, only read through at the 3 interactive user-facing sites (`PATCHES.md` #17) — `hasStatusIcon`'s pure layout use keeps the simpler ghost-only variant.
- `UserIdentityVerificationState.witlyEffective(for:identity:)` — forces `.notVerified` for bridge ghosts across every verification-badge/violation read site; `RoomScreenViewModel`/`ComposerToolbarViewModel`'s identity-status-change handlers additionally skip bridge ghosts entirely (no footer banner, no composer block, no error log); `RoomMemberDetailsScreenModels.showVerifyIdentitySection` separately checks `isBridgeGhost` directly, since forcing `.notVerified` alone doesn't hide a prompt that's shown *for* `.notVerified` (`PATCHES.md` #18).

Normal, non-bridge Matrix users are completely unaffected by both filters — `isBridgeIdentity`/`isBridgedRoom` only match the configured bridge namespaces, so a real undecryptable message, a real verification violation, a real unverified Matrix contact, or a genuine impersonation attempt still shows Element's standard warnings exactly as before.

### 8.1 Service-room filtering (`Element/WitlyServiceRoom.swift`, `WitlyServiceRoomQuieter.swift`)

Matrix infrastructure rooms must never look like conversations: the homeserver admin room, bridge management rooms, and chats with bridge bots. `WitlyServiceRoom.classify` decides from room metadata only, never names, and fails open:

- **Portal evidence wins.** A room whose `serviceMembers` contain a same-homeserver bridge bot is a customer conversation, even if everything else is missing. mautrix puts `io.element.functional_members` in `initial_state` of every portal, so a real portal always carries it.
- **Bridge management:** created by a same-homeserver bridge bot (`mautrix bridgev2 GetManagementRoom`: `is_direct`, topic "<Platform> bridge management room", no marker), with no member other than bots and no ghost.
- **Chat with a bot:** every other member is a bridge bot and the room is not a portal (e.g. the backend's `delete-all-portals` chat created by the user).
- **Homeserver admin:** created by the Tuwunel server user (`@conduit:<server>` by default) or aliased `#admins:<server>`.
- Bots are matched by `WitlyPlatformIdentity.isBotLocalpart` (legacy `<service>bot`, per-bridge `<service>bot-<8 hex>`) on the account's own homeserver only. Messenger/Discord/Telegram are not recognised until those platforms are enabled.

`RoomSummary.serviceRoom` is set in the summary builder and the full list stays intact (SDK diff indices must stay aligned); customer lists apply `.witlyCustomerRooms` (home inbox, so also chips, platform filter and search, plus forwarding, room selection and search). An account with only service rooms shows the inbox without chats (§8.2), like one with no rooms at all. `WitlyServiceRoomQuieter`, owned by `ClientProxy` and fed by the unfiltered `staticRoomSummaryProvider` (so active filters or search never hide a room from it), mutes each service room and sends a bounded number of read receipts so they stop raising pushes, unread counts and the app badge (computed by the homeserver), without leaving or blocking them. Notification-settings screens and deep links still reach these rooms.

### 8.2 The inbox without chats (`Inbox/`)

`HomeScreenEmptyStateView` (seam #31) says what is going on with the user's apps, and leads to Connected apps. `WitlyEmptyInboxState` has the words, picks the first line that fits, and takes the state of each app from `GET /bridges` the way Connected apps does (`WitlyRecentConnections` included):

| Any app is | Title | Button |
|---|---|---|
| bringing in chats | Bringing in your chats… | |
| not set up properly (`needsAttention`) | Instagram setup didn't finish | Open Connected apps |
| disconnected | WhatsApp is disconnected | Open Connected apps |
| interrupted | WhatsApp is reconnecting… | |
| connected | No chats yet | Connect another app, if there is one left |
| unknown, or the request failed | No chats yet | Try again |
| none of these | Connect your first app | Connect an app |

- Until the first answer is in, the grey loading rows stay. Never show "Connect your first app" before that.
- It asks only while the inbox has no chats: when it appears, on return to the app, when Connected apps closes (also in Settings), and every 10 seconds while bringing in or reconnecting. A failed check keeps the last answer.
- **The last chat goes:** the homeserver (Tuwunel 1.9.1) leaves a list without rooms out of its sync answer instead of sending a count of 0, so the SDK keeps the old count, also after a restart. `RoomSummaryProvider.updateState` (seam #59) reports 0 when the rooms on the phone say there is nothing to list (`witlyHasListableRooms`). After a restart it waits for the first sync, since chats may still come with it.
- "Bringing in your chats…" can end before the first chat is on the phone. The backend only estimates it: 3 minutes after a login, then 5 minutes after the bridge last logged an import. The inbox then says that the app is connected, until the first chat arrives.

### 8.3 The inbox of the redesign (`Inbox/WitlyInbox{Screen,Row,FilterBar,Models}.swift`)

Off in every build until the bottom bar is on. A debug build can be started with `WITLY_INBOX=1` (§13). It takes the place of Element's `HomeScreen` view (seam #73) and keeps its `HomeScreenViewModel`, so opening a chat, invitations, warnings, service rooms (§8.1) and the inbox without chats (§8.2) work as before.

- **Filters:** `WitlyInboxSelection` holds the filters that are on, which all have to fit, and one app or none. It is a view on the view model's own `filtersState` and `selectedPlatforms`, so the room list still filters before it pages (`WitlyInboxFilter`). All takes every filter and the app off. The order of the chats is the room list's, newest first; favourites don't move up. The row scrolls sideways when it doesn't fit, and brings what was turned on into view. Its text stops growing at xxxLarge.
- **Apps menu:** lists the apps that have chats on the phone, from the platform index and, until that is done, from the chats in the list. An app that is connected but has no chats yet isn't in it. The button shows at most three logos, those of the apps with the newest chats, and the menu all. While an app is chosen the button is tinted and shows only that app. With many apps the list scrolls between the title and Cancel, which stay, and fades out above Cancel while there is more.
- **No chat fits:** "All read" with its joke only if Unread is the only filter and no chat has new messages at all. The filter leaves out chats that don't notify, muted or only for mentions, so `WitlyInboxNews` looks at all chats (`staticRoomSummaryProvider`): if only such chats have new messages, it says so. With another filter on too, there may be new messages elsewhere, so it says "Try another filter." Until all chats are there, "All read" isn't known to be true, so with Unread on an empty list keeps its loading look. They are there once the platform index has finished for the first time, which it does when no chat was added for a second. While the index still looks for an app's chats it says so, instead of "No chats here". The room list answers a moment after a filter changes (`witlyListUpdates`), also when the index finds more chats of the chosen app, and until then nothing is said.
- **Search:** a field at the top, only where the bottom bar has no search tab (`WitlyRedesign.hasSearchTab`). `witlySearch` sets what the view model takes for "focused", as that is when it searches. It looks through all chats, whatever filter or app is on, and those are on again afterwards. Today's inbox searches in the chosen app only, so the view model is told (`witlySearchesAllPlatforms`).
- **Scrolling:** the visible rows go to the room list, also while searching, which loads the next chats and the last messages by them. After a change that waits half a second for the new height of the list, and so it does when VoiceOver or a keyboard scrolls. When chats change places the list is moved by a point and back, which Element needs too: without it a tap can open the wrong chat.
- **Not in it yet:** requests (invitations are still rows), swipe and hold (today's menu on a chat isn't there either), notices about a stopped app or no signal, and what a search without a match says. Each is a step of its own.

## 9. What landed when

**On `witly-dev`, December 2026, not yet in `witly`:** What Witly knows (§7.8, seam #54), suggestions for one chosen message (§7, seam #52a), Your devices, the connected apps as one list, the regrouped Settings, the new look of the inbox, which apps are still bringing in chats, the later changes to creating images and videos, and Ask Witly's answers in a bubble. To see what else there is: `git log --merges origin/witly..origin/witly-dev`.

**On both branches since December 2026:** the redesigned suggestion bar and panel with undo and a used-up-credits state (§7), Ask Witly with saved past conversations and hidden references (§7.6, seam #50), images and videos with or without photos (§7.7, seams #51 and #52), and the Witly Dev app itself (§11).

**On both branches, from before that.** The following was added after the first onboarding work: the room-level "catching up" banner (`RoomScreen.swift` topBanners seam, `PATCHES.md` #12), the full Account Setup screen + flow-coordinator gating fix, the merged Connect preparing/ready screen with tutorial placeholder, the `WitlyIndeterminateBar` `TimelineView` rewrite, the `RoomSummaryProvider.swift` crash fix (`PATCHES.md` #13), the in-room suggestions feature in §7 (seams #9/#10/#11, `Suggestions/`), the Witly panel + response-style controls in §7.5 (seam #14, `Panel/`), the swappable theming system (bubble colours + room background, `PATCHES.md` #15/#16, `Brand/`), and the bridge-ghost crypto/verification noise suppression in §8 (seams #17/#18). Later work, all described in `PATCHES.md`: the Phase 1 redesign (simplified inbox, platform badges and filter, Settings information architecture, customer terminology), the Slack pilot (§4.2), logout and account deletion (§12) and deleted-account detection (§12).

## 10. P0 — fresh-install Matrix sessions

Fresh onboarding waits for the owner’s homeserver to be ready, then calls
`POST /provision/installation-sessions` using the signed-in Supabase session
and the installation secret. `WitlySessionRestorer` uses the device ID supplied
by this endpoint. It does not fall back to a shared provisioning token or a
placeholder device ID. Existing SDK sessions still use normal local restoration.

The installation secret is device-local, non-synchronizing, 32 random bytes,
scoped to the Supabase account. It is persisted to Keychain before use.
It is not a Matrix recovery code and must not be synced or logged.
The secret decides the device ID. When the crypto store of that device is gone (offline logout, reinstall),
`WitlyInstallationSessionProvisioning` replaces the secret, because bridges reject new keys under a device ID
they already know ("the bridge hasn't received the decryption keys"). It knows this from the crypto identity record
of the old device, so the secret and that record only ever go together (§12, "What stays on the phone").

There is no legacy migration. The first device's encryption recovery is described in `docs/witly-recovery-code-p1.md`. It goes on after a slow sign-up or a
restart (`Element/WitlyFirstDeviceRecovery.swift`, seam #65).

A new sign-in is a new device, which can't read older encrypted messages until it is confirmed. `WitlySavedRecoveryCode`
does that by itself with the recovery code this phone still holds for the account, or a staged passphrase that was kept
(§12). It runs on Element's page "Confirm your digital identity" (seam #63), once each time the page opens. If it fails,
the page says so and offers to try again next to the usual ways. Without a saved code the page is as in Element.
Whenever the app becomes active it looks again for a code that couldn't be read or that iCloud Keychain brought since.

Confirming signs the device first and stores the key of the message backup last. If the app is closed or goes offline in
between, the page never opens again although older messages stay locked. `WitlyUnfinishedRecovery` finishes that for as
long as a session lives: verified, but recovery incomplete.

## 11. Build / test commands (inherited from root `AGENTS.md`)

```bash
xcodegen                              # regenerate ElementX.xcodeproj from project.yml/target.yml
swift run tools ci unit-tests --skip-previews   # unit tests, without the picture tests
swift run tools ci preview-tests                # picture tests alone (--record saves new reference pictures)
```

**Witly Dev** is the same app against the dev server (`infrastructure/dev-server` in AGChat), with its own name, bundle ID and data, so it installs next to Witly. The phone has to be on Tailscale. Its settings are in `Components/Variants/WitlyDev/witly-dev.yml`, and its project isn't committed:

```bash
WITLY_TEAM_ID=<Apple team ID> xcodegen --spec witly-dev.yml && open WitlyDev.xcodeproj
```

Its icon is Dub on cream (`Components/Variants/WitlyDev/Resources/WitlyDevAppIcon.icon`). It doesn't change with the mascot or the colour. The normal app keeps its icon for now.

Xcode Cloud builds the `witly-dev` branch every night at 03:00 London time and sends it to TestFlight, as its own app next to Witly. A merge or push starts no build: to try a change sooner, start the workflow "Witly Dev Testflight" by hand in Xcode Cloud. Merge a change into `witly-dev` to try it on the dev server, and into `witly` to release it to the normal app; never merge `witly-dev` into `witly`. `ci_scripts/ci_post_clone.sh` recognises the app by its bundle ID and writes this variant over `ElementX.xcodeproj`, because Xcode Cloud only builds the project its workflow names.

Sign in with an email and password: Google and Apple sign-in are not set up in the dev Supabase project. New testers sign up in the app with an email and password; dev confirms the address by itself, so they need not be added in the dashboard.

**Accessibility identifiers** for QA (`WitlyKnowsA11yIdentifiers`, and `WitlyKnowsForgetScreen` for the check). Keep them stable.

| Where | Identifiers |
|---|---|
| Ways in | `witly-settings-knows`, `witly-chat_info-knows`, `witly-knows-info` |
| List | `witly-knows-list`, `witly-knows-off_row` |
| A page | `witly-knows-forget_chat`, `witly-knows-turn_off`, `witly-knows-turn_on` |
| Off | `witly-panel-witly_switch`, `witly-chat_info-witly_switch`, `witly-chat-off_note`, `witly-turn_on-try_again`, `witly-turn_on-close` |
| Inbox without chats (`WitlyEmptyInboxA11yIdentifiers`) | `witly-inbox-connect_app`, `witly-inbox-open_connected_apps`, `witly-inbox-connect_another_app`, `witly-inbox-try_again`; `witly-connected_apps-close` on the page it opens |
| ⋯ in a chat (`WitlyInChatA11yIdentifiers`) | `witly-chat-menu` |
| Witly in this chat | `witly-in_chat-ideas`, `-ask`, `-knows`, `-why`, `-turn_on`, `-turn_off`, and `witly-in_chat-control-<id>` for a switch, such as `…-flirt`. On Flirting without an app: `witly-flirting-connect_app` |
| You, not shown yet (`WitlyBoardA11yIdentifiers`) | `witly-board-needs`, `witly-board-find`, `witly-board-search`, `witly-board-rules_text`, `witly-board-save_rules`, and `witly-board-<setting>` for every tile and row, such as `witly-board-connectedApps` |
| The check | `witly-off-confirm`, `-keep`, `-try_again`, `-show_all`, and the same with `witly-forget-` |

Witly code has focused unit tests in `UnitTests/Sources/Witly*Tests.swift` (bridge logins, platforms and platform index, inbox, account management and deletion, scoped logout and deleted-account detection, onboarding diagnostics). They use synthetic transports only: nothing talks to a real Supabase project or bridge, so they prove the app's handling, not live behaviour. View-level coverage uses the Element X pattern: `PreviewProvider` + `TestablePreview` previews are picked up by the Sourcery build phases into `PreviewTests/Sources/GeneratedPreviewTests.swift` and `AccessibilityTests/Sources/GeneratedAccessibilityTests.swift`.

**Picture tests (`PreviewTests`) are not checked on pull requests yet.** They compare each preview with a saved picture, and here most of them fail: Element's saved pictures predate Witly's colours, Witly's own previews have no saved pictures, and many of those previews are captured while still loading. The tests stay in the repo and run on their own with the command above. To check them on pull requests again, make the previews settle, record and review the pictures, then add them to the Xcode Cloud workflow below, and remove `--skip-previews` from `.github/workflows/unit-tests.yml`.

**Unit tests run in Xcode Cloud**, in its workflow "Witly Unit Tests": every night at 02:00 London time on `witly-dev`, an hour before the TestFlight build. It also starts by itself after every push to `redesign` (§13). Nothing else starts it at a push or a pull request; only "Code style" runs by itself there.

- **Risky pull request into `witly-dev`** (sign-in and sign-out, recovery and encryption, sending messages, deleting anything, credits, or a large change): start it by hand when the pull request is ready to merge. In App Store Connect, open the Xcode Cloud workflow "Witly Unit Tests", press Start Build and choose the pull request, or ask the QA Officer or the Captain to start it. A new commit after the run is not covered by it.
- **Small change:** it can be merged after the tests that touch it have passed on a Mac. The nightly run catches the rest.

It can also be started by hand for a branch. A run takes about 18 to 23 minutes and doesn't include the picture tests. The result of a run for a pull request appears on GitHub as the check `ElementX | Witly Unit Tests | Test - iOS`. The "Tests" job on GitHub Actions, which often waits a long time for a free Mac, runs on pushes to `witly` and `develop`, or by hand: Actions → Unit Tests → Run workflow, with the branch. Do that for a pull request into `witly`, which Xcode Cloud doesn't test.

A test build uses the committed `ElementX.xcodeproj`, not the Witly Dev variant, because `WitlyConfigTests` expects the production addresses.

These tests run in Debug, but TestFlight and App Store builds are Release, where the optimiser can break code that passes here (§6). After changing how `Knows/` loads, also run `WitlyKnowsSettingsRouteTests` with `-configuration Release ENABLE_TESTABILITY=YES`.

**New Swift files must be registered in the checked-in Xcode project.** The project is generated by XcodeGen but `ElementX.xcodeproj/project.pbxproj` is committed, so after adding or moving a file run `xcodegen` and commit the `project.pbxproj` change in the same commit; otherwise another checkout fails with `Cannot find '<Type>' in scope`. SwiftFormat (`swiftformat --lint .`, run by the pre-commit hook over the whole repo) must pass, and an editor that reformats on save with a different style will rewrite files and make the hook abort — keep diffs to the intended change.

## 12. Account lifecycle (Settings → Account management)

Settings has one structure (`PATCHES.md` #38–#43, redesigned as below): Profile · Connected apps ("1 needs you" for disconnected or unfinished ones) and Account · **App**: Appearance, Notifications, Privacy and security (with Ask Witly's "Use my general area", §7.6), Your devices (`Settings/WitlyDevices*`: `GET /devices`, sign out one or all others after one confirmation page, no password step; `device_name` is the iPhone model, sent with the installation session) · **Help**: Report a problem, About Witly, Developer options (the seven-tap gesture on the version text unlocks it). Appearance opens directly (System/Light/Dark and Violet/Midnight). Account (`Settings/WitlyAccountManagementScreen*`) shows the AI credit balance (`GET /ai/credits`; exhausted, with the day there are more, no allocation and unavailable are distinct states), Log out and Delete account. The verified sign-in method and email/phone are shown read-only on the Profile screen (`WitlyProfileIdentitySection`), not here.

- **Log out.** Reuses Element's confirmation and recovery/backup safeguards (`UserSessionFlowCoordinator.runLogoutFlow`, wording "Log out of Witly?", `PATCHES.md` #44; the "Witly AI" device doesn't count as a second device and without an answer from the homeserver this one counts as the only one, `Element/WitlyOwnDevices.swift`, #64), then Matrix logout and local teardown, then `WitlyExplicitLogoutHandler` revokes **only this device's** Supabase session (`scope=local`). Only an explicit customer logout does this; token invalidation, app-lock force logout, soft logout and account deletion never contact Supabase for a revoke (details: `PATCHES.md` LOG-01). A sign-out from another device counts as the user's own request, see below. Every way of signing out also empties the cache of `URLSession.shared` (`WitlySharedCache`, seam #61), and so does the first start of an installation that hasn't done it yet.
- **Which sign-outs warn about messages.** The three Log out buttons (inbox, Settings, Account) go through `runLogoutFlow`. "Forgot PIN?" can't, as the app is locked: after its own question, `WitlyLogoutCheck` (`Element/`, seam #64) makes the same check and shows the same warning with Log out / Cancel, but only if the messages would be lost. With recovery set up it logs out without the page about the recovery key. Before the session is there, it warns. Two sign-outs don't check, on purpose: too many wrong PINs, which protects the account and leaves nothing to choose, and "Remove this device" on "Confirm your digital identity", where the device was never confirmed and holds no older messages.
- **Signed out from another device.** The homeserver ends the session. `WitlySignOutCleanup` then asks AGChat with the Witly sign-in, and only `403 device_signed_out` means that the user did it: the sign-in is ended as at a logout, and the start page says "You were signed out from another device." Any other answer, or none within 5 seconds, counts as a passing failure and keeps the sign-in.
- **What stays on the phone.** `WitlySignOutCleanup` (`Services/`, seam #62) is the one place that removes things, after every way of signing out except a soft logout, and only for the account that leaves. A new thing the app keeps for an account belongs there.

  | | Logout, or signed out from another device | Account deleted |
  |---|---|---|
  | Witly sign-in (`…witly.session`) | Goes | Goes |
  | Downloaded images and videos (`WitlyCreationFiles`) | Go, also at a soft logout | Go |
  | Installation secret and crypto identity | Go together once the homeserver has logged the device out, as its keys are gone too. After an offline logout they stay: the next sign-in needs them to log the old device out, and replaces them | Go |
  | Staged recovery passphrase, its markers and the pending warning | Go if the passphrase was never used or is the saved recovery code. Otherwise they stay, as it may be the only key to the message backup, and the next sign-in tries it | Go, also those of earlier sign-ins |
  | That a deletion was accepted (`WitlyAcceptedDeletion`) | Goes | Goes |
  | Recovery code (`…witly.recoveryCode`, syncs with iCloud Keychain) | **Stays**: the next sign-in confirms its new device with it, which opens the older messages (§10). A recovery key that the user changed or typed replaces it once it has worked (`WitlyRecoveryCodeKeeper`), and Settings shows it on any confirmed device unless it is outdated (`WitlyRecoveryCodeReveal`) | Goes, on all the user's devices |

  "Deleted" has to be certain: the deletion screen reached its end, or Supabase says `user_not_found`. A sign-in that was only rejected (`WitlyAccountPresence.gone`) counts as a passing failure. The app lock's "forgot PIN" keeps the Witly sign-in too.
- **Delete account.** Behind `WitlyAccountDeletionEnabled` (true in `target.yml` for this release candidate; off when the key is absent). One page: a warning that names what goes and what stays, then "Step 1 of 2" verify identity (the account's own sign-in method: Google/Apple/Microsoft OAuth in an ephemeral session, email or phone code, or password), then "Step 2 of 2" typing `DELETE`; the fresh credential is memory-only and `DELETE /account` is sent once with the server-issued challenge. An uncertain outcome is never retried and says so.
  - **After the server accepted it** (`deletion_pending`) the screen stays, without a way back, and asks `GET /account/deletion` every 3 s with the app's own session. Only `complete` or a refusal (401, 403, or the session is gone) is the end, because the login goes last. **Server errors, timeouts and a phone without a network say nothing**, however many there are, and neither does a 403 `device_signed_out`. A failed step, or 2 minutes since it was accepted, shows "check back later" with a Close button, and it keeps asking every 15 s while the screen is open.
  - **Opening the page asks first** (`GET /account/deletion`, a spinner meanwhile). A deletion under way, also one from another device, shows how far it is. A refusal is no proof here, so it explains the deletion as usual.
  - **After the app was closed** it goes on: `WitlyAcceptedDeletion` keeps in `UserDefaults` that the server accepted it, and when, until the sign-out. `UserSessionFlowCoordinator` then opens on the same screen over the inbox (`witlyResumeAccountDeletion`). If the server knows of no deletion (a 404 of the API itself), that is forgotten and the inbox shows.
  - **The end is a screen of its own** (`.deleted`, also after a 204). Only its button clears the Witly session and signs the device out.
  - **Meanwhile the homeserver goes away**, so `UserSessionFlowCoordinator` shows no "Server unreachable" and keeps `WitlyDeletedAccountWatcher` still (`witlyIsDeletingAccountSubject`) from sending the request until the screen is closed or the request failed.
  - **The warning says only what the server does** (AGChat's `backend/app/services/deletion.py`, `STEP_ORDER`). Update it when that list changes.
- **Account deleted elsewhere.** Deleting an account removes its homeserver too, so a still-signed-in device only sees "Server unreachable" and Matrix reports no auth error. `WitlyDeletedAccountWatcher` (seam #45) starts when the device is online but the homeserver is unreachable and asks Supabase whether the user still exists (after 3 s, then every 15 s, then every 60 s until the homeserver is back). Only `user_not_found`, or a session Supabase already rejected and the app removed, counts as gone; offline, 5xx and ambiguous 401/403 conclude nothing. It keeps still while this device deletes the account itself. When gone it clears the Witly session and sends `witlySignOut` with the reason, so the app returns to the start page through the same teardown as a confirmed deletion.

## 13. The redesign

The new look is built step by step on the branch `redesign`; pull requests go into it. Until a screen is ready, everything new is unused or behind a switch that is off. Colours, sizes and words come from the design reference in the private repo: use its words letter for letter, and don't copy its notes here. On texts, this section goes before the guide in the root of the repo.

**A new screen, from start to end**
1. Put its files in `ElementX/Sources/Witly/`, in the folder of its area, and run `xcodegen`.
2. If it is reached from an Element screen, add one small hook in Element's file, tagged `// WITLY SEAM (<name>)`, with a row in `PATCHES.md`. Use the number that your step was given, or set it right before the merge.
3. If it replaces something that today's app shows, put the hook behind a switch: `static let showsInbox = WitlyRedesign.isOn("WITLY_INBOX")` in an `extension WitlyRedesign` in a file of your own. It can only be on in a debug build.
4. Add its texts to the file of its area, see below, and run SwiftGen.
5. Add a file to `MadeUp/Screens/` so that it can be shown on made-up data, and take pictures of it in light and dark.
6. Test what it does with a server that doesn't have its part yet.

Two pull requests often meet in generated files: the project, `Untranslated*.swift` and the mocks. Never merge these by hand. Take either side and generate them again.

**What is there to build on**

| For | Use |
|---|---|
| The colour the user chose | `@Environment(\.witlyAccent)`, a `WitlyAccent`. `fill` is for fills only; text, icons and lines take `text`, and what stands on a fill takes `onFill`. |
| Other colours, corners, spaces, fonts, movements, and how long a message stays | `WitlyTokens`: `Radius`, `Space`, `Fonts`, `Motion`, `Stay`. An open chat has a few darker colours, `WitlyTokens.Chat`. With Reduce Motion, swap at once and use none of `Motion`. |
| Logo of an app | `WitlyAppLogo(platform:size:)`, white on the app's disc. |
| Main button | `WitlyMainButton(title:)` in `Common/`, or `WitlyMainButtonStyle` for another label or a button that deletes. An inactive one is grey by itself: give it `.disabled`, and no opacity or colour of your own. |
| A button that is only text | `WitlyTextButton`, in `Common/WitlyTextButton.swift`. As wide as what it stands in, or `isSmall` among text. |
| Mascot | `WitlyMascotView(.idea, size: 68)`: the one the user chose, in their colour. It is still; give **only one on a screen** `isAnimated: true`. With Reduce Motion that one is still too. On Welcome, `isOnAccent: true`. VoiceOver skips it, so say what it means in words. |
| What the user chose under Look | `WitlyLook.shared`: `mascot` and `accent`. The root of the app puts both into the environment (seam #71), so read them there, and they change at once. Only a view that Element puts into UIKit by hand, such as a message in a chat, needs `.witlyLook()` of its own. |
| Wallpaper | `WitlyWallpaper()`. In an open chat, `WitlyWallpaper(color: WitlyTokens.Chat.wall)`. |
| Moods, and how Witly sounds | `WitlyCatalogResponse.replies`, from `AGChatAPIClient.getCatalog()`: `moods` and `styleControls`. A control with `isSwitch`, such as Flirting, is drawn as a switch. Show `value(saved:)`, as a control can lose the option that was saved. The mood on a reply, `WitlySuggestion.mood`, isn't sent yet. |
| What can be made | `WitlyCreationStore.makeKinds`. Nil from an older server. |
| Making something | `WitlyCreationStore.make`, with the price on the screen as `agreedCredits` and, for a meme, `lettering`. One of Witly's ideas: `WitlyCreationService.make(ideaID:agreedCredits:)`. If the price changed nothing is made, and `WitlyCreationProblem.priceFirst` brings the new one. |
| Message field | Witly's part is `Suggestions/View/WitlyMessageFieldArea.swift`, not `RoomScreen.swift`. |
| Inbox | `Inbox/WitlyInboxScreen.swift`, §8.3. Start a debug build with `WITLY_INBOX=1`, alone or with the bar. |
| Bottom bar | `Redesign/WitlyBarView.swift`. Only Chats has something in it. Start a debug build with `WITLY_BAR=1` to see it. |
| You | `You/WitlyBoardScreen.swift`, with seam #72. Start a debug build with `WITLY_BOARD=1` to see it in place of the settings. Its rows, groups and wide buttons are in `WitlyBoardParts.swift`. |
| A list from the server | `container.readable(_:forKey:)` leaves out an entry that this build can't read, and keeps the others. |

**Texts** are in one file per area, so that two pull requests rarely meet in one file. They all end up in `UntranslatedL10n`, and a key may be in only one of them. Run SwiftGen after a change.

| File in `en.lproj/` | Keys after `screen_witly_` |
|---|---|
| `UntranslatedInbox` | `inbox`, `syncing`; new: `requests` |
| `UntranslatedChat` | `chat`, `suggestions`, `ideas` |
| `UntranslatedMake` | `create`, `creations` |
| `UntranslatedAsk` | `ask` |
| `UntranslatedKnows` | `knows`, `off` |
| `UntranslatedYou` | All of settings: `account`, `credits`, `devices`, `logout`, `platforms`, `preferences`, `privacy`, `profile`, `saved`, `security`, `settings`, `signed`; new: `look`, `hidden` |
| `UntranslatedOnboarding` | `diagnostics`, `slack`; new: `welcome`, `new_phone` |
| `Untranslated` | Element's own, and the keys without `screen_witly_` |

Plurals go into a `.stringsdict` of the same name.

**You, the Board.** A value that isn't known is left out, never guessed: no answer about an app is neither "connected" nor "stopped". `WitlyBoardModel.needs` is what shows at the top: the recovery code, then apps that stopped, then those whose setup didn't finish. With several, the row counts them and names the first two, and a sheet lists them all. The code shows only if this phone is confirmed: "Save" when there is none yet, "Enter" when there is one that this phone doesn't have. While Witly could not make sure that the code it made is saved (`WitlyRecoveryStoragePendingIndicatorStore`), the tile says "Code not confirmed" and nothing is asked for, whatever Matrix says about recovery: setting it up again could replace a key that works.

**Switch `showsBoard` on only together with the tabs, step 8 and Look** (`showsLook`). Without them the Board has no way to close it, status, the version and the taps for developer options can't be reached, and some rows open one of today's pages that doesn't have what they promise.

- **A new setting, or one that moves,** needs a case in `WitlySetting`: its title, the page it is on, and in `otherWords` what people may call it and what is on its page. `WitlyBoardCoordinator.open` says where it leads. `WitlySettingSearchTests` checks that everything from the old settings is still found.
- The search holds names of settings only: never a chat, a person, or anything Witly knows.
- **Your rules** is a page of What Witly knows (`WitlyKnowsDestination.rules`), so it is behind the same lock (§7.8). Open it with `WitlyKnowsFlowCoordinator`, never directly.

**Made-up data** is `WitlyMadeUp`: `chats`, `moods`, `replies`, `styleControls`, `ideas`, `kinds`, `creations`, and `clientProxy` for Element's screens. Put data for a new area into a file of its own, `WitlyMadeUp+<Area>.swift`. It is invented, and stays so: never put anything of a real person there. To show a screen with it, start a debug build in the simulator:

```sh
SIMCTL_CHILD_UI_TESTS_SCREEN=witlyMadeUp SIMCTL_CHILD_WITLY_SCREEN=app SIMCTL_CHILD_WITLY_BAR=1 \
  xcrun simctl launch --terminate-running-process <simulator> <bundle ID>
```

- `app` is the whole app on the made-up chats, `chat` and `settings` the same with one of them open, `parts` the colours, mascot, moods and kinds, `look` the Look page, `mascots` every state of every mascot.
- `board`, `boardEnd` (scrolled down, for the largest text), `boardNeeds` and `boardNeedsMore` (two and three things need the user), `boardNeedsSheet` and `boardNeedsMoreSheet`, `boardNotConfirmed` (the recovery code may not be saved), `credits`, `find`, `findResults`, `findNothing`, `rules` and `rulesEmpty` are You.
- `inbox` is the new inbox by itself, `inbox_apps` with the apps menu open, `inbox_many_apps` that menu with twelve apps, `inbox_groups`, `inbox_favourites`, `inbox_all_read` and `inbox_only_muted` with filters on, `inbox_unread_loading` with Unread on before all chats are there, `inbox_many_chats` with 1,000 chats.
- For a new screen, add a file to `MadeUp/Screens/` with a subclass of `WitlyMadeUpScreen` that has a `name` and a `view`, or of `WitlyMadeUpAppScreen` with a `route` into the app. It is found by itself: there is no list to add it to.
- Ask Witly, Make and What Witly knows are the app's own in `app`, `chat` and `settings`, on `WitlyMadeUp.assistantAnswers`. To open one of them at once, give a subclass of `WitlyMadeUpAppScreen` an `assistantAction`, such as `.showConversation(.inbox)` or `.showKnows(.list)`. Forgetting something and switching Witly off in a chat have no answers yet. Forget even looks as if it worked, because the app takes a 404 for "already gone", so don't take a picture of it before your screen has answers for it.
- Leave `WitlyMadeUpAppScreen.swift` alone, as several steps build on it: put your screen and its answers, merged with `super.answers`, into a file of your own. **One exception:** if you change the `init` of `WitlyAssistant`, or `WitlyAssistantAction`, repair that file in the same pull request, or no debug build compiles.
- **It never uses the account that the simulator is signed in with,** as the pictures are public. `WitlySession()` holds `WitlyMadeUp.account`, and `WitlyMadeUpServer` answers every request through `URLSession.witly`. Keep both: use no other `URLSession` for Witly's services, and make a `KeychainWitlySessionPersistence` nowhere else. What has no answer is a 404. Add one in `answers` of your screen, such as `"POST /create": .init(json, status: 409)`.
- Movements work, except `Animation.elementDefault`, which Element turns off in its UI test mode.
- Light or dark: `xcrun simctl ui <simulator> appearance dark`.
- Another mascot or colour, on every screen: `SIMCTL_CHILD_WITLY_MASCOT=mochi1` (`dubB`, `bloom`, `dub1`, `mochi1`) and `SIMCTL_CHILD_WITLY_COLOUR=blue` (`coral`, `violet`, `blue`, `mint`).
- In a simulator the same names also work as launch arguments (`UI_TESTS_SCREEN=witlyMadeUp WITLY_SCREEN=chat`), for one that takes no environment. They count only when `UI_TESTS_SCREEN=witlyMadeUp` is among them, so they can't change the app of somebody who is signed in. To read a switch, use `WitlyRedesign.isOn` or, inside `#if DEBUG`, `ProcessInfo.witlySetting`. The second doesn't exist in a release build, so a use of it outside breaks that build.
- A preview that uses this data must not be a `TestablePreview`: the generated list of those is in release builds too, and this data isn't.

**Pictures without a Mac.** A cloud simulator can take them, in light and dark:

1. Give the screen a file in `MadeUp/Screens/`, and push your branch. Only pushed code of this public repository is built there.
2. In a checkout of the private repo, run `scripts/cloud-pictures.py <your branch> <screen>=<a text on it> …`, for example `parts=ink chat=Message`. `app+bar=…` shows the bottom bar. A picture is taken once the text is there, so choose one that only this screen has.
3. Look at every picture before you put it in a pull request. The guide `docs/qa/cloud-pictures.md` there says what it costs and what it can't do, such as a signed-in app, Face ID or a push.

**The Look page** (`Settings/WitlyLookScreen*`) has the mascot, the colour, and light or dark. Start a debug build with `WITLY_LOOK=1` and it opens from today's Appearance row; without that the row opens today's page. The mascot is kept in `UserDefaults` under `witly.mascot`, and the colour where today's theme is, `witly.theme.id`: someone who chose Violet keeps it, Midnight becomes mint, and coral is for everyone else. **Only the redesign's screens take these colours so far.** The others follow `WitlyThemeStore` until the four colours come in; it doesn't know the names of three of them and shows Violet for those.

**The drawings of the mascots** are in `Brand/WitlyMascotDrawing.swift`, with the numbers of the design reference, and their movements in `Brand/WitlyMascotMovement.swift`. The four share one set of faces. A new state needs a face there; a new mascot needs an outline, a shine, the height of its face, and how it breathes and jumps.

**Tests:** Xcode Cloud runs "Witly Unit Tests" by itself after every push to `redesign`, so don't start it by hand for that branch. Before that, run the tests on your Mac (§11).

### 13.1 Witly in this chat (`InChat/`)

One page per chat, which replaces the Settings tab of the panel, and "Flirting", which lists the chats and leads to it. Seam #74, off until `WitlyRedesign.showsWitlyInChat` is on (`WITLY_IN_CHAT=1`). Then ⋯ in a chat's top bar offers Chat info, Witly in this chat, Photos and files, and Ask about this chat.

- **Open it** with `WitlyInChatFlowCoordinator`: `openChat(roomID:)` or `openFlirting(chats:)`, which asks again for the chats while there are none, on any navigation stack. Keep the coordinator while they are open. What Witly knows and "Why these replies?" open through `WitlyKnowsFlowCoordinator`, so behind the lock.
- **The switches are those that the server lists** (`WitlyStyleControl.isSwitch`), with its names. With none, or from an older server, the page has no group for them and no spinner. The last list stays while the app runs.
- **A switch belongs to one chat.** Only `on` and `off` in the room's own values count. `global`, and `low`, `medium` or `high` from before, show as the default and aren't sent. They stay saved, for older versions of the app.
- **A switch that couldn't be saved goes back** and the page says so.
- **Off and on** are `WitlyChatSwitch` and `WitlyKnowsForgetModel` (§7.8), and the check before Off is the same sheet as everywhere (`.witlyChatSwitch`), here always in the new look. While Witly is off, the switches, "Show reply ideas" and "Ask about this chat" are gone, and so is the dot at What Witly knows.
- **Flirting without chats** (`WitlyFlirtingModel`) says whether an app has to be connected first, from `GET /bridges` as the inbox without chats does (§8.2). "Connect an app" opens Connected apps through `WitlyAssistant.actions`, which does nothing over another sheet.
- **"Show reply ideas"** goes back to the chat and only asks for replies if there are none, as they cost credits.
- **Pictures:** `in-chat`, `in-chat-flirting`, `in-chat-off`, `in-chat-no-switches`, `in-chat-turn-off` (with the check), `flirting`, `flirting-no-app`, `flirting-no-chats`, `chat-menu`, and `chat` with `SIMCTL_CHILD_WITLY_IN_CHAT=1` for ⋯. `SIMCTL_CHILD_WITLY_END=1` scrolls them to their end and `SIMCTL_CHILD_WITLY_MIDDLE=1` to the middle, for the largest text.
