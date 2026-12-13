# Witly fork — PATCHES

This is a **fork of [element-hq/element-x-ios](https://github.com/element-hq/element-x-ios)**. Witly is built
as an **additive, thin-seams layer** on top of Element X (see `docs/witly/ios-implementation-plan.md` in the
parent AGChat repo).

**The rule:** the large majority of Witly lives in **new files** under `ElementX/Sources/Witly/`. Element's own
source is touched **only** at the small, documented set of seams listed below — each just enough to mount a
Witly surface, and each preferring the app's official extension point (`AppHooks`) over a raw core edit. This
file is the single source of truth for those seams, so they can be **re-applied after every upstream merge**.

## Branch model

| Branch | Role |
|---|---|
| `develop` | Mirror of `upstream/develop` (element-hq/element-x-ios) at fork time. **Never** commit Witly code here. |
| `witly` | Our working branch, branched from the stable tag `release/26.09.1`. All Witly code + the seams below live here. |

Remotes: `origin` → `A-Hassan7/witly-ios` · `upstream` → `element-hq/element-x-ios`.

## Upstream-merge workflow

```bash
# from client/witly-ios
git fetch upstream
git checkout develop && git merge --ff-only upstream/develop   # keep mirror in sync (optional)
git checkout witly && git merge upstream/develop               # or merge a newer upstream release tag
# re-check each seam below still applies (esp. AppHooks signatures); regenerate with `xcodegen`; build
```

## AppHooks (the preferred attach point — no core edit)

`ElementX/Sources/AppHooks/AppHooks.swift` is Element's own fork-extension seam: a set of `@AppHook`
properties, each swappable via a generated `register<Name>(_:)` method, called from `AppHooks().setUp()` in
`AppCoordinator.init`. Witly registers its own hook implementations there — **this is not a "seam" in the
table below because it requires no core edit**, just a call into an API Element already ships for this exact
purpose.

| Hook | Witly implementation | Purpose |
|---|---|---|
| `compoundHook` | `WitlyCompoundHook` | Overrides Compound accent/action/gradient/bubble colour tokens with the active Witly theme (`WitlyThemeStore`, swappable at runtime — see seam #15 and the Brand palette row below). |
| `appSettingsHook` | `WitlyAppSettingsHook` | `AppSettings.override(...)`: brand chrome off, Witly URLs, backend hosts. |
| `clientFactoryHook` | `WitlyClientFactoryHook` | Builds/restores the Matrix `Session` from AGChat-provisioned credentials. |

## Seams (Element X core files we modify)

> Keep this table exhaustive. Each row: the file, what we changed, and why. Prefer `AppHooks` over editing
> core; only add a row here when no hook reaches.

| # | Element file | Change | Why | Status |
|---|---|---|---|---|
| 1 | `ElementX/Sources/Application/AppCoordinator.swift` (`init`) | Register `WitlyAppHooks`' hook implementations via the generated `register<Name>(_:)` calls, immediately after `appHooks.setUp()`. | `AppHooks` is designed for exactly this, but *which* concrete hooks are installed still has to be wired from somewhere in the app's startup — this one call site is that wiring. Purely additive; reverting it (and removing `Witly/`) restores vanilla Element X hooks (all `Default*` no-ops). | active |
| 2 | `ElementX/Sources/Application/AppCoordinator.swift` (`init`) | Wrap the `appHooks.compoundHook.override(colors:uiColors:)` call in `MainActor.assumeIsolated { }`. | Under Xcode 27/Swift 6.4, `init` is no longer inferred as `@MainActor` even though the target sets `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`, so the MainActor-isolated `Color.compound`/`UIColor.compound` (Compound package uses `.defaultIsolation(MainActor.self)`) can't be referenced directly. `init` genuinely only ever runs on the main thread at app launch, so this is a safe assertion, not a behaviour change. Standard Swift API, compiles fine under Xcode 26.5 too. | active |
| 3 | `compound-ios/Sources/Compound/Colors/CompoundUIColors.swift` (`UIColor.compound`, `CompoundUIColors`) | Added `nonisolated` to the `static let compound` accessor, and `@unchecked Sendable` to the `CompoundUIColors` class. | `CompoundUIColors` itself is already declared `nonisolated class` upstream (explicitly for attributed-string/background-thread use per its own doc comment), but the exposing `UIColor.compound` static property wasn't, so it fell back to the package's `.defaultIsolation(MainActor.self)`. Under Xcode 27/Swift 6.4 this now surfaces as a hard error (e.g. `AttributedStringBuilder`, used by the NSE, reading `UIColor.compound._bgCodeBlock` off the main thread). Making the property `nonisolated` alone then requires the type to be `Sendable`; `@unchecked` is safe since `overrides` is only ever written once at startup before concurrent reads begin (same pattern already used throughout the codebase, e.g. Sourcery's generated mocks). Matches the upstream code's own stated intent; standard Swift syntax, compiles fine under Xcode 26.5 too. | active |
| 4 | `ElementX/Sources/Other/VoiceMessage/EstimatedWaveformView.swift` (`WaveformShape.path(in:)`) and `ElementX/Sources/Other/SwiftUI/Views/RoundedCornerShape.swift` (`RoundedCornerShape.path(in:)`) | Marked both `path(in:)` implementations `nonisolated`. | `Shape.path(in:)` is a nonisolated SwiftUI protocol requirement; under Xcode 27/Swift 6.4 the module's default `MainActor` isolation makes the conformance "cross into main actor-isolated code", which is now a hard error (`#ConformanceIsolation`) rather than a warning. Both methods are pure geometry computations with no MainActor-only API use, so `nonisolated` is correct, not just a workaround — matches the compiler's own suggested fix. Standard Swift syntax, compiles fine under Xcode 26.5 too. | active |
| 5 | `ElementX/Sources/Other/NetworkMonitor/NetworkMonitorProtocol.swift` (`NetworkMonitorReachability`, `HomeserverReachability`) | Marked both enums `nonisolated`. | Their synthesized `Equatable` conformances were inheriting the module's default `MainActor` isolation, but `MediaProvider`'s retry loop (`for await reachability in ...`) compares them (`reachability == .reachable`) from an off-main-actor (`@concurrent`) context. Both are plain, threadsafe value-type network-state enums with no reason to be MainActor-bound. Standard Swift syntax, compiles fine under Xcode 26.5 too. | active |
| 6 | Miscellaneous warning cleanup (non-functional): `ElementX/Sources/Other/HTMLParsing/ElementXAttributeScope.swift` (added explicit `import SwiftUI`/`import UIKit` — first tried `import SwiftUICore` directly, reverted, since it's an implementation-detail module Swift refuses to import directly), `ElementX/Sources/Services/Client/ClientFactory.swift` (`var client` → `let client`), several `Task { }`/`DispatchQueue...async { }` sites given explicit `[self]` capture where an inner closure already captured `[weak self]` (`AppCoordinator.swift`, `SpaceScreenViewModel.swift`, `RoomMembersFlowCoordinator.swift`, `HomeScreenViewModel.swift`, `NotificationSettingsEditScreenViewModel.swift`, `MessageComposerTextField.swift`, `KnockRequestsListScreenViewModel.swift`), and several fire-and-forget `Task { }` sites given an explicit `_ = ` discard (`WindowManager.swift`, `UserSessionFlowCoordinator.swift`, `UserIndicatorController.swift`, `PollFormScreenViewModel.swift`, `SessionVerificationControllerProxyMock.swift`, `Tools/Scripts/Templates/SimpleScreenExample/ElementX/TemplateScreenViewModel.swift`). | All warnings under Xcode 27/Swift 6.4 (isolated-conformances, ambiguous capture semantics, unused throwing-task results); no behaviour change, all standard Swift syntax valid under Xcode 26.5 too. | active |
| 7 | `ElementX/Sources/Application/AppCoordinator.swift` (`startAuthentication()`, class conformance, `witlyOnboardingFlowCoordinator` property, `WitlyOnboardingFlowCoordinatorDelegate` conformance) | Route the signed-out state to `WitlyOnboardingFlowCoordinator` (intro → auth → connect) instead of Element's own `AuthenticationFlowCoordinator`, using the same `didLoginWithSession` handoff pattern. | No `AppHook` reaches "which auth flow to launch" — this is iP1's core seam. Fully additive/reversible: restoring the original `startAuthentication()` body (see git history prior to this seam) and dropping the new delegate conformance reverts to vanilla Element auth. | active |
| 8 | `ElementX/Sources/Screens/RoomScreen/RoomScreenViewModel.swift` (`updateVerificationBadge()`) | Changed `MXLog.failure(...)` to `MXLog.error(...)` when a DM recipient has no resolvable cross-signing identity. | `MXLog.failure` calls `assertionFailure` in DEBUG, which traps (SIGTRAP) and crashes the app outside a debugger. Bridge puppet users (e.g. WhatsApp ghosts) legitimately have no cross-signing identity — an expected, recoverable case (the code already falls back to `.notVerified` either way), not a real programming error worth crashing over. | active |
| 9 | `ElementX/Sources/Screens/RoomScreen/RoomScreenCoordinator.swift` (new `witlySuggestionsViewModel` property, its construction in `init`, wiring in `stop()`/`toPresentable()`) | Construct one `WitlyRoomSuggestionsViewModel` per room (reusing the coordinator's own `timelineController` for read-only observation and the existing `shareText(_:)` method as the composer-insert adapter), and pass it into `RoomScreen`'s init. | No `AppHook`/module-API-equivalent extension point reaches "which per-room AI suggestion state exists" or "insert this text into the composer" — this is the in-room-suggestions feature's core seam. Fully additive/reversible: dropping the property/wiring and the `witlySuggestionsViewModel` init parameter (and removing `ElementX/Sources/Witly/Suggestions/`) restores vanilla `RoomScreenCoordinator`. | active |
| 10 | `ElementX/Sources/Screens/RoomScreen/View/RoomScreen.swift` (`init`, `body`'s bottom `safeAreaInset`) and 3 preview call sites (`RoomScreen_Previews`, `HighlightedTimelineItemModifier.swift`'s `HighlightedTimelineItemTimeline_Previews`, `TimelineView.swift`'s `TimelineView_Previews`) | Add a required `witlySuggestionsViewModel: WitlyRoomSuggestionsViewModel` init parameter and mount `WitlySuggestionsBarContainer(viewModel:)` between `RoomScreenFooterView` and `composer`. | Mirrors the I2-1 `topBanners`/`WitlySyncingBanner` seam's pattern (mount point only, no logic in this file) — the compact suggestion bar sits between the timeline and Element's own, unmodified composer. The 3 preview sites needed a mock `WitlyRoomSuggestionsViewModel` (built from `TimelineControllerMock(.init())` + `AGChatAPIClient(session: WitlySession())`, matching the existing `TimelineControllerMock` preview convention) purely because the init signature grew a required parameter — no seam of their own. | active |
| 11 | `ElementX/Sources/Screens/RoomScreen/ComposerToolbar/View/ComposerToolbar.swift` (removed the `.safeAreaInset(edge: .top)` "not encrypted" notice) + `ElementX/Sources/Screens/RoomScreen/View/RoomScreen.swift` (new `notEncryptedNotice` view, rendered above `WitlySuggestionsBarContainer`) | Relocated Element's "not encrypted" composer notice from inside `ComposerToolbar` to `RoomScreen`, directly above the Witly suggestion bar instead of directly above the composer. | The notice was anchored to the composer's own top safe-area inset, so it always rendered *between* the suggestion carousel and the composer, regardless of how the carousel was mounted (a sibling-order or wrapping change alone can't fix this — the inset is intrinsic to `ComposerToolbar`'s own layout). Moving the (visually identical) notice to `RoomScreen.swift`, gated on the same `composerToolbar.context.viewState.isRoomEncrypted` flag (already externally readable — see the existing `composerViewModel.context.plainComposerText` reads in `RoomScreenCoordinator.swift`), keeps the carousel directly adjacent to the composer for every room, encrypted or not. | active |
| 12 | `ElementX/Sources/Screens/RoomScreen/View/RoomScreen.swift` (`.topBanners([...])`'s vertical banners array) | Added a `TopBannerItem(witlySyncingBanner, isVisible: isCatchingUpOnHistory && !isVoiceOverEnabled)` alongside Element's existing pinned-events/live-location banner items. | No `AppHook` reaches the room screen's top banner stack — this is the one-line insertion point for a neutral "still catching up on older messages" notice, distinct from Element's own error/warning banners (product-spec I2-1). Fully additive: `TopBannerItem`/`TopBannerLayer` are Element's own array-driven mechanism, so removing this one entry restores vanilla behaviour. | active |
| 13 | `ElementX/Sources/Services/Room/RoomSummary/RoomSummaryProvider.swift` (`buildDiff(from:on:eventStringBuilder:)`'s `.remove(let index)` case) | Added a `rooms.indices.contains(Int(index))` bounds check before the `rooms[Int(index)]` subscript, logging and skipping the diff instead of subscripting out of bounds. | A genuine, reproducible `EXC_BREAKPOINT` crash: a burst of rapid room-list diffs (e.g. right after connecting a bridge) can desync the SDK's reported remove-index from this local `rooms` snapshot, and the unguarded subscript trapped. | active |
| 14 | `ElementX/Sources/Services/Client/ClientProxyProtocol.swift` / `ClientProxy.swift` (new `witlyAccountDataEvent(eventType:)` / `setWitlyAccountDataEvent(eventType:content:)` methods) | Thin passthrough to the Rust SDK's global account data API (`Client.accountData(eventType:)` / `setAccountData(eventType:content:)`), following the exact `Result<T, ClientProxyError>` pattern already used by e.g. `setUserDisplayName`. | No `AppHook`/existing `ClientProxyProtocol` member reaches raw global account data, which is the persistence primitive the response-style controls feature needs (`WitlyStyleControlsStore`, `witly.style_controls` — global default + per-room overrides, one combined event, mirroring the web client's `witly.room_settings` pattern rather than per-room account data). Fully additive: two new protocol methods with no behaviour change to any existing member; removing them (and `Witly/Panel/Settings/`) restores vanilla `ClientProxyProtocol`. | active |
| 15 | `compound-ios/Sources/Compound/Colors/CompoundColors.swift` (`_bgBubbleIncoming`/`_bgBubbleOutgoing`) | Changed both from `public let` to `public var`. | These two are explicitly-marked placeholder tokens (`@available(..., message: "This token should be generated by now.")`), declared directly on `CompoundColors` rather than as part of the `CompoundColorTokens`/`override(keyPath:)` dictionary the rest of the theming system uses — so they weren't reachable by `WitlyCompoundHook` at all. Making them settable is the minimal change that lets `WitlyCompoundHook`/`WitlyThemeStore` recolor message bubbles per-theme; no default *value* changed, so vanilla Element X behaviour (both bubbles the same neutral gray) is unaffected until a Witly theme explicitly sets them. | active |
| 16 | `ElementX/Sources/Screens/Timeline/TimelineTableViewController.swift` (`init`, new `applyWitlyRoomBackground()`) | Replaced the flat `tableView.backgroundColor = .compound.bgCanvasDefault` with `tableView.backgroundColor = .clear` + a `tableView.backgroundView` hosting `WitlyRoomBackground`'s SwiftUI renderer, re-applied on `.witlyThemeDidChange`. | No `AppHook` reaches the room timeline's background — this is the seam that lets a Witly theme define a solid colour, gradient, or procedural pattern behind the message bubbles, not just Compound's single flat canvas colour. Fully additive/reversible: reverting to the one-line `backgroundColor` assignment (and dropping the `applyWitlyRoomBackground`/notification-subscription lines) restores vanilla Element X. | active |
| 17 | `ElementX/Sources/Services/Timeline/TimelineItems/EventBasedTimelineItemProtocol.swift` (`hasStatusIcon`, layout-only, still ghost-only filter), `ElementX/Sources/Screens/Timeline/View/ItemMenu/TimelineItemMenu.swift` (encryption-authenticity label branch), `ElementX/Sources/Screens/Timeline/TimelineViewModel.swift` (tap-to-view-info alert branch), `ElementX/Sources/Screens/Timeline/View/Style/TimelineItemSendInfoLabel.swift` (status-icon status computation, `TimelineItemSendInfo` init gained `ownUserID`/`isBridgedRoom` params) | The 3 interactive sites read the new `item.witlyVisibleEncryptionAuthenticity(ownUserID:isBridgedRoom:)` (see `Witly/Element/WitlyEncryptionAuthenticity.swift`) instead of `item.properties.encryptionAuthenticity` directly, passing `context.viewState.ownUserID` / `WitlyBridgeIdentity.isBridgedRoom(memberIDs: context.viewState.members.keys)` from state each view/view-model already holds. `hasStatusIcon` (pure text-layout sizing, no room context available) keeps reading the simpler ghost-only `witlyVisibleEncryptionAuthenticity` instead — a minor icon/spacing imprecision for double-puppeted self-sends, not a correctness issue, since it never affects what's actually rendered. | Suppresses Element's `mismatchedSender` shield ("The sender of the event does not match the owner of the device that sent it") for (a) mautrix bridge ghost senders (e.g. WhatsApp contacts) and (b) the logged-in Witly user's own double-puppeted messages *inside a bridged room* — both expected artifacts of the bridge's encryption topology (every event the bridge relays, including ones it sends on the user's own behalf, is actually encrypted by the bridge bot's device — see mau.fi/bridges/general/troubleshooting.html#why-are-messages-showing-up-as-encrypted-by-a-deleted-session), not a real security concern. Condition (b) is deliberately scoped to `isBridgedRoom` (any member recognised as a bridge ghost/bot) — a genuine second device of the same account can never trigger `mismatchedSender`, so suppressing "sender is self" unconditionally would risk hiding a real impersonation attempt in a non-bridged room. `properties.encryptionAuthenticity` itself is left untouched; `RoomTimelineItemFactory.swift`'s 13 `buildEncryptionAuthenticity(...)` call sites still needed no changes. Every other authenticity state, and `mismatchedSender` outside these two cases, is unaffected. Fully reversible: reverting the 3 interactive-site reads back to the ghost-only property (and removing `WitlyEncryptionAuthenticity.swift`/`WitlyBridgeIdentity.swift`) restores vanilla behaviour. | active |
| 18 | `ElementX/Sources/Screens/RoomScreen/RoomScreenViewModel.swift` (`processIdentityStatusChanges`, extends seam #8's `updateVerificationBadge`), `ElementX/Sources/Screens/ThreadTimelineScreen/ThreadTimelineScreenViewModel.swift` (`updateVerificationBadge` — same `MXLog.failure`→`MXLog.error` fix as seam #8, previously unaddressed here), `ElementX/Sources/Screens/RoomDetailsScreen/RoomDetailsScreenViewModel.swift` (`updateMemberIdentityVerificationStates`), `ElementX/Sources/Screens/RoomMemberDetailsScreen/RoomMemberDetailsScreenViewModel.swift` (`loadMember`), `ElementX/Sources/Screens/RoomMemberDetailsScreen/RoomMemberDetailsScreenModels.swift` (`showVerifyIdentitySection`), `ElementX/Sources/Screens/RoomMemberListScreen/RoomMembersListScreenViewModel.swift` (`userIdentityVerificationState(for:)`), `ElementX/Sources/Screens/RoomScreen/ComposerToolbar/ComposerToolbarViewModel.swift` (`processIdentityStatusChanges`), `ElementX/Sources/Screens/UserProfileScreen/UserProfileScreenViewModel.swift` (verification-badge assignment) | Every site resolving a `UserIdentityVerificationState` for a given user ID now goes through the new `UserIdentityVerificationState.witlyEffective(for:identity:)` (see `Witly/Element/WitlyVerificationState.swift`), which forces `.notVerified` for recognised bridge ghosts regardless of what the SDK reports; `RoomScreenViewModel`/`ComposerToolbarViewModel`'s `processIdentityStatusChanges` additionally skip pin/verification-violation processing entirely for bridge ghosts (no footer banner, no composer-send block, no error log); `RoomMemberDetailsScreenModels.showVerifyIdentitySection` additionally checks `WitlyBridgeIdentity.isBridgeGhost` directly (forcing notVerified alone doesn't hide the "verify this user" prompt, since that's shown *for* `.notVerified`). | Bridge ghosts (WhatsApp contacts today) never have a genuine Matrix cross-signing identity, so Element's verification badges, "verify this user"/"withdraw verification" actions, and pin/verification-violation banners are meaningless Matrix implementation detail for them, not real security signals. Real Matrix-native users' verification/security behaviour (and `MXLog.error` logging for a genuinely-missing identity) is completely unaffected — `WitlyBridgeIdentity.isBridgeGhost` only matches the configured bridge ghost namespaces. Fully reversible: reverting each `witlyEffective(...)`/`isBridgeGhost(...)` call back to the direct SDK read (and removing `WitlyVerificationState.swift`) restores vanilla behaviour. | active |
| 19 | `UnitTests/Sources/NotificationContentBuilderTests.swift` (`init`) | Marked `@MainActor`. | Under Xcode 27/Swift 6.4, `init` on this `nonisolated struct` is no longer inferred as `@MainActor` even though the target sets `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`, so it can't call `AttributedStringBuilder.init(mentionBuilder:)` (MainActor-isolated) directly. Swift Testing hops to `@MainActor` for an isolated `init`/test function as needed, so this is a safe annotation, not a behaviour change. Standard Swift syntax, compiles fine under Xcode 26.5 too. | active |
| 20 | `ElementX/Sources/FlowCoordinators/OnboardingFlowCoordinator.swift` (`init` gained a defaulted `firstInstallVerificationSignal: WitlyFirstInstallVerificationSignal = .shared` parameter, new `isGenuinelyVerifiedWitlyFirstInstall` property, new `persistWitlyFirstInstallVerificationIfConfirmed()` called from `start(animated:)`) | For a genuine first-install Witly session only, skip presenting Element's identity confirmation screen when the one-shot `WitlyFirstInstallVerificationSignal` (set by `WitlyOnboardingFlowCoordinator.markIfGenuinelyVerifiedFirstInstall`) says the bounded post-restore check already observed `.verified` for this exact restored session instance *and* the live `sessionSecurityStatePublisher` still genuinely reports `.verified` right now (always re-checked here, never trusted from the signal alone) — then persists `appSettings.hasRunIdentityConfirmationOnboarding = true`, the same global flag Element's own QR-login (`AuthenticationService.loginWithQRCode`) and Classic-app-secrets-import (`verifyClientIfPossible`) paths already flip after an equivalent out-of-band verification, so future launches don't re-prompt either. `requiresVerification` itself is untouched. Fully inert for anything else: a second device's session is never marked (`isFirstInstall` is only ever `true` for the one authorized installation), a claim with a stale/false live state is rejected by the recheck, and a timed-out bootstrap simply never marks the signal — all three fall through to the exact same verification path as vanilla Element X. No change to `EncryptionResetFlowCoordinator` or any post-reset verification behaviour. | active |
| 21 | `ElementX/Sources/Witly/Onboarding/WitlyOnboardingFlowCoordinator.swift` (`finishOnboarding()`, new `markIfGenuinelyVerifiedFirstInstall(userSession:)`, new `firstInstallVerificationTimeout`/`firstInstallVerificationPollInterval` constants) | After a successful first-install (`credentials.isFirstInstall == true`) session restore, bounded-poll (clock-based, `.seconds(3)` cap, `.milliseconds(150)` interval — not an indefinite wait) the *same* restored `UserSessionProtocol`'s `sessionSecurityStatePublisher` for `.verified`, awaited before handing the session to `AppCoordinator` (so `OnboardingFlowCoordinator`'s routing decision is made with the result already known). If observed, calls `WitlyFirstInstallVerificationSignal.shared.markVerified(session:)` — see seam #20. Relies entirely on the existing `ClientFactory`'s `autoEnableCrossSigning(true)` to actually bootstrap/self-sign the device; performs no custom cross-signing, self-trust, or SDK calls of its own. Second installs (`isFirstInstall == false`) never call this at all. | This file is itself additive (not a core seam), but is listed here since it's the direct counterpart to seam #20 and depends on `WitlyFirstInstallVerificationSignal` (new module, below). | active |
| 22 | **TEMPORARY — multi-platform testing only; remove when the real Settings redesign ships.** `ElementX/Sources/Screens/Settings/SettingsScreen/` (`SettingsScreenModels.swift`, `SettingsScreenViewModel.swift`, `SettingsScreenCoordinator.swift`, `View/SettingsScreen.swift`) and `ElementX/Sources/FlowCoordinators/SettingsFlowCoordinator.swift` (new `witlyPlatforms` action threaded through each layer, new `presentWitlyPlatforms()`; every addition is tagged `// WITLY SEAM (temporary)`) | Adds a "Platforms" row to the **Developer options section** of Settings (visible only once developer options are enabled). It pushes the existing `WitlyOnboardingConnectCoordinator` using the current `WitlySession` and `clientProxy.deviceID`; finishing or skipping pops back to Settings. | Lets a signed-in tester connect an additional platform without re-running onboarding. It never touches the Matrix session, crypto identity or recovery state (Connect only makes AGChat REST calls), and it only affects the platform you pick. Known limits: the picker doesn't show which platforms are already connected (don't re-run a connected one), and backing out mid-login lets the view model's tasks run to completion. **To remove:** delete the `witlyPlatforms` cases, the row, and `presentWitlyPlatforms()`; nothing under `Witly/` depends on it. | active (temporary) |

**Reverted (do not reapply):** `ElementX/Sources/Other/Extensions/Alert.swift`'s `AlertInfo<T: Hashable>` was briefly changed to `T: Hashable & Sendable` to silence an isolated-conformance *warning*, but several real alert-type enums used as `T` (e.g. `LocationSharingViewAlert`, `SecureBackupLogoutConfirmationScreenAlertType`, `ServerSelectionScreenErrorType`, `TimelineAlertInfoType`, `UserProfileScreenAlertType`) have MainActor-isolated `Hashable` conformances that don't satisfy `Sendable`, turning the warning into ~69 hard errors elsewhere. Reverted back to `T: Hashable` — that warning is left as-is.


<!--
Template for a new seam:
| 2 | ElementX/Sources/Screens/RoomScreen/View/RoomScreen.swift | Mount WitlySuggestionBar in the safeAreaInset VStack, above `composer` | No AppHook reaches the room-screen composer footer | active |
-->

## New (additive) Witly modules

Additive code that does **not** count as a seam (no upstream conflict risk). Recorded for orientation.
All live under `ElementX/Sources/Witly/` and are picked up automatically by `xcodegen` (the `ElementX`
target's `sources` already includes the whole `Sources` folder recursively).

| Area | Location (in fork) | Notes |
|---|---|---|
| AppHooks install point | `ElementX/Sources/Witly/Element/WitlyAppHooks.swift` | `install(into:)` — the only file seam #1 calls into. |
| Brand palette | `ElementX/Sources/Witly/Brand/WitlyColorScheme.swift` | `WitlyColorScheme` value type — accent/gradient tokens, message-bubble colours, and `roomBackground` (see `WitlyRoomBackground.swift`) all in one theme. Ships `.violet` (default, ported 1:1 from the web `--witly-*` tokens) and `.midnight` (alt accent + dotted pattern background, proving the multi-theme system end-to-end). `WitlyColorScheme.all` is the registry a future theme-picker UI would read from; adding a theme is one `static let` + one array entry, no other code changes. `WitlyBrand.colorScheme` forwards to `WitlyThemeStore.shared.current` for backwards-compatible call sites. |
| Theme switching + persistence | `ElementX/Sources/Witly/Brand/WitlyThemeStore.swift` | `@Observable @MainActor` singleton owning the active theme; `select(_:)` persists the choice (`UserDefaults`, key `witly.theme.id`) and re-applies it live via `WitlyCompoundHook.apply(_:colors:uiColors:)`, then posts `.witlyThemeDidChange` for UIKit consumers (SwiftUI consumers get Observation-based reactivity for free by reading `WitlyBrand.colorScheme`/`WitlyThemeStore.shared.current` directly). Call `WitlyThemeStore.shared.select(.midnight)` (or any theme) from anywhere to test switching at runtime; no settings UI ships yet since `.all` only has two built-in themes so far. |
| Room background rendering | `ElementX/Sources/Witly/Brand/WitlyRoomBackground.swift` | `WitlyRoomBackground` enum (`.defaultCanvas`/`.solid`/`.gradient`/`.pattern`) + `WitlyBackgroundPattern` (procedurally-drawn `.dots`/`.grid`, no image assets) + a SwiftUI renderer and a `UIView`-producing bridge for seam #16's `UITableView.backgroundView`. Adding a new pattern/background kind is a new case + a draw/render branch here only. |
| Compound theming | `ElementX/Sources/Witly/Brand/WitlyCompoundHook.swift` | `CompoundHookProtocol` impl; overrides Compound's action/accent/gradient tokens plus (seam #15) the bubble-colour placeholder tokens with the active theme. `apply(_:colors:uiColors:)` takes the scheme explicitly so `WitlyThemeStore` can call it without reading `WitlyBrand.colorScheme` (which would reenter `WitlyThemeStore.shared` during its own initialization). |
| Config | `ElementX/Sources/Witly/Config/WitlyConfig.swift` | Backend + Supabase base URL/key, from Info.plist w/ dev fallbacks. |
| Bridge identity classification | `ElementX/Sources/Witly/Element/WitlyBridgeIdentity.swift` | `WitlyBridgeIdentity.isBridgeGhost(userID:)` — recognises mautrix bridge ghost Matrix IDs by localpart prefix (`whatsapp_` today; add Meta/Instagram/Telegram prefixes here when those bridges ship). The single place bridge-ghost detection lives; nothing else hardcodes a `@whatsapp_` check. |
| Encryption-authenticity suppression | `ElementX/Sources/Witly/Element/WitlyEncryptionAuthenticity.swift` | `EncryptionAuthenticity.witlyFiltered(senderID:)` + `EventBasedTimelineItemProtocol.witlyVisibleEncryptionAuthenticity` — hides the `mismatchedSender` shield for recognised bridge ghosts only (seam #17), leaving every other authenticity state and `properties.encryptionAuthenticity` itself untouched. |
| Verification-state suppression | `ElementX/Sources/Witly/Element/WitlyVerificationState.swift` | `UserIdentityVerificationState.witlyEffective(for:identity:)` — forces `.notVerified` for recognised bridge ghosts across every verification-badge/violation surface (seam #18). |
| Networking | `ElementX/Sources/Witly/Services/{WitlySession,SupabaseAuthService,SupabaseOAuthPresenter,AGChatAPIClient,WitlyProvisioning,WitlyBridgeConnectController,WitlyLog}.swift` | Supabase auth: email/phone OTP + email/password sign-up and sign-in (`SupabaseAuthService`), and OAuth via `ASWebAuthenticationSession` (`SupabaseOAuthPresenter`) generalized over `WitlySupportedOAuthProvider` (Google/Apple/Microsoft — explicit Supabase provider IDs `google`/`apple`/`azure`); AGChat control-plane client (provisioning + bridge/login endpoints), homeserver provisioning poll, WhatsApp bridge deploy/login helper. |
| Session restore | `ElementX/Sources/Witly/Element/{WitlySessionRestorer,WitlyCryptoIdentityStore}.swift` | Restores an AGChat-provisioned Matrix session into the Rust SDK via public `ClientFactory`/`UserSessionStore` APIs (no core edit); persists the local crypto identity per device ID so repeated onboarding runs reuse it instead of generating a fresh one each time (see seam #7's sibling bug fix history). |
| First-install verification signal | `ElementX/Sources/Witly/Element/WitlyFirstInstallVerificationSignal.swift` | One-shot, purely in-memory (never persisted) handoff keyed by exact session object identity, written by `WitlyOnboardingFlowCoordinator.markIfGenuinelyVerifiedFirstInstall` (seam #21) and consumed exactly once by `OnboardingFlowCoordinator.init` (seam #20). Not itself trusted as proof — every consumer re-checks the live SDK verification state before acting. |
| Onboarding UI | `ElementX/Sources/Witly/Onboarding/` (`WitlyOnboardingFlowCoordinator` + `Intro/`, `Auth/`, `Connect/`) | Intro (value-prop + video placeholder) → auth (Google/email/phone) → connect (WhatsApp bridge pairing state machine w/ country-code phone picker). Launched by seam #7. |
| In-room AI suggestions | `ElementX/Sources/Witly/Suggestions/` (`WitlyRoomTimelineWatcher`, `WitlySuggestionsService`, `WitlyRoomSuggestionsViewModel`, `View/{WitlySuggestionsBarView,WitlySuggestionsBarContainer}`) + `Services/WitlyAIStreamClient.swift` + `AGChatAPIClient.postSuggestions(...)` | Per-room compact suggestion bar above the composer: watches the live timeline (read-only, via the existing `TimelineControllerProtocol` already threaded through `RoomScreenCoordinator` — no raw Rust SDK access needed) for genuinely new inbound messages, fires a 5s-debounced `POST /suggestions` (`suggestions/mix` — the backend's zero-config default mix, no Wit-mix UI on iOS yet) + `GET /ai/stream/{stream_key}` SSE round, and inserts a tapped suggestion via seam #9's `shareText(_:)`. One instance per `RoomScreenCoordinator`, torn down with it — never leaks across rooms. Mounted by seam #10. |
| Onboarding diagnostics | `ElementX/Sources/Witly/Services/WitlyOnboardingDiagnostics.swift`, `Common/WitlyDiagnosticsAlert.swift` | Opt-in, one-shot failure report for sign-up/auth and WhatsApp connect, sent only after the user taps "Share diagnostics". Foundation-only Sentry envelope POST built from the existing native DSN; no Sentry SDK, scope or analytics involvement. Design, payload, protocol link and release checklist: `docs/witly-onboarding-diagnostics.md`. |

## Fork configuration (not a seam — `app.yml`/`target.yml` config, no source edits)

- `app.yml`: rebranded (`APP_DISPLAY_NAME`/`PRODUCTION_APP_NAME` = Witly, `APP_GROUP_IDENTIFIER` =
  `group.uk.agchat.witly`, `BASE_BUNDLE_IDENTIFIER` = `uk.agchat.witly`, `DEVELOPMENT_TEAM` blank — no
  Apple Developer account for this phase, Simulator builds use "Sign to Run Locally").
- `ElementX/SupportingFiles/target.yml` entitlements: removed `aps-environment` (Push Notifications),
  `com.apple.developer.associated-domains` (Element's own applink/webcredentials domains),
  `com.apple.developer.usernotifications.communication` (Communication Notifications). All three
  require a paid-account provisioning profile even for Simulator builds, and none are in scope for
  Stage 1-4 (push is explicitly deferred — see `docs/witly/ios-implementation-plan.md` §13). App Groups
  + Keychain Sharing are kept (needed for app/extension data sharing, no paid account required). Re-add
  push once Witly has its own push design; re-add associated domains once Witly has its own domain for
  an OAuth/deep-link callback.
- `app.yml`: Element Classic migration identifiers (`CLASSIC_APP_GROUP_IDENTIFIER`,
  `CLASSIC_APP_KEYCHAIN_SERVICE_IDENTIFIER`, `CLASSIC_APP_KEYCHAIN_ACCESS_GROUP_IDENTIFIER`,
  `CLASSIC_APP_DEEP_LINK_URL`) were re-pointed from Element's own `group.im.vector`/`im.vector.app.*`
  values to unique `uk.agchat.witly.*` ones. Kept the Classic-migration *feature code* as-is (not removed —
  it's a large surface area); this migration flow is effectively a no-op for Witly (no real "Classic app"
  counterpart), the actual risk being avoided is an App Group/keychain identifier collision with Element's
  real app during provisioning.
- `NSE/SupportingFiles/target.yml` entitlements: removed `com.apple.developer.usernotifications.filtering`
  — an Apple-managed entitlement that requires explicit approval and isn't available for local/initial
  forks. Request it from Apple later if the fork needs to suppress notifications after processing them.
- `ElementX/SupportingFiles/target.yml`/`Info.plist` `CFBundleURLSchemes`: added `"witly"` alongside the
  existing `$(BASE_BUNDLE_IDENTIFIER)`/`"matrix"` schemes, so Supabase's Google OAuth can redirect to
  `witly://auth-callback` (handled by `SupabaseOAuthPresenter` via `ASWebAuthenticationSession`). Requires
  `witly://auth-callback` to be on Supabase's Redirect URLs allow-list (Dashboard → Authentication → URL
  Configuration) — without it Supabase falls back to its configured Site URL instead of the app.
- **Known discrepancy to resolve before the next `xcodegen` regen:** the checked-in
  `ElementX.xcodeproj` currently has `DEVELOPMENT_TEAM` set to a real Apple team ID (set via Xcode's
  Signing & Capabilities UI, for on-device/TestFlight signing), but `app.yml`'s `DEVELOPMENT_TEAM` is
  still blank. Since `app.yml` is the xcodegen source of truth, running `xcodegen` again will silently
  wipe the team back to blank. Fill in `app.yml`'s `DEVELOPMENT_TEAM` with the real value once you're
  ready to commit to a specific team for this fork.

## Module API dependency notes

Witly attaches primarily via `AppHooks` (Element's own fork-extension API, used internally for their
commercial/enterprise builds — actively maintained, not a deprecated path). Where a hook doesn't reach
(confirmed case-by-case, not assumed), a minimal core seam is added above instead.

## Sign-up provider release checklist (Apple / Microsoft / Passkey)

The sign-up chooser (`WitlyOnboardingAuthScreen`) always shows Apple, Microsoft and Passkey as rows, but
Apple and Microsoft are each gated behind an explicit `WitlyConfig` capability flag
(`isAppleSignInEnabled`/`isMicrosoftSignInEnabled`, read from Info.plist) that defaults to `false`;
Passkey has no flag and is always dimmed. **Apple is enabled (provider configured in Supabase); Microsoft
and Passkey are not** — flipping a flag on before the corresponding steps below are done
will route users into OAuth that fails server-side (passkey remains unavailable regardless). This is the exact checklist for each:

### Apple (`WitlyAppleSignInEnabled`)

1. Supabase Dashboard → Authentication → Providers → Apple: configure the Services ID, Team ID, Key ID
   and private key for a "Sign in with Apple" association, and add `witly://auth-callback` to the
   Redirect URLs allow-list (same requirement Google already has, see the fork-configuration note
   above).
2. No new Xcode entitlement is required for this specific flow: `SupabaseOAuthPresenter.signIn(with:
   .apple)` goes through Supabase's generic web `/auth/v1/authorize` redirect (`ASWebAuthenticationSession`),
   the same mechanism Google already uses — not Apple's native `ASAuthorizationController`/
   `com.apple.developer.applesignin` entitlement path. (A future switch to the native Apple API, if ever
   wanted for a more native button, *would* need that entitlement — out of scope here.)
3. Set the Boolean `WitlyAppleSignInEnabled` in the app Info.plist and its source `ElementX/SupportingFiles/target.yml` once step 1 is live.

### Microsoft (`WitlyMicrosoftSignInEnabled`)

1. Register an app in Microsoft Entra ID (Azure AD), add `https://<supabase-project>.supabase.co/auth/v1/callback`
   as a redirect URI there.
2. Supabase Dashboard → Authentication → Providers → Azure: configure the resulting Application
   (client) ID + secret, then add `witly://auth-callback` to the Redirect URLs allow-list.
3. Set the Boolean `WitlyMicrosoftSignInEnabled` in the same files once step 2 is live. `SupabaseOAuthPresenter.signIn(with:
   .microsoft)` maps to Supabase's `azure` provider ID with an explicit `scopes=email` query parameter —
   no app-side config beyond the flag.

### Passkey

**Deliberately unwired.** This repo's Supabase client is a handrolled Auth REST layer
(`SupabaseAuthService`/`SupabaseOAuthPresenter`, no Supabase SDK dependency), and Supabase's passkey/WebAuthn
support is documented as experimental in the Supabase Swift SDK; this app does not implement that ceremony. The
chooser row is always shown, dimmed; tapping it routes to the honest
"not available yet" explanation (`WitlyUnsupportedAuthProvider.passkey`) — **the row never performs a
partial/faked ceremony**, and it never will until all of the following are true:

1. Add the Supabase Swift SDK as a real `Package.swift` dependency (not done — out of scope for this
   pass per explicit instruction not to add dependencies just to expose a button) and confirm it exposes
   a passkey/WebAuthn registration + authentication API in a released (non-experimental) state, or an
   explicitly-accepted experimental one.
2. Register an associated domain (`webcredentials:<domain>`) for Witly and re-add the
   `com.apple.developer.associated-domains` entitlement removed in the fork-configuration section above
   (needs a paid Apple Developer account/team — `app.yml`'s `DEVELOPMENT_TEAM` must be set) — relying
   party ID must match the Supabase project's configured RP ID.
3. Configure the relying party on the Supabase project per Supabase's passkey setup docs.
4. Only then mark the row available and replace the `.tappedUnsupportedProvider(.passkey)`
   routing in `WitlyOnboardingAuthViewModel` with a real ceremony call.

## Auth chooser: cards, brand marks and layout

`WitlyOnboardingAuthScreen`'s chooser uses `WitlyAuthChoiceCard` (new, `Witly/Onboarding/Auth/View/`), a single
local button primitive: Compound's button styles are capsules, so the brand's 16pt rounded card is drawn
locally with Compound colour tokens (`bgCanvasDefault`, `bgSubtleSecondary` when pressed,
`borderInteractiveSecondary`, `textPrimary`/`textDisabled`, `iconSecondary`) and Compound fonts. Intent:

- Order: Google, Apple, Microsoft (centered icon + name), a small "or" divider, then Email & password,
  Mobile number and Passkey as leading-icon rows with chevrons. Options stay collapsed.
- Chooser is one scrollable column in `FullscreenDialog`'s main content (empty bottom content, so no pinned
  gap): 20pt gutters via `horizontalPadding: 20`, a left-aligned "✨ Witly" wordmark
  (`WitlyOnboardingBrandLabel`, shared with the intro screen), title/subtitle, then the cards with a 24pt
  gap. Form modes keep the default padding; the header and form are one vertically centered block with no
  bottom Back button — the navigation bar's back button returns from a form to the chooser (not the intro),
  and the chooser and forms swap with a horizontal slide transition.
- Min height 52pt (scaled with Dynamic Type), 8pt stack gap, 24pt icon slot, chevron flips for RTL.
- The tap target is the whole card (`contentShape` applied after sizing), including blank trailing space.
  Accessibility IDs (`witly*ProviderRow`, `witlyEmailPasswordRow`, ...) are unchanged.
- Marks: Google `WitlyGoogleMark` (vector SVG with a transparent background, 20pt) and
  Microsoft `WitlyMicrosoftMark` (original four-colour mark, drawn at 22pt) live in `Assets.xcassets`;
  unavailable cards are dimmed to 50% opacity as a whole (no status text; VoiceOver still reads
  "Not available yet" as the hint);
  Apple uses the system `apple.logo` SF Symbol (22pt, adaptive black/white). No letter icons or runtime assets.
- Provenance: <https://developers.google.com/identity/branding-guidelines> and
  <https://learn.microsoft.com/en-us/entra/identity-platform/howto-add-branding-in-apps>.
- Coverage: `WitlyOnboardingAuthUITests` checks the equal-width cards and taps blank trailing space to open
  the email and mobile forms without authenticating.
