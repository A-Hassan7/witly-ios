//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// How long a place takes no tap once something has come there, or has gone from it. All of these times are here.
enum WitlyRestTime {
    /// One of our small questions: once it opens, and once it was answered. The answers in a sheet, and one of iOS: again once it stands. What
    /// has just come to the end of the message field (`WitlyEndOfField`).
    nonisolated static let question: Duration = .milliseconds(700)
    /// "Stop" and Send of our bar once a recording shows: nobody means to send a shorter one. So whoever taps every 0.8 seconds sends none either.
    nonisolated static let shortestRecording: Duration = .seconds(1)
    /// The red button of a sheet that has come up under the tap that opened the sheet (`WitlyOpeningTap`). It goes by when that finger went down.
    nonisolated static let redAnswer: Duration = .milliseconds(1500)
    /// The Make sheet, once it opens: a tap above it would close it again.
    nonisolated static let makeSheet: Duration = .milliseconds(700)
    /// A page that is about to open, or on its way in: no row of the one below opens another.
    nonisolated static let page: Duration = .milliseconds(500)
    /// Where a notice with "Undo" stood.
    nonisolated static let undo: Duration = .seconds(1)
    /// Send and the buttons beside it, where "Stop making" was. They wait by themselves (`WitlyTapRest`), as VoiceOver has to wait there too.
    nonisolated static let send: Duration = .seconds(1)
    /// Send below a popular meme or GIF that has just opened, where a picture of the list was. VoiceOver doesn't wait there.
    nonisolated static let popular: Duration = .milliseconds(500)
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
        /// Of the answers in a sheet that opens, so its time starts again once that stands.
        let isForSheet: Bool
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
        begin(for: time, atMost: max(WitlyRestTime.most, time * 3), now: now) { place?.contains($0) != false }
    }
    
    /// The same for what can still move or go.
    /// - Parameter place: where it is in the window, asked for each tap. Nil stops nothing.
    func stop(for time: Duration, now: ContinuousClock.Instant = .now, at place: @escaping () -> CGRect?) {
        begin(for: time, atMost: max(WitlyRestTime.most, time * 3), now: now) { place()?.contains($0) == true }
    }
    
    /// For a sheet of `WitlyQuestionSheet` that begins to open now. At first no tap counts but one on the way out. What lies under the answers rests
    /// for longer: iOS loses a tap that comes to one of them on the way up, and the app never hears of it. So that tap can't start the time again,
    /// and the next one would answer. Once the sheet stands their time starts again (`sheetMoved`).
    /// - Parameter isAt: whether a point in the window is at such a part of the sheet.
    func stopForSheet(for time: Duration, now: ContinuousClock.Instant = .now,
                      isAt: @escaping (WitlySheetPart, CGPoint) -> Bool = { WitlySheetPlace.contains($1, in: $0) }) {
        let most = max(WitlyRestTime.most, time * 3)
        begin(for: time, atMost: most, now: now) { !isAt(.wayOut, $0) }
        begin(for: time, atMost: most, isForSheet: true, now: now) { isAt(.answers, $0) }
    }
    
    /// The sheet that began to open last has moved on, and in the end it stands. The time of its answers starts again, but never goes on beyond the limit that it
    /// had from the start. Does nothing for a sheet that stops no tap.
    func sheetMoved(now: ContinuousClock.Instant = .now) {
        if let index = stops.lastIndex(where: \.isForSheet) {
            startAgain(index, from: now)
        }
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
            startAgain(index, from: start)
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
    
    private func startAgain(_ index: Int, from start: ContinuousClock.Instant) {
        stops[index].end = min(max(stops[index].end, start + stops[index].time), stops[index].limit)
        stops[index].isOverSince = nil
    }
    
    private func begin(for time: Duration, atMost most: Duration, isForSheet: Bool = false, now: ContinuousClock.Instant,
                       covers: @escaping (CGPoint) -> Bool) {
        stops.append(.init(covers: covers, time: time, isForSheet: isForSheet, limit: now + most, end: now + time))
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
            taps?.stopsTap(at: touch.location(in: nil), begunAt: WitlyFinger.start(of: touch)) == true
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
                if let press = presses.removeValue(forKey: ObjectIdentifier(touch)), !press.hasMoved {
                    taps?.tapWasStopped(at: press.point, begunAt: press.start)
                }
            }
            finish()
        }
        
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches {
                presses[ObjectIdentifier(touch)] = nil
            }
            finish()
        }
        
        override func reset() {
            super.reset()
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

// MARK: - Once a sheet stands

/// What is in a sheet that asks something, as its parts don't rest for the same time.
enum WitlySheetPart {
    case answers
    /// Cancel. It never waits for the sheet.
    case wayOut
}

extension View {
    /// Around what is in a sheet that has `WitlyLateTaps.stopForSheet` from when it begins to open. Nothing looks different.
    func witlyRestsAgainOnceSheetStands() -> some View {
        background {
            WitlySheetMoves()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
    
    /// Says where a part of such a sheet is.
    func witlySheetPart(_ part: WitlySheetPart) -> some View {
        background {
            WitlySheetPlace(part: part)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// As large as its part. A view of UIKit says where that is in the window, also while the sheet comes up or scrolls.
struct WitlySheetPlace: UIViewRepresentable {
    let part: WitlySheetPart
    
    private static let places = NSHashTable<Place>.weakObjects()
    
    static func contains(_ point: CGPoint, in part: WitlySheetPart) -> Bool {
        places.allObjects.contains { $0.part == part && $0.window != nil && $0.convert($0.bounds, to: nil).contains(point) }
    }
    
    func makeUIView(context: Context) -> Place {
        let place = Place(part: part)
        Self.places.add(place)
        return place
    }
    
    func updateUIView(_ view: Place, context: Context) { }
    
    final class Place: UIView {
        let part: WitlySheetPart
        
        init(part: WitlySheetPart) {
            self.part = part
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }
}

/// Only a view controller hears when the sheet that it is in comes up and when it stands.
private struct WitlySheetMoves: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }
    
    func updateUIViewController(_ controller: Controller, context: Context) { }
    
    final class Controller: UIViewController {
        /// From then on it can only come back from below another page.
        private var hasStood = false
        
        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }
        
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            tell()
        }
        
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            tell()
            hasStood = true
        }
        
        /// SwiftUI can add it while the sheet is on its way, so it also asks for the end of that.
        private func tell() {
            guard !hasStood else { return }
            WitlyLateTaps.shared.sheetMoved()
            transitionCoordinator?.animate(alongsideTransition: nil) { context in
                if !context.isCancelled {
                    WitlyLateTaps.shared.sheetMoved()
                }
            }
        }
    }
}

// MARK: - At the end of the message field

/// What stands at the end of the message field. They take each other's place, so the second of two taps on one of them comes to the next.
nonisolated enum WitlyEndOfField: CaseIterable {
    /// For a text. It never waits.
    case textSend
    case microphone
    /// Of Element, while it records.
    case stop
    /// Of Element, for a voice message that has been stopped.
    case voiceSend
    /// Of our bar for a voice message (`WitlyVoiceBar`), which has it from the start. "Stop" stands elsewhere there.
    case barSend
    /// The ring while a voice message is sent.
    case sending
    /// Nothing, as while a text is formatted.
    case other
    
    /// For how long it takes no tap: where nobody can have meant it yet, and it would record, stop or send. Nil where it takes one at once.
    /// - Parameter former: what stood there until now.
    func rest(after former: Self) -> Duration? {
        switch (former, self) {
        case (.textSend, .microphone), (.sending, .microphone), (.stop, .voiceSend): WitlyRestTime.question
        case (.microphone, .stop), (.microphone, .barSend): WitlyRestTime.shortestRecording
        // A letter was typed while the recorder started.
        case (.textSend, .stop), (.textSend, .barSend): WitlyRestTime.shortestRecording
        default: nil
        }
    }
}

extension ComposerToolbarViewState {
    /// - Parameter hasVoiceBar: our bar for a voice message, in place of Element's.
    func witlyEndOfField(hasVoiceBar: Bool) -> WitlyEndOfField {
        if bindings.composerFormattingEnabled {
            .other
        } else if isUploading {
            .sending
        } else if isVoiceMessageModeActivated {
            hasVoiceBar ? .barSend : showSendButton ? .voiceSend : .stop
        } else {
            showSendButton ? .textSend : .microphone
        }
    }
}

extension View {
    /// Around the message field. What has just come to its end rests for a moment where a second tap would record, stop or send a voice
    /// message that nobody meant (`WitlyEndOfField.rest`). The rest is over as soon as something else stands there. Put
    /// `.witlyEndOfFieldPlace()` on each of these buttons.
    func witlyRestsAtEndOfField(_ state: ComposerToolbarViewState) -> some View {
        modifier(WitlyEndOfFieldRest(state: state))
    }
    
    /// - Parameter isInVoiceBar: on Send of our bar, as Element's buttons are still there below it, unseen.
    func witlyEndOfFieldPlace(isInVoiceBar: Bool = false) -> some View {
        modifier(WitlyEndOfFieldPlaceReader(isInVoiceBar: isInVoiceBar))
    }
}

private extension EnvironmentValues {
    @Entry var witlyEndOfFieldPlace: WitlyEndOfFieldPlace?
}

/// Nothing is drawn from it.
private final class WitlyEndOfFieldPlace {
    /// In the window.
    var element: CGRect?
    var voiceBar: CGRect?
    /// Nil while the field isn't on the screen.
    var shown: WitlyEndOfField?
    
    func frame(of button: WitlyEndOfField) -> CGRect? {
        guard shown == button else { return nil }
        return button == .barSend ? voiceBar : element
    }
}

private struct WitlyEndOfFieldRest: ViewModifier {
    let state: ComposerToolbarViewState
    
    @Environment(\.witlyShowsPlusMenu) private var hasVoiceBar
    @State private var place = WitlyEndOfFieldPlace()
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyEndOfFieldPlace, place)
            .onChange(of: state.witlyEndOfField(hasVoiceBar: hasVoiceBar)) { former, shown in
                place.shown = shown
                guard let time = shown.rest(after: former) else { return }
                WitlyLateTaps.shared.stop(for: time) { [place] in place.frame(of: shown) }
            }
            .onDisappear { place.shown = nil }
    }
}

private struct WitlyEndOfFieldPlaceReader: ViewModifier {
    let isInVoiceBar: Bool
    
    @Environment(\.witlyEndOfFieldPlace) private var place
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                if isInVoiceBar {
                    place?.voiceBar = frame
                } else {
                    place?.element = frame
                }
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
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).forEach { watching.watch($0) }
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
    /// `false` takes the rest out, and every question of iOS answers at once again. Return still takes the way out.
    static let isOn = true
    
    /// Once, when the app starts.
    static func takeNoLateTaps() {
        // For the red buttons of our sheets.
        WitlyOpeningTap.watch()
        _ = added
    }
    
    /// What Return on a keyboard has to take in an alert with a red button. By itself iOS presses the red one if there are two.
    static func wayOut(of question: UIAlertController) -> UIAlertAction? {
        guard question.preferredStyle == .alert, question.actions.contains(where: { $0.style == .destructive }) else { return nil }
        return question.actions.first { $0.style == .cancel }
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
        add(to: #selector(UIViewController.viewWillAppear)) { question in
            givesReturnTheWayOut(question)
            if isOn { opens(question) }
        }
        add(to: #selector(UIViewController.viewDidAppear)) { question in
            if isOn { stands(question) }
        }
    }()
    
    /// On iOS 18 `.keyboardShortcut(.defaultAction)` on Cancel isn't enough. From iOS 26 on it is, and this would fill more buttons there.
    private static func givesReturnTheWayOut(_ question: UIAlertController) {
        if #unavailable(iOS 26), question.preferredAction == nil {
            question.preferredAction = wayOut(of: question)
        }
    }
    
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

extension View {
    /// For a page with an alert whose answer changes the rows below it. They can go later than the alert, and until then the second of two taps
    /// would open the one that lies under its button.
    func witlyRestsOnceClosed(_ isPresented: Bool) -> some View {
        onChange(of: isPresented) { _, isPresented in
            if !isPresented {
                WitlyLateTaps.shared.stop(for: WitlyRestTime.question)
            }
        }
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
