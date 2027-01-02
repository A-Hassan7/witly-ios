//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Which taps are stopped, where and for how long. Each time is in milliseconds. What a finger really does is in `WitlyLateTapsUITests`.
@MainActor
struct WitlyLateTapsTests {
    private let taps = WitlyLateTaps { [] }
    private let now = ContinuousClock.now
    private let point = CGPoint(x: 100, y: 400)
    
    @Test("A tap that begins within the time is stopped",
          arguments: [(-1, true), (0, true), (500, true), (650, true), (699, true), (700, false), (5000, false)] as [(Int, Bool)])
    func time(_ time: Int, isStopped: Bool) {
        #expect(!taps.stopsTap(at: point, begunAt: now))
        taps.stop(for: WitlyRestTime.question, now: now)
        #expect(taps.stopsTap(at: point, begunAt: moment(time)) == isStopped)
    }
    
    @Test("Only at its place, and without one everywhere")
    func place() {
        taps.stop(at: .init(x: 50, y: 380, width: 200, height: 50), for: .seconds(1), now: now)
        #expect(taps.stopsTap(at: point, begunAt: now))
        #expect(!taps.stopsTap(at: .init(x: 100, y: 300), begunAt: now))
        taps.stop(for: .milliseconds(300), now: now)
        #expect(taps.stopsTap(at: .init(x: 100, y: 300), begunAt: now))
        #expect(!taps.stopsTap(at: .init(x: 100, y: 300), begunAt: moment(300)))
    }
    
    @Test("A place that can move or go is asked for each tap, and has the same limit")
    func movingPlace() {
        var place: CGRect? = .init(x: 50, y: 300, width: 200, height: 50)
        taps.stop(for: WitlyRestTime.question, now: now) { place }
        #expect(!taps.stopsTap(at: point, begunAt: now))
        place = .init(x: 50, y: 380, width: 200, height: 50)
        for time in stride(from: 0, to: 3000, by: 600) {
            #expect(taps.stopsTap(at: point, begunAt: moment(time)), "\(time)")
            taps.tapWasStopped(at: point, begunAt: moment(time))
        }
        #expect(!taps.stopsTap(at: point, begunAt: moment(3000)))
        place = nil
        #expect(!taps.stopsTap(at: point, begunAt: moment(2900)))
    }
    
    @Test("At the end of the message field only what nobody can have meant yet rests. Send for a text never does")
    func endOfField() {
        let resting: [(former: WitlyEndOfField, shown: WitlyEndOfField, time: Duration)] = [
            (.textSend, .microphone, WitlyRestTime.question), (.sending, .microphone, WitlyRestTime.question), (.stop, .voiceSend, WitlyRestTime.question),
            (.microphone, .stop, WitlyRestTime.shortestRecording), (.microphone, .barSend, WitlyRestTime.shortestRecording),
            (.textSend, .stop, WitlyRestTime.shortestRecording), (.textSend, .barSend, WitlyRestTime.shortestRecording)
        ]
        for former in WitlyEndOfField.allCases {
            for shown in WitlyEndOfField.allCases {
                let time = resting.first { $0.former == former && $0.shown == shown }?.time
                #expect(shown.rest(after: former) == time, "\(shown) after \(former)")
            }
        }
    }
    
    /// The second of these taps has started a recording, which shows a little later.
    @Test("Taps every 0.8 seconds don't send the recording that one of them has started, and one tap sends it after 1.5 seconds", arguments: [3, 4, 5])
    func tapsGoOn(count: Int) {
        let shown = 850
        taps.stop(for: WitlyRestTime.shortestRecording, now: moment(shown))
        #expect(!taps.stopsTap(at: point, begunAt: moment(shown + 1500)))
        for time in (2..<count).map({ $0 * 800 }) {
            #expect(taps.stopsTap(at: point, begunAt: moment(time)), "\(time)")
            taps.tapWasStopped(at: point, begunAt: moment(time))
        }
    }
    
    @Test("Each tap that is stopped starts the time again, from when the finger went down")
    func startsAgain() {
        taps.stop(for: WitlyRestTime.question, now: now)
        for time in [500, 1100, 1799] {
            #expect(taps.stopsTap(at: point, begunAt: moment(time)), "\(time)")
            taps.tapWasStopped(at: point, begunAt: moment(time))
        }
        #expect(taps.stopsTap(at: point, begunAt: moment(2498)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(2499)))
    }
    
    @Test("After three seconds every tap counts, whatever was tapped meanwhile", arguments: [WitlyRestTime.question, WitlyRestTime.undo])
    func limit(time: Duration) {
        taps.stop(for: time, now: now)
        for time in stride(from: 600, to: 3000, by: 600) {
            #expect(taps.stopsTap(at: point, begunAt: moment(time)), "\(time)")
            taps.tapWasStopped(at: point, begunAt: moment(time))
        }
        #expect(taps.stopsTap(at: point, begunAt: moment(2999)))
        // One that began before doesn't put it off either, however late it is told.
        taps.tapWasStopped(at: point, begunAt: moment(2999))
        #expect(!taps.stopsTap(at: point, begunAt: moment(3000)))
        
        // What comes next, such as another question, has a time of its own.
        taps.stop(for: time, now: moment(3000))
        #expect(taps.stopsTap(at: point, begunAt: moment(3600)))
    }
    
    @Test("Once its sheet stands the time of the answers starts again, also if it was over by then, and a calm one counts 0.7 seconds later", arguments: [550, 900])
    func sheetStands(at standing: Int) {
        openSheet()
        #expect(taps.stopsTap(at: point, begunAt: moment(699)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(700)))
        taps.sheetMoved(now: moment(standing))
        #expect(taps.stopsTap(at: point, begunAt: moment(standing + 699)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(standing + 700)))
    }
    
    @Test("Only the answers of a sheet rest for longer. Cancel never does, whatever was tapped, and everything else for 0.7 seconds")
    func sheetParts() {
        openSheet()
        let (cancel, above) = (CGPoint(x: 100, y: 460), CGPoint(x: 100, y: 50))
        taps.sheetMoved(now: moment(600))
        #expect(!taps.stopsTap(at: cancel, begunAt: now))
        #expect(taps.stopsTap(at: above, begunAt: moment(699)))
        #expect(!taps.stopsTap(at: above, begunAt: moment(700)))
        taps.tapWasStopped(at: point, begunAt: moment(900))
        #expect(taps.stopsTap(at: point, begunAt: moment(1599)))
        #expect(!taps.stopsTap(at: cancel, begunAt: moment(900)))
        #expect(!taps.stopsTap(at: above, begunAt: moment(900)))
    }
    
    /// A tap on a button that is still coming up never reaches the app, so nothing can be said of it here either.
    @Test("Whoever keeps tapping answers nothing for three seconds, though the taps during the way up are lost", arguments: [350, 500, 600], [450, 590, 610, 650])
    func sheetWithLostTaps(every gap: Int, standing: Int) {
        // The question comes as the first finger lifts.
        let opened = 90
        openSheet(at: opened)
        taps.sheetMoved(now: moment(standing))
        for time in stride(from: gap, to: opened + 3000, by: gap) where time > standing {
            #expect(taps.stopsTap(at: point, begunAt: moment(time)), "\(time)")
            taps.tapWasStopped(at: point, begunAt: moment(time))
        }
        #expect(!taps.stopsTap(at: point, begunAt: moment(opened + 3000)))
    }
    
    @Test("A sheet that stands late doesn't put off the end, and it starts only its own time again")
    func sheetLimit() {
        openSheet()
        taps.sheetMoved(now: moment(2700))
        #expect(taps.stopsTap(at: point, begunAt: moment(2999)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(3000)))
        
        // Without a sheet that opens there is nothing to start.
        let others = WitlyLateTaps { [] }
        others.stop(for: WitlyRestTime.question, now: now)
        others.sheetMoved(now: moment(500))
        #expect(!others.stopsTap(at: point, begunAt: moment(700)))
    }
    
    @Test("Two places each keep their own time")
    func twoPlaces() {
        let other = CGPoint(x: 100, y: 100)
        taps.stop(at: .init(x: 0, y: 380, width: 200, height: 50), for: WitlyRestTime.undo, now: now)
        taps.stop(at: .init(x: 0, y: 80, width: 200, height: 50), for: WitlyRestTime.question, now: now)
        taps.tapWasStopped(at: point, begunAt: moment(900))
        #expect(taps.stopsTap(at: point, begunAt: moment(1899)))
        #expect(!taps.stopsTap(at: other, begunAt: moment(700)))
    }
    
    /// While the app is busy, the end can pass before it hears of the tap.
    @Test("A tap made in time is stopped also if the app hears of it only after the end, and a later one counts")
    func heardLate() {
        taps.stop(for: WitlyRestTime.question, now: now)
        taps.forgetOld(now: moment(900))
        #expect(taps.stopsTap(at: point, begunAt: moment(650)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(700)))
        // It starts the time again, from when it was made.
        taps.tapWasStopped(at: point, begunAt: moment(650))
        #expect(taps.stopsTap(at: point, begunAt: moment(1349)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(1350)))
        
        // However long the app was busy. Then it is forgotten.
        taps.forgetOld(now: moment(9000))
        taps.forgetOld(now: moment(9999))
        #expect(taps.stopsTap(at: point, begunAt: moment(1349)))
        taps.forgetOld(now: moment(10000))
        #expect(!taps.stopsTap(at: point, begunAt: moment(1349)))
    }
    
    @Test("The gesture takes only a finger that went down in time. Any other one it doesn't even see, also while it is still on the window")
    func onlyInTime() {
        let recognizer = WitlyLateTaps.Recognizer(taps: taps)
        let start = ProcessInfo.processInfo.systemUptime
        taps.stop(for: WitlyRestTime.question, now: ContinuousClock.now - .seconds(0.8))
        #expect(recognizer.gestureRecognizer(recognizer, shouldReceive: Finger(at: point, time: start - 0.5)))
        #expect(!recognizer.gestureRecognizer(recognizer, shouldReceive: Finger(at: point, time: start)))
    }
    
    @Test("A scroll goes on, and nothing else")
    func whatGoesOn() {
        let recognizer = WitlyLateTaps.Recognizer(taps: taps)
        for other in [UIPanGestureRecognizer(), UIScreenEdgePanGestureRecognizer(), UIScrollView().panGestureRecognizer] {
            #expect(!recognizer.canPrevent(other))
            #expect(recognizer.gestureRecognizer(recognizer, shouldRecognizeSimultaneouslyWith: other))
        }
        for other in [UITapGestureRecognizer(), UILongPressGestureRecognizer()] {
            #expect(recognizer.canPrevent(other))
            #expect(!recognizer.gestureRecognizer(recognizer, shouldRecognizeSimultaneouslyWith: other))
        }
    }
    
    @Test("It listens only for its time, and once on each window")
    func listens() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let taps = WitlyLateTaps { [window] }
        func count() -> Int {
            window.gestureRecognizers?.count { $0 is WitlyLateTaps.Recognizer } ?? 0
        }
        taps.stop(for: .milliseconds(200))
        taps.stop(for: .milliseconds(50))
        let first = count()
        #expect(first == 1)
        for _ in 0..<300 where count() > 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        let last = count()
        #expect(last == 0)
    }
    
    // MARK: - A red answer under the first tap
    
    nonisolated static let answer = CGRect(x: 50, y: 380, width: 200, height: 50)
    
    @Test("A red answer waits only if the first tap was inside it or less than 12 points beside it",
          arguments: [(.init(x: 100, y: 400), true), (.init(x: 100, y: 441), true), (.init(x: 100, y: 443), false),
                      (.init(x: 100, y: 369), true), (.init(x: 100, y: 367), false), (.init(x: 39, y: 400), true), (.init(x: 37, y: 400), false),
                      (.init(x: 261, y: 400), true), (.init(x: 263, y: 400), false), (.init(x: 40, y: 370), false)] as [(CGPoint, Bool)])
    func underTheFirstTap(_ first: CGPoint, waits: Bool) {
        taps.stopRedAnswer(under: .init(point: first, start: now), openedAt: moment(100)) { Self.answer }
        #expect(taps.stopsTap(at: point, begunAt: moment(1000)) == waits)
    }
    
    @Test("It waits for a second and a half from the first tap, and Cancel doesn't",
          arguments: [(0, true), (700, true), (1000, true), (1300, true), (1499, true), (1500, false), (1700, false)] as [(Int, Bool)])
    func redAnswer(_ time: Int, isStopped: Bool) {
        taps.stopRedAnswer(under: .init(point: point, start: now), openedAt: moment(200)) { Self.answer }
        #expect(taps.stopsTap(at: point, begunAt: moment(time)) == isStopped)
        #expect(!taps.stopsTap(at: .init(x: 100, y: 460), begunAt: moment(time)))
    }
    
    @Test("More taps on it start the time again, and after three seconds it takes every tap")
    func redAnswerAgain() {
        taps.stopRedAnswer(under: .init(point: point, start: now), openedAt: moment(200)) { Self.answer }
        taps.tapWasStopped(at: point, begunAt: moment(1000))
        #expect(taps.stopsTap(at: point, begunAt: moment(2499)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(2500)))
        taps.tapWasStopped(at: point, begunAt: moment(2400))
        #expect(taps.stopsTap(at: point, begunAt: moment(2999)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(3000)))
    }
    
    @Test("A question that came long after the tap has a time of its own")
    func redAnswerThatCameLate() {
        taps.stopRedAnswer(under: .init(point: point, start: now), openedAt: moment(5000)) { Self.answer }
        #expect(taps.stopsTap(at: point, begunAt: moment(6499)))
        #expect(!taps.stopsTap(at: point, begunAt: moment(6500)))
    }
    
    @Test("It goes by where the answer is when the tap comes")
    func redAnswerThatMoves() {
        var answer = Self.answer.offsetBy(dx: 0, dy: 300)
        taps.stopRedAnswer(under: .init(point: point, start: now), openedAt: now) { answer }
        #expect(!taps.stopsTap(at: point, begunAt: moment(1000)))
        answer = Self.answer
        #expect(taps.stopsTap(at: point, begunAt: moment(1000)))
    }
    
    @Test("What looks for the first tap takes no finger")
    func watchesOnly() {
        var last: WitlyOpeningTap?
        let watching = WitlyOpeningTap.Watching { last = $0 }
        #expect(!watching.gestureRecognizer(UITapGestureRecognizer(), shouldReceive: Finger(at: point, time: ProcessInfo.processInfo.systemUptime)))
        #expect(last?.point == point)
    }
    
    /// The button is there from the start, but takes nothing while Witly checks what goes.
    @Test("The red button of Forget waits from when it can be pressed, however long its check took")
    func forgetAfterASlowCheck() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        var window = UIWindow(windowScene: scene)
        let former = WitlyOpeningTap.last
        defer {
            window.isHidden = true
            WitlyOpeningTap.last = former
        }
        /// - Returns: where the button is, once it can be pressed.
        func open(_ checks: [Result<WitlyForgetCheck, ForgetService.Failure>]) async throws -> CGRect {
            let model = WitlyKnowsForgetModel(roomID: "!priya:example.com", chatName: "Priya", line: nil, service: ForgetService(checks: checks),
                                              retryDelay: WitlyRestTime.redAnswer + .milliseconds(500))
            window.isHidden = true
            window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: WitlyKnowsForgetScreen(model: model, lock: nil))
            window.isHidden = false
            window.layoutIfNeeded()
            // Without a slow check it can be done by now.
            if !checks.isEmpty {
                #expect(model.phase == .checking)
                #expect(place(in: window) == nil)
            }
            for _ in 0..<1000 where place(in: window) == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(model.phase != .checking)
            let view = try #require(place(in: window))
            window.layoutIfNeeded()
            return view.convert(view.bounds, to: nil)
        }
        
        let button = try await open([])
        let middle = CGPoint(x: button.midX, y: button.midY)
        WitlyOpeningTap.last = .init(point: middle, start: .now)
        // Busy once, so it asks again only after the time of the red button.
        let again = try await open([.failure(.status(429))])
        #expect(again.contains(middle))
        #expect(WitlyLateTaps.shared.stopsTap(at: middle))
        #expect(!WitlyLateTaps.shared.stopsTap(at: middle, begunAt: .now + WitlyRestTime.redAnswer))
    }
    
    /// With its answers around `point` and Cancel below them.
    private func openSheet(at time: Int = 0) {
        taps.stopForSheet(for: WitlyRestTime.question, now: moment(time)) { part, point in
            switch part {
            case .answers: Self.answer.contains(point)
            case .wayOut: Self.answer.offsetBy(dx: 0, dy: 54).contains(point)
            }
        }
    }
    
    private func place(in view: UIView) -> UIView? {
        view is WitlyRedAnswerPlace.Place ? view : view.subviews.lazy.compactMap { place(in: $0) }.first
    }
    
    private final class Finger: UITouch {
        private let point: CGPoint
        private let time: TimeInterval
        
        init(at point: CGPoint, time: TimeInterval) {
            self.point = point
            self.time = time
            super.init()
        }
        
        override var timestamp: TimeInterval {
            time
        }
        
        override func location(in view: UIView?) -> CGPoint {
            point
        }
    }
    
    private func moment(_ time: Int) -> ContinuousClock.Instant {
        now + .milliseconds(time)
    }
}

/// That the questions of iOS take no late tap. What a finger really does is in `WitlyLateTapsUITests`.
@MainActor
@Suite(.serialized)
struct WitlySystemQuestionsTests {
    private let window: UIWindow
    private let now = ContinuousClock.now
    private let point = CGPoint(x: 100, y: 200)
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        WitlySystemQuestions.takeNoLateTaps()
    }
    
    @Test("Whatever has to be read takes no late tap: an alert with two answers, red or not, and a small sheet with a red one")
    func whatAsks() {
        #expect(WitlySystemQuestions.asks(question([.destructive, .cancel])))
        #expect(WitlySystemQuestions.asks(question([.default, .cancel])))
        #expect(!WitlySystemQuestions.asks(question([.default])))
        #expect(!WitlySystemQuestions.asks(question([.cancel])))
        #expect(WitlySystemQuestions.asks(question([.default, .destructive], style: .actionSheet)))
        #expect(!WitlySystemQuestions.asks(question([.default, .default], style: .actionSheet)))
    }
    
    @Test("Return on a keyboard takes Cancel in an alert with a red button, and has nothing to take anywhere else")
    func wayOut() {
        #expect(WitlySystemQuestions.wayOut(of: question([.destructive, .cancel]))?.style == .cancel)
        #expect(WitlySystemQuestions.wayOut(of: question([.default, .destructive, .cancel]))?.style == .cancel)
        #expect(WitlySystemQuestions.wayOut(of: question([.default, .cancel])) == nil)
        #expect(WitlySystemQuestions.wayOut(of: question([.destructive])) == nil)
        #expect(WitlySystemQuestions.wayOut(of: question([.destructive, .cancel], style: .actionSheet)) == nil)
    }
    
    @Test("So it is in an alert of SwiftUI once it is open, on every iOS")
    func returnInSwiftUI() async throws {
        defer { window.isHidden = true }
        let page = UIHostingController(rootView: Page(isSheet: false, hasTwoAnswers: true))
        show(page)
        try await waitUntil { (page.presentedViewController as? UIAlertController).map { !$0.isBeingPresented } == true }
        let question = try #require(page.presentedViewController as? UIAlertController)
        #expect(question.preferredAction?.style == .cancel)
    }
    
    @Test("A finger doesn't reach a question until it has stood for a moment, and then it does")
    func uiKit() async throws {
        defer { window.isHidden = true }
        let page = show(UIViewController())
        let question = question([.destructive, .cancel])
        page.present(question, animated: false)
        try await waitUntil { cover != nil }
        let start = ContinuousClock.now
        let shown = try #require(cover)
        #expect(shown.question === question)
        #expect(window.subviews.last === shown, "It lies over the question")
        #expect(shown.frame == window.bounds)
        #expect(shown.point(inside: point, with: Touch()))
        #expect(!shown.point(inside: point, with: nil), "Something that only asks what is there finds the question")
        #expect(shown.accessibilityElementsHidden)
        #expect(question.view.accessibilityIdentifier == WitlySystemQuestions.Cover.identifier)
        
        try await waitUntil { !shown.point(inside: point, with: Touch()) }
        // It is seen here a little late.
        #expect(start.duration(to: .now) >= WitlyRestTime.question - .milliseconds(100))
        try await waitUntil { question.view.accessibilityIdentifier == nil }
        #expect(cover === shown, "It stays for a tap that the app hears of late")
        let end = ContinuousClock.now
        #expect(shown.point(inside: point, with: Touch(secondsAgo: start.duration(to: end) / .seconds(1))), "One that was made in time")
        #expect(!shown.point(inside: point, with: Touch()), "One that is made now")
        
        try await waitUntil { cover == nil }
        #expect(!shown.point(inside: point, with: Touch(secondsAgo: 2)))
        #expect(question.presentingViewController != nil, "The question is still there")
    }
    
    @Test("So it is for every alert and small sheet of SwiftUI, without a word about it", arguments: [false, true])
    func swiftUI(isSheet: Bool) async throws {
        defer { window.isHidden = true }
        show(UIHostingController(rootView: Page(isSheet: isSheet, hasTwoAnswers: true)))
        try await waitUntil { cover != nil }
        let start = ContinuousClock.now
        try await waitUntil { cover?.point(inside: point, with: Touch()) != true }
        #expect(start.duration(to: .now) >= WitlyRestTime.question - .milliseconds(100))
        try await waitUntil { cover == nil }
    }
    
    @Test("A message with one button doesn't wait")
    func message() async throws {
        defer { window.isHidden = true }
        let page = UIHostingController(rootView: Page(isSheet: false, hasTwoAnswers: false))
        show(page)
        try await waitUntil {
            #expect(cover == nil)
            return (page.presentedViewController as? UIAlertController).map { !$0.isBeingPresented } == true
        }
        #expect(cover == nil)
    }
    
    @Test("After three seconds every tap counts, also if nobody ever said that the question stands, and whatever was tapped")
    func hardEnd() {
        let question = question([.destructive, .cancel])
        let cover = WitlySystemQuestions.Cover(question: question, now: now)
        #expect(cover.takesTap(at: point, begunAt: moment(0), now: moment(0)))
        #expect(cover.takesTap(at: point, begunAt: moment(2900), now: moment(2900)))
        #expect(!cover.takesTap(at: point, begunAt: moment(2900), now: moment(3000)))
        #expect(!cover.takesTap(at: point, begunAt: moment(3000), now: moment(3000)))
        // The three seconds go by when it began to open, not by when it stood.
        cover.stands()
        #expect(!cover.takesTap(at: point, begunAt: moment(3000), now: moment(3000)))
        // The cover doesn't keep it.
        #expect(cover.question === question)
    }
    
    @Test("It gives way for good to what comes over the question, to another size of the window and to the background", arguments: [.secondQuestion, .turning, .background, .answer] as [WayOut])
    func givesWay(to wayOut: WayOut) async throws {
        defer { window.isHidden = true }
        let page = show(UIViewController())
        // So that it gets only the one below.
        let question = question([.cancel])
        page.present(question, animated: false)
        try await waitUntil { question.view.window != nil && !question.isBeingPresented }
        let center = NotificationCenter()
        let cover = WitlySystemQuestions.Cover(question: question, center: center)
        cover.lie(over: window)
        cover.stands()
        #expect(cover.point(inside: point, with: Touch()))
        
        switch wayOut {
        case .secondQuestion:
            question.present(self.question([.cancel]), animated: false)
        case .turning:
            cover.frame.size = .init(width: window.bounds.height, height: window.bounds.width)
            cover.layoutIfNeeded()
        case .background:
            center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        case .answer:
            question.dismiss(animated: false)
        }
        // At once, and not only once its time is over.
        #expect(!cover.point(inside: point, with: Touch()))
        try await waitUntil { cover.superview == nil }
        cover.stands()
        #expect(!cover.point(inside: point, with: Touch()))
    }
    
    @Test("A question with a text field keeps its cursor")
    func textField() async throws {
        defer { window.isHidden = true }
        let page = show(UIViewController())
        window.makeKey()
        let question = question([.default, .cancel])
        question.addTextField()
        page.present(question, animated: false)
        try await waitUntil { cover != nil && question.textFields?.first?.isFirstResponder == true }
        try await waitUntil { cover == nil }
        #expect(question.textFields?.first?.isFirstResponder == true)
    }
    
    // MARK: - Helpers
    
    nonisolated enum WayOut {
        case secondQuestion, turning, background, answer
    }
    
    /// A finger that goes down now, or of which the app hears late, as a window asks with it where it is.
    private final class Touch: UIEvent {
        private let time: TimeInterval
        
        init(secondsAgo: Double = 0) {
            time = ProcessInfo.processInfo.systemUptime - secondsAgo
            super.init()
        }
        
        override var type: UIEvent.EventType {
            .touches
        }
        
        override var timestamp: TimeInterval {
            time
        }
    }
    
    private struct Page: View {
        let isSheet: Bool
        let hasTwoAnswers: Bool
        
        var body: some View {
            Color.clear
                .alert("Delete this?", isPresented: .constant(!isSheet)) {
                    Button("Cancel", role: .cancel) { }
                        .keyboardShortcut(hasTwoAnswers ? .defaultAction : nil)
                    if hasTwoAnswers {
                        Button("Delete", role: .destructive) { }
                    }
                }
                .confirmationDialog("", isPresented: .constant(isSheet)) {
                    Button("Choose another") { }
                    Button("Remove", role: .destructive) { }
                }
        }
    }
    
    private var cover: WitlySystemQuestions.Cover? {
        window.subviews.lazy.compactMap { $0 as? WitlySystemQuestions.Cover }.first
    }
    
    @discardableResult
    private func show(_ page: UIViewController) -> UIViewController {
        window.rootViewController = page
        window.isHidden = false
        return page
    }
    
    private func question(_ answers: [UIAlertAction.Style], style: UIAlertController.Style = .alert) -> UIAlertController {
        let question = UIAlertController(title: "Delete this?", message: nil, preferredStyle: style)
        for (index, answer) in answers.enumerated() {
            question.addAction(.init(title: "Answer \(index)", style: answer))
        }
        return question
    }
    
    private func moment(_ time: Int) -> ContinuousClock.Instant {
        now + .milliseconds(time)
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}
