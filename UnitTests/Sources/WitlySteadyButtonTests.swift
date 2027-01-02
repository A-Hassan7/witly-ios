//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import MatrixRustSDKMocks
import SwiftUI
import Testing

/// The buttons of small sheets, which a slow pull at the sheet must not press. What a finger does is in `WitlySlowDragUITests`.
/// Every person and device is invented.
struct WitlySteadyButtonTests {
    /// A sheet whose buttons are inside its `ScrollView`, and one of them.
    nonisolated enum Sheet: CaseIterable {
        case signOut
        case removeMessage
        case removeMedia
        case invite
        case sendFailure
        case chatMenu
        case mascotMenu
        case apps
        case needs
        
        var button: String {
            switch self {
            case .signOut: UntranslatedL10n.screenWitlyDevicesSignOut
            case .removeMedia: L10n.actionCancel
            case .removeMessage: L10n.actionRemove
            case .invite: L10n.screenBottomSheetCreateDmConfirmationButtonTitle
            case .sendFailure: L10n.actionCancelForNow
            case .chatMenu: UntranslatedL10n.screenWitlyChatInfoTitle
            case .mascotMenu: UntranslatedL10n.screenWitlyIdeasRefresh
            case .apps: UntranslatedL10n.screenWitlyInboxAppsAdd
            case .needs: UntranslatedL10n.screenWitlySettingsNeedsCode
            }
        }
    }
    
    private final class Presses {
        var count = 0
    }
    
    private nonisolated struct Devices: WitlyDevicesService {
        let onSignOut: @MainActor @Sendable () -> Void
        
        func devices() async throws -> [WitlyDevice] {
            []
        }
        
        func signOut(deviceID: String) async throws {
            await onSignOut()
        }
        
        func signOutOtherDevices() async throws { }
    }
    
    private let presses = Presses()
    
    /// It can't show that the buttons ask the finger: a plain `Button` in such a sheet would pass too, though a slow pull presses it.
    /// `WitlySlowDragUITests` shows that, so a new sheet needs a made-up screen and a test there as well.
    @Test("Each of these sheets watches the finger, and VoiceOver, which needs none, presses also after it has pulled",
          arguments: Sheet.allCases.filter { $0 != .removeMedia })
    func sheetWatchesFinger(sheet: Sheet) async throws {
        let (view, kept) = view(of: sheet)
        defer { withExtendedLifetime(kept) { } }
        try await withWindow(showing: view) { window in
            let button = try await pulled(sheet.button, in: window)
            #expect(button.accessibilityActivate())
            try await waitUntil { presses.count > 0 }
            // Once, and not also as a tap.
            try await Task.sleep(for: .milliseconds(300))
            #expect(presses.count == 1)
        }
    }
    
    @Test("So do the pages of What Witly knows that can be in a sheet, in both looks", arguments: [true, false])
    func knowsPagesWatchFinger(isNewLook: Bool) async throws {
        let knows = WitlyKnows.preview()
        let rules = WitlyRulesScreen(model: .init(loader: knows.loader), lock: knows.lock) { _ in }
        for view in [AnyView(WitlyKnowsPreviews_Previews.editor(.you)), AnyView(WitlyKnowsSetPINScreen(onSet: { }, onCancel: { })), AnyView(rules)] {
            try await withWindow(showing: view.environment(\.witlyShowsNewKnows, isNewLook)) { window in
                try await waitUntil { window.watchedFinger != nil }
            }
        }
    }
    
    @Test("\"Show all\" before a Forget watches the finger, and VoiceOver still unfolds the list", arguments: [true, false])
    func showAllBeforeForget(isNewLook: Bool) async throws {
        let service = WitlyPreviewContextService(forgetCheckResult: .init(code: "1", also: [.init(id: "2", text: "Bring a cape")],
                                                                          media: ["photo": 9], aboutYou: 2, askAnswers: 3))
        let view = WitlyKnowsForgetScreen_Previews.screen(line: WitlyKnowsForgetScreen_Previews.line, service: service)
            .environment(\.witlyShowsNewKnows, isNewLook)
        try await withWindow(showing: view) { window in
            let title = UntranslatedL10n.screenWitlyKnowsForgetShowAll(4)
            let button = try await pulled(title, in: window)
            #expect(button.accessibilityActivate())
            try await waitUntil { window.accessibleButton(title) == nil }
        }
    }
    
    #if DEBUG
    @Test("So do the other pages with buttons in what scrolls")
    func otherPagesWatchFinger() async throws {
        let assistant = WitlyMadeUp.askAssistant()
        let sources = WitlyAskSourcesSheet(answer: WitlyMadeUp.mixedAnswer, references: .all, loader: WitlyPreviewSourceLoader()) { _ in }
        let ask = WitlyAskPage(conversation: assistant.conversation(for: .inbox), assistant: assistant)
        let creation = WitlyCreationPage(id: "made-up", assistant: assistant, place: .init(), onClose: { }, onCreations: { }, onOpenTool: { _ in })
        let makePage = WitlyMakePageSheet(start: .init(id: "made-up"), assistant: assistant) { }
        let address = JoinRoomByAddressView(context: JoinRoomByAddressView_Previews.viewModel.context)
        let (media, kept) = view(of: .removeMedia)
        defer { withExtendedLifetime(kept) { } }
        for view in [AnyView(WitlyTestingNote()), AnyView(sources), AnyView(ask), AnyView(creation), AnyView(makePage), AnyView(address), media] {
            try await withWindow(showing: view) { window in
                try await waitUntil { window.watchedFinger != nil }
            }
        }
    }
    
    @Test("So do the + menu, the past questions and the pages of today's look")
    func todayPagesWatchFinger() async throws {
        let assistant = WitlyAssistant.preview()
        let conversation = assistant.conversation(for: .inbox)
        let suggestions = WitlyRoomSuggestionsViewModel(roomID: "!made-up:example.com",
                                                        timelineController: TimelineControllerMock(.init(timelineItems: [])),
                                                        apiClient: AGChatAPIClient(session: WitlySession()),
                                                        styleControlsStore: assistant.styleControls,
                                                        assistant: assistant)
        let plus = WitlyPlusSheet(chat: .init(), choices: [.file], photos: .init(library: WitlyMadeUpPhotoLibrary(access: .full))) { _ in }
        let past = WitlyPastQuestionsPage(list: .init(conversation: conversation, assistant: assistant))
        let ask = WitlyAskView(conversation: conversation, assistant: assistant, mediaProvider: nil)
        let tool = WitlyCreateScreen(assistant: assistant, onMade: { _ in }, draft: .init(scope: .inbox))
        let photo = WitlyMakeSomethingScreen(assistant: assistant, roomID: "!made-up:example.com", recipientName: nil) { nil }
        let creation = WitlyCreationDetailView(id: "done", assistant: assistant, onClose: { }, onOpenTool: { _ in })
        for view in [AnyView(plus), AnyView(past), AnyView(ask), AnyView(tool), AnyView(photo), AnyView(creation),
                     AnyView(WitlyPanelSuggestionsView(viewModel: suggestions))] {
            try await withWindow(showing: view) { window in
                try await waitUntil { window.watchedFinger != nil }
            }
        }
    }
    #endif
    
    @Test("The two buttons of today's look ask the finger as well, and VoiceOver still presses them")
    func buttonsOfTodaysLook() async throws {
        let view = VStack(spacing: 8) {
            WitlyPillButton(title: "Pill") { presses.count += 1 }
            WitlyPrimaryButton(title: "Primary") { presses.count += 1 }
        }
        .witlySteadyButtons()
        try await withWindow(showing: view) { window in
            for (index, title) in ["Pill", "Primary"].enumerated() {
                let button = try await pulled(title, in: window)
                #expect(button.accessibilityActivate())
                try await waitUntil { presses.count > index }
                // Once, and not also as a tap.
                try await Task.sleep(for: .milliseconds(300))
                #expect(presses.count == index + 1)
            }
        }
    }
    
    @Test("Element's dialogs watch the finger where their buttons scroll: with large text, and on a small iPhone always",
          arguments: [(.large, false), (.xLarge, true), (.accessibility1, true)] as [(DynamicTypeSize, Bool)])
    func dialogWatchesFinger(dynamicTypeSize: DynamicTypeSize, isLarge: Bool) async throws {
        let dialog = FullscreenDialog {
            Text("Log out?")
        } bottomContent: {
            WitlySteadyButton("Log out") { presses.count += 1 }
        }
        .environment(\.dynamicTypeSize, dynamicTypeSize)
        try await withWindow(showing: dialog) { window in
            try await waitUntil { window.accessibleButton("Log out") != nil }
            if isLarge || WitlyDialogButtons.isOnSmallPhone {
                let button = try await pulled("Log out", in: window)
                #expect(button.accessibilityActivate())
                try await waitUntil { presses.count == 1 }
            } else {
                // The button can be found before the finger is watched.
                try await Task.sleep(for: .milliseconds(300))
                #expect(window.watchedFinger == nil)
            }
        }
    }
    
    @Test("An inactive button stays inactive, for VoiceOver too")
    func inactive() async throws {
        let view = VStack(spacing: 8) {
            WitlySteadyButton("Inactive") { presses.count += 1 }.disabled(true)
            WitlySteadyButton("Active") { }
        }
        .witlySteadyButtons()
        try await withWindow(showing: view) { window in
            _ = try await pulled("Active", in: window)
            _ = window.accessibleButton("Inactive")?.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(300))
            #expect(presses.count == 0)
        }
    }
    
    @Test("Where nothing scrolls it is a usual button, and nothing watches")
    func withoutFinger() async throws {
        try await withWindow(showing: WitlyMainButton(title: "Save") { presses.count += 1 }) { window in
            try await waitUntil { window.accessibleButton("Save") != nil }
            #expect(window.watchedFinger == nil)
            #expect(window.accessibleButton("Save")?.accessibilityActivate() == true)
            try await waitUntil { presses.count == 1 }
        }
    }
    
    // MARK: - Buttons that take the place of another
    
    @Observable
    final class Making {
        var isInProgress: Bool? = true
        var isCovered = false
    }
    
    private struct MakingView: View {
        let making: Making
        let rest: WitlyTapRest
        
        var body: some View {
            Color.clear
                .witlyRestsFromTaps(rest, onceMade: "made-up", isInProgress: making.isInProgress, isCovered: making.isCovered)
                .environment(\.witlyTapRestTime, .seconds(60))
                .environment(\.scenePhase, .active)
        }
    }
    
    @Test("Once a creation is ready its buttons rest, counted from when nothing lies over them")
    func restsOnceMade() async throws {
        let (making, rest) = (Making(), WitlyTapRest())
        try await withWindow(showing: MakingView(making: making, rest: rest)) { _ in
            try await Task.sleep(for: .milliseconds(300))
            #expect(rest.takesTap(begunAt: .now))
            
            making.isCovered = true
            try await Task.sleep(for: .milliseconds(300))
            making.isInProgress = false
            try await waitUntil { !rest.takesTap(begunAt: .now) }
            try await Task.sleep(for: .milliseconds(300))
            #expect(!rest.takesTap(begunAt: ContinuousClock.now + .seconds(120)))
            
            making.isCovered = false
            try await waitUntil { rest.takesTap(begunAt: ContinuousClock.now + .seconds(61)) }
            #expect(!rest.takesTap(begunAt: .now))
        }
    }
    
    @Test("VoiceOver finds a button that rests, and presses it only after that")
    func voiceOverRestsToo() async throws {
        let rest = WitlyTapRest()
        rest.began()
        let view = WitlyMainButton(title: "Send") { presses.count += 1 }
            .environment(\.witlyTapRest, rest)
            .witlySteadyButtons()
        try await withWindow(showing: view) { window in
            let button = try await pulled("Send", in: window)
            #expect(button.accessibilityTraits.contains(.button))
            #expect(!button.accessibilityTraits.contains(.notEnabled))
            _ = button.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(300))
            #expect(presses.count == 0)
            
            rest.shown(for: .zero)
            #expect(button.accessibilityActivate())
            try await waitUntil { presses.count == 1 }
        }
    }
    
    @Test("Without a connection \"Log out anyway\" rests where \"Log out\" was, and \"Stay signed in\" doesn't", arguments: [true, false])
    func logOutAnywayRests(isResting: Bool) async throws {
        let secureBackupController = SecureBackupControllerMock()
        secureBackupController.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.enabled).asCurrentValuePublisher()
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        let clientProxy = ClientProxyMock(.init(homeserverReachability: .unreachable))
        clientProxy.secureBackupController = secureBackupController
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: .saveRecoveryKey)
        var (stays, logOuts) = (0, 0)
        let cancellable = viewModel.actions.sink { action in
            switch action {
            case .cancel: stays += 1
            case .logout: logOuts += 1
            case .checkRecoveryKey, .generateRecoveryKey, .witlyStartBackup, .witlyShowCode: break
            }
        }
        defer { cancellable.cancel() }
        
        let page = SecureBackupLogoutConfirmationScreen(context: viewModel.context)
            .environment(\.witlyTapRestTime, isResting ? .seconds(60) : .zero)
            .environment(\.scenePhase, .active)
        try await withWindow(showing: page) { window in
            viewModel.context.send(viewAction: .logout)
            try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyLogoutAnyway) != nil }
            let logOut = try #require(window.accessibleButton(UntranslatedL10n.screenWitlyLogoutAnyway))
            if isResting {
                // The rest has begun to count by then.
                try await Task.sleep(for: .milliseconds(300))
                _ = logOut.accessibilityActivate()
                try await Task.sleep(for: .milliseconds(300))
                #expect(logOuts == 0)
                let stay = try #require(window.accessibleButton(UntranslatedL10n.screenWitlyLogoutOfflineStay))
                _ = stay.accessibilityActivate()
                try await waitUntil { stays == 1 }
            } else {
                try await waitUntil {
                    _ = logOut.accessibilityActivate()
                    return logOuts > 0
                }
            }
        }
    }
    
    /// It can take seconds to come, and nothing else asks there.
    @Test("A page that opens with \"Log out anyway\" takes no tap on it at first", arguments: [SecureBackupLogoutConfirmationScreenViewMode.witlyNoBackup, .noRecovery],
          [true, false])
    func logOutAnywayRestsFromTheStart(mode: SecureBackupLogoutConfirmationScreenViewMode, isResting: Bool) async throws {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: mode == .noRecovery ? .enabled : .unknown))
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: mode)
        var logOuts = 0
        let cancellable = viewModel.actions.sink { action in
            if case .logout = action {
                logOuts += 1
            }
        }
        defer { cancellable.cancel() }
        
        let page = SecureBackupLogoutConfirmationScreen(context: viewModel.context)
            .environment(\.witlyTapRestTime, isResting ? .seconds(60) : .zero)
            .environment(\.scenePhase, .active)
        try await withWindow(showing: page) { window in
            try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyLogoutAnyway) != nil }
            let logOut = try #require(window.accessibleButton(UntranslatedL10n.screenWitlyLogoutAnyway))
            if isResting {
                _ = logOut.accessibilityActivate()
                // The rest has begun to count by then.
                try await Task.sleep(for: .milliseconds(300))
                _ = logOut.accessibilityActivate()
                try await Task.sleep(for: .milliseconds(300))
                #expect(logOuts == 0)
            } else {
                try await waitUntil {
                    _ = logOut.accessibilityActivate()
                    return logOuts > 0
                }
            }
        }
    }
    
    @Test("Below a popular GIF that has just opened VoiceOver sends at once, on the page and on the card", arguments: [true, false])
    func popularPictureDoesNotHoldVoiceOver(isCard: Bool) async throws {
        let klipy = PopularFake()
        await klipy.draw(UIGraphicsImageRenderer(size: .init(width: 40, height: 30)).pngData { $0.fill(.init(x: 0, y: 0, width: 40, height: 30)) })
        let page = WitlyPopularItemPage(popular: .init(client: klipy), item: PopularFake.item("cat", kind: .gif), isFull: true, sendTitle: "Send to Priya",
                                        onBack: { }, onConfirm: { presses.count += 1 })
            .environment(\.witlyIsPopularCard, isCard)
            .environment(\.witlyPopularRestTime, .seconds(60))
        try await withWindow(showing: page) { window in
            try await waitUntil { window.accessibleButton("Send to Priya")?.accessibilityTraits.contains(.notEnabled) == false }
            _ = window.accessibleButton("Send to Priya")?.accessibilityActivate()
            try await waitUntil { presses.count == 1 }
        }
    }
    
    @Test("A rest that leaves VoiceOver alone still stops a finger")
    func restForFingersOnly() {
        #expect(WitlyRestTime.popular == .milliseconds(500))
        let (finger, rest) = (WitlyFinger(), WitlyTapRest(stopsVoiceOver: false))
        let start = ContinuousClock.now
        rest.began()
        #expect(rest.takesPressWithoutFinger())
        rest.shown(for: WitlyRestTime.popular, at: start)
        finger.touched(at: 400, time: start + .milliseconds(300))
        finger.lifted(at: start + .milliseconds(350))
        #expect(!rest.takesPress(of: finger, at: start + .milliseconds(350)))
        #expect(rest.takesPressWithoutFinger())
        // Half a second after that one.
        finger.touched(at: 400, time: start + .milliseconds(850))
        finger.lifted(at: start + .milliseconds(900))
        #expect(rest.takesPress(of: finger, at: start + .milliseconds(900)))
        
        let forAll = WitlyTapRest()
        forAll.began()
        #expect(!forAll.takesPressWithoutFinger())
    }
    
    @Test("With VoiceOver too somebody who presses again and again gets to send in the end")
    func voiceOverHasTheLimitToo() async throws {
        let rest = WitlyTapRest()
        rest.began()
        let view = WitlyMainButton(title: "Send") { presses.count += 1 }
            .environment(\.witlyTapRest, rest)
            .witlySteadyButtons()
        try await withWindow(showing: view) { window in
            let button = try await pulled("Send", in: window)
            let start = ContinuousClock.now
            rest.shown(at: start)
            while presses.count == 0, ContinuousClock.now - start < .seconds(8) {
                _ = button.accessibilityActivate()
                try await Task.sleep(for: .milliseconds(250))
            }
            #expect(presses.count == 1)
            #expect(ContinuousClock.now - start >= .seconds(3))
        }
    }
    
    @Test("A press that isn't taken doesn't make the button fainter", arguments: [true, false])
    func pressThatIsNotTaken(isResting: Bool) throws {
        let (finger, rest) = (WitlyFinger(), WitlyTapRest())
        if isResting {
            rest.began()
        }
        finger.touched(at: 400)
        let pressed = Color.black.frame(width: 4, height: 4)
            .witlyPressed(true, opacity: 0.5)
            .environment(\.witlyFinger, finger)
            .environment(\.witlyTapRest, rest)
        #expect(try abs(alpha(of: pressed) - (isResting ? 1 : 0.5)) < 0.05)
    }
    
    @Test("Good and Not funny are fainter while the page can't be used, such as while it sends")
    func ratingWhileBusy() throws {
        let creation = WitlyCreation(id: "made-up", kind: .image, status: .done, createdAt: .now)
        let rating = WitlyCreationRatingView(creation: creation, store: .init(service: WitlyPreviewCreationService())).frame(width: 320, height: 50)
        let usual = try alpha(of: rating)
        #expect(usual > 0.2)
        #expect(try alpha(of: rating.disabled(true)) < usual * 0.7)
    }
    
    @Test("A page that pauses looks as before until that takes long")
    func pauseKeepsTheLook() throws {
        let creation = WitlyCreation(id: "made-up", kind: .image, status: .done, createdAt: .now)
        let store = WitlyCreationStore(service: WitlyPreviewCreationService())
        let buttons = VStack(spacing: 8) {
            WitlyMainButton(title: "Send") { }
            WitlyTextButton(title: "Make another") { }
            WitlyCreationRatingView(creation: creation, store: store)
            WitlySteadyButton("Save") { }.buttonStyle(WitlyRestingButtonStyle())
            WitlySteadyButton("Saved") { }.buttonStyle(WitlyRestingButtonStyle()).disabled(true)
        }
        .frame(width: 320)
        let usual = try bytes(of: buttons)
        #expect(try bytes(of: buttons.witlyPauses(true, isShown: false)) == usual)
        #expect(try bytes(of: buttons.witlyPauses(false, isShown: false)) == usual)
        #expect(try bytes(of: buttons.witlyPauses(true, isShown: true)) != usual)
    }
    
    @Test("A page that pauses takes no press from the first moment, and VoiceOver hears that its buttons are off", arguments: [false, true])
    func pauseTakesNoPress(isShown: Bool) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        for isPaused in [true, false] {
            let presses = Presses()
            window.rootViewController = UIHostingController(rootView: WitlyMainButton(title: "Send") { presses.count += 1 }
                .witlySteadyButtons()
                .witlyPauses(isPaused, isShown: isShown && isPaused))
            window.isHidden = false
            try await waitUntil { window.accessibleButton("Send") != nil }
            let button = try #require(window.accessibleButton("Send"))
            #expect(button.accessibilityTraits.contains(.notEnabled) == isPaused)
            _ = button.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(presses.count == (isPaused ? 0 : 1))
        }
    }
    
    @Test("When the connection is back the buttons of the question rest, so a tap on \"Log out anyway\" doesn't get a new code", arguments: [true, false])
    func questionRestsAfterOffline(isResting: Bool) async throws {
        let secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled)) // So that no question comes before the new code.
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectReturnValue = .failure(.failedUploadingForBackup)
        let reachability = CurrentValueSubject<HomeserverReachability, Never>(.unreachable)
        let clientProxy = ClientProxyMock(.init())
        clientProxy.homeserverReachabilityPublisher = reachability.asCurrentValuePublisher()
        clientProxy.secureBackupController = secureBackupController
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: .saveRecoveryKey)
        var newCodes = 0
        let cancellable = viewModel.actions.sink { action in
            if case .generateRecoveryKey = action {
                newCodes += 1
            }
        }
        defer { cancellable.cancel() }
        
        let page = SecureBackupLogoutConfirmationScreen(context: viewModel.context)
            .environment(\.witlyTapRestTime, isResting ? .seconds(60) : .zero)
            .environment(\.scenePhase, .active)
        try await withWindow(showing: page) { window in
            viewModel.context.send(viewAction: .logout)
            try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyLogoutAnyway) != nil }
            reachability.send(.reachable)
            try await waitUntil { window.accessibleButton(L10n.screenSignoutSaveRecoveryKeyActionGenerate) != nil }
            let newCode = try #require(window.accessibleButton(L10n.screenSignoutSaveRecoveryKeyActionGenerate))
            if isResting {
                _ = newCode.accessibilityActivate()
                // The rest has begun to count by then.
                try await Task.sleep(for: .milliseconds(300))
                _ = newCode.accessibilityActivate()
                try await Task.sleep(for: .milliseconds(300))
                #expect(newCodes == 0)
            } else {
                try await waitUntil {
                    _ = newCode.accessibilityActivate()
                    return newCodes > 0
                }
            }
        }
    }
    
    @Test("After a new code the page shows no \"Log out\" until the new backup is finished, upright and on its side",
          arguments: [UserInterfaceSizeClass.regular, .compact])
    func noLogOutBeforeTheNewBackup(height: UserInterfaceSizeClass) async throws {
        let (backup, backupIsDone) = AsyncStream<Void>.makeStream()
        defer { backupIsDone.finish() }
        let secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: .unknown))
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { _ in
            for await _ in backup { }
            return .success(())
        }
        let clientProxy = ClientProxyMock(.init())
        clientProxy.secureBackupController = secureBackupController
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: .witlyNoBackup,
                                                                      witlyFollowsRecovery: true, witlySlowTime: .seconds(600))
        let cancellable = viewModel.actions.sink { action in
            if case .witlyStartBackup(let continuation) = action {
                continuation.yield()
            }
        }
        defer { cancellable.cancel() }
        let logOuts = [UntranslatedL10n.screenWitlyAccountLogoutTitle, UntranslatedL10n.screenWitlyLogoutAnyway]
        let buttons = [UntranslatedL10n.screenWitlyLogoutOfflineStay, L10n.bannerSetUpRecoverySubmit, UntranslatedL10n.screenWitlyLogoutAnyway]
        try await withWindow(showing: SecureBackupLogoutConfirmationScreen(context: viewModel.context).environment(\.verticalSizeClass, height)) { window in
            try await waitUntil { buttons.allSatisfy { window.accessibleButton($0) != nil } }
            viewModel.context.send(viewAction: .generateRecoveryKey)
            try await waitUntil { viewModel.context.viewState.mode.witlyIsWaiting && logOuts.allSatisfy { window.accessibleButton($0) == nil } }
            backupIsDone.finish()
            try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyAccountLogoutTitle) != nil }
            #expect(viewModel.context.viewState.mode == .saveRecoveryKey)
        }
    }
    
    @Test("When the backup moves again \"Log out\" rests on the progress page, as \"Log out anyway\" stood there", arguments: [true, false])
    func progressRests(isResting: Bool) async throws {
        let clock = ManualClock()
        var uploadState: CurrentValueSubject<SecureBackupSteadyState, Never>?
        let secureBackupController = SecureBackupControllerMock(.init())
        secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = {
            uploadState = $0
            try? await Task.sleep(for: .seconds(600))
            return .success(())
        }
        let clientProxy = ClientProxyMock(.init())
        clientProxy.secureBackupController = secureBackupController
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: .saveRecoveryKey,
                                                                      witlyClock: clock)
        let page = SecureBackupLogoutConfirmationScreen(context: viewModel.context)
            .environment(\.witlyTapRestTime, isResting ? .seconds(60) : .zero)
            .environment(\.scenePhase, .active)
        try await withWindow(showing: page) { window in
            viewModel.context.send(viewAction: .logout)
            await clock.waitForScheduledSleep()
            clock.advance(by: .seconds(5))
            try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyLogoutAnyway) != nil }
            // A tap that counts looks for unsent messages first.
            let looks = clientProxy.witlyUnsentMessageCountCallsCount
            uploadState?.send(.uploading(uploadedKeyCount: 1, totalKeyCount: 2))
            try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyAccountLogoutTitle) != nil }
            let logOut = try #require(window.accessibleButton(UntranslatedL10n.screenWitlyAccountLogoutTitle))
            if isResting {
                _ = logOut.accessibilityActivate()
                try await Task.sleep(for: .milliseconds(200))
                #expect(clientProxy.witlyUnsentMessageCountCallsCount == looks)
            } else {
                try await waitUntil {
                    _ = logOut.accessibilityActivate()
                    return clientProxy.witlyUnsentMessageCountCallsCount > looks
                }
            }
        }
    }
    
    @Test("When the recovery is no longer in order only \"Log out\" stays on the page, upright and on its side", arguments: [UserInterfaceSizeClass.regular, .compact])
    func onlyLogOutWithoutARecoveryInOrder(height: UserInterfaceSizeClass) async throws {
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.enabled)
        let secureBackupController = SecureBackupControllerMock(.init())
        secureBackupController.recoveryState = recoveryState.asCurrentValuePublisher()
        let clientProxy = ClientProxyMock(.init())
        clientProxy.secureBackupController = secureBackupController
        let viewModel = SecureBackupLogoutConfirmationScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: .saveRecoveryKey,
                                                                      witlyFollowsRecovery: true)
        let codeButtons = [L10n.screenSignoutSaveRecoveryKeyActionCheck, L10n.screenSignoutSaveRecoveryKeyActionGenerate]
        try await withWindow(showing: SecureBackupLogoutConfirmationScreen(context: viewModel.context).environment(\.verticalSizeClass, height)) { window in
            try await waitUntil { codeButtons.allSatisfy { window.accessibleButton($0) != nil } }
            recoveryState.send(.incomplete)
            try await waitUntil { codeButtons.allSatisfy { window.accessibleButton($0) == nil } }
            #expect(window.accessibleButton(UntranslatedL10n.screenWitlyAccountLogoutTitle) != nil)
            #expect(viewModel.context.viewState.mode == .saveRecoveryKey)
        }
    }
    
    @Test("While it is busy \"Log out\" has the grey of our other main buttons, in light and dark", arguments: [(ColorScheme.light, [0xED, 0xEF, 0xF2]), (.dark, [0x39, 0x3B, 0x42])])
    func busyLogOut(scheme: ColorScheme, grey: [Int]) throws {
        let renderer = ImageRenderer(content: WitlyLogOutButton(isBusy: true) { }.frame(width: 300).environment(\.colorScheme, scheme))
        let image = try #require(renderer.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let sRGB = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: sRGB,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // In the middle of its height, 20 points from its left end, where no word is.
        context.draw(image, in: .init(x: -20, y: -image.height / 2, width: image.width, height: image.height))
        for (part, wanted) in zip(pixel, grey) {
            #expect(abs(Int(part) - wanted) <= 3, "\(pixel)")
        }
    }
    
    // MARK: - "Stop making this picture?"
    
    @Observable
    final class Asking {
        var creation: WitlyCreation? = .init(id: "made-up", kind: .image, status: .running, prompt: "A cape", createdAt: .now)
        @ObservationIgnored var closed: ContinuousClock.Instant?
        @ObservationIgnored var stopped: [ContinuousClock.Instant] = []
    }
    
    private struct AskingView: View {
        let asking: Asking
        
        var body: some View {
            let creation = Binding {
                asking.creation
            } set: { new in
                asking.creation = new
                asking.closed = .now
            }
            Text("Making")
                .witlyAsksToStop()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .witlyStopQuestion(about: creation, named: { _ in "picture" }, onStop: { _ in asking.stopped.append(.now) })
        }
    }
    
    @Test("After \"Stop\" the card fades first, as after every other answer, and only then it is stopped, once")
    func stopsOnceTheCardHasFaded() async throws {
        let asking = Asking()
        try await withWindow(showing: AskingView(asking: asking)) { window in
            let button = try await pulled(L10n.actionStop, in: window)
            #expect(button.accessibilityActivate())
            try await waitUntil { !asking.stopped.isEmpty }
            #expect(asking.creation == nil)
            let (closed, stopped) = try (#require(asking.closed), #require(asking.stopped.first))
            #expect(closed.duration(to: stopped) >= WitlyQuestionFade.time)
            try await Task.sleep(for: .milliseconds(300))
            #expect(asking.stopped.count == 1)
        }
    }
    
    // MARK: - The titles of the reports
    
    @Test("The pages that report a chat or a message have a title that fits the bar")
    func reportTitles() {
        for title in [UntranslatedL10n.screenWitlyChatReportTitle, UntranslatedL10n.screenWitlyChatReportMessageTitle] {
            #expect(title == "Report")
            // "Report message" was cut to this between "Cancel" and "Send report", on an iPhone as wide as the SE.
            #expect(width(title) < width("Report me…"))
        }
    }
    
    // MARK: - Helpers
    
    private func bytes(of view: some View) throws -> [UInt8] {
        let image = try #require(ImageRenderer(content: view).cgImage)
        let (width, height) = (image.width, image.height)
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: .init(x: 0, y: 0, width: width, height: height))
        let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: bytes, count: width * height * 4))
    }
    
    /// Of all of the view, on average.
    private func alpha(of view: some View) throws -> Double {
        let image = try #require(ImageRenderer(content: view).cgImage)
        let (width, height) = (image.width, image.height)
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: .init(x: 0, y: 0, width: width, height: height))
        let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        let sum = (0..<width * height).reduce(0) { $0 + Int(bytes[$1 * 4 + 3]) }
        return Double(sum) / Double(width * height * 255)
    }
    
    private func width(_ title: String) -> CGFloat {
        (title as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]).width
    }
    
    /// Also what has to stay as long as the view does.
    private func view(of sheet: Sheet) -> (AnyView, [Any]) {
        let press = { presses.count += 1 }
        switch sheet {
        case .signOut:
            let device = WitlyDevice(id: "made-up", name: "iPhone 13", lastActiveAt: nil, isThisDevice: false)
            let viewModel = WitlyDevicesViewModel(ownDeviceID: "this-one", service: Devices { [presses] in presses.count += 1 },
                                                  initialState: .init(list: .loaded([device]), bindings: .init(pendingSignOut: .one(device))))
            return (AnyView(WitlySignOutQuestion(request: .one(device), context: viewModel.context)), [viewModel])
        case .removeMessage:
            return (AnyView(RedactConfirmationView { _ in press() }), [])
        case .removeMedia:
            let viewModel = TimelineMediaPreviewRedactConfirmationView_Previews.viewModel
            guard case .media(let item) = viewModel.state.currentItem else { fatalError("It shows a picture") }
            return (AnyView(TimelineMediaPreviewRedactConfirmationView(item: item, context: viewModel.context)), [])
        case .invite:
            return (AnyView(SendInviteConfirmationView(userToInvite: .init(user: .mockBob, isUnknown: false), mediaProvider: nil, onInvite: press)), [])
        case .sendFailure:
            let viewModel = ResolveVerifiedUserSendFailureScreenViewModel(failure: .changedIdentity(users: ["@alice:matrix.org"]), sendHandle: .mock,
                                                                          roomProxy: JoinedRoomProxyMock(.init()),
                                                                          userIndicatorController: UserIndicatorControllerMock())
            let cancellable = viewModel.actionsPublisher.sink { _ in press() }
            return (AnyView(ResolveVerifiedUserSendFailureScreen(context: viewModel.context)), [viewModel, cancellable])
        case .chatMenu:
            let slide = WitlyMenuSlide()
            let items = [WitlyMenuItem(id: "info", icon: .compound(\.info), title: UntranslatedL10n.screenWitlyChatInfoTitle)]
            return (AnyView(WitlyMenuCard(items: items, slide: slide, identifier: "menu", onChoose: { _ in press() }, onClose: { })), [slide])
        case .mascotMenu:
            return (AnyView(WitlyMascotMenu(hasIdea: true) { _ in press() }), [])
        case .apps:
            return (AnyView(WitlyInboxAppsSheet(app: .constant(nil), apps: WitlyInboxApp.list([.whatsapp]), onAddApp: press)), [])
        case .needs:
            return (AnyView(WitlyBoardNeedsSheet(needs: [.saveCode]) { _ in press() }), [])
        }
    }
    
    /// SwiftUI tells of its buttons only if something asks for them.
    private func withWindow(showing view: some View, _ body: (UIWindow) async throws -> Void) async throws {
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        defer { window.isHidden = true }
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        try await body(window)
    }
    
    /// The button with this label, right after a finger has pulled at the sheet.
    private func pulled(_ label: String, in window: UIWindow) async throws -> NSObject {
        // The button can be found before the finger is watched, so it waits for both.
        try await waitUntil { window.watchedFinger != nil }
        try await waitUntil { window.accessibleButton(label) != nil }
        let finger = try #require(window.watchedFinger)
        let button = try #require(window.accessibleButton(label))
        finger.touched(at: 400)
        finger.moved(to: 440)
        finger.lifted()
        try #require(finger.isScrolling())
        return button
    }
}
