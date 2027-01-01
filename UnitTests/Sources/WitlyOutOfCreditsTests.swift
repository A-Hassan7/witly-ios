//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing
import UIKit

@MainActor
struct WitlyOutOfCreditsTests {
    /// Its own, as other tests come to the foreground at the same time.
    private let notificationCenter = NotificationCenter()
    
    /// What the server says about the credits, which a test can change.
    private final class Balance {
        var response: WitlyCreditsResponse
        var isReachable = true
        private(set) var loads = 0
        
        init(remaining: Int, allocated: Int) {
            response = Self.response(remaining: remaining, allocated: allocated)
        }
        
        static func response(remaining: Int, allocated: Int) -> WitlyCreditsResponse {
            .init(tokensRemaining: remaining, tokensAllocated: allocated,
                  lastResetAt: Date(timeIntervalSince1970: 1_796_083_200), resetPeriod: "month")
        }
        
        func load() throws -> WitlyCreditsResponse {
            loads += 1
            guard isReachable else { throw URLError(.timedOut) }
            return response
        }
    }
    
    // MARK: How often the server is asked
    
    @Test("Pages that come and go ask once. What uses credits, the page about them and coming back to the app ask each time")
    func asksOnlyWhenItNeedsTo() async throws {
        let balance = Balance(remaining: 1_900_000, allocated: 2_000_000)
        let assistant = makeAssistant(balance, events: [.answer(WitlyAskAnswer(text: "On Friday."))])
        let board = makeBoard(assistant)
        #expect(balance.loads == 0)
        
        // You, Ask Witly and Make, again and again.
        for _ in 0..<5 {
            await board.refresh()
            await assistant.refresh()
        }
        #expect(balance.loads == 1)
        #expect(board.creditsText == "95% left")
        
        await board.refreshCredits()
        #expect(balance.loads == 2)
        
        assistant.conversation(for: .inbox).ask("When does Sam land?")
        try await waitUntil { balance.loads == 3 }
        
        notificationCenter.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        try await waitUntil { balance.loads == 4 }
        
        await board.refresh()
        await assistant.refresh()
        try await Task.sleep(for: .milliseconds(100))
        #expect(balance.loads == 4)
    }
    
    @Test("A page asks again after a failure, and two at once ask together")
    func asksAgainAfterAFailure() async {
        let balance = Balance(remaining: 100, allocated: 100)
        balance.isReachable = false
        let credits = WitlyCredits { try balance.load() }
        await credits.loadIfNeeded()
        #expect(credits.state == .unavailable)
        #expect(balance.loads == 1)
        
        balance.isReachable = true
        async let first: Void = credits.loadIfNeeded()
        async let second: Void = credits.loadIfNeeded()
        _ = await (first, second)
        #expect(balance.loads == 2)
        #expect(credits.remaining == 100)
        
        balance.isReachable = false
        await credits.refresh()
        #expect(credits.remaining == 100, "what was known still counts")
    }
    
    // MARK: The balance
    
    @Test("An allowance of 0 has nothing left, and one that isn't known can't be counted")
    func noAllowance() async {
        let balance = Balance(remaining: 0, allocated: 0)
        let credits = WitlyCredits { try balance.load() }
        await credits.refresh()
        #expect(credits.isUsedUp)
        #expect(credits.remaining == 0)
        
        balance.response = .init(tokensRemaining: nil, tokensAllocated: nil, lastResetAt: nil, resetPeriod: nil)
        await credits.refresh()
        #expect(!credits.isUsedUp)
        #expect(!credits.isNearlyUsedUp)
        #expect(credits.remaining == nil)
    }
    
    @Test("While the server refuses, the same balance doesn't end that, and a larger one does")
    func lookingForMore() async {
        let balance = Balance(remaining: 300, allocated: 100_000)
        let credits = WitlyCredits { try balance.load() }
        await credits.requestWasRefused().value
        await credits.lookForMore()
        #expect(credits.isUsedUp)
        
        balance.response = Balance.response(remaining: 100_000, allocated: 100_000)
        await credits.lookForMore()
        #expect(!credits.isUsedUp)
    }
    
    @Test("That they run low is remembered for the account over a new start of the app")
    func lowNoticeIsRemembered() throws {
        let suite = "witly.tests.low-credits.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date(timeIntervalSince1970: 1_796_083_200)
        
        #expect(WitlyLowCreditsMemory(userID: "@a:b", defaults: defaults).take(now: now))
        #expect(!WitlyLowCreditsMemory(userID: "@a:b", defaults: defaults).take(now: now + 60))
        #expect(WitlyLowCreditsMemory(userID: "@c:b", defaults: defaults).take(now: now + 60))
        #expect(WitlyLowCreditsMemory(userID: "@a:b", defaults: defaults).take(now: now - 60), "the clock was set back")
        
        WitlyLowCreditsMemory(userID: "@a:b", defaults: defaults).startAgain()
        #expect(WitlyLowCreditsMemory(userID: "@a:b", defaults: defaults).take(now: now))
        WitlyLowCreditsMemory.forget(userID: "@a:b", defaults: defaults)
        #expect(WitlyLowCreditsMemory(userID: "@a:b", defaults: defaults).take(now: now))
    }
    
    // MARK: Ask Witly
    
    @Test(arguments: [0, 1])
    func aFreeQuestionCanBeAskedWithoutCredits(allocated: Int) async throws {
        let balance = Balance(remaining: 0, allocated: allocated)
        let answer = WitlyAskAnswer(text: "Open Settings, then Account, then Log out.")
        let assistant = makeAssistant(balance, events: [.answer(answer)])
        await assistant.credits.requestWasRefused().value
        #expect(assistant.credits.isUsedUp)
        
        let conversation = assistant.conversation(for: .inbox)
        #expect(WitlyAskView(conversation: conversation, assistant: assistant, mediaProvider: nil).fieldDisabledReason == nil)
        
        let loads = balance.loads
        conversation.ask("How do I log out of Witly?")
        try await waitUntil { balance.loads > loads && !conversation.isAnswering }
        await assistant.credits.refresh()
        
        guard case .answer = conversation.entries.last?.content else {
            Issue.record("Expected an answer")
            return
        }
        #expect(assistant.credits.isUsedUp, "a free answer doesn't bring the credits back, so the card with the date stays")
        #expect(assistant.credits.resetDateText != nil)
    }
    
    @Test
    func theFieldIsStillLockedWhereAskWitlyIsNotReady() async throws {
        let assistant = makeAssistant(Balance(remaining: 100, allocated: 100), error: .unavailable)
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask("When does Sam land?")
        try await waitUntil { conversation.isUnavailable }
        
        let view = WitlyAskView(conversation: conversation, assistant: assistant, mediaProvider: nil)
        #expect(view.fieldDisabledReason == UntranslatedL10n.screenWitlyAskFieldUnavailable)
    }
    
    // MARK: Free questions about Witly
    
    private static let midnight = Date(timeIntervalSince1970: 1_798_761_600) // 1 January 2027, 00:00 UTC
    private static let help = "You can still ask how Witly works."
    
    @Test("Both looks say that help is free, but only where the server answers it. An older one doesn't say so", arguments: [true, false, nil])
    func theHintThatHelpIsFree(helpAnswers: Bool?) async throws {
        let balance = Balance(remaining: 0, allocated: 100)
        balance.response.helpAnswers = helpAnswers
        let assistant = makeAssistant(balance)
        await assistant.credits.refresh()
        let date = try #require(assistant.credits.resetDateText)
        
        for (words, title) in shownWords(assistant) {
            #expect(words.at(.now).title == title)
            let lines = try #require(words.at(.now).message).split(separator: "\n").map(String.init)
            #expect(lines.count == (helpAnswers == true ? 2 : 1))
            #expect(lines[0].contains(date))
            #expect(lines.contains(Self.help) == (helpAnswers == true))
        }
    }
    
    @Test
    func theCreditsSayWhetherHelpIsFree() throws {
        let json = #"{"tokens_allocated": 100, "tokens_used": 100, "tokens_remaining": 0, "help_answers": true}"#
        #expect(try AGChatAPIClient.jsonDecoder.decode(WitlyCreditsResponse.self, from: Data(json.utf8)).helpAnswers == true)
        let older = #"{"tokens_allocated": 100, "tokens_used": 100, "tokens_remaining": 0}"#
        #expect(try AGChatAPIClient.jsonDecoder.decode(WitlyCreditsResponse.self, from: Data(older.utf8)).helpAnswers == nil)
    }
    
    @Test("After today's last free question both looks say so until there are new ones, and never name the day the credits come back")
    func theDailyLimit() async throws {
        let balance = Balance(remaining: 0, allocated: 100)
        balance.response.helpAnswers = true
        let limit = WitlyHelpLimit(questions: 30, resetsAt: Self.midnight)
        let assistant = makeAssistant(balance, error: .helpLimit(limit))
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask("How do I delete my account?")
        try await waitUntil { assistant.credits.helpLimit != nil && assistant.credits.isHelpFree }
        
        let before = Self.midnight - 60 * 60
        #expect(assistant.credits.isUsedUp)
        for (words, title) in shownWords(assistant) {
            #expect(words.at(before).title == "That’s today’s 30 free help questions")
            #expect(words.at(before).message == limit.message(at: before))
            #expect(words.at(Self.midnight).title == title)
            #expect(words.at(Self.midnight).message?.hasSuffix(Self.help) == true)
        }
        
        // What else is refused knows nothing about the free questions.
        await assistant.credits.requestWasRefused().value
        #expect(assistant.credits.helpLimit == limit)
    }
    
    @Test("The balance alone says that the free questions are used up, and one without it takes nothing back")
    func theBalanceKnowsTheDailyLimit() async throws {
        let json = #"{"tokens_allocated": 100, "tokens_used": 100, "tokens_remaining": 0, "help_answers": true, "daily_limit": {"questions": 30, "resets_at": "2027-01-01T00:00:00+00:00"}}"#
        let balance = Balance(remaining: 0, allocated: 100)
        balance.response = try AGChatAPIClient.jsonDecoder.decode(WitlyCreditsResponse.self, from: Data(json.utf8))
        let limit = WitlyHelpLimit(questions: 30, resetsAt: Self.midnight)
        let assistant = makeAssistant(balance)
        await assistant.refresh()
        
        #expect(balance.loads == 1, "the page asks for the balance anyway")
        #expect(assistant.credits.helpLimit == limit)
        for (words, _) in shownWords(assistant) {
            #expect(words.at(Self.midnight - 60).title == limit.title)
        }
        
        // As from an older server.
        balance.response.helpLimit = nil
        await assistant.credits.refresh()
        #expect(assistant.credits.helpLimit == limit)
    }
    
    @Test("A question that the server deals with ends the limit, also while the clock of the phone is behind", arguments: [nil, WitlyAskError.outOfCredits])
    func theDailyLimitEndsWithTheNextQuestion(error: WitlyAskError?) async throws {
        let assistant = makeAssistant(Balance(remaining: 0, allocated: 100), events: error == nil ? [.answer(WitlyAskAnswer(text: "Open Settings."))] : [],
                                      error: error)
        await assistant.credits.requestWasRefused(helpLimit: .init(questions: 30, resetsAt: .distantFuture)).value
        #expect(assistant.credits.helpLimit != nil)
        
        assistant.conversation(for: .inbox).ask("How do I log out of Witly?")
        try await waitUntil { assistant.credits.helpLimit == nil }
        #expect(assistant.credits.isUsedUp)
    }
    
    @Test("A question that fails says nothing about the limit")
    func aFailureKeepsTheDailyLimit() async throws {
        let balance = Balance(remaining: 0, allocated: 100)
        let assistant = makeAssistant(balance, error: .failed)
        await assistant.credits.requestWasRefused(helpLimit: .init(questions: 30, resetsAt: .distantFuture)).value
        let loads = balance.loads
        
        assistant.conversation(for: .inbox).ask("How do I log out of Witly?")
        try await waitUntil { balance.loads > loads }
        #expect(assistant.credits.helpLimit != nil)
    }
    
    /// The limit ends at midnight UTC. How a time is written is up to the system, and differs between its versions.
    @Test("The time of new free questions is that of the phone",
          arguments: [("America/New_York", "en_GB", -60, false, "19:00"),
                      ("Europe/Berlin", "en_GB", -120, true, "1:00"),
                      // Midnight has passed there.
                      ("Europe/Berlin", "en_GB", -30, false, "1:00"),
                      ("Asia/Kolkata", "en_GB", -60, false, "5:30"),
                      ("America/Toronto", "en_CA", -60, false, "7:00"),
                      ("Europe/Berlin", "en_CA", -120, true, "1:00"),
                      // The time can end with a full stop there.
                      ("America/New_York", "es_US", -60, false, "7:00")])
    func theTimeOfNewQuestions(zone: String, locale: String, minutes: Int, isTomorrow: Bool, hour: String) throws {
        let timeZone = try #require(TimeZone(identifier: zone))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.timeZone = timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        let written = formatter.string(from: Self.midnight)
        let time = written.hasSuffix(".") ? String(written.dropLast()) : written
        
        let shown = message(minutes: minutes, in: timeZone, locale: locale)
        #expect(withPlainSpaces(shown) == withPlainSpaces("You’ll get 30 more \(isTomorrow ? "tomorrow " : "")at \(time)."))
        #expect(shown.contains(hour))
        #expect(!shown.hasSuffix(".."))
    }
    
    @Test
    func newQuestionsAtMidnightComeTomorrow() throws {
        let london = try #require(TimeZone(identifier: "Europe/London"))
        #expect(message(minutes: -60, in: london, locale: "en_GB") == "You’ll get 30 more tomorrow.")
    }
    
    /// - Parameter minutes: from the end of the limit.
    private func message(minutes: Int, in timeZone: TimeZone, locale: String) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return WitlyHelpLimit(questions: 30, resetsAt: Self.midnight)
            .message(at: Self.midnight + Double(minutes * 60), calendar: calendar, locale: Locale(identifier: locale))
    }
    
    /// The one before "PM" can be a narrow one.
    private func withPlainSpaces(_ text: String) -> String {
        text.replacing(/\s/, with: " ")
    }
    
    /// Of the redesign and of today's look, each with its usual title.
    private func shownWords(_ assistant: WitlyAssistant) -> [(WitlyAskUsedUpWords, String)] {
        let conversation = assistant.conversation(for: .inbox)
        return [(WitlyAskPage(conversation: conversation, assistant: assistant).usedUpWords, "Out of AI credits"),
                (WitlyAskView(conversation: conversation, assistant: assistant, mediaProvider: nil).usedUpWords, "You’re out of AI credits")]
    }
    
    // MARK: Suggested replies
    
    @Test
    func theBarSaysItBeforeATapAndStopsWhenTheCreditsAreBack() async throws {
        let balance = Balance(remaining: 0, allocated: 100)
        let assistant = makeAssistant(balance)
        let viewModel = makeSuggestions(assistant)
        #expect(viewModel.state.phase == .idle, "nothing is known yet")
        
        await assistant.credits.refresh()
        #expect(viewModel.state.phase == .outOfCredits)
        
        balance.response = Balance.response(remaining: 100, allocated: 100)
        notificationCenter.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        try await waitUntil { viewModel.state.phase == .idle }
    }
    
    @Test
    func aRefusalEndsWithTheNextAllowance() async {
        let balance = Balance(remaining: 0, allocated: 0)
        balance.response = .init(tokensRemaining: nil, tokensAllocated: nil, lastResetAt: nil, resetPeriod: nil)
        let credits = WitlyCredits { try balance.load() }
        await credits.requestWasRefused().value
        
        await credits.refresh()
        #expect(credits.isUsedUp, "when the balance can't be counted only the refusal says so")
        
        balance.response = Balance.response(remaining: 100, allocated: 100)
        await credits.refresh()
        #expect(!credits.isUsedUp)
    }
    
    // MARK: Images and videos
    
    @Test
    func onlyAVideoIsToldWhatCostsLess() {
        let problem = WitlyCreationProblem.outOfCredits
        #expect(problem.message(for: .video) == UntranslatedL10n.screenWitlyCreateOutOfCreditsMessage)
        for kind in [WitlyCreationKind.image, .meme] {
            #expect(problem.message(for: kind) == UntranslatedL10n.screenWitlyCreateOutOfCreditsMessageImage)
        }
        #expect(WitlyCreationProblem.busy.message(for: .image) == WitlyCreationProblem.busy.message)
    }
    
    // MARK: Account
    
    @Test
    func theAccountPageKnowsTheDate() throws {
        let state = WitlyCreditsState(response: Balance.response(remaining: 0, allocated: 100))
        #expect(state.isExhausted)
        #expect(try state == .available(remaining: 0, allocated: 100, resetDate: Date("2027-01-01T00:00:00Z", strategy: .iso8601)))
    }
    
    // MARK: Helpers
    
    private func makeAssistant(_ balance: Balance, events: [WitlyAskEvent] = [], error: WitlyAskError? = nil) -> WitlyAssistant {
        WitlyAssistant(askService: WitlyPreviewAskService(events: events, error: error),
                       creationService: WitlyPreviewCreationService(),
                       historyService: WitlyPreviewAskHistoryService(),
                       loadCredits: { try balance.load() },
                       sources: WitlyPreviewSourceLoader(),
                       notificationCenter: notificationCenter)
    }
    
    private func makeBoard(_ assistant: WitlyAssistant) -> WitlyBoardModel {
        let parameters = WitlyMadeUp.boardParameters()
        return WitlyBoardModel(userSession: parameters.userSession, appLockService: parameters.appLockService,
                               notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                               credits: assistant.credits, devicesService: parameters.devicesService,
                               recoverySaveCheck: .init(clientProxy: parameters.userSession.clientProxy, storage: parameters.recoveryStorage),
                               checkSavedCopy: { .works })
    }
    
    private func makeSuggestions(_ assistant: WitlyAssistant) -> WitlyRoomSuggestionsViewModel {
        WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                      timelineController: TimelineControllerMock(.init()),
                                      apiClient: AGChatAPIClient(session: WitlySession(keychainService: "witly.tests.credits")),
                                      styleControlsStore: WitlyStyleControlsStore(clientProxy: ClientProxyMock(.init())),
                                      assistant: assistant)
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 {
            if condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting")
    }
}
