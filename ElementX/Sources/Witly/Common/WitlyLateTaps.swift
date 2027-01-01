//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import os
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// How long a place takes no tap once something has come there, or has gone from it. All of these times are here.
enum WitlyRestTime {
    /// One of our small questions: once it opens, and once it was answered. One of iOS: once it stands.
    nonisolated static let question: Duration = .milliseconds(700)
    /// The red button of a sheet that has come up under the tap that opened the sheet (`WitlyOpeningTap`). It goes by when that finger went down.
    nonisolated static let redAnswer: Duration = .milliseconds(1500)
    /// The Make sheet, once it opens: a tap above it would close it again.
    nonisolated static let makeSheet: Duration = .milliseconds(700)
    /// Where a notice with "Undo" stood.
    nonisolated static let undo: Duration = .seconds(1)
    /// Send and the buttons beside it, where "Stop making" was. They wait by themselves (`WitlyTapRest`), as VoiceOver has to wait there too.
    nonisolated static let send: Duration = .seconds(1)
    /// As long as a place can rest in all, whatever is tapped meanwhile. Send has the same.
    nonisolated static let most: Duration = .seconds(3)
    /// Not a rest: how long a stop is kept once it is over. The app can hear only then of a tap that was made in time, if it was busy. Nothing is
    /// stopped for longer, as what counts is when the finger went down.
    nonisolated static let delivery: Duration = .seconds(1)
}

/// Stops late taps at a place: those that were meant for what stood there a moment ago, or that come before anybody can have read what is there
/// now. Each one starts the time again, but after three seconds every tap counts, or somebody who can't help tapping again too soon would be
/// locked out. A scroll goes through from its first move, and so does a pull at a sheet.
///
/// Only a finger is stopped. VoiceOver, Switch Control and a keyboard press what they want, and Voice Control too where it needs no finger.
/// Nothing looks different meanwhile. A menu of iOS can still open from a late tap, and a context menu from a late
/// long press, but neither chooses anything in it.
///
/// It listens on the windows and lies over nothing. It goes by the clock, so after its time everything counts, whatever happens.
final class WitlyLateTaps {
    static let shared = WitlyLateTaps()
    
    private struct Stop {
        let id = UUID()
        /// Whether it holds at a point in the window.
        let covers: (CGPoint) -> Bool
        let time: Duration
        /// It is over then at the latest.
        let limit: ContinuousClock.Instant
        var end: ContinuousClock.Instant
        /// When the app first saw that it is over. While the app is busy it sees nothing, and hears of no tap either.
        var isOverSince: ContinuousClock.Instant?
    }
    
    private let windows: () -> [UIWindow]
    private var stops: [Stop] = []
    private var recognizers: [Recognizer] = []
    private var cleaning: Task<Void, Never>?
    
    /// - Parameter windows: where a tap can come from. All of the app's, as a notice and the page below it are in two.
    init(windows: @escaping () -> [UIWindow] = { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows) }) {
        self.windows = windows
    }
    
    /// From now on. A finger that is already down isn't stopped.
    func stop(at place: CGRect? = nil, for time: Duration, now: ContinuousClock.Instant = .now) {
        // Three times as long where a UI test needs a long time.
        WitlyTapTrace.say("stop for \(time), place \(place.map { "\($0)" } ?? "all")")
        begin(for: time, atMost: max(WitlyRestTime.most, time * 3), now: now) { place?.contains($0) != false }
    }
    
    /// For a red answer that lies under the tap that opened its question: nobody can have read it yet when a slow second tap comes.
    /// - Parameter place: where it is in the window, asked for each tap, as it can still move.
    func stopRedAnswer(under tap: WitlyOpeningTap, openedAt: ContinuousClock.Instant = .now, place: @escaping () -> CGRect?) {
        begin(for: WitlyRestTime.redAnswer, atMost: WitlyRestTime.most, now: tap.start(ofQuestionOpenedAt: openedAt)) { point in
            place().map { $0.contains(point) && tap.isUnder($0) } == true
        }
    }
    
    /// - Parameter start: when the finger went down.
    func stopsTap(at point: CGPoint, begunAt start: ContinuousClock.Instant = .now) -> Bool {
        !idsOfStops(at: point, begunAt: start).isEmpty
    }
    
    /// It was one, and not a scroll. So what has stopped it starts again, from when the finger went down: one that was held for long adds nothing.
    /// It never goes on beyond its limit.
    func tapWasStopped(at point: CGPoint, begunAt start: ContinuousClock.Instant) {
        let ids = idsOfStops(at: point, begunAt: start)
        for index in stops.indices where ids.contains(stops[index].id) {
            stops[index].end = min(max(stops[index].end, start + stops[index].time), stops[index].limit)
            stops[index].isOverSince = nil
            WitlyTapTrace.say("  starts again, ends in \(ContinuousClock.now.duration(to: stops[index].end))")
        }
    }
    
    /// Forgets the stops that are over, each a second after this was first asked about it.
    func forgetOld(now: ContinuousClock.Instant = .now) {
        for index in stops.indices {
            stops[index].isOverSince = now < stops[index].end ? nil : stops[index].isOverSince ?? now
        }
        stops.removeAll { $0.isOverSince.map { now - $0 >= WitlyRestTime.delivery } == true }
    }
    
    /// Whether a finger that goes down now can be stopped.
    var isStopping: Bool {
        stops.contains { $0.end > ContinuousClock.now }
    }
    
    /// Whether the app can still hear of a finger that has to be stopped.
    var isWaiting: Bool {
        !stops.isEmpty
    }
    
    /// These two can tap with a made-up finger.
    static var sparesFingers: Bool {
        UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
    }
    
    // MARK: - Private
    
    private func idsOfStops(at point: CGPoint, begunAt start: ContinuousClock.Instant) -> Set<UUID> {
        Set(stops.filter { start < $0.end && $0.covers(point) }.map(\.id))
    }
    
    private func begin(for time: Duration, atMost most: Duration, now: ContinuousClock.Instant, covers: @escaping (CGPoint) -> Bool) {
        stops.append(.init(covers: covers, time: time, limit: now + most, end: now + time))
        listen()
        clean()
    }
    
    private func listen() {
        for window in windows() where !recognizers.contains(where: { $0.view === window }) {
            let recognizer = Recognizer(taps: self)
            window.addGestureRecognizer(recognizer)
            recognizers.append(recognizer)
        }
    }
    
    /// Takes itself off the windows. If that is late, it stops nothing all the same.
    private func clean() {
        cleaning?.cancel()
        cleaning = Task { [weak self] in
            while let self, !Task.isCancelled {
                // What a finger began goes on until it lifts, and can start the time again.
                if !recognizers.contains(where: \.hasFinger) {
                    forgetOld()
                }
                guard !stops.isEmpty else {
                    for recognizer in recognizers {
                        recognizer.view?.removeGestureRecognizer(recognizer)
                    }
                    recognizers = []
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
    
    /// Takes the finger as soon as it goes down, as a scroll does when it starts: whatever else could come of it is over then. Only a scroll isn't.
    final class Recognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
        private struct Press {
            let start: ContinuousClock.Instant
            let point: CGPoint
            var hasMoved = false
        }
        
        private weak var taps: WitlyLateTaps?
        private var presses: [ObjectIdentifier: Press] = [:]
        
        var hasFinger: Bool {
            !presses.isEmpty
        }
        
        init(taps: WitlyLateTaps) {
            self.taps = taps
            super.init(target: nil, action: nil)
            delegate = self
            // A button of UIKit's hears that it isn't pressed.
            cancelsTouchesInView = true
        }
        
        /// It doesn't even see any other finger, so it can't hold one up while it is on the window for longer than it stops taps.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let takes = taps?.stopsTap(at: touch.location(in: nil), begunAt: WitlyFinger.start(of: touch)) == true
            WitlyTapTrace.say("  ours: asked, takes it: \(takes), state \(state.rawValue)")
            return takes
        }
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                let press = Press(start: WitlyFinger.start(of: touch), point: touch.location(in: nil))
                guard !WitlyLateTaps.sparesFingers,
                      taps?.stopsTap(at: press.point, begunAt: press.start) == true else {
                    ignore(touch, for: event)
                    continue
                }
                presses[ObjectIdentifier(touch)] = press
            }
            WitlyTapTrace.say("  ours: began, has a finger: \(hasFinger), state \(state.rawValue)")
            if hasFinger, state == .possible {
                state = .began
            }
        }
        
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            touches.forEach(move)
        }
        
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                // While the app is busy, the last part of its way can come only now.
                move(touch)
                WitlyTapTrace.say("  ours: ended, known: \(presses[ObjectIdentifier(touch)] != nil), moved: \(presses[ObjectIdentifier(touch)]?.hasMoved == true)")
                if let press = presses.removeValue(forKey: ObjectIdentifier(touch)), !press.hasMoved {
                    taps?.tapWasStopped(at: press.point, begunAt: press.start)
                }
            }
            finish()
        }
        
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                move(touch)
                WitlyTapTrace.say("  ours: cancelled, known: \(presses[ObjectIdentifier(touch)] != nil), moved: \(presses[ObjectIdentifier(touch)]?.hasMoved == true)")
                WitlyTapTrace.sayGestures(of: touch)
                presses[ObjectIdentifier(touch)] = nil
            }
            finish()
        }
        
        override func reset() {
            super.reset()
            WitlyTapTrace.say("  ours: reset, still had a finger: \(hasFinger)")
            presses = [:]
        }
        
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool {
            !isScroll(other)
        }
        
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool {
            false
        }
        
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            isScroll(other)
        }
        
        /// Or a pull at a sheet, or the swipe back.
        private func isScroll(_ other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
        
        private func move(_ touch: UITouch) {
            guard let press = presses[ObjectIdentifier(touch)] else { return }
            let point = touch.location(in: nil)
            if max(abs(point.x - press.point.x), abs(point.y - press.point.y)) > WitlyFinger.slack {
                presses[ObjectIdentifier(touch)]?.hasMoved = true
            }
        }
        
        private func finish() {
            // Another finger can still be down.
            guard presses.isEmpty, state == .began || state == .changed else { return }
            state = .ended
        }
    }
}

// MARK: - Trace

/// Only in this trial: writes what becomes of each finger to the file that `WITLY_TRACE` names, and to the log. Places and times, no content.
enum WitlyTapTrace {
    private static let file = ProcessInfo.processInfo.environment["WITLY_TRACE"].map { URL(filePath: $0) }
    private static let logger = Logger(subsystem: "witly-tap-trace", category: "taps")
    private static let start = ProcessInfo.processInfo.systemUptime
    private static var text = ""
    
    static func say(_ line: String) {
        guard let file else { return }
        let time = Int(((ProcessInfo.processInfo.systemUptime - start) * 1000).rounded())
        logger.notice("\(time) \(line, privacy: .public)")
        text += "\(time) \(line)\n"
        try? text.write(to: file, atomically: true, encoding: .utf8)
    }
    
    /// Everything but those that wait.
    static func sayGestures(of touch: UITouch) {
        for gesture in touch.gestureRecognizers ?? [] where gesture.state != .possible {
            say("    gesture \(type(of: gesture)) on \(gesture.view.map { "\(type(of: $0))" } ?? "nothing"), state \(gesture.state.rawValue)")
        }
    }
    
    /// Every finger that the app hears of at all, before anything else gets it.
    static func watch() {
        _ = watching
    }
    
    private static let watching: Void = {
        let selector = #selector(UIApplication.sendEvent(_:))
        guard file != nil, let method = class_getInstanceMethod(UIApplication.self, selector) else { return }
        typealias Call = @convention(c) (UIApplication, Selector, UIEvent) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Call.self)
        let both: @convention(block) (UIApplication, UIEvent) -> Void = { application, event in
            let touches = event.type == .touches ? (event.allTouches ?? []).filter { [.began, .ended, .cancelled].contains($0.phase) } : []
            touches.forEach(sayApp)
            original(application, selector, event)
            for touch in touches where touch.phase == .began {
                sayGestures(of: touch)
            }
        }
        class_replaceMethod(UIApplication.self, selector, imp_implementationWithBlock(both), method_getTypeEncoding(method))
    }()
    
    private static func sayApp(_ touch: UITouch) {
        let point = touch.location(in: nil)
        let late = Int(((ProcessInfo.processInfo.systemUptime - touch.timestamp) * 1000).rounded())
        let ours = touch.gestureRecognizers?.contains { $0 is WitlyLateTaps.Recognizer } == true
        say("app: \(name(of: touch.phase)) at \(Int(point.x)) \(Int(point.y)), \(late) ms ago, on \(touch.view.map { "\(type(of: $0))" } ?? "nothing"), ours has it: \(ours)")
        guard touch.phase == .began else { return }
        say("    " + sheet(in: touch.window))
    }
    
    /// Where the sheet is drawn now and where it will stand, and whether iOS lets it take a finger.
    private static func sheet(in window: UIWindow?) -> String {
        guard let root = window?.rootViewController else { return "no window" }
        guard let page = sequence(first: root, next: \.presentedViewController).reversed().first, page !== root,
              let presentation = page.presentationController, let view = presentation.presentedView else { return "no sheet" }
        let drawn = view.layer.presentation()?.frame.minY ?? -1
        let takes = sequence(first: view, next: \.superview).allSatisfy(\.isUserInteractionEnabled)
        return "sheet drawn at \(Int(drawn)), stands at \(Int(view.frame.minY)), opening: \(page.isBeingPresented), closing: \(page.isBeingDismissed), takes fingers: \(takes)"
    }
    
    private static func name(of phase: UITouch.Phase) -> String {
        switch phase {
        case .began: "began"
        case .ended: "ended"
        case .cancelled: "cancelled"
        default: "other"
        }
    }
}

// MARK: - Under the first tap

/// The last finger that went down before something opened. If a dangerous answer comes up there, a slow second tap would press it.
struct WitlyOpeningTap {
    /// Nil until a finger has gone down.
    static var last: WitlyOpeningTap?
    /// A finger hits what it means no better than this, so an answer that is nearer counts as under it.
    nonisolated static let margin: CGFloat = 12
    
    /// In the window.
    let point: CGPoint
    /// When the finger went down.
    let start: ContinuousClock.Instant
    
    /// Inside, or nearer to the edge than the margin.
    func isUnder(_ place: CGRect) -> Bool {
        let x = max(place.minX - point.x, 0, point.x - place.maxX)
        let y = max(place.minY - point.y, 0, point.y - place.maxY)
        return hypot(x, y) < Self.margin
    }
    
    /// Usually with the tap itself. What came later, such as after an answer of the server or from a key, has a time of its own.
    func start(ofQuestionOpenedAt opened: ContinuousClock.Instant) -> ContinuousClock.Instant {
        opened - start < WitlyRestTime.question ? start : opened
    }
    
    /// On every window of the app, from now on.
    static func watch() {
        _ = watching
    }
    
    private static let watching: Watching = {
        let watching = Watching { last = $0 }
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).forEach(watching.watch)
        return watching
    }()
    
    /// Only looks. It refuses every finger, so it can't hold one up or take it from anything.
    final class Watching: NSObject, UIGestureRecognizerDelegate {
        private let onTap: (WitlyOpeningTap) -> Void
        
        init(onTap: @escaping (WitlyOpeningTap) -> Void) {
            self.onTap = onTap
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(windowCame), name: UIWindow.didBecomeVisibleNotification, object: nil)
        }
        
        func watch(_ window: UIWindow) {
            guard window.gestureRecognizers?.contains(where: { $0.delegate === self }) != true else { return }
            let recognizer = UITapGestureRecognizer()
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
            window.addGestureRecognizer(recognizer)
        }
        
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            onTap(.init(point: touch.location(in: nil), start: WitlyFinger.start(of: touch)))
            return false
        }
        
        @objc private func windowCame(_ notification: Notification) {
            if let window = notification.object as? UIWindow {
                watch(window)
            }
        }
    }
}

extension View {
    /// For the button of a sheet that signs out, deletes or forgets at once. If the sheet has brought it up under the tap that opened it, it takes
    /// a tap only after a second and a half (`WitlyRestTime.redAnswer`). It looks as always meanwhile, and nothing else waits. Not for alerts, which
    /// have only the rest of `WitlySystemQuestions`.
    /// - Parameter isDangerous: false also while the button is inactive, as the time has to start once it can be pressed.
    func witlyWaitsUnderFirstTap(_ isDangerous: Bool = true) -> some View {
        background {
            if isDangerous {
                WitlyRedAnswerPlace()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// As large as the button. A view of UIKit says where that is in the window, also while the sheet comes up.
struct WitlyRedAnswerPlace: UIViewRepresentable {
    func makeUIView(context: Context) -> Place {
        Place()
    }
    
    func updateUIView(_ view: Place, context: Context) { }
    
    final class Place: UIView {
        private var hasBegun = false
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !hasBegun else { return }
            hasBegun = true
            guard let tap = WitlyOpeningTap.last else { return }
            WitlyLateTaps.shared.stopRedAnswer(under: tap) { [weak self] in
                guard let self, window != nil else { return nil }
                return convert(bounds, to: nil)
            }
        }
    }
}

// MARK: - The questions of iOS

/// Every alert and every small sheet of iOS that asks something takes no tap until it has stood for a moment, as our own questions do
/// (`WitlyRestTime.question`). New ones get it by themselves, as this is added to `UIAlertController`, which SwiftUI shows for `alert` and
/// `confirmationDialog` too. Questions of the system and of other apps aren't in our process, so they stay as they are.
///
/// The gesture of `WitlyLateTaps` isn't enough here, as the buttons of an alert have one of their own. So a clear view lies over the question for
/// that time, and nothing below it is hit. The tap beside a small sheet, which closes it, waits as well, and so does a scroll.
enum WitlySystemQuestions {
    /// `false` takes all of it out, and every question of iOS answers at once again.
    static let isOn = true
    
    /// Once, when the app starts.
    static func takeNoLateTaps() {
        WitlyTapTrace.watch()
        // For the red buttons of our sheets.
        WitlyOpeningTap.watch()
        guard isOn else { return }
        _ = added
    }
    
    /// A message with one button asks nothing. An alert with more has to be read, also where none of them is red. In a small sheet without a red
    /// button the user only chooses, such as where a photo comes from.
    static func asks(_ question: UIAlertController) -> Bool {
        switch question.preferredStyle {
        case .alert: question.actions.count > 1
        default: question.actions.contains { $0.style == .destructive }
        }
    }
    
    private static let added: Void = {
        // While it opens iOS itself takes no tap as a rule, but doesn't promise it.
        add(to: #selector(UIViewController.viewWillAppear)) { opens($0) }
        add(to: #selector(UIViewController.viewDidAppear)) { stands($0) }
    }()
    
    /// Those that got their cover when they began to open. So one that has given way doesn't come back.
    private static let opened = NSHashTable<UIAlertController>.weakObjects()
    
    private static func opens(_ question: UIAlertController) {
        opened.remove(question)
        // It can be in no window yet.
        guard asks(question), let window = question.viewIfLoaded?.window ?? question.presentingViewController?.viewIfLoaded?.window else { return }
        opened.add(question)
        cover(of: question, in: window)?.leave()
        Cover(question: question).lie(over: window)
    }
    
    private static func stands(_ question: UIAlertController) {
        guard asks(question), let window = question.viewIfLoaded?.window else { return }
        if let former = cover(of: question, in: window) {
            former.stands()
        } else if !opened.contains(question) {
            let new = Cover(question: question)
            new.lie(over: window)
            new.stands()
        }
    }
    
    private static func cover(of question: UIAlertController, in window: UIWindow) -> Cover? {
        window.subviews.lazy.compactMap { $0 as? Cover }.first { $0.question === question }
    }
    
    /// Does this after what iOS does there.
    private static func add(to selector: Selector, _ action: @escaping (UIAlertController) -> Void) {
        guard let method = class_getInstanceMethod(UIAlertController.self, selector) else { return }
        typealias Call = @convention(c) (UIAlertController, Selector, Bool) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Call.self)
        let both: @convention(block) (UIAlertController, Bool) -> Void = { question, isAnimated in
            original(question, selector, isAnimated)
            action(question)
        }
        // Only for alerts, also if the method is that of every view controller.
        class_replaceMethod(UIAlertController.self, selector, imp_implementationWithBlock(both), method_getTypeEncoding(method))
    }
    
    /// Lies over the whole window and takes the fingers. Nobody can see it, and VoiceOver, Switch Control and a keyboard don't know of it.
    ///
    /// Whatever happens, the question is never kept from its answer: three seconds after it began to open this takes nothing any more, by the
    /// clock alone. It goes sooner if something else comes over the question, if the window gets another size, as when the phone is turned, and if
    /// the app goes to the background.
    final class Cover: UIView {
        /// The question has it while it takes no answer, for the UI tests. The view itself stays a little longer, for a tap that the app hears of
        /// late. VoiceOver doesn't read it.
        static let identifier = "witly-question-rests"
        
        private(set) weak var question: UIAlertController?
        private let limit: ContinuousClock.Instant
        /// Only for the times: it listens on no window.
        private var taps = WitlyLateTaps { [] }
        private var presses: [ObjectIdentifier: (start: ContinuousClock.Instant, point: CGPoint)] = [:]
        private var size = CGSize.zero
        private var hasOpened = false
        private var isOver = false
        private var formerIdentifier: String?
        private var leaving: Task<Void, Never>?
        
        /// - Parameter center: tells when the app goes to the background.
        init(question: UIAlertController, now: ContinuousClock.Instant = .now, center: NotificationCenter = .default) {
            self.question = question
            limit = now + WitlyRestTime.most
            super.init(frame: .zero)
            taps.stop(for: WitlyRestTime.most, now: now)
            autoresizingMask = [.flexibleWidth, .flexibleHeight]
            isMultipleTouchEnabled = true
            accessibilityElementsHidden = true
            center.addObserver(self, selector: #selector(leave), name: UIApplication.didEnterBackgroundNotification, object: nil)
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
        
        func lie(over window: UIWindow) {
            size = window.bounds.size
            frame = window.bounds
            window.addSubview(self)
            formerIdentifier = question?.view.accessibilityIdentifier
            tellTests()
            leaving = Task { [weak self] in
                repeat {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !Task.isCancelled else { return }
                    self?.tellTests()
                } while self?.isNeeded == true
                self?.leave()
            }
        }
        
        /// The time that somebody needs to read it starts only now.
        func stands() {
            guard !isOver, !hasOpened else { return }
            hasOpened = true
            taps = WitlyLateTaps { [] }
            taps.stop(for: WitlyRestTime.question)
            // What UIKit has put there for the question comes before this one.
            if question?.presentedViewController == nil {
                superview?.bringSubviewToFront(self)
            }
        }
        
        /// For good. From here on the question is as iOS has made it.
        @objc func leave() {
            guard !isOver else { return }
            isOver = true
            leaving?.cancel()
            question?.viewIfLoaded?.accessibilityIdentifier = formerIdentifier
            removeFromSuperview()
        }
        
        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != size {
                leave()
            }
        }
        
        /// By the clock, so if it goes late, it takes nothing all the same.
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            // Without an event nobody has tapped: something only asks what is there.
            guard let event, event.type == .touches, !WitlyLateTaps.sparesFingers else { return false }
            return takesTap(at: point, begunAt: Self.start(event.timestamp))
        }
        
        func takesTap(at point: CGPoint, begunAt start: ContinuousClock.Instant, now: ContinuousClock.Instant = .now) -> Bool {
            isOverQuestion && now < limit && taps.stopsTap(at: point, begunAt: start)
        }
        
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                presses[ObjectIdentifier(touch)] = (Self.start(touch.timestamp), touch.location(in: self))
            }
        }
        
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { }
        
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                guard let press = presses.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
                let end = touch.location(in: self)
                // A try to scroll doesn't start the time again.
                if max(abs(end.x - press.point.x), abs(end.y - press.point.y)) <= WitlyFinger.slack {
                    taps.tapWasStopped(at: press.point, begunAt: press.start)
                }
            }
        }
        
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                presses[ObjectIdentifier(touch)] = nil
            }
        }
        
        private func tellTests() {
            question?.viewIfLoaded?.accessibilityIdentifier = taps.isStopping ? Self.identifier : formerIdentifier
        }
        
        /// A finger that is still down can start the time again, and the app can still hear of one that went down in time.
        private var isNeeded: Bool {
            isOverQuestion && ContinuousClock.now < limit && (taps.isWaiting || !presses.isEmpty)
        }
        
        /// Not once it was answered, such as with a key, or something else has come over it.
        private var isOverQuestion: Bool {
            guard !isOver, let question, !question.isBeingDismissed, question.presentedViewController == nil else { return false }
            return !hasOpened || question.viewIfLoaded?.window === window
        }
        
        /// The app can hear of it late, while it is busy drawing.
        private static func start(_ timestamp: TimeInterval) -> ContinuousClock.Instant {
            ContinuousClock.now - .seconds(max(0, ProcessInfo.processInfo.systemUptime - timestamp))
        }
    }
}

extension View {
    /// For a list whose rows can be answered. Once one goes, those below move up under the finger, and the second of two taps would be for the
    /// next one. So for a moment the list takes no tap (`WitlyLateTaps`). It goes around the list, not on what scrolls.
    /// - Parameter isPaused: while something lies over the list that was opened on purpose.
    func witlyRestsWhenRowsGo(_ ids: [String], isPaused: Bool = false) -> some View {
        modifier(WitlyRestWhenRowsGo(ids: ids, isPaused: isPaused))
    }
}

private struct WitlyRestWhenRowsGo: ViewModifier {
    let ids: [String]
    let isPaused: Bool
    
    /// In the window.
    @State private var frame = CGRect.zero
    /// Not below another page.
    @State private var isInFront = false
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .onChange(of: ids) { old, new in
                if isInFront, !isPaused, !Set(old).isSubset(of: new) {
                    WitlyLateTaps.shared.stop(at: frame, for: WitlyRestTime.question)
                }
            }
            .onAppear { isInFront = true }
            .onDisappear { isInFront = false }
    }
}
