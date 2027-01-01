//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The second of two taps on "Undo" must not press what lies below the notice. One after the other, as all stop taps at the same place.
@Suite(.serialized)
struct WitlyTapsAfterNoticeTests {
    private let window: UIWindow
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
    }
    
    @Test("On a page, a tap where the notice stood does nothing for a moment, and one beside it still counts")
    func page() async throws {
        defer { window.isHidden = true }
        let notice = Notice()
        window.rootViewController = UIHostingController(rootView: Page(notice: notice))
        window.isHidden = false
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        try await waitUntil { notice.place?.frame?.contains(center) == true }
        // Undo itself can be tapped, once the test before is over.
        try await waitUntil { !isStopped(at: center) }
        
        let start = ContinuousClock.now
        notice.id = nil
        try await waitUntil { isStopped(at: center) }
        #expect(!isStopped(at: .init(x: center.x, y: center.y + 150)))
        try await waitUntil { !isStopped(at: center) }
        #expect(start.duration(to: .now) >= WitlyRestTime.undo)
    }
    
    @Test("A tap on the button counts at once, before its notice has gone")
    func tapped() async throws {
        defer { window.isHidden = true }
        let notice = Notice()
        window.rootViewController = UIHostingController(rootView: Page(notice: notice))
        window.isHidden = false
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        try await waitUntil { notice.place?.frame?.contains(center) == true && !isStopped(at: center) }
        notice.place?.takeTaps()
        try await waitUntil { isStopped(at: center) }
    }
    
    @Test("In a list that can be answered no tap counts for a moment once a row goes, but one that comes stops nothing")
    func rows() async throws {
        defer { window.isHidden = true }
        let list = Rows()
        window.rootViewController = UIHostingController(rootView: RowsPage(list: list))
        window.isHidden = false
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        try await waitUntil { list.isShown && !isStopped(at: center) }
        
        list.ids = ["a", "b", "c"]
        try await Task.sleep(for: .milliseconds(200))
        #expect(!isStopped(at: center))
        
        let start = ContinuousClock.now
        list.ids = ["b", "c"]
        try await waitUntil { isStopped(at: center) }
        #expect(!isStopped(at: .init(x: center.x, y: center.y + 150)), "Only in the list")
        try await waitUntil { !isStopped(at: center) }
        #expect(start.duration(to: .now) >= WitlyRestTime.question)
        
        // Such as another question that is open.
        list.isPaused = true
        list.ids = ["c"]
        try await Task.sleep(for: .milliseconds(200))
        #expect(!isStopped(at: center))
    }
    
    @Test("In the past questions of Ask Witly no tap counts for a moment once one is deleted, in both looks", arguments: [true, false])
    func pastQuestionGoes(isNewLook: Bool) async throws {
        defer { window.isHidden = true }
        let assistant = WitlyAssistant.preview(history: .init(saved: .samples))
        let list = WitlyAskHistoryList(conversation: assistant.conversation(for: .inbox), assistant: assistant)
        let page = if isNewLook {
            AnyView(NavigationStack { WitlyPastQuestionsPage(list: list) })
        } else {
            AnyView(WitlyAskHistoryView(list: list))
        }
        window.rootViewController = UIHostingController(rootView: page)
        window.isHidden = false
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        try await waitUntil { list.conversations.count == 2 && !isStopped(at: center) }
        // Until the rows are there.
        try await Task.sleep(for: .milliseconds(500))
        #expect(!isStopped(at: center), "Rows that come stop nothing")
        
        let first = try #require(list.conversations.first)
        let start = ContinuousClock.now
        await list.delete(first)
        #expect(list.conversations.count == 1)
        try await waitUntil { isStopped(at: center) }
        try await waitUntil { !isStopped(at: center) }
        #expect(start.duration(to: .now) >= WitlyRestTime.question)
    }
    
    /// As with a slow server: the first one goes only now.
    @Test("A past question that goes while the next one is asked about doesn't stop the answer, in both looks", arguments: [true, false])
    func pastQuestionGoesBehindAnAlert(isNewLook: Bool) async throws {
        defer { window.isHidden = true }
        let assistant = WitlyAssistant.preview(history: .init(saved: .samples))
        let list = WitlyAskHistoryList(conversation: assistant.conversation(for: .inbox), assistant: assistant)
        let page = if isNewLook {
            AnyView(NavigationStack { WitlyPastQuestionsPage(list: list) })
        } else {
            AnyView(WitlyAskHistoryView(list: list))
        }
        window.rootViewController = UIHostingController(rootView: page)
        window.isHidden = false
        // SwiftUI tells of its buttons only if something asks for them.
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        let title = isNewLook ? UntranslatedL10n.screenWitlyAskPastDelete : UntranslatedL10n.screenWitlyAskHistoryDeleteAll
        try await waitUntil { list.conversations.count == 2 && window.accessibleButton(title) != nil && !isStopped(at: center) }
        
        let button = try #require(window.accessibleButton(title))
        #expect(button.accessibilityActivate())
        try await waitUntil { window.rootViewController.map(showsAlert) == true }
        // Until it stands.
        try await Task.sleep(for: .milliseconds(500))
        
        let first = try #require(list.conversations.first)
        await list.delete(first)
        #expect(list.conversations.count == 1)
        var wasStopped = false
        for _ in 0..<30 {
            wasStopped = wasStopped || isStopped(at: center)
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!wasStopped)
        #expect(window.rootViewController.map(showsAlert) == true, "It is still open")
    }
    
    @Test("No tap counts for a moment once an alert has closed, as its rows can go later, but it can be answered at once")
    func alertCloses() async throws {
        defer { window.isHidden = true }
        let alert = Alert()
        window.rootViewController = UIHostingController(rootView: AlertPage(alert: alert))
        window.isHidden = false
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        try await waitUntil { alert.isShown && !isStopped(at: center) }
        
        alert.isPresented = true
        try await Task.sleep(for: .milliseconds(200))
        #expect(!isStopped(at: center))
        alert.isPresented = false
        try await waitUntil { isStopped(at: center) }
        try await waitUntil { !isStopped(at: center) }
    }
    
    @Test("Once Send has turned into the microphone, that takes no tap for a moment. Send never waits. With both bars for a voice message", arguments: [true, false])
    func microphoneAfterSend(hasNewBar: Bool) async throws {
        defer { window.isHidden = true }
        let composer = ComposerToolbarViewModel.mock()
        // SwiftUI tells of its buttons only if something asks for them.
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        let microphone = try await showMicrophone(of: composer, hasNewBar: hasNewBar)
        func write(_ text: String) {
            composer.context.plainComposerText = .init(string: text)
        }
        
        write("on my way")
        try await waitUntil { window.accessibleButton(L10n.actionSend) != nil }
        #expect(!isStopped(at: microphone))
        
        let start = ContinuousClock.now
        write("")
        try await waitUntil { isStopped(at: microphone) }
        #expect(!isStopped(at: .init(x: window.bounds.midX, y: microphone.y)), "The field takes every tap")
        
        // Whoever writes on at once can send at once. The time of the stop itself isn't over for a tap that began then.
        write("and hungry")
        try await waitUntil { !WitlyLateTaps.shared.stopsTap(at: microphone, begunAt: start) }
        #expect(start.duration(to: .now) < WitlyRestTime.question + WitlyRestTime.delivery)
        
        let second = ContinuousClock.now
        write("")
        try await waitUntil { isStopped(at: microphone) }
        try await waitUntil { !isStopped(at: microphone) }
        #expect(second.duration(to: .now) >= WitlyRestTime.question)
        
        // A voice message that is thrown away.
        composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: AudioRecorderState())))
        try await Task.sleep(for: .milliseconds(300))
        composer.process(timelineAction: .setMode(mode: .default))
        try await Task.sleep(for: .milliseconds(300))
        #expect(!isStopped(at: microphone))
        
        // One that is sent.
        let player = AudioPlayerState(id: .recorderPreview, title: L10n.commonVoiceMessage, duration: 10)
        composer.process(timelineAction: .setMode(mode: .previewVoiceMessage(state: player, waveform: .data([0.5, 1, 0.5]), isUploading: true)))
        try await Task.sleep(for: .milliseconds(300))
        #expect(!isStopped(at: microphone))
        composer.process(timelineAction: .setMode(mode: .default))
        try await waitUntil { isStopped(at: microphone) }
        try await waitUntil { !isStopped(at: microphone) }
    }
    
    @Test("What takes the place of the microphone, and Send in place of Stop, takes no tap for a moment. Send for a text does at once", arguments: [true, false])
    func voiceMessageButtons(hasNewBar: Bool) async throws {
        defer { window.isHidden = true }
        let composer = ComposerToolbarViewModel.mock()
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        let end = try await showMicrophone(of: composer, hasNewBar: hasNewBar)
        let player = AudioPlayerState(id: .recorderPreview, title: L10n.commonVoiceMessage, duration: 10)
        let stopped = ComposerMode.previewVoiceMessage(state: player, waveform: .data([0.5, 1, 0.5]), isUploading: false)
        
        // Stop in today's look, and Send in ours.
        let start = ContinuousClock.now
        composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: AudioRecorderState())))
        try await waitUntil { isStopped(at: end) }
        #expect(!isStopped(at: .init(x: window.bounds.midX, y: end.y)), "Only the button at the end")
        try await waitUntil { !isStopped(at: end) }
        #expect(start.duration(to: .now) >= WitlyRestTime.shortestRecording)
        
        let second = ContinuousClock.now
        composer.process(timelineAction: .setMode(mode: stopped))
        if hasNewBar {
            // Send was there before.
            try await Task.sleep(for: .milliseconds(200))
            #expect(!isStopped(at: end))
        } else {
            try await waitUntil { isStopped(at: end) }
            try await waitUntil { !isStopped(at: end) }
            #expect(second.duration(to: .now) >= WitlyRestTime.question)
        }
        composer.process(timelineAction: .setMode(mode: .default))
        try await Task.sleep(for: .milliseconds(300))
        
        // Send for a text stands there while the rest of the recording would go on.
        let third = ContinuousClock.now
        composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: AudioRecorderState())))
        try await waitUntil { isStopped(at: end) }
        composer.context.plainComposerText = .init(string: "on my way")
        composer.process(timelineAction: .setMode(mode: .default))
        try await waitUntil { !WitlyLateTaps.shared.stopsTap(at: end, begunAt: third) }
        #expect(third.duration(to: .now) < WitlyRestTime.shortestRecording + WitlyRestTime.delivery)
        
        // It gives way to a recording too, if it was typed while the recorder started. First the rest from before has to be over.
        try await Task.sleep(for: .seconds(1))
        composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: AudioRecorderState())))
        try await waitUntil { isStopped(at: end) }
    }
    
    #if DEBUG
    /// `WitlyBlockUITests` can't show it on a fast iPhone: the sheet takes its first tap hardly sooner than its rest is over.
    @Test("On Requests no tap counts for a moment once the sheet of an invitation opens")
    func invitationOpens() async throws {
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: WitlyMadeUpRequestsScreen().view)
        window.isHidden = false
        // SwiftUI tells of its buttons only if something asks for them.
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        try await waitUntil { window.accessibleButton("Park run") != nil && !isStopped(at: center) }
        let row = try #require(window.accessibleButton("Park run"))
        
        let start = ContinuousClock.now
        #expect(row.accessibilityActivate())
        try await waitUntil { isStopped(at: center) }
        // Or nothing has opened.
        try await waitUntil { window.accessibleButton(L10n.actionDecline) != nil }
        try await waitUntil { !isStopped(at: center) }
        #expect(start.duration(to: .now) >= WitlyRestTime.question)
    }
    
    /// A tap that comes while the sheet is on its way can be lost, so the time from when it began to open isn't enough.
    @Test("A sheet takes no answer until it has stood for 0.7 seconds. Cancel works at once, and the Make sheet waits no longer than before",
          arguments: [.requests, .search, .make] as [OpenedSheet])
    func sheetStands(_ sheet: OpenedSheet) async throws {
        defer { window.isHidden = true }
        let opening = Opening()
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        window.rootViewController = switch sheet {
        case .requests: UIHostingController(rootView: WitlyMadeUpRequestsScreen().view)
        case .search: UIHostingController(rootView: SearchPage(opening: opening))
        case .make: UIHostingController(rootView: MakePage(opening: opening))
        }
        window.isHidden = false
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        try await waitUntil { (opening.isShown || window.accessibleButton("Park run") != nil) && !isStopped(at: center) }
        #expect(presented(from: window.rootViewController) == nil)
        
        let start = ContinuousClock.now
        switch sheet {
        case .requests: #expect(window.accessibleButton("Park run")?.accessibilityActivate() == true)
        case .search: opening.question = .join(HomeScreenRoom(summary: WitlyMadeUp.waiting[2]))
        case .make: opening.isMaking = true
        }
        try await waitUntil {
            guard let sheet = presented(from: window.rootViewController) else { return false }
            return sheet.viewIfLoaded?.window != nil && !sheet.isBeingPresented && sheet.transitionCoordinator == nil
        }
        let stood = ContinuousClock.now
        // It is seen here a little late, or a little sooner than the sheet itself hears of it.
        try await Task.sleep(for: .milliseconds(50))
        #expect(!WitlyLateTaps.shared.stopsTap(at: .init(x: 1, y: 1), begunAt: stood + .milliseconds(500)))
        guard sheet != .make else {
            #expect(!WitlyLateTaps.shared.stopsTap(at: center, begunAt: stood + .milliseconds(500)))
            return
        }
        let answers = try #require(middle(of: .answers, in: window))
        #expect(WitlyLateTaps.shared.stopsTap(at: answers, begunAt: stood + .milliseconds(500)))
        #expect(!WitlyLateTaps.shared.stopsTap(at: answers, begunAt: stood + .milliseconds(800)))
        let cancel = try #require(middle(of: .wayOut, in: window))
        #expect(!WitlyLateTaps.shared.stopsTap(at: cancel, begunAt: start + .milliseconds(100)))
    }
    #endif
    
    /// Its window lets every tap through to the page where nothing is drawn, so the window of the page has to stop them.
    @Test("Above every page, a tap where the notice stood does nothing for a moment")
    func abovePages() async throws {
        defer { window.isHidden = true }
        let controller = UserIndicatorController()
        controller.window = window
        window.isHidden = false
        try await waitUntil { window.safeAreaInsets.top > 0 }
        // In the notice, which stands 24 above the bottom.
        let point = CGPoint(x: window.bounds.midX, y: window.bounds.maxY - window.safeAreaInsets.bottom - 24 - 20)
        try await waitUntil { !keepsTap(at: point) }
        
        controller.showWitlyNotice(.init(text: "Blocked in Witly", button: "Undo block") { })
        try await waitUntil { keepsTap(at: point) }
        // Until it goes at once.
        try await Task.sleep(for: .seconds(controller.minimumDisplayDuration + 0.2))
        
        let start = ContinuousClock.now
        controller.activeIndicator?.witlyUndo?.onUndo?()
        #expect(controller.activeIndicator == nil)
        try await waitUntil { isStopped(at: point) }
        try await waitUntil { !isStopped(at: point) }
        #expect(start.duration(to: .now) >= WitlyRestTime.undo)
    }
    
    /// It is here because it stops taps everywhere, and these tests run one after the other.
    @Test("The Make sheet takes no tap for a moment once it opens, and nor does what is above it")
    func makeSheet() async throws {
        defer { window.isHidden = true }
        let corner = CGPoint(x: 1, y: 1)
        try await waitUntil { !isStopped(at: corner) }
        let start = ContinuousClock.now
        window.rootViewController = UIHostingController(rootView: WitlyMakeSheet(assistant: WitlyMadeUp.assistant(),
                                                                                 draft: .init(scope: .inbox, kind: .meme)) { _ in })
        window.isHidden = false
        try await waitUntil { isStopped(at: corner) }
        try await waitUntil { !isStopped(at: corner) }
        #expect(start.duration(to: .now) >= WitlyRestTime.makeSheet)
    }
    
    #if DEBUG
    @Test("On the options of Make no tap counts for a moment once a chosen photo goes, but Done does")
    func photosOfMake() async throws {
        defer { window.isHidden = true }
        let assistant = WitlyAssistant(askService: WitlyPreviewAskService(),
                                       creationService: WitlyPreviewCreationService(creations: [], makeKinds: WitlyMadeUp.kinds),
                                       historyService: WitlyPreviewAskHistoryService(),
                                       loadCredits: { .init(tokensRemaining: 50000, tokensAllocated: 2_000_000) },
                                       sources: WitlyPreviewSourceLoader())
        await assistant.refresh()
        let draft = WitlyCreationDraft(scope: .inbox, prompt: "A bigger stage", photos: [.preview(.systemTeal), .preview(.systemOrange), .preview(.systemIndigo)])
        let form = WitlyMakeForm(draft: draft, store: assistant.creations, credits: assistant.credits)
        window.rootViewController = UIHostingController(rootView: WitlyMakeSheet(assistant: assistant, form: form, page: .options) { _ in })
        window.isHidden = false
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        try await removesOneAtATime { form.usedPhotos.count }
        
        let done = try #require(window.accessibleButton(L10n.actionDone)).accessibilityFrame
        try form.removePhoto(#require(form.usedPhotos.first))
        try await Task.sleep(for: .milliseconds(200))
        #expect(!isStopped(at: .init(x: done.midX, y: done.midY)))
    }
    #endif
    
    @Test("In today's tool no tap counts for a moment once a photo goes")
    func photosOfTodaysTool() async throws {
        defer { window.isHidden = true }
        let draft = WitlyCreationDraft(scope: .inbox, prompt: "A bigger stage", photos: [.preview(.systemTeal), .preview(.systemOrange), .preview(.systemIndigo)])
        let tool = WitlyCreationToolView(draft: draft, assistant: .preview(), style: .sheet) { _ in }
        window.rootViewController = UIHostingController(rootView: ScrollView { tool.padding(16) })
        window.isHidden = false
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        try await removesOneAtATime { draft.usedPhotos.count }
    }
    
    // MARK: - Helpers
    
    /// - Returns: its middle, where Send and Stop come too.
    private func showMicrophone(of composer: ComposerToolbarViewModel, hasNewBar: Bool) async throws -> CGPoint {
        window.rootViewController = UIHostingController(rootView: ComposerToolbar(context: composer.context)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .environment(\.witlyShowsPlusMenu, hasNewBar))
        window.isHidden = false
        try await waitUntil { window.accessibleButton(L10n.a11yVoiceMessageRecord) != nil }
        // Until it stands.
        try await Task.sleep(for: .milliseconds(500))
        let button = try #require(window.accessibleButton(L10n.a11yVoiceMessageRecord)).accessibilityFrame
        let middle = CGPoint(x: button.midX, y: button.midY)
        try await waitUntil { !isStopped(at: middle) }
        return middle
    }
    
    /// Presses the first "Remove photo". The next photo comes to its place, and that takes no tap until the rest is over.
    private func removesOneAtATime(count: () -> Int) async throws {
        let name = UntranslatedL10n.screenWitlyCreateRemovePhoto
        try await waitUntil { window.accessibleButton(name) != nil }
        // Until all that moves as it opens stands still, and its own rest is over.
        try await Task.sleep(for: .seconds(1))
        let button = try #require(window.accessibleButton(name))
        let place = CGPoint(x: button.accessibilityFrame.midX, y: button.accessibilityFrame.midY)
        try #require(!isStopped(at: place))
        let before = count()
        
        let start = ContinuousClock.now
        #expect(button.accessibilityActivate())
        try await waitUntil { isStopped(at: place) }
        let after = count()
        #expect(after == before - 1)
        try await waitUntil { !isStopped(at: place) }
        #expect(start.duration(to: .now) >= WitlyRestTime.question)
    }
    
    @Observable
    fileprivate final class Notice {
        var id: UUID? = .init()
        @ObservationIgnored var place: WitlyNoticePlace?
    }
    
    private struct Page: View {
        let notice: Notice
        
        var body: some View {
            Color.white
                .overlay {
                    ZStack {
                        if notice.id != nil {
                            WitlyUndoNotice(text: "Muted in Witly") { }
                                .background { PlaceReader(notice: notice) }
                                .transition(.identity)
                        }
                    }
                    .witlyTakesTapsAfterNotice(notice.id)
                }
                .ignoresSafeArea()
        }
    }
    
    private struct PlaceReader: View {
        @Environment(\.witlyNoticePlace) private var place
        
        let notice: Notice
        
        var body: some View {
            Color.clear.onAppear { notice.place = place }
        }
    }
    
    @Observable
    fileprivate final class Rows {
        var ids = ["a", "b"]
        var isPaused = false
        @ObservationIgnored var isShown = false
    }
    
    private struct RowsPage: View {
        let list: Rows
        
        var body: some View {
            Color.white
                .frame(width: 200, height: 200)
                .witlyRestsWhenRowsGo(list.ids, isPaused: list.isPaused)
                .onAppear { list.isShown = true }
        }
    }
    
    @Observable
    fileprivate final class Alert {
        var isPresented = false
        @ObservationIgnored var isShown = false
    }
    
    private struct AlertPage: View {
        let alert: Alert
        
        var body: some View {
            Color.white
                .witlyRestsOnceClosed(alert.isPresented)
                .onAppear { alert.isShown = true }
        }
    }
    
    private func showsAlert(_ controller: UIViewController) -> Bool {
        controller is UIAlertController || controller.presentedViewController is UIAlertController || controller.children.contains { showsAlert($0) }
    }
    
    #if DEBUG
    nonisolated enum OpenedSheet {
        case requests, search, make
    }
    
    @Observable
    fileprivate final class Opening {
        var question: WitlyRequestsScreen.Question?
        var isMaking = false
        @ObservationIgnored var isShown = false
    }
    
    /// As in Chats and on Find a chat.
    private struct SearchPage: View {
        @Bindable var opening: Opening
        
        private let answers: WitlyInvitationAnswers
        
        /// Its answers are made here, as `WitlyInvitationAnswer.maker` has none while `WITLY_BLOCK` is off.
        init(opening: Opening) {
            self.opening = opening
            let userSession = UserSessionMock(.init(clientProxy: WitlyMadeUp.clientProxy))
            answers = WitlyInvitationAnswers(makeAnswer: { userID, roomID in
                WitlyInvitationAnswer(userID: userID, roomID: roomID, userSession: userSession,
                                      blocking: WitlyBlocking(clientProxy: userSession.clientProxy),
                                      userIndicatorController: UserIndicatorControllerMock())
            }, canReport: { false }, accept: { _ in }, decline: { _ in })
        }
        
        var body: some View {
            Color.white
                .modifier(WitlyFoundInvitationSheet(question: $opening.question, answers: answers, words: "Park run") { _ in true })
                .onAppear { opening.isShown = true }
        }
    }
    
    private struct MakePage: View {
        @Bindable var opening: Opening
        
        var body: some View {
            Color.white
                .sheet(isPresented: $opening.isMaking) {
                    WitlyMakeSheet(assistant: WitlyMadeUp.assistant(), draft: .init(scope: .inbox, kind: .meme)) { _ in }
                }
                .onAppear { opening.isShown = true }
        }
    }
    
    private func middle(of part: WitlySheetPart, in view: UIView) -> CGPoint? {
        if let place = view as? WitlySheetPlace.Place, place.part == part {
            return place.convert(CGPoint(x: place.bounds.midX, y: place.bounds.midY), to: nil)
        }
        return view.subviews.lazy.compactMap { middle(of: part, in: $0) }.first
    }
    
    private func presented(from page: UIViewController?) -> UIViewController? {
        page?.presentedViewController ?? page?.children.lazy.compactMap { presented(from: $0) }.first
    }
    #endif
    
    private func isStopped(at point: CGPoint) -> Bool {
        WitlyLateTaps.shared.stopsTap(at: point)
    }
    
    /// As `PassthroughWindow` decides it.
    private func keepsTap(at point: CGPoint) -> Bool {
        guard let root = window.rootViewController?.view else { return false }
        if #available(iOS 26, *) {
            guard let name = root.layer.hitTest(point)?.name else { return true }
            return name.starts(with: "@")
        } else {
            let hit = window.hitTest(point, with: nil)
            return WitlyNoticeTaps.target(at: point, in: window, hit: hit) != nil || (hit != nil && hit != window && hit != root)
        }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
