//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// From when to when a finger is on the screen, in seconds, and where.
struct WitlyTestFinger {
    let down: Double
    let at: CGPoint
    /// Where it is drawn to.
    var to: CGPoint?
    let up: Double
    
    static func tap(_ point: CGPoint, at time: Double) -> Self {
        .init(down: time, at: point, up: time + 0.05)
    }
}

enum WitlySwipe { case up, down }

extension XCUIApplication {
    /// As `swipeUp()` and `swipeDown()`, also with the phone on its side. With an iPhone 17 on its side, `swipeUp()` goes from (201, 65) to the top edge:
    /// 201 is the middle of the upright screen. On a page with a navigation bar the finger is on the bar, and nothing scrolls. So there it goes over
    /// the middle of the window, half as far as that is high.
    func swipe(_ direction: WitlySwipe, velocity: XCUIGestureVelocity = .default) {
        let window = windows.firstMatch.frame
        guard window.width > window.height else {
            direction == .up ? swipeUp(velocity: velocity) : swipeDown(velocity: velocity)
            return
        }
        let middle = coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: window.midX, dy: window.midY))
        let low = middle.withOffset(.init(dx: 0, dy: window.height / 4))
        let high = middle.withOffset(.init(dx: 0, dy: -window.height / 4))
        let (start, end) = direction == .up ? (low, high) : (high, low)
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: velocity, thenHoldForDuration: 0)
    }
    
    /// A simulator can hide its own keyboard. The element exists then too, below the edge of the screen, and nothing can close it.
    func waitForKeyboardOnScreen(timeout: TimeInterval = 10) -> Bool {
        let keyboard = keyboards.firstMatch
        let isOnScreen = NSPredicate { [self] _, _ in
            keyboard.exists && keyboard.frame.minY < windows.firstMatch.frame.maxY - 100
        }
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: isOnScreen, object: nil)], timeout: timeout) == .completed
    }
    
    /// Swipes up slowly until all of it is inside the window, and says whether it is.
    func scroll(toAllOf element: XCUIElement, atMost count: Int = 20) -> Bool {
        for _ in 0..<count {
            if shows(allOf: element) { return true }
            swipe(.up, velocity: .slow)
        }
        return shows(allOf: element)
    }
    
    /// `isHittable` alone is true as soon as an edge of it shows.
    /// - Parameter keyboard: if it is open, all of the element has to be above it.
    func shows(allOf element: XCUIElement, above keyboard: XCUIElement? = nil) -> Bool {
        guard element.exists, element.isHittable else { return false }
        let (window, place) = (windows.firstMatch.frame, element.frame)
        var end = window.maxY
        if let keyboard, keyboard.exists {
            end = min(end, keyboard.frame.minY)
        }
        return place.minY >= window.minY - 0.5 && place.maxY <= end + 0.5
    }
}

/// Plays fingers at exact times, also two at once. `tap()` takes as long as it likes. XCTest can do it, but only inside, so a test is skipped where
/// that has changed, and then it has proved nothing.
///
/// A finger that follows another one has to come at least 0.3 seconds after that one went down: sooner XCTest doesn't play it at all. It plays
/// one call at a time and refuses the next one until it has answered, which takes a little longer on a busy Mac. So the next one waits for the
/// answer, and the test fails if it comes too late by that.
///
/// If they weren't played it throws, so the test fails and says nothing about the app. The error has what XCTest answered and when. The report
/// of every test has these times too, as "Fingers: …", to compare with.
@MainActor
enum WitlyFingers {
    struct NotPlayed: LocalizedError, CustomStringConvertible {
        let description: String
        
        var errorDescription: String? {
            description
        }
    }
    
    /// How long XCTest gets to answer after the last finger was handed to it.
    private static let limit: TimeInterval = 20
    
    /// - Parameter waitsForAnswers: false only to see what XCTest says to a finger that comes too soon.
    static func play(_ fingers: [WitlyTestFinger], waitsForAnswers: Bool = true) throws {
        // Those that are on the screen together are played together. Any other one needs a call of its own, or it doesn't wait for its time.
        var groups: [[WitlyTestFinger]] = []
        for finger in fingers.sorted(by: { $0.down < $1.down }) {
            if let last = groups.last, finger.down <= last.map(\.up).max() ?? 0 {
                groups[groups.count - 1].append(finger)
            } else {
                groups.append([finger])
            }
        }
        var calls: [Call] = []
        let start = ProcessInfo.processInfo.systemUptime
        for group in groups {
            let first = group[0].down
            if waitsForAnswers, let last = calls.last {
                waitForAnswer(of: [last])
                // No answer or a no. What comes next would say nothing either, and the report below tells it.
                guard last.isPlayed else { break }
            }
            let late = ProcessInfo.processInfo.systemUptime - start - first
            if late < 0 {
                Thread.sleep(forTimeInterval: -late)
            } else if !calls.isEmpty {
                XCTAssertLessThan(late, 0.04, "This Mac is too busy for exact times")
            }
            try calls.append(begin(group.map { .init(down: $0.down - first, at: $0.at, to: $0.to, up: $0.up - first) }))
        }
        let answers = calls.map(\.answered)
        var isInTime = true
        if XCTWaiter().wait(for: answers, timeout: limit) != .completed {
            isInTime = false
            // It has failed by now. This only tells an answer that is late from one that never comes. Nobody may wait for an expectation twice.
            waitForAnswer(of: calls)
        }
        let report = calls.map { $0.report(since: start) }.joined(separator: "; ")
        XCTContext.runActivity(named: "Fingers: \(report)") { _ in }
        guard isInTime, calls.allSatisfy(\.isPlayed) else {
            throw NotPlayed(description: "The fingers weren't played, so this says nothing about the app. \(report)")
        }
    }
    
    // MARK: - Private
    
    /// Not with their expectations, as `play` waits for those at the end.
    private static func waitForAnswer(of calls: [Call]) {
        let end = ProcessInfo.processInfo.systemUptime + limit
        while !calls.allSatisfy(\.hasAnswer), ProcessInfo.processInfo.systemUptime < end {
            RunLoop.current.run(until: .now + 0.002)
        }
    }
    
    private typealias NewRecord = @convention(c) (AnyObject, Selector, NSString, Int) -> Unmanaged<NSObject>?
    private typealias NewPath = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Unmanaged<NSObject>?
    private typealias Move = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Void
    private typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
    private typealias Synthesize = @convention(c) (AnyObject, Selector, NSObject, @convention(block) @Sendable (Bool, NSError?) -> Void) -> Unmanaged<AnyObject>?
    
    private static let missing = XCTSkip("This XCTest can't play fingers at exact times")
    
    /// One call of XCTest, and its answer. That can come on any thread.
    private final class Call: @unchecked Sendable {
        private struct Answer {
            let isPlayed: Bool
            let error: String?
            let time = ProcessInfo.processInfo.systemUptime
        }
        
        /// With a yes or a no.
        let answered = XCTestExpectation(description: "XCTest has answered")
        private let sent = ProcessInfo.processInfo.systemUptime
        private let lock = NSLock()
        private var answer: Answer?
        
        var hasAnswer: Bool {
            lock.withLock { answer != nil }
        }
        
        var isPlayed: Bool {
            lock.withLock { answer?.isPlayed == true }
        }
        
        func end(isPlayed: Bool, error: NSError?) {
            lock.withLock {
                answer = .init(isPlayed: isPlayed, error: error.map { "\($0.domain) \($0.code): \($0.localizedDescription)" })
            }
            answered.fulfill()
        }
        
        func report(since start: TimeInterval) -> String {
            let beginning = String(format: "sent at %.3f s", sent - start)
            guard let given = lock.withLock({ answer }) else { return "\(beginning), no answer" }
            let result = given.isPlayed ? "played" : "not played"
            return beginning + String(format: ", answer at %.3f s: ", given.time - start) + result + (given.error.map { " (\($0))" } ?? "")
        }
    }
    
    private static func begin(_ fingers: [WitlyTestFinger]) throws -> Call {
        guard let recordClass = NSClassFromString("XCSynthesizedEventRecord") as? NSObject.Type,
              let pathClass = NSClassFromString("XCPointerEventPath") as? NSObject.Type,
              let record = make(recordClass, "initWithName:interfaceOrientation:", as: NewRecord.self, { $0($1, $2, "fingers", 1) }),
              XCUIDevice.shared.responds(to: NSSelectorFromString("eventSynthesizer")),
              let synthesizer = XCUIDevice.shared.value(forKey: "eventSynthesizer") as? NSObject,
              let synthesize = method("synthesizeEvent:completion:", of: synthesizer, as: Synthesize.self) else { throw missing }
        for finger in fingers {
            guard let path = make(pathClass, "initForTouchAtPoint:offset:", as: NewPath.self, { $0($1, $2, finger.at, finger.down) }),
                  let move = method("moveToPoint:atOffset:", of: path, as: Move.self),
                  let lift = method("liftUpAtOffset:", of: path, as: Lift.self) else { throw missing }
            if let end = finger.to {
                for step in 1...20 {
                    let part = Double(step) / 20
                    let point = CGPoint(x: finger.at.x + (end.x - finger.at.x) * part, y: finger.at.y + (end.y - finger.at.y) * part)
                    move.call(path, move.selector, point, finger.down + (finger.up - finger.down - 0.1) * part)
                }
            }
            lift.call(path, lift.selector, finger.up)
            record.perform(NSSelectorFromString("addPointerEventPath:"), with: path)
        }
        let call = Call()
        let completion: @convention(block) @Sendable (Bool, NSError?) -> Void = { isPlayed, error in
            call.end(isPlayed: isPlayed, error: error)
        }
        _ = synthesize.call(synthesizer, synthesize.selector, record, completion)
        return call
    }
    
    private static func method<Function>(_ name: String, of object: NSObject, as type: Function.Type) -> (call: Function, selector: Selector)? {
        let selector = NSSelectorFromString(name)
        guard object.responds(to: selector), let method = object.method(for: selector) else { return nil }
        return (unsafeBitCast(method, to: type), selector)
    }
    
    /// `alloc` and the `init` with this name, which takes over what `alloc` has made.
    private static func make<Function>(_ kind: NSObject.Type, _ name: String, as type: Function.Type,
                                       _ call: (Function, AnyObject, Selector) -> Unmanaged<NSObject>?) -> NSObject? {
        guard kind.instancesRespond(to: NSSelectorFromString(name)),
              let empty = (kind as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() as? NSObject,
              let function = method(name, of: empty, as: type) else { return nil }
        return call(function.call, empty, function.selector)?.takeRetainedValue()
    }
}

@MainActor
extension XCUIElement {
    /// For an alert or a small sheet of iOS. Waits until it is there and takes an answer: at first it takes none, as the second of two taps would
    /// answer it (`WitlySystemQuestions`). A key doesn't have to wait.
    func waitUntilItTakesAnswers(timeout: TimeInterval = 5) -> Bool {
        guard waitForExistence(timeout: timeout) else { return false }
        // `WitlySystemQuestions.Cover.identifier`, which it has until then.
        let takesAnswers = XCTNSPredicateExpectation(predicate: .init(format: "identifier != %@", "witly-question-rests"), object: self)
        return XCTWaiter().wait(for: [takesAnswers], timeout: 5) == .completed
    }
}
