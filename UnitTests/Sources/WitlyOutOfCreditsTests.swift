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
    /// What the server says about the credits, which a test can change.
    private final class Balance {
        var response: WitlyCreditsResponse
        private(set) var loads = 0
        
        init(remaining: Int, allocated: Int) {
            response = Self.response(remaining: remaining, allocated: allocated)
        }
        
        static func response(remaining: Int, allocated: Int) -> WitlyCreditsResponse {
            .init(tokensRemaining: remaining, tokensAllocated: allocated,
                  lastResetAt: Date(timeIntervalSince1970: 1_796_083_200), resetPeriod: "month")
        }
        
        func load() -> WitlyCreditsResponse {
            loads += 1
            return response
        }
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
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        try await waitUntil { viewModel.state.phase == .idle }
    }
    
    @Test
    func aRefusalEndsWithTheNextAllowance() async {
        let balance = Balance(remaining: 0, allocated: 0)
        let credits = WitlyCredits { balance.load() }
        await credits.requestWasRefused().value
        
        await credits.refresh()
        #expect(credits.isUsedUp, "without an allowance only the refusal says so")
        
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
                       loadCredits: { balance.load() },
                       sources: WitlyPreviewSourceLoader())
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
