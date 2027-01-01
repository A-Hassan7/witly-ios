//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation
import SwiftUI

/// What is left of the user's AI credits, shared by Suggestions and Ask Witly.
@Observable
final class WitlyCredits {
    /// A question can use up to about this many tokens.
    static let tokensPerQuestion = 20000
    
    /// Nil as long as it can't be counted.
    private(set) var remaining: Int?
    /// The day the allowance is refilled, if the backend said so.
    private(set) var resetDate: Date?
    /// The backend turned down a request for lack of credits, whatever the balance says.
    private(set) var isRefused = false
    /// Questions about Witly itself are answered for free, also when nothing is left.
    private(set) var isHelpFree = false
    /// Today's free questions about Witly are used up. The balance says so, and so does a refusal.
    private(set) var helpLimit: WitlyHelpLimit?
    /// What the pages about the balance say.
    private(set) var state = WitlyCreditsState.loading
    @ObservationIgnored private var isLoading = false
    /// Set before it starts, as `isLoading` only is once it runs.
    @ObservationIgnored private var loadForPages: Task<Void, Never>?
    
    @ObservationIgnored private let load: () async throws -> WitlyCreditsResponse
    @ObservationIgnored private let lowMemory: WitlyLowCreditsMemory
    
    var isUsedUp: Bool {
        isRefused || remaining.map { $0 <= 0 } ?? false
    }
    
    var isNearlyUsedUp: Bool {
        !isUsedUp && remaining.map { $0 < Self.tokensPerQuestion } ?? false
    }
    
    /// "1 January", in words that fit in a sentence.
    var resetDateText: String? {
        resetDate.map(Self.text)
    }
    
    init(lowMemory: WitlyLowCreditsMemory = .init(), load: @escaping () async throws -> WitlyCreditsResponse) {
        self.lowMemory = lowMemory
        self.load = load
    }
    
    /// After something that used credits, when the user comes back to the app, and on the page about them. Each call costs the server
    /// a check with Supabase and a write, so nothing else does this, and never a page that only appears again.
    func refresh() async {
        guard let response = await answer() else { return }
        // A balance that can't be counted doesn't take a refusal back, and nor does a free answer.
        update(response, isRefused: isRefused && (response.tokensAllocated ?? 0) <= 0)
    }
    
    /// For every page that shows them. What is known stays right until something uses credits, and that loads them again.
    func loadIfNeeded() async {
        // Two that appear together wait for the same answer.
        if let loadForPages {
            return await loadForPages.value
        }
        guard !isLoading, [.loading, .unavailable].contains(state) else { return }
        // It goes on when the user leaves this page, as the next one may count on it.
        let load = Task {
            await refresh()
            loadForPages = nil
        }
        loadForPages = load
        await load.value
    }
    
    /// Shows that it is asking again.
    func retry() async {
        state = .loading
        await refresh()
    }
    
    /// Finds out whether there are more by now, while they are used up. A refusal ends only when the balance has grown, as the same one
    /// would be refused again.
    func lookForMore() async {
        guard let response = await answer() else { return }
        let before = remaining
        update(response, isRefused: isRefused)
        if isRefused, let before, let remaining, remaining > before {
            isRefused = false
        }
    }
    
    /// Whether to say now that they are running low: once when they get there, and then once a day at most. Asking counts as saying it.
    func takeLowNotice(now: Date = .now) -> Bool {
        isNearlyUsedUp && lowMemory.take(now: now)
    }
    
    /// The server dealt with a question of Ask Witly without naming the limit, so it is over, whatever the clock of this phone says.
    func helpWasPossible() {
        helpLimit = nil
    }
    
    /// A request was turned down for lack of credits.
    /// - Parameter helpLimit: only Ask Witly is told about it. What else is refused changes nothing about it.
    @discardableResult
    func requestWasRefused(helpLimit: WitlyHelpLimit? = nil) -> Task<Void, Never> {
        isRefused = true
        if let helpLimit {
            self.helpLimit = helpLimit
        }
        return Task {
            if let response = await answer() {
                update(response, isRefused: true)
            }
        }
    }
    
    static func text(for resetDate: Date) -> String {
        resetDate.formatted(.dateTime.day().month(.wide))
    }
    
    nonisolated static func nextReset(after date: Date, period: String?) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(byAdding: period == "day" ? .day : .month, value: 1, to: date)
    }
    
    // MARK: - Private
    
    private func answer() async -> WitlyCreditsResponse? {
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await load()
            state = .init(response: response)
            return response
        } catch {
            // The user left the page meanwhile, which says nothing about the server.
            if !Task.isCancelled, (error as? URLError)?.code != .cancelled {
                state = .unavailable
            }
            return nil
        }
    }
    
    private func update(_ response: WitlyCreditsResponse, isRefused: Bool) {
        // An allowance of 0 has nothing left. One that isn't known can't be counted: the backend decides.
        remaining = response.tokensAllocated.flatMap { $0 > 0 ? response.tokensRemaining : 0 }
        resetDate = response.lastResetAt.flatMap { Self.nextReset(after: $0, period: response.resetPeriod) }
        self.isRefused = isRefused
        isHelpFree = response.helpAnswers ?? false
        // Without one it stays as it is, as an older server only says it with a refusal. It ends by itself.
        if let helpLimit = response.helpLimit {
            self.helpLimit = helpLimit
        }
        if let remaining, remaining >= Self.tokensPerQuestion {
            lowMemory.startAgain()
        }
    }
}

/// How many free questions about Witly somebody without credits had today, and when there are new ones. Both come from the server.
nonisolated struct WitlyHelpLimit: Equatable, Sendable, Codable {
    let questions: Int
    /// Midnight UTC, which is another time of the day on most phones.
    let resetsAt: Date
    
    enum CodingKeys: String, CodingKey {
        case questions
        case resetsAt = "resets_at"
    }
    
    var title: String {
        UntranslatedL10n.screenWitlyAskHelpLimitTitle(questions.formatted())
    }
    
    /// "You’ll get 30 more at 19:00.", in the time of this phone.
    func message(at now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let number = questions.formatted()
        let isToday = calendar.isDate(resetsAt, inSameDayAs: now)
        if !isToday, calendar.startOfDay(for: resetsAt) == resetsAt {
            return UntranslatedL10n.screenWitlyAskHelpLimitTomorrow(number)
        }
        var time = resetsAt.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour().minute())
        // The sentence has its own, and in some languages the time is "7:00 p.m.".
        if time.hasSuffix(".") {
            time.removeLast()
        }
        return isToday ? UntranslatedL10n.screenWitlyAskHelpLimitToday(number, time) : UntranslatedL10n.screenWitlyAskHelpLimitTomorrowAt(number, time)
    }
}

/// What Ask Witly says while the credits are used up: the words of its look, and what somebody can still ask for free.
struct WitlyAskUsedUpWords {
    private let usual: (title: String, message: String?)
    private let isHelpFree: Bool
    private let helpLimit: WitlyHelpLimit?
    
    init(title: String, message: String?, credits: WitlyCredits) {
        usual = (title, message)
        isHelpFree = credits.isHelpFree
        helpLimit = credits.helpLimit
    }
    
    /// They change with the time: the limit ends by itself, and "tomorrow" is wrong after midnight. So show them in a `SwiftUI.TimelineView`.
    func at(_ now: Date) -> (title: String, message: String?) {
        if let helpLimit, now < helpLimit.resetsAt {
            return (helpLimit.title, helpLimit.message(at: now))
        }
        guard isHelpFree else { return usual }
        return (usual.title, [usual.message, UntranslatedL10n.screenWitlyAskHelpHint].compactMap(\.self).joined(separator: "\n"))
    }
}

/// When a chat last said that the AI credits are running low. Kept on this phone only.
final class WitlyLowCreditsMemory {
    private static let pause: TimeInterval = 24 * 60 * 60
    
    private let defaults: UserDefaults?
    private let key: String
    private var date: Date?
    
    /// - Parameter defaults: where the date is kept, nil for nowhere.
    init(userID: String = "", defaults: UserDefaults? = nil) {
        self.defaults = defaults
        key = Self.key(userID)
        date = defaults?.object(forKey: key) as? Date
    }
    
    /// - Returns: false if it was said within the last day. A clock that was set back doesn't silence it.
    func take(now: Date) -> Bool {
        if let date, (0..<Self.pause).contains(now.timeIntervalSince(date)) { return false }
        date = now
        defaults?.set(now, forKey: key)
        return true
    }
    
    /// There are enough credits, so the next time they run low is news.
    func startAgain() {
        guard date != nil else { return }
        date = nil
        defaults?.removeObject(forKey: key)
    }
    
    /// The account leaves this phone.
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: key(userID))
    }
    
    private static func key(_ userID: String) -> String {
        "witly.low_credits.\(userID)"
    }
}

/// Says that the AI credits are used up and when there are more. The same card wherever they are needed.
struct WitlyCreditsUsedUpCard: View {
    let credits: WitlyCredits
    let action: () -> Void
    
    var body: some View {
        WitlyNoticeCard(title: UntranslatedL10n.screenWitlyCreditsUsedUpTitle,
                        message: credits.resetDateText.map { UntranslatedL10n.screenWitlyCreditsUsedUpMessage($0) },
                        actionTitle: UntranslatedL10n.screenWitlyCreditsAction, action: action)
    }
}
