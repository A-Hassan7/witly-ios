//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import Foundation
import Testing

/// Every person and invitation is invented: nothing is sent to anybody.
struct WitlyInvitationAnswerTests {
    private static let roomID = "!invitation:example.com"
    private static let userID = "@nina:example.com"
    private static let failed = "That didn’t work. Try again."
    
    private let server = StandInServer()
    private let indicators = UserIndicatorControllerMock()
    
    @Test
    func withTheSwitchOffElementsPageAnswers() {
        #expect(WitlyInvitationAnswer.maker(userSession: UserSessionMock(.init()), userIndicatorController: indicators) == nil)
    }
    
    // MARK: - Decline and block
    
    @Test
    func declinesAndThenBlocks() async {
        let answer = makeAnswer()
        answer.userSession.userSettings.account.seenInvites = [Self.roomID]
        await answer.model.declineAndBlock()
        
        #expect(server.steps == [.decline, .block])
        #expect(notices == ["Declined and blocked in Witly"])
        #expect(notice?.button == "Undo block")
        #expect(answer.model.isDone && !answer.model.hasFailed && !answer.model.isWorking)
        #expect(answer.userSession.userSettings.account.seenInvites.isEmpty)
    }
    
    @Test
    func nobodyIsBlockedIfDecliningFails() async {
        server.failing = [.decline]
        let answer = makeAnswer().model
        await answer.declineAndBlock()
        
        #expect(server.steps == [.decline])
        #expect(answer.hasFailed && !answer.isDone)
        #expect(notices.isEmpty)
        
        server.failing = []
        await answer.declineAndBlock()
        #expect(server.steps == [.decline, .decline, .block])
        #expect(!answer.hasFailed && answer.isDone)
    }
    
    @Test
    func anotherTryAfterAFailedBlockOnlyBlocks() async throws {
        server.failing = [.block]
        let answer = makeAnswer().model
        await answer.declineAndBlock()
        #expect(answer.isDone)
        #expect(notices == ["Declined, but not blocked."])
        #expect(notice?.button == "Try again")
        
        server.failing = []
        notice?.onUndo?()
        try await wait { notices.count == 2 }
        #expect(server.steps == [.decline, .block, .block])
        #expect(notices.last == "Declined and blocked in Witly")
        #expect(notice?.button == "Undo block")
    }
    
    @Test
    func undoUnblocksAndTheInvitationStaysDeclined() async throws {
        await makeAnswer().model.declineAndBlock()
        notice?.onUndo?()
        try await wait { notices.count == 2 }
        
        #expect(server.steps == [.decline, .block, .unblock])
        #expect(notices.last == "Unblocked. The invitation stays declined.")
        #expect(notice?.onUndo == nil)
    }
    
    @Test
    func aFailedUndoSaysSo() async throws {
        server.failing = [.unblock]
        await makeAnswer().model.declineAndBlock()
        notice?.onUndo?()
        try await wait { notices.count == 2 }
        #expect(notices.last == Self.failed)
        #expect(notice?.onUndo == nil)
    }
    
    @Test
    func whoWasBlockedBeforeCannotBeUnblockedByUndo() async {
        await makeAnswer(blockedBefore: true).model.declineAndBlock()
        #expect(notices == ["Declined and blocked in Witly"])
        #expect(notice?.onUndo == nil)
    }
    
    // MARK: - Report and decline
    
    @Test(arguments: [(false, [Step.report, .decline], "Reported and declined"),
                      (true, [Step.report, .decline, .block], "Reported, declined and blocked in Witly")])
    func reportsThenDeclinesAndThenBlocks(blocks: Bool, steps: [Step], text: String) async {
        let answer = makeAnswer().model
        #expect(!answer.blocks, "Off at first")
        answer.reason = "Spam"
        answer.blocks = blocks
        await answer.reportAndDecline()
        
        #expect(server.steps == steps)
        #expect(server.reason == "Spam")
        #expect(notices == [text])
        #expect(notice?.onUndo == nil)
        #expect(answer.isDone)
    }
    
    @Test
    func nothingElseHappensIfReportingFails() async {
        server.failing = [.report]
        let answer = makeAnswer().model
        answer.reason = "Spam"
        answer.blocks = true
        await answer.reportAndDecline()
        
        #expect(server.steps == [.report])
        #expect(answer.hasFailed && !answer.isDone)
        #expect(answer.reason == "Spam" && answer.blocks)
        #expect(answer.alert == nil)
        #expect(notices.isEmpty)
    }
    
    @Test
    func anotherTryNeverReportsASecondTime() async throws {
        server.failing = [.decline]
        let answer = makeAnswer().model
        answer.blocks = true
        await answer.reportAndDecline()
        
        #expect(server.steps == [.report, .decline])
        #expect(answer.alert?.title == "Reported, but the invitation couldn’t be declined.")
        #expect(answer.alert?.primaryButton.title == "Dismiss")
        #expect(answer.alert?.secondaryButton?.title == "Try again")
        #expect(!answer.isDone && !answer.hasFailed)
        
        server.failing = []
        answer.alert?.secondaryButton?.action?()
        try await wait { answer.isDone }
        #expect(server.steps == [.report, .decline, .decline, .block])
        #expect(notices == ["Reported, declined and blocked in Witly"])
    }
    
    @Test
    func dismissClosesThePageAfterTheReport() async {
        server.failing = [.decline]
        let answer = makeAnswer().model
        await answer.reportAndDecline()
        answer.alert?.primaryButton.action?()
        #expect(answer.isDone)
        #expect(server.steps == [.report, .decline])
    }
    
    @Test
    func aFailedBlockAfterAReportCanBeTriedAgain() async throws {
        server.failing = [.block]
        let answer = makeAnswer().model
        answer.blocks = true
        await answer.reportAndDecline()
        #expect(notices == ["Declined, but not blocked."])
        
        server.failing = []
        notice?.onUndo?()
        try await wait { notices.count == 2 }
        #expect(server.steps == [.report, .decline, .block, .block])
        #expect(notices.last == "Reported, declined and blocked in Witly")
        #expect(notice?.onUndo == nil)
    }
    
    // MARK: - Helpers
    
    nonisolated enum Step {
        case report
        case decline
        case block
        case unblock
    }
    
    /// Writes down what it is asked, in order.
    private final class StandInServer {
        var failing: Set<Step> = []
        private(set) var steps: [Step] = []
        var reason: String?
        
        func takes(_ step: Step) -> Bool {
            steps.append(step)
            return !failing.contains(step)
        }
    }
    
    private var notice: WitlyUndoIndicator? {
        indicators.submitIndicatorDelayReceivedInvocations.compactMap(\.indicator.witlyUndo).last
    }
    
    private var notices: [String] {
        indicators.submitIndicatorDelayReceivedInvocations.compactMap(\.indicator.witlyUndo?.text)
    }
    
    private func makeAnswer(blockedBefore: Bool = false) -> (model: WitlyInvitationAnswer, userSession: UserSessionMock) {
        let failure = ClientProxyError.sdkError(ClientProxyMockError.generic)
        let clientProxy = ClientProxyMock(.init(userID: "@user:example.com"))
        clientProxy.ignoredUsersPublisher = .init(blockedBefore ? [Self.userID] : [])
        clientProxy.roomForIdentifierClosure = { [server] id in
            let room = InvitedRoomProxyMock(.init(id: id))
            room.rejectInvitationClosure = { server.takes(.decline) ? .success(()) : .failure(.sdkError(ClientProxyMockError.generic)) }
            return .invited(room)
        }
        clientProxy.reportRoomForIdentifierReasonClosure = { [server] _, reason in
            server.reason = reason
            return server.takes(.report) ? .success(()) : .failure(failure)
        }
        clientProxy.ignoreUserClosure = { [server] _ in server.takes(.block) ? .success(()) : .failure(failure) }
        clientProxy.unignoreUserClosure = { [server] _ in server.takes(.unblock) ? .success(()) : .failure(failure) }
        
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        var blocking = WitlyBlocking(clientProxy: clientProxy)
        blocking.isOn = true
        return (.init(userID: Self.userID, roomID: Self.roomID, userSession: userSession, blocking: blocking, userIndicatorController: indicators), userSession)
    }
    
    private func wait(until isRight: () -> Bool) async throws {
        for _ in 0..<500 where !isRight() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(isRight())
    }
}
#endif
