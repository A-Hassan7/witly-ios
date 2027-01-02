//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Wherever a finger pulls at the Make sheet something has to scroll, or it pulls at the sheet itself, which stopped the app on an iPhone SE
/// with iOS 27.3. What the pull does there is in `WitlySheetHeightUITests`.
struct WitlyMakeFrameTests {
    private let window: UIWindow
    /// The top of the sheet, below the status bar.
    private let sheet = UIView()
    private let head = UIView()
    private let foot = UIView()
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
    }
    
    @Test("A finger finds something that scrolls and bounces everywhere, also on the title and on the foot", arguments: [100, 1500] as [CGFloat])
    func everywhere(contentHeight: CGFloat) async throws {
        defer { window.isHidden = true }
        try await show(contentHeight: contentHeight)
        for y in stride(from: frame(of: head).minY + 2, to: frame(of: foot).maxY, by: 8) {
            let scrollView = scrollView(around: window.hitTest(.init(x: window.bounds.midX, y: y), with: nil))
            #expect(scrollView?.isScrollEnabled == true, "at \(y)")
            #expect(scrollView?.alwaysBounceVertical == true, "at \(y)")
        }
    }
    
    @Test("The title and the foot stay where they are while a finger pulls at them")
    func stays() async throws {
        defer { window.isHidden = true }
        try await show(contentHeight: 1500)
        // Before any pull they are at the edges of the sheet, so nothing holds them in a wrong place.
        #expect(abs(frame(of: head).minY - frame(of: sheet).minY) < 1)
        #expect(abs(frame(of: foot).maxY - (frame(of: sheet).maxY - 24)) < 1)
        for part in [head, foot] {
            let before = frame(of: part)
            let scrollView = try #require(scrollView(around: part))
            #expect(abs(scrollView.bounds.height - scrollView.contentSize.height) < 1)
            scrollView.contentOffset.y = 40
            // Only what isn't held in its place moves, and at once.
            try await Task.sleep(for: .milliseconds(200))
            #expect(scrollView.contentOffset.y == 40)
            #expect(abs(frame(of: part).minY - before.minY) < 1)
        }
    }
    
    @Test("The sheet is as high as all of it")
    func height() async throws {
        defer { window.isHidden = true }
        let heights = Heights()
        try await show(contentHeight: 100) { heights.last = $0 }
        // With the 8 above and the 24 below the foot. iOS adds the room of the home indicator itself.
        try await waitUntil { abs(heights.last - (54 + 100 + 8 + 60 + 24 - 34)) < 1 }
    }
    
    @Test("The page is a new one once the typing ends, and never when it begins, as the field would lose the focus")
    func newAfterTyping() {
        let turns = WitlyMakeTurns()
        let counts = [false, true, true, false, false, true, false].map { turns.count(isEditing: $0, isNewAfterTyping: true) }
        #expect(counts == [0, 0, 0, 1, 1, 1, 2])
    }
    
    @Test("The page stays where the sheet has all of the height, and with VoiceOver or a hardware keyboard, also if that is switched on or off later")
    func sameAfterTyping() {
        let turns = WitlyMakeTurns()
        let counts = [true, false, true, false].map { turns.count(isEditing: $0, isNewAfterTyping: false) }
        #expect(counts == [0, 0, 0, 0])
        #expect(turns.count(isEditing: false, isNewAfterTyping: true) == 0)
    }
    
    @Test("What is on the page is made anew once the typing ends, and the height it asks for never falls below that of its parts")
    func newPage() async throws {
        defer { window.isHidden = true }
        let made = Made()
        let heights = Heights()
        func page(isEditing: Bool, hasKeyboard: Bool = true) -> some View {
            WitlyMakeFrame(isEditing: isEditing, hasKeyboard: hasKeyboard) { heights.all.append($0) } head: {
                Color.red.frame(height: 54)
            } content: {
                Counted(made: made).frame(height: 100)
            } foot: {
                Color.red.frame(height: 60)
            }
            .environment(\.witlyMakeRoom, .init())
            .environment(\.verticalSizeClass, .regular)
            .dynamicTypeSize(.large)
        }
        let host = UIHostingController(rootView: page(isEditing: false))
        try await place(host)
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 24 - 34)) < 1 } == true }
        #expect(made.count == 1)
        host.rootView = page(isEditing: true)
        // The 24 below the foot are 10 then, and the home indicator has no room.
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 10)) < 1 } == true }
        #expect(made.count == 1)
        heights.all = []
        host.rootView = page(isEditing: false)
        try await waitUntil { made.count == 2 }
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 24 - 34)) < 1 } == true }
        #expect(heights.all.allSatisfy { $0 > 190 })
        
        // With a hardware keyboard it stays, so that Tab goes on from where it is.
        host.rootView = page(isEditing: true, hasKeyboard: false)
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 10)) < 1 } == true }
        host.rootView = page(isEditing: false, hasKeyboard: false)
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 24 - 34)) < 1 } == true }
        #expect(made.count == 2)
    }
    
    @Test("The height it starts with leaves out the room of the home indicator too, or the sheet is too high should it stay at that",
          arguments: [0, 34] as [CGFloat])
    func startHeight(bottomInset: CGFloat) {
        #expect(WitlyMakeSheet.startHeight(in: .init(bottomInset: bottomInset)) + bottomInset == 549)
    }
    
    #if DEBUG
    @Test("The page scrolls to the line about missing photos as the sheet opens, and doesn't go back to it when the iPhone is turned")
    func turnedAfterMissingPhotos() async throws {
        defer { window.isHidden = true }
        let assistant = WitlyAssistant(askService: WitlyPreviewAskService(),
                                       creationService: WitlyPreviewCreationService(creations: [], makeKinds: WitlyMadeUp.kinds),
                                       historyService: WitlyPreviewAskHistoryService(),
                                       loadCredits: { .init(tokensRemaining: 50000, tokensAllocated: 2_000_000) },
                                       sources: WitlyPreviewSourceLoader())
        await assistant.refresh()
        let draft = WitlyCreationDraft(scope: .inbox, prompt: "A bigger stage", photos: [.preview(.systemTeal)], missingPhotos: .replaced(wereSeveral: true))
        window.traitOverrides.verticalSizeClass = .regular
        window.traitOverrides.preferredContentSizeCategory = .extraExtraExtraLarge
        let host = UIHostingController(rootView: WitlyMakeSheet(assistant: assistant, draft: draft) { _ in })
        try await place(host)
        // So low that there is a lot to scroll, whatever iPhone this is.
        host.view.frame.size.height = 420
        // Until it has scrolled to the line.
        try await Task.sleep(for: .seconds(1))
        let page = try #require(largestScrollView(in: host.view))
        let end = page.contentSize.height + page.adjustedContentInset.bottom - page.bounds.height
        try #require(end > 150, "Or this proves nothing")
        page.setContentOffset(.init(x: 0, y: end), animated: false)
        try await Task.sleep(for: .milliseconds(300))
        
        window.traitOverrides.verticalSizeClass = .compact
        try await Task.sleep(for: .seconds(1))
        let turned = try #require(largestScrollView(in: host.view))
        // The line stands right under the title now, at the top.
        #expect(turned.contentOffset.y > 100, "It went back to the line.")
    }
    #endif
    
    // MARK: - The kinds
    
    #if DEBUG
    @Test("An idea that comes late fills in the sheet, but not after a change of kind, also one without a finger", arguments: [false, true])
    func lateIdea(afterKindChange: Bool) async throws {
        let automation = try WitlyTestAutomation()
        defer {
            window.isHidden = true
            automation.end()
        }
        let assistant = WitlyAssistant(askService: WitlyPreviewAskService(),
                                       creationService: WitlyPreviewCreationService(creations: [], makeKinds: WitlyMadeUp.kinds),
                                       historyService: WitlyPreviewAskHistoryService(),
                                       loadCredits: { .init(tokensRemaining: 50000, tokensAllocated: 2_000_000) },
                                       sources: WitlyPreviewSourceLoader())
        await assistant.refresh()
        let form = WitlyMakeForm(draft: .init(scope: .inbox, kind: .meme), store: assistant.creations, credits: assistant.credits)
        let idea = WitlyIdea(id: "late", format: .meme, words: "JUST ONE SONG", scene: "A singer takes the stage")
        func sheet(with idea: WitlyIdea?) -> some View {
            WitlyMakeSheet(assistant: assistant, form: form, lateIdea: idea, isLooking: idea == nil, ideas: idea.map { [$0] } ?? []) { _ in }
                .dynamicTypeSize(.large)
        }
        let host = UIHostingController(rootView: sheet(with: nil))
        try await place(host)
        // Its buttons can be found before it has come up, and an idea that comes before that isn't one that comes late.
        try await waitUntil { window.accessibleButton("Video") != nil && hasComeUp }
        try await Task.sleep(for: .milliseconds(500))
        #expect(window.accessibleButton("JUST ONE SONG") == nil)
        if afterKindChange {
            for name in ["Picture", "Video", "Meme", "Video"] {
                // As VoiceOver does it, so no finger says that the sheet is in use.
                #expect(window.accessibleButton(name)?.accessibilityActivate() == true)
                try await waitUntil { form.kind?.name == name }
            }
        }
        #expect(form.content.prompt.isEmpty)
        
        host.rootView = sheet(with: idea)
        // Its picture comes in either case, so the sheet has heard of it.
        try await waitUntil { window.accessibleButton("JUST ONE SONG") != nil }
        #expect(form.content.prompt == (afterKindChange ? "" : "A singer takes the stage"))
        #expect(form.content.lettering == (afterKindChange ? "" : "JUST ONE SONG"))
        #expect(form.kind?.id == (afterKindChange ? .video : .meme))
        #expect(form.price?.credits == (afterKindChange ? 15000 : 1000))
        #expect(!form.isLocked, "Nothing was ordered")
    }
    #endif
    
    @Test("The names of the kinds are never cut beside each other: the letters get smaller first, and never larger than the user's",
          arguments: [["Meme", "Picture", "Video"], ["Meme", "Afbeelding", "Video"]], [DynamicTypeSize.xSmall, .large, .xxxLarge])
    func kindNamesFit(names: [String], size: DynamicTypeSize) {
        // An iPhone SE, with "Done" beside them, and the narrowest iPhone with the ×.
        for width in [248, 232] as [CGFloat] {
            let shown = WitlyMakeKindWords.size(of: names, in: width, upTo: size)
            #expect(shown <= size)
            #expect(WitlyMakeKindWords.width(of: names, at: shown) <= width)
        }
        // With room for all of it nothing gets smaller.
        #expect(WitlyMakeKindWords.size(of: names, in: 1000, upTo: size) == size)
    }
    
    @Test("At the usual text size the kinds are equally wide on an iPhone SE, and the largest text has no room for them beside each other")
    func kindWidths() {
        let names = ["Meme", "Picture", "Video"]
        #expect(WitlyMakeKindWords.size(of: names, in: 287, upTo: .large) == .large)
        let widths = WitlyMakeKindWords.widths(of: names, in: 287, at: .large)
        #expect(widths.allSatisfy { abs($0 - widths[0]) < 0.5 })
        #expect(WitlyMakeKindWords.height(at: .large) == 44)
        #expect(WitlyMakeKindWords.width(of: names, at: .accessibility5) > 400)
    }
    
    @Test("The filled part goes along with the finger, never leaves the track, and ends on the kind that its middle is on",
          arguments: [(0, 0, 0), (0, 49, 0), (0, 51, 1), (0, 260, 2), (0, -80, 0), (2, -40, 2), (2, -60, 1), (2, -500, 0), (1, 90, 2)] as [(Int, CGFloat, Int)])
    func drawnAlongTheKinds(from: Int, distance: CGFloat, to: Int) {
        let track = WitlyMakeKindTrack(widths: [100, 100, 100])
        #expect(track.index(from: from, drawnBy: distance) == to)
        #expect((0...200).contains(track.start(of: from, drawnBy: distance)))
    }
    
    @Test("The kinds fill the whole slider, also where a longer name needs more room than the others")
    func kindsFillTheTrack() {
        for names in [["Meme", "Picture", "Video"], ["Meme", "Afbeelding", "Video"]] {
            let widths = WitlyMakeKindWords.widths(of: names, in: 250, at: .large)
            #expect(abs(widths.reduce(0, +) - 250) < 0.5)
            #expect(WitlyMakeKindTrack(widths: widths).start(of: 2) == widths[0] + widths[1])
        }
    }
    
    @Test("What comes into view a single time doesn't do so again as a new view, and all else does", arguments: [true, false])
    func comesIntoViewOnce(isOnce: Bool) async throws {
        defer { window.isHidden = true }
        let scrolls = Made()
        let host = UIHostingController(rootView: Moved(isFirst: true, isOnce: isOnce, scrolls: scrolls))
        try await place(host)
        try await waitUntil { scrolls.count == 1 }
        host.rootView = Moved(isFirst: false, isOnce: isOnce, scrolls: scrolls)
        try await Task.sleep(for: .milliseconds(300))
        #expect(scrolls.count == (isOnce ? 1 : 2))
    }
    
    // MARK: - Helpers
    
    /// A line that stands in one of two places, as the one about missing photos does.
    private struct Moved: View {
        let isFirst: Bool
        let isOnce: Bool
        let scrolls: Made
        
        @State private var hasCome = false
        
        var body: some View {
            VStack(spacing: 0) {
                if isFirst {
                    line
                }
                Color.red.frame(height: 50)
                if !isFirst {
                    line
                }
            }
            .environment(\.witlyScrollTo) { _ in scrolls.count += 1 }
        }
        
        private var line: some View {
            Text("A line").modifier(WitlyMakeComesIntoView(value: 1, hasCome: isOnce ? $hasCome : nil))
        }
    }
    
    /// The title and the foot have small ones of their own.
    private func largestScrollView(in view: UIView) -> UIScrollView? {
        scrollViews(in: view).filter { !($0 is UITextView) }.max { $0.contentSize.height < $1.contentSize.height }
    }
    
    private func scrollViews(in view: UIView) -> [UIScrollView] {
        (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap { scrollViews(in: $0) }
    }
    
    private final class Heights {
        var last: CGFloat = 0
        var all: [CGFloat] = []
    }
    
    private final class Made {
        var count = 0
    }
    
    /// Counts how often it is made.
    private struct Counted: UIViewRepresentable {
        let made: Made
        
        func makeUIView(context: Context) -> UIView {
            made.count += 1
            return UIView()
        }
        
        func updateUIView(_ uiView: UIView, context: Context) { }
    }
    
    private struct Part: UIViewRepresentable {
        let view: UIView
        
        func makeUIView(context: Context) -> UIView {
            view
        }
        
        func updateUIView(_ uiView: UIView, context: Context) { }
    }
    
    private func show(contentHeight: CGFloat, onHeight: @escaping (CGFloat) -> Void = { _ in }) async throws {
        let page = WitlyMakeFrame(onHeight: onHeight) {
            Part(view: head).frame(height: 54)
        } content: {
            Color.red.frame(height: contentHeight)
        } foot: {
            Part(view: foot).frame(height: 60)
        }
        .environment(\.witlyMakeRoom, .init())
        .environment(\.verticalSizeClass, .regular)
        .dynamicTypeSize(.large)
        try await place(UIHostingController(rootView: page))
        try await waitUntil { head.window != nil && foot.window != nil && frame(of: head).height == 54 && frame(of: foot).height == 60 }
    }
    
    private func place(_ host: UIViewController) async throws {
        let behind = UIViewController()
        window.rootViewController = behind
        window.isHidden = false
        try await waitUntil { window.safeAreaInsets.top > 0 }
        // As a sheet, which starts below the status bar. In a page over all of the window the scroll view of the title would also take the room
        // behind the status bar, 62 on an iPhone 17. No user sees that: the Make sheet is never such a page while its title stays in its place.
        sheet.frame = behind.view.bounds.inset(by: .init(top: window.safeAreaInsets.top, left: 0, bottom: 0, right: 0))
        behind.view.addSubview(sheet)
        behind.addChild(host)
        host.view.frame = sheet.bounds
        sheet.addSubview(host.view)
        host.didMove(toParent: behind)
        try await waitUntil { host.view.safeAreaInsets.top == 0 }
    }
    
    private func frame(of view: UIView) -> CGRect {
        view.convert(view.bounds, to: window)
    }
    
    private func scrollView(around view: UIView?) -> UIScrollView? {
        var around = view
        while let view = around, !(view is UIScrollView) {
            around = view.superview
        }
        return around as? UIScrollView
    }
    
    /// Whether the Make sheet has appeared, which is when it begins to listen to the finger.
    private var hasComeUp: Bool {
        (window.gestureRecognizers ?? []).contains { ($0 as? WitlyFingerMoveWatch.Recognizer)?.finger?.onTouch != nil }
    }
    
    private func waitUntil(sourceLocation: SourceLocation = #_sourceLocation, _ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition(), sourceLocation: sourceLocation)
    }
}
