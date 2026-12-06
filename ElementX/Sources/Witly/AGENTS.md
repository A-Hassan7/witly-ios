# Witly Module — Agent Guide (iOS)

> **Status:** Active — describes the current `ElementX/Sources/Witly/` module on branch `witly`. **This file does not replace the repo root [`AGENTS.md`](../../../AGENTS.md)** (Element X's own upstream conventions: SwiftLint/SwiftFormat, `AppHooks`, Sourcery/SwiftGen, PR rules, localisation) — that file is untouched and still governs all non-Witly code, and its rules (comment style, member ordering, logging discipline, string localisation) apply to Witly code too unless noted otherwise below.
> **Scope:** `ElementX/Sources/Witly/**` (the additive Witly module) and the small set of Element-core seams that mount it (documented in `PATCHES.md`, root of this repo). Does not attempt to re-document Element X itself.
> **Owner / responsible area:** Witly product frontend (iOS).
> **Last verified date:** 2026-09-28
> **Last verified commit:** branch `witly`, HEAD — the work described in §9 (Account Setup screen, merged Connect preparing/ready flow, `WitlyIndeterminateBar` rewrite, `RoomSummaryProvider` crash fix, in-room suggestions §7) has since been committed; this document describes the code as it currently exists on disk.
> **Source documents and paths:** Verified directly by listing and reading every file under `ElementX/Sources/Witly/**`, `PATCHES.md` in full, the root `AGENTS.md`, and cross-referenced with `docs/witly/ios-implementation-plan.md` and `docs/witly/parity-ledger.md` in the parent AGChat repo.
> **Documents this supersedes:** None — this is the first Witly-module-scoped doc. `PATCHES.md` remains authoritative for the exact seam table; this file summarizes and adds module-tree/flow orientation `PATCHES.md` doesn't cover in narrative form.

---

## 1. What this module is

Witly iOS is a fork of [element-hq/element-x-ios](https://github.com/element-hq/element-x-ios), built the same way as the web fork: an **additive, thin-seams layer**. The large majority of Witly code is new files under `ElementX/Sources/Witly/`; Element's own source is touched at a small, documented set of seams (currently 10, see `PATCHES.md`), each preferring the app's own `AppHooks` fork-extension point over a raw core edit where possible.

Remotes: `origin` → `A-Hassan7/witly-ios` · `upstream` → `element-hq/element-x-ios`. Branch `develop` mirrors `upstream/develop`; branch `witly` (branched from stable tag `release/26.09.1`) holds all Witly code — **never commit Witly code to `develop`**.

## 2. Read `PATCHES.md` first

`PATCHES.md` (repo root) is the single source of truth for the exact seam table (10 rows as of this writing — Xcode 27/Swift 6.4 compatibility fixes, the `AppHooks` registration wiring, the onboarding-flow routing seam, the `MXLog.failure`→`.error` crash fix for unverifiable DM recipients, and the two seams mounting the in-room suggestion bar), the `AppHooks` table (which Witly types implement which hook), the "new additive modules" table, and the fork-configuration notes (bundle IDs, entitlements removed, URL scheme). This file adds module-tree and flow-level orientation; treat `PATCHES.md` as authoritative when the two disagree.

## 3. Module tree (`ElementX/Sources/Witly/`)

| Folder | Purpose | Key files |
|---|---|---|
| `Brand/` | `WitlyColorScheme` (swappable theme value type: accent/gradient, bubble colours, room background — `.violet` default + `.midnight` alt, ported 1:1 from web's `--witly-*` tokens where applicable) + `WitlyThemeStore` (runtime theme switching/persistence) + `WitlyRoomBackground` (solid/gradient/procedural-pattern timeline background) + `WitlyCompoundHook` (the `CompoundHookProtocol` implementation that overrides Compound's action/accent/gradient/bubble tokens). |
| `Config/` | `WitlyConfig.swift` — backend base URL + Supabase URL/anon key, read from Info.plist with dev fallbacks (`apiBase = https://api.agchat.uk`). |
| `Element/` | `WitlyAppHooks.swift` (`install(into:)` — the one call site seam #1 invokes), `WitlySessionRestorer.swift` (restores an AGChat-provisioned Matrix session into the Rust SDK via public `ClientFactory`/`UserSessionStore` APIs — no core edit), `WitlyCryptoIdentityStore.swift` (persists the local crypto identity/passphrase in Keychain keyed by device ID, so repeated onboarding runs for the same backend-issued device ID reuse the same Olm/crypto material instead of generating fresh keys each time — see §6 for why this matters), `WitlyInstallationCredentialStore.swift` (device-local, non-synchronizing installation secret scoped to the Supabase account; see §10). |
| `Services/` | `SupabaseAuthService.swift` + `SupabaseOAuthPresenter.swift` (Google OAuth via `ASWebAuthenticationSession`, email/phone OTP), `WitlySession.swift`, `AGChatAPIClient.swift` (typed control-plane client: provisioning, bridge CRUD/status, bridge login-flow steps; custom `Self.jsonDecoder` handles Python's naive-UTC timestamps that lack a timezone suffix), `WitlyProvisioning.swift` (homeserver provisioning poll), `WitlyBridgeConnectController.swift` (`ensureBridgeReady` — deploys/polls a bridge, deletes-and-recreates if found already `ERROR`), `WitlyLog.swift`. |
| `Onboarding/` | `WitlyOnboardingFlowCoordinator.swift` (drives intro → auth → account-setup (if provisioning not yet ready) → connect → session restore; the flow launched by seam #7). Sub-flows: `Intro/` (value-prop + video placeholder, single screen — not a carousel), `Auth/` (Google/email/phone via Supabase), `AccountSetup/` (provisioning-wait screen — rotating emoji + witty line + indeterminate progress bar, shown only while `POST /provision`/`GET /provision/status` is still `PROVISIONING`), `Connect/` (WhatsApp bridge pairing: platform picker → preparing/ready (single merged screen, user stays on the tutorial view until they tap Continue) → phone entry (country-code picker) → pairing code → connected). |
| `Common/` | `WitlyIndeterminateBar.swift` (progress bar driven by `SwiftUI.TimelineView(.animation)` — see §6 for why it isn't a `repeatForever` animation), `WitlySyncingBanner.swift` (neutral "catching up on older messages…" banner, mounted via the `RoomScreen.swift` seam). |
| `Suggestions/` | In-room AI suggestions (P4-equivalent — see §7): `WitlyRoomTimelineWatcher` (read-only timeline observation + Smart-timing burst debounce), `WitlySuggestionsService` (generation orchestration over `AGChatAPIClient.postSuggestions` + `WitlyAIStreamClient`), `WitlyRoomSuggestionsViewModel` (per-room `ObservableObject` state — also owns the Witly panel's presentation flag and style-controls metadata, see §7.5), `WitlySuggestionModels.swift` (shared types), `View/{WitlySuggestionsBarView,WitlySuggestionsBarContainer}.swift` (the compact bar mounted above the composer; the container also presents the panel sheet). `Services/WitlyAIStreamClient.swift` (SSE reader for `GET /ai/stream/{stream_key}`) lives alongside the other networking types. |
| `Panel/` | The Witly bottom sheet (§7.5): `WitlyPanelTab.swift` + `WitlyPanelView.swift` (tab shell: Suggestions · Ask AI · Wits · Settings; Ask AI/Wits are `WitlyPanelPlaceholderView` shells), `Suggestions/WitlyPanelSuggestionsView.swift` (full suggestion list + regenerate + custom-intent field), `Settings/WitlyStyleControlsView.swift` + `WitlyStyleControlsStore.swift` (response-style controls: Boldness/Flirt/Bluntness/Dryness, global default + per-room override via Matrix account data). |

## 4. Onboarding flow, in order

```
Intro (single screen, video placeholder)
  → Auth (Google OAuth / email OTP / phone OTP via Supabase)
  → [Account Setup screen, shown only if provisioning is still in flight]
  → Connect (WhatsApp): picker → preparing/ready → phone → pairing code → connected
     — skipped entirely on re-login if `GET /bridges/whatsapp/status` already reports
       `login_status == CONNECTED` (see `hasConnectedBridge()`)
  → WitlySessionRestorer hands the Matrix session to Element's own session flow
```

`isProvisioningLikelyReady()` in `WitlyOnboardingFlowCoordinator` gates whether the Account Setup screen is shown at all — it is skipped entirely if provisioning finishes fast enough. **Do not reintroduce a `withTaskGroup` race here**: an earlier version raced a 300ms sleep against `await provisioningTask.value` inside `withTaskGroup`, but `withTaskGroup` blocks until ALL child tasks finish (an `await task.value` child has no cancellation checkpoint), so the race silently blocked for the full real provisioning duration instead of returning after 300ms. The current implementation uses a plain `isProvisioningComplete` flag set via `defer` inside the provisioning `Task`, checked after a bare `Task.sleep`.

`hasConnectedBridge()` (same file) makes re-login skip the connect step too: re-provisioning returns the user's *existing* homeserver and any bridge they already connected is left untouched server-side, so re-showing the platform picker after a sign-out/sign-in would make them redo setup for no reason. Checked before the account-setup/connect branch above (not inside `WitlyOnboardingConnectCoordinator`) so a positive result skips presenting that flow at all. Any failure (404 for a first-time user, network error, bridge mid-login) is treated as "not connected" and falls through to the normal connect step — this can only skip a redundant setup, never mask a real failure.

## 5. Web/iOS parity status (verified against `docs/witly/parity-ledger.md`)

**iOS is materially behind web, but the gap narrowed with the in-room suggestions feature (§7).** As of this writing, iOS has the onboarding flow (intro/auth/connect), the crash/hang fixes below, and a first-cut in-room suggestion bar (single `suggestions/mix` source — no Wit mix/Wildcard/custom Wits fan-out). Web additionally has: the multi-source suggestion engine (per-Wit + Wildcard, `suggestions/`), the tabbed Witly panel (`panel/`), Ask AI (`ask/`), the Wit Library (`wits/`), and the account-settings tab (`account/`) — **none of the panel/Ask AI/Wit Library/account surfaces exist yet in `ElementX/Sources/Witly/`**. `docs/witly/parity-ledger.md`'s iOS/Android columns still read "⬜ not started" across the board (design tokens, terminology, flows, and §5's suggestion-triggering-policy table) — this is stale relative to both the onboarding work and this suggestions work; reconcile the ledger before trusting it for iOS status.

## 6. Fixes worth knowing before touching adjacent code

- **Crypto identity reuse (`WitlyCryptoIdentityStore`):** the backend hands out the *same* Matrix device ID on every re-provision of the same user (sign-out doesn't invalidate it server-side). Generating a fresh local `SessionDirectories()`/crypto identity on every onboarding run desyncs client and server crypto state, producing "Our own device might have been deleted" SDK warnings and an app hang on entering a room. Fixed by persisting the crypto identity + passphrase in Keychain keyed by device ID and reusing it.
- **`RoomScreenViewModel.updateVerificationBadge()` (seam #8):** bridge-puppet users (e.g. WhatsApp ghosts) legitimately have no cross-signing identity — the code already falls back to `.notVerified`, but the old `MXLog.failure(...)` call traps via `assertionFailure` in DEBUG builds outside a debugger. Downgraded to `.error`. **Extended (seams #17/#18, implemented):** the same crash-risk `MXLog.failure` also existed, unaddressed, in `ThreadTimelineScreenViewModel.updateVerificationBadge()` — fixed there too. Plus a full suppression pass for bridge-ghost crypto/verification noise — see §8 below.
- **`RoomSummaryProvider.buildDiff` — `.remove(index)` bounds check (`PATCHES.md` #13):** a genuine, reproducible `EXC_BREAKPOINT` crash — a burst of rapid room-list diffs (e.g. right after connecting a bridge) can desync the SDK's reported remove-index from the local `rooms` snapshot. Fixed with a `rooms.indices.contains(Int(index))` guard before the subscript access.
- **`WitlyIndeterminateBar`:** a `repeatForever` SwiftUI animation driven by `@State` is silently interrupted whenever any sibling view in the same hierarchy re-renders (here, a parent's rotating text every 4s) — it stops after one cycle. Fixed by computing the bar's offset as a pure function of wall-clock time via `SwiftUI.TimelineView(.animation)` (must be fully qualified — Element X has its own unrelated `TimelineView` type for the chat timeline).

## 7. In-room AI suggestions (`Suggestions/`)

Seams #9/#10 in `PATCHES.md` mount a compact suggestion bar between the timeline and Element's own composer (`RoomScreen.swift`'s bottom `safeAreaInset`). Split by concern, per the task spec this was built against:

- **Room/timeline observation** — `WitlyRoomTimelineWatcher` consumes the *existing* `TimelineControllerProtocol` already passed to `RoomScreenCoordinator` (the same one `TimelineViewModel` uses) rather than touching the raw Rust SDK or Element's `RoomTimelineItemFactory` — no new coupling to `matrix-rust-sdk` was needed. It tracks new items by `TimelineItemIdentifier` plus a newest-seen-timestamp watermark (so a backward pagination loading *older* history — unseen IDs, but older timestamps — is never misread as new activity) to detect genuinely new inbound vs. own messages, debounces (5s) with a 30s cooldown, and never looks at composer/typing state (typing must never suppress generation — see `docs/witly/product-spec.md` §7.2 / `DRIVE-C3`, and the stale `docs/witly/architecture.md` "suppress-on-typing" line this task corrected).
- **Generation + streaming** — `WitlySuggestionsService` calls `AGChatAPIClient.postSuggestions(feature: "suggestions/mix", ...)` (the backend's zero-config default-mix handler — no Wit selection required, matching `DRIVE-C2`) then reads `WitlyAIStreamClient.stream(streamKey:)`, a minimal `URLSession.bytes(for:)`-based SSE parser for `GET /ai/stream/{stream_key}` (intentionally unauthenticated — the `stream_key` UUID is the capability token, see `docs/project/BACKEND_CONTEXT.md` §7.1).
- **Per-room state** — `WitlyRoomSuggestionsViewModel` (one instance per `RoomScreenCoordinator`, torn down with it) orchestrates both of the above into `idle → generating → streaming → ready` (or `error`), and is the *only* place a generation is cancelled/invalidated (on a new inbound message) or retried (regenerate).
- **UI** — `View/WitlySuggestionsBarView.swift` is a pure, state-in/callbacks-out view (5 `PreviewProvider`/`TestablePreview` states: idle/generating/streaming/ready/error — see §10) with no networking or timeline dependency; `WitlySuggestionsBarContainer` is the thin `@ObservedObject` binding so `RoomScreen.swift`'s own diff stays a single mount line.
- **Composer insertion** — reuses `RoomScreenCoordinator.shareText(_:)` verbatim (already sets mode `.default`, replaces the composer's text, and focuses it) rather than adding a new composer-write seam — tapping a suggestion is functionally identical to the existing share-extension hand-off.
- **Layout:** Element's "not encrypted" composer notice is anchored to `ComposerToolbar`'s own top safe-area inset, so it always renders directly above the composer — which put it *between* the carousel and the composer once the carousel was mounted above it. Moved to `RoomScreen.swift` (seam #11 in `PATCHES.md`), rendered above the carousel instead, so the carousel stays adjacent to the composer either way.
- **Deliberately v1-scoped:** single suggestion source (no wit-mix/Wildcard fan-out — iOS has no wit-mix storage yet, see §5), no credits UI beyond a generic 402 message, no background/multi-room generation. The ✨ button now opens the real Witly panel (§7.5) rather than a placeholder toast; its Ask AI and Wits tabs are shells (out of scope this pass), not dead ends — see `WitlyPanelPlaceholderView`.

### 7.5 The Witly panel (`Panel/`)

The ✨ button presents `WitlyPanelView` as a plain SwiftUI `.sheet` (`.presentationDetents([.medium, .large])`), attached in `WitlySuggestionsBarContainer` and driven by `WitlyRoomSuggestionsViewModel.isPanelPresented` — no `RoomFlowCoordinator`/state-machine changes were needed (contrast with Element's own screens, which route sheet presentation through `RoomFlowCoordinator`'s state machine; the panel is entirely Witly-owned SwiftUI state instead, a deliberately simpler pattern for a self-contained additive surface). Four tabs (product-spec §7.3):

- **Suggestions** (`WitlyPanelSuggestionsView`) — the same `WitlyRoomSuggestionsViewModel.state` the carousel renders, plus a free-form "what do you want to say" field. Submitting it calls `generate(customIntent:)`, which sends the text as the *existing* `draft_text` variable (the Me + Wittier prompt already treats that as "additional evidence of what I intend to say" — no backend change needed). Tapping a suggestion inserts it into the composer and dismisses the sheet.
- **Ask AI**, **Wits** — `WitlyPanelPlaceholderView` shells (icon + "coming soon" copy). Not wired to any backend handler yet.
- **Settings** (`WitlyStyleControlsView`) — renders **response-style controls** (Boldness/Flirt/Bluntness/Dryness) entirely from backend metadata (`GET /ai/catalog`'s active `suggestions/me_wittier` prompt's `style_controls` — id/name/description/default/options only; the prompt-injection text behind each option is never sent to the client, see `backend/app/ai/style_controls.py`). A single "Custom for this chat" toggle switches every control between editing the **global default** and a **per-room override**; turning it off calls `resetRoomStyleOverrides()`, restoring "Me + Wittier by default, tuned for this person when the user wants it."
- **Persistence** (`WitlyStyleControlsStore`) — one combined Matrix account data event, `witly.style_controls` (`{global: {...}, rooms: {roomId: {...}}}`), mirroring the web client's `witly.room_settings` shape (global default + per-room override in one event, not per-room account data) so it's consistent with the established Witly account-data convention even though this is iOS's first use of it. Reads/writes go through `ClientProxyProtocol`'s new `witlyAccountDataEvent`/`setWitlyAccountDataEvent` (`PATCHES.md` seam #14) — no live cross-device observation yet (`Client.observeAccountDataEvent` only supports well-known Matrix event types, not custom `witly.*` ones), just read-once-per-panel-open + write-on-change.
- **Generation wiring** — every `suggestions/me_wittier` request (both the automatic carousel and the panel) now includes the room's *effective* style-control selections (`WitlyRoomSuggestionsViewModel`'s `generate(customIntent:)` merges `styleControlsStore.effectiveValues(forRoom:)` into the request) as a top-level `style_controls: {control_id: option_id}` field on `POST /suggestions` — stable identifiers only, never prompt text; the backend resolves them against the loaded prompt's own schema.

## 8. Bridge-ghost crypto/verification noise suppression (`Element/Witly{BridgeIdentity,EncryptionAuthenticity,VerificationState}.swift`)

Mautrix bridges (WhatsApp today) put remote contacts in Matrix as ghost users, and route their messages through the bridge bot's own device rather than a genuine per-contact Matrix device/cross-signing identity. This is expected bridge topology, but Element X's crypto/verification UI doesn't know that and surfaces two kinds of Matrix-implementation-detail noise for it:

- **`mismatchedSender` shield** ("The sender of the event does not match the owner of the device that sent it") on every bridged message.
- **Verification badges/actions** treating a bridge ghost as if it were a normal Matrix user that should be cross-signing-verified — "verify this user" prompts, pin/verification-violation footer banners, even a potential composer send-block in `ComposerToolbarViewModel`.

`WitlyBridgeIdentity.isBridgeGhost(userID:)` / `.isBridgeBot(userID:)` / `.isBridgeIdentity(userID:)` recognise mautrix-owned Matrix IDs (ghost localpart-prefix match, `whatsapp_` today; bot exact-localpart match, `whatsappbot` today — extend `ghostLocalpartPrefixes`/`botLocalparts` for Meta/Instagram/Telegram) everything else reads from — no scattered `hasPrefix("@whatsapp_")` checks. `.isBridgedRoom(memberIDs:)` checks whether any room member is a recognised bridge identity, meant to be computed once per room (from the room's member list) rather than per timeline item. Two thin filters build on these:

- `EncryptionAuthenticity.witlyFiltered(senderID:)` / `EventBasedTimelineItemProtocol.witlyVisibleEncryptionAuthenticity` (ghost-only, zero-arg — used only where room context isn't cheaply available, e.g. pure text-layout sizing) and `.witlyFiltered(senderID:ownUserID:isBridgedRoom:)` / `.witlyVisibleEncryptionAuthenticity(ownUserID:isBridgedRoom:)` (the full version) — hide `mismatchedSender` for (a) bridge ghosts, and (b) the logged-in Witly user's own double-puppeted messages *inside a bridged room* (every event the bridge relays, including ones sent on the user's own behalf, is actually encrypted by the bridge bot's device — confirmed via live `/keys/query` inspection and documented mautrix behaviour: mau.fi/bridges/general/troubleshooting.html#why-are-messages-showing-up-as-encrypted-by-a-deleted-session). Condition (b) is deliberately scoped to `isBridgedRoom` — a genuine second device of the same account can never trigger `mismatchedSender`, so suppressing "sender is self" unconditionally would risk hiding a real impersonation attempt outside a bridge-managed room. Every other authenticity state is untouched, and the raw `properties.encryptionAuthenticity` is never mutated, only read through at the 3 interactive user-facing sites (`PATCHES.md` #17) — `hasStatusIcon`'s pure layout use keeps the simpler ghost-only variant.
- `UserIdentityVerificationState.witlyEffective(for:identity:)` — forces `.notVerified` for bridge ghosts across every verification-badge/violation read site; `RoomScreenViewModel`/`ComposerToolbarViewModel`'s identity-status-change handlers additionally skip bridge ghosts entirely (no footer banner, no composer block, no error log); `RoomMemberDetailsScreenModels.showVerifyIdentitySection` separately checks `isBridgeGhost` directly, since forcing `.notVerified` alone doesn't hide a prompt that's shown *for* `.notVerified` (`PATCHES.md` #18).

Normal, non-bridge Matrix users are completely unaffected by both filters — `isBridgeIdentity`/`isBridgedRoom` only match the configured bridge namespaces, so a real undecryptable message, a real verification violation, a real unverified Matrix contact, or a genuine impersonation attempt still shows Element's standard warnings exactly as before.

## 9. Recently landed work

The following has been committed on `witly` since the fork's earlier state: the room-level "catching up" banner (`RoomScreen.swift` topBanners seam, `PATCHES.md` #12), the full Account Setup screen + flow-coordinator gating fix, the merged Connect preparing/ready screen with tutorial placeholder, the `WitlyIndeterminateBar` `TimelineView` rewrite, the `RoomSummaryProvider.swift` crash fix (`PATCHES.md` #13), the in-room suggestions feature in §7 (seams #9/#10/#11, `Suggestions/`), the Witly panel + response-style controls in §7.5 (seam #14, `Panel/`), the swappable theming system (bubble colours + room background, `PATCHES.md` #15/#16, `Brand/`), and the bridge-ghost crypto/verification noise suppression in §8 (seams #17/#18).

## 10. P0 — fresh-install Matrix sessions

Fresh onboarding waits for the owner’s homeserver to be ready, then calls
`POST /provision/installation-sessions` using the signed-in Supabase session
and the installation secret. `WitlySessionRestorer` uses the device ID supplied
by this endpoint. It does not fall back to a shared provisioning token or a
placeholder device ID. Existing SDK sessions still use normal local restoration.

The installation secret is device-local, non-synchronizing, 32 random bytes,
scoped to the Supabase account. It is persisted to Keychain before use.
It is not a Matrix recovery code and must not be synced or logged.

No legacy migration, automatic cross-signing, or iCloud recovery is included.
These local changes are not rollout-ready: verify an Xcode build and a
two-device fresh-account install against a disposable backend before shipping.

## 11. Build / test commands (inherited from root `AGENTS.md`)

```bash
xcodegen                              # regenerate ElementX.xcodeproj from project.yml/target.yml
swift run tools ci unit-tests         # unit tests
```

Most Witly code is still not covered by `{Unit|UI|A11y}Tests` — the exception is `WitlySuggestionsBarView`, whose `PreviewProvider`/`TestablePreview` conformance (idle/generating/streaming/ready/error) is picked up automatically by the Sourcery build phases into `PreviewTests/Sources/GeneratedPreviewTests.swift` (snapshot) and `AccessibilityTests/Sources/GeneratedAccessibilityTests.swift` (`testWitlySuggestionsBarView`) — this is the established Element X pattern for view-level coverage without a dedicated test target; verified by a full `xcodebuild` after adding the previews.
