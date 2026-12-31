//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// Chooses how the mascot in the message field of one chat moves. `WitlyIdeaCard` and `WitlyRoomSuggestionsViewModel` tell it what happens,
/// and `WitlyLivelyMascotView` draws what it shows. Nothing here runs while the mascot isn't there to be seen.
@Observable
final class WitlyLivelyDirector {
    /// What the mascot stands for while it doesn't move.
    nonisolated struct Situation: Equatable, Sendable {
        /// What is being made for the chat: suggestions, one more of them, pictures.
        var jobs: Set<String> = []
        var isMenuShown = false
        /// On the card, or behind the mascot.
        var hasIdea = false
        var hasDraft = false
        
        var face: WitlyLivelyFace {
            if !jobs.isEmpty {
                .dots
            } else if isMenuShown {
                .up
            } else if hasIdea {
                .wink
            } else {
                faceWithoutIdea
            }
        }
        
        var faceWithoutIdea: WitlyLivelyFace {
            hasDraft ? .soft : .rest
        }
    }
    
    nonisolated enum Show: Equatable, Sendable {
        case still(WitlyLivelyPose)
        /// `offset` is how much of the movement was over at its start.
        case moving(WitlyLivelyMoment, start: Date, offset: TimeInterval)
        /// The three dots jump once.
        case dots(start: Date)
    }
    
    nonisolated struct Times: Sendable {
        /// Messages that come closer together than this are one.
        var burst: TimeInterval = 2
        /// Two changes of the text that are closer together than this are fast typing.
        var fast: TimeInterval = 0.19
        /// How long the user has to stop for that to be over.
        var pause: TimeInterval = 0.7
        /// A draft that begins sooner than this after the last change goes on with the one before.
        var newDraft: TimeInterval = 1.1
        var quiet: TimeInterval = 13
        /// As much of the press as a tap goes on from.
        var press: TimeInterval = 0.095
        /// Until the phone knows that a finger that lifted was no tap.
        var lift: TimeInterval = 0.06
    }
    
    /// How long a finger holds the mascot until its menu opens.
    nonisolated static let holdTime: TimeInterval = 0.45
    /// How far that finger may move, in points.
    nonisolated static let holdDistance: CGFloat = 10
    
    private(set) var show = Show.still(.init(.rest))
    
    /// Something that isn't part of the chat is over it. Asked when a movement would start.
    @ObservationIgnored var isCovered: () -> Bool = { false }
    @ObservationIgnored private(set) var situation = Situation()
    @ObservationIgnored private var lively: WitlyLively?
    /// The view that has the mascot now. When it goes from the field to the row under it, the new one can come before the old one has gone.
    @ObservationIgnored private var view: AnyHashable?
    @ObservationIgnored private var hasEntered = false
    @ObservationIgnored private var isFast = false
    @ObservationIgnored private var isPressed = false
    @ObservationIgnored private var hasDozed = false
    /// In place of the last face of the movement.
    @ObservationIgnored private var lastFace: WitlyLivelyFace?
    @ObservationIgnored private var pressedAt: Date?
    @ObservationIgnored private var lastArrival = Date.distantPast
    @ObservationIgnored private var lastEdit = Date.distantPast
    @ObservationIgnored private let times: Times
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var showTask: Task<Void, Never>?
    @ObservationIgnored private var liftTask: Task<Void, Never>?
    @ObservationIgnored private var pauseTask: Task<Void, Never>?
    @ObservationIgnored private var quietTask: Task<Void, Never>?
    
    /// The app is in front.
    @ObservationIgnored var isActive = true {
        didSet { if isActive != oldValue { surroundingsChanged() } }
    }
    
    /// The user reads further up in the chat.
    @ObservationIgnored var isReading = false {
        didSet { if isReading != oldValue { surroundingsChanged() } }
    }
    
    @ObservationIgnored var reducesMotion = false {
        didSet { if reducesMotion != oldValue { surroundingsChanged() } }
    }
    
    init(times: Times = .init(), now: @escaping () -> Date = { .now }) {
        self.times = times
        self.now = now
    }
    
    deinit {
        showTask?.cancel()
        liftTask?.cancel()
        pauseTask?.cancel()
        quietTask?.cancel()
    }
    
    /// How it looks at a time.
    func pose(at date: Date) -> WitlyLivelyPose {
        switch show {
        case .still(let pose): pose
        case .moving(let moment, let start, let offset): score(moment).pose(at: offset + max(0, date.timeIntervalSince(start)))
        case .dots(let start): WitlyLivelyDots.pose(at: date.timeIntervalSince(start))
        }
    }
    
    /// Whether the picture changes by itself now.
    var isMoving: Bool {
        if case .still = show { false } else { true }
    }
    
    // MARK: - The screen
    
    func appeared(_ lively: WitlyLively, in situation: Situation, view: AnyHashable = "field") {
        self.lively = lively
        self.situation = situation
        self.view = view
        if hasEntered {
            settle()
            waitForQuiet()
        } else {
            hasEntered = true
            play(.entry)
        }
    }
    
    /// The chat was closed or left, or it has no mascot now.
    func disappeared(view: AnyHashable = "field") {
        guard view == self.view else { return }
        self.view = nil
        isFast = false
        settle()
        pauseTask?.cancel()
        quietTask?.cancel()
    }
    
    func changed(to new: Situation) {
        guard new != situation else { return }
        let isNewJob = !new.jobs.subtracting(situation.jobs).isEmpty
        situation = new
        guard isThere else { return }
        if isNewJob {
            play(.thinking)
        } else {
            // A movement goes on, and looks at the situation once it is over.
            if !isBusy || isAsleep {
                settle()
            }
            waitForQuiet()
        }
    }
    
    // MARK: - What happens
    
    func messageArrived() {
        let isBurst = now().timeIntervalSince(lastArrival) < times.burst
        lastArrival = now()
        if isBurst {
            somethingHappened()
        } else {
            play(.arrival)
        }
    }
    
    /// A round has its first suggestion, or one more is there.
    func suggestionsArrived() {
        play(.ready)
    }
    
    func suggestionUsed() {
        play(.typing)
    }
    
    func messageSent() {
        isFast = false
        lastEdit = .distantPast
        play(.sent)
    }
    
    /// - Parameters:
    ///   - isFirst: The field was empty before.
    ///   - isEmpty: It is now.
    func textChanged(isFirst: Bool, isEmpty: Bool) {
        let gap = now().timeIntervalSince(lastEdit)
        lastEdit = now()
        guard isThere else { return }
        isFast = !isEmpty && gap < times.fast
        if isEmpty || isFast {
            settle()
        } else if isFirst, gap > times.newDraft {
            play(.typing)
        } else if isAsleep {
            settle()
        }
        waitForQuiet()
        pauseTask?.cancel()
        guard isFast else { return }
        pauseTask = after(times.pause) { director in
            director.isFast = false
            director.settle()
            director.waitForQuiet()
        }
    }
    
    /// Anything else, such as a tap into the field.
    func somethingHappened() {
        guard isThere else { return }
        if isAsleep {
            settle()
        }
        waitForQuiet()
    }
    
    // MARK: - The finger
    
    func fingerDown() {
        guard isThere, !isPressed else { return }
        play(.hold, until: Self.holdTime)
        isPressed = true
        pressedAt = now()
    }
    
    /// It moved away, or the phone took the touch.
    func pressCancelled() {
        liftTask?.cancel()
        pressedAt = nil
        guard isPressed else { return }
        settle()
    }
    
    /// The tap itself comes at about the same time, in either order.
    func fingerLifted() {
        guard isPressed else { return }
        liftTask?.cancel()
        liftTask = after(times.lift) { $0.pressCancelled() }
    }
    
    /// Goes on from where the press is. Without a finger, as with VoiceOver, it is all of the movement.
    /// - Parameter showsIdea: false when the tap puts the idea away, or there is none. Then the mascot doesn't wink, and rests.
    func tapped(showsIdea: Bool = true) {
        let pressed = pressedAt.map { now().timeIntervalSince($0) } ?? 0
        pressedAt = nil
        play(.tap, from: min(max(0, pressed), times.press), lastFace: showsIdea ? nil : situation.faceWithoutIdea)
    }
    
    /// The menu opens now. Call it before that, as a menu can cover the chat.
    func held() {
        pressedAt = nil
        play(.hold, from: Self.holdTime)
    }
    
    #if DEBUG
    
    // MARK: - Pictures
    
    /// Stops a movement at a time in it, until something happens.
    func freeze(_ moment: WitlyLivelyMoment, at time: TimeInterval) {
        stop()
        quietTask?.cancel()
        show = .still(score(moment).pose(at: time))
    }
    
    func playForFilm(_ moment: WitlyLivelyMoment) {
        play(moment)
    }
    #endif
    
    // MARK: - Private
    
    /// The mascot is on the screen.
    private var isThere: Bool {
        view != nil
    }
    
    private var isWorking: Bool {
        !situation.jobs.isEmpty
    }
    
    private var canMove: Bool {
        isThere && isActive && !isReading && !isFast && !isCovered()
    }
    
    private var isBusy: Bool {
        if isPressed { return true }
        if case .moving = show { return true }
        return false
    }
    
    /// Or it yawns now and is about to be.
    private var isAsleep: Bool {
        if case .moving(.quiet, _, _) = show { return true }
        return hasDozed
    }
    
    private func score(_ moment: WitlyLivelyMoment) -> WitlyLivelyScore {
        let score = lively?.scores[moment] ?? .init(keys: [])
        return lastFace.map(score.ending) ?? score
    }
    
    /// In place of the movement, with Reduce Motion.
    private func stillFace(_ moment: WitlyLivelyMoment) -> WitlyLivelyFace {
        guard !isWorking else { return .dots }
        return lastFace ?? lively?.stillFaces[moment] ?? .rest
    }
    
    /// Takes the place of what moves now.
    private func play(_ moment: WitlyLivelyMoment, from offset: TimeInterval = 0, until end: TimeInterval? = nil, lastFace: WitlyLivelyFace? = nil) {
        guard isThere else { return }
        stop()
        self.lastFace = lastFace
        if moment != .quiet {
            waitForQuiet()
        }
        guard canMove else { return settle() }
        let isPress = end != nil
        guard !reducesMotion else {
            show = .still(.init(isPress ? .press : stillFace(moment)))
            hasDozed = moment == .quiet
            if moment == .tap {
                // Nothing moves, but the wink has to end here too when the tap has brought no idea.
                showTask = after(self.score(moment).duration - offset) { director in
                    if !director.situation.hasIdea {
                        director.settle()
                    }
                }
            }
            return
        }
        let score = score(moment)
        let end = end ?? score.duration
        show = .moving(moment, start: now(), offset: offset)
        showTask = after(end - offset) { director in
            if isPress {
                director.show = .still(score.pose(at: end))
            } else {
                director.ended(moment)
            }
        }
    }
    
    /// The last face stays until something else happens, unless it would say something that isn't so.
    private func ended(_ moment: WitlyLivelyMoment) {
        let stays = switch moment {
        case .arrival, .quiet: true
        case .ready, .tap: situation.hasIdea
        case .hold: situation.isMenuShown
        case .entry, .typing, .thinking, .sent: false
        }
        guard stays, !isWorking else { return settle() }
        show = .still(score(moment).end)
        hasDozed = moment == .quiet
    }
    
    /// The still face of the situation. While something is being made, the dots go on.
    private func settle() {
        stop()
        show = .still(.init(situation.face))
        if isWorking, isThere, isActive, !isReading, !isFast, !reducesMotion {
            jumpDots()
        }
    }
    
    /// Once, and after the pause again. It draws only while they jump.
    private func jumpDots() {
        guard !isCovered() else {
            showTask = after(WitlyLivelyDots.interval) { $0.jumpDots() }
            return
        }
        show = .dots(start: now())
        showTask = after(WitlyLivelyDots.duration) { director in
            director.show = .still(.init(.dots))
            director.showTask = director.after(WitlyLivelyDots.interval - WitlyLivelyDots.duration) { $0.jumpDots() }
        }
    }
    
    private func stop() {
        showTask?.cancel()
        liftTask?.cancel()
        isPressed = false
        hasDozed = false
        lastFace = nil
    }
    
    private func surroundingsChanged() {
        guard isThere else { return }
        pressedAt = nil
        settle()
        waitForQuiet()
    }
    
    private func waitForQuiet() {
        quietTask?.cancel()
        guard isThere, isActive, !isReading, !isWorking else { return }
        quietTask = after(times.quiet) { director in
            guard director.canMove, !director.isWorking, !director.situation.hasIdea, !director.situation.isMenuShown, !director.isPressed else { return }
            director.play(.quiet)
        }
    }
    
    private func after(_ time: TimeInterval, _ action: @escaping (WitlyLivelyDirector) -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, time)))
            guard !Task.isCancelled, let self else { return }
            action(self)
        }
    }
}
