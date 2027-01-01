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
