//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import Foundation
import MatrixRustSDKMocks
import Testing

/// Every person, chat and note is invented.
struct WitlyRequestsTests {
    private static let ines = "!request-ines:example.com"
    private static let theo = "!request-theo:example.com"
    
    // MARK: - Which chats wait
    
    @Test
    func requestsAndInvitationsWaitAndOtherChatsDont() async throws {
        let bridge = Bridge(requests: [Self.ines, Self.theo])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting + WitlyMadeUp.chats.map(\.summary))
        try await expect(requests) { !$0.isLooking }
        
        #expect(requests.requests.map(\.name) == ["Ines", "Theo"])
        #expect(requests.requestIDs == [Self.ines, Self.theo])
        #expect(requests.invitations.map(\.name) == ["Park run"])
        #expect(requests.invitations.first?.inviter?.displayName == "Nina")
        #expect(requests.count == 3)
        // In the order of the chats, the newest first.
        #expect(requests.waiting.map(\.name) == ["Ines", "Theo", "Park run"])
        // Only Instagram's chats, and all at once.
        #expect(bridge.questions == [[Self.ines, Self.theo, "!kofi:example.com", "!leila:example.com"]])
    }
    
    @Test
    func requestsAndInvitationsKeepTheOrderOfTheChats() async throws {
        let bridge = Bridge(requests: [Self.ines, Self.theo])
        let requests = bridge.makeRequests(chats: [WitlyMadeUp.waiting[1], WitlyMadeUp.waiting[2], WitlyMadeUp.waiting[0]])
        try await expect(requests) { $0.count == 3 }
        #expect(requests.waiting.map(\.name) == ["Theo", "Park run", "Ines"])
    }
    
    @Test
    func anInvitationNeedsNoAnswerFromTheHomeserver() async throws {
        let bridge = Bridge()
        let requests = bridge.makeRequests(chats: [WitlyMadeUp.invitation(to: "Park run", from: WitlyMadeUp.nina)])
        try await expect(requests) { $0.count == 1 && !$0.isLooking }
        #expect(bridge.questions.isEmpty)
    }
    
    @Test
    func withoutAnAnswerAChatIsNoRequestAndIsAskedAboutAgainLater() async throws {
        let bridge = Bridge(requests: [Self.ines])
        bridge.isOffline = true
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await expect(requests) { !$0.isLooking }
        #expect(requests.requests.isEmpty)
        #expect(requests.invitations.count == 1)
        // The page can't say that there are none.
        #expect(requests.isIncomplete)
        #expect(requests.waiting.map(\.name) == ["Park run"])
        
        bridge.isOffline = false
        try await expect(requests) { $0.requestIDs == [Self.ines] }
        #expect(!requests.isIncomplete)
    }
    
    @Test
    func aChatThatWasntAnsweredForLeavesThePageIncomplete() async throws {
        let bridge = Bridge(requests: [Self.ines])
        bridge.unanswered = [Self.theo]
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await expect(requests) { $0.requestIDs == [Self.ines] && $0.isIncomplete }
        
        bridge.unanswered = []
        requests.lookAgain()
        // Before there is an answer.
        #expect(requests.isLooking && !requests.isIncomplete)
        try await expect(requests) { !$0.isIncomplete && !$0.isLooking }
        #expect(requests.requestIDs == [Self.ines])
    }
    
    @Test
    func itGivesUpAfterSomeFailuresUntilTheUserComesBack() async throws {
        let bridge = Bridge(requests: [Self.ines])
        bridge.isOffline = true
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await Task.sleep(for: .seconds(3))
        // Once, and once after each of the three delays.
        #expect(bridge.questions.count == 4)
        
        bridge.isOffline = false
        bridge.returns.send(())
        try await expect(requests) { $0.requestIDs == [Self.ines] }
    }
    
    @Test
    func afterAnAnswerItTriesAsOftenAgain() async throws {
        let bridge = Bridge(requests: [Self.ines])
        bridge.isOffline = true
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await Task.sleep(for: .seconds(3))
        #expect(bridge.questions.count == 4)
        
        bridge.isOffline = false
        bridge.returns.send(())
        try await expect(requests) { !$0.isIncomplete && !$0.isLooking }
        bridge.isOffline = true
        bridge.chats.send(bridge.chats.value + [WitlyMadeUp.request(from: "Max", saying: "Hi", at: "18:59")])
        try await expect(requests) { $0.isIncomplete }
        bridge.isOffline = false
        try await expect(requests) { !$0.isIncomplete && !$0.isLooking }
    }
    
    // MARK: - Changes
    
    @Test
    func aRequestIsAskedAboutAgainAfterAMessageAndGoesOnceItIsAccepted() async throws {
        let bridge = Bridge(requests: [Self.ines])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await expect(requests) { $0.requestIDs == [Self.ines] }
        #expect(bridge.questions.count == 1)
        
        bridge.requests = []
        let answered = WitlyMadeUp.request(from: "Ines", saying: "Hi! Which one?", at: "18:59")
        bridge.chats.send([answered] + WitlyMadeUp.waiting.dropFirst())
        try await expect(requests) { $0.requests.isEmpty }
        // Theo's chat isn't one, so it isn't asked about again.
        #expect(bridge.questions.dropFirst().allSatisfy { $0 == [Self.ines] })
    }
    
    @Test
    func aMessageInAnotherChatAsksNothing() async throws {
        let bridge = Bridge(requests: [Self.ines])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await expect(requests) { $0.requestIDs == [Self.ines] }
        
        let ines = WitlyMadeUp.waiting[0]
        bridge.chats.send([WitlyMadeUp.request(from: "Theo", saying: "Hello?", at: "18:59"), ines])
        try await Task.sleep(for: .seconds(1))
        #expect(bridge.questions.count == 1)
    }
    
    @Test
    func aNewChatIsAskedAboutAlone() async throws {
        let bridge = Bridge(requests: [Self.ines])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.chats.map(\.summary))
        try await expect(requests) { !$0.isLooking }
        #expect(requests.requests.isEmpty)
        
        bridge.chats.send([WitlyMadeUp.waiting[0]] + WitlyMadeUp.chats.map(\.summary))
        try await expect(requests) { $0.requestIDs == [Self.ines] }
        #expect(bridge.questions.last == [Self.ines])
    }
    
    /// A reaction accepts a request too, but brings no new message.
    @Test
    func leavingARequestAsksAboutItAgain() async throws {
        let bridge = Bridge(requests: [Self.ines])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting, delaysAfterAnswer: [.seconds(1)])
        try await expect(requests) { $0.requestIDs == [Self.ines] }
        
        bridge.openChat.send(Self.ines)
        try await Task.sleep(for: .milliseconds(600))
        #expect(bridge.questions.count == 1)
        
        bridge.openChat.send(nil)
        // The bridge needs a moment, so the first question comes too early.
        try await wait { bridge.questions.count == 2 }
        bridge.requests = []
        try await expect(requests) { $0.requests.isEmpty }
        #expect(bridge.questions.dropFirst().allSatisfy { $0 == [Self.ines] })
    }
    
    @Test
    func leavingAnotherChatAsksNothing() async throws {
        let bridge = Bridge(requests: [Self.ines])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await expect(requests) { $0.requestIDs == [Self.ines] }
        bridge.openChat.send(Self.theo)
        bridge.openChat.send(nil)
        try await Task.sleep(for: .seconds(1))
        #expect(bridge.questions.count == 1)
    }
    
    /// It can be accepted in Instagram, which brings no message.
    @Test
    func comingBackAsksAboutTheRequestsAgain() async throws {
        let bridge = Bridge(requests: [Self.ines])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await expect(requests) { $0.requestIDs == [Self.ines] }
        
        bridge.requests = []
        bridge.returns.send(())
        try await expect(requests) { $0.requests.isEmpty }
        #expect(bridge.questions.last == [Self.ines])
    }
    
    @Test
    func aKnownRequestStaysWhenTheHomeserverDoesntAnswer() async throws {
        let bridge = Bridge(requests: [Self.ines])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await expect(requests) { $0.requestIDs == [Self.ines] }
        
        bridge.isOffline = true
        requests.lookAgain()
        try await Task.sleep(for: .seconds(1))
        #expect(bridge.questions.count == 2)
        #expect(requests.requestIDs == [Self.ines])
        // It is still there, so nothing is missing.
        #expect(!requests.isIncomplete)
    }
    
    @Test
    func aChatThatIsGoneWaitsNoLonger() async throws {
        let bridge = Bridge(requests: [Self.ines])
        let requests = bridge.makeRequests(chats: WitlyMadeUp.waiting)
        try await expect(requests) { $0.count == 2 }
        bridge.chats.send(WitlyMadeUp.chats.map(\.summary))
        try await expect(requests) { $0.count == 0 }
    }
    
    // MARK: - The inbox
    
    @Test
    func theInboxLeavesOutWhatThePageHasButASearchFindsIt() {
        let rooms = (WitlyMadeUp.waiting + WitlyMadeUp.chats.map(\.summary)).map { HomeScreenRoom(summary: $0) }
        let rows = rooms.witlyInboxRows(requestIDs: [Self.ines, Self.theo], isSearching: false)
        #expect(rows.map(\.name) == WitlyMadeUp.chats.map(\.name))
        #expect(rooms.witlyInboxRows(requestIDs: [Self.ines], isSearching: true) == rooms)
        // Not known to be a request.
        #expect(rooms.witlyInboxRows(requestIDs: [Self.ines], isSearching: false).first?.name == "Theo")
    }
    
    @Test
    func theVisibleRowsAreFoundInTheWholeList() {
        let chats = WitlyMadeUp.chats.map(\.summary)
        let rooms = ([chats[0]] + WitlyMadeUp.waiting + chats.dropFirst() + [WitlyMadeUp.invitation(to: "Choir", from: WitlyMadeUp.nina)])
            .map { HomeScreenRoom(summary: $0) }
        let rows = rooms.witlyInboxRows(requestIDs: [Self.ines, Self.theo], isSearching: false)
        #expect(rooms.witlyRange(of: 0..<1, in: rows) == 0..<1)
        #expect(rooms.witlyRange(of: 0..<2, in: rows) == 0..<5)
        #expect(rooms.witlyRange(of: 2..<4, in: rows) == 5..<7)
        // At the end of the rows, further chats have to come.
        #expect(rooms.witlyRange(of: 5..<rows.count, in: rows) == 8..<rooms.count)
        #expect(rooms.witlyRange(of: 0..<0, in: rows).isEmpty)
        #expect(rooms.witlyRange(of: 0..<99, in: rows).isEmpty)
    }
    
    @Test
    func aRequestIsNoNewsAndKeepsTheInboxFromSayingAllRead() {
        let request = WitlyMadeUp.waiting[0]
        #expect(WitlyInboxNews([request]) == .notifying)
        #expect(WitlyInboxNews([request], requestIDs: [Self.ines]) == .none)
        
        let unread = WitlyInboxSelection(filters: [.unreads])
        for selection in [unread, .init(filters: [.unreads, .rooms])] {
            #expect(WitlyInboxNoMatch.reason(selection, isAnswered: true, indexStatus: .ready, news: .none, requests: 3) == .onlyRequests(3))
            #expect(WitlyInboxNoMatch.reason(selection, isAnswered: true, indexStatus: .ready, news: .onlyQuiet, requests: 3) == .onlyRequestsAndQuiet(3))
        }
        // An unread chat that only the other filter leaves out.
        #expect(WitlyInboxNoMatch.reason(.init(filters: [.unreads, .rooms]), isAnswered: true, indexStatus: .ready, news: .notifying, requests: 3) == .nothingHere)
        #expect(WitlyInboxNoMatch.reason(unread, isAnswered: true, indexStatus: .ready, news: .notifying, requests: 3) == nil)
        #expect(WitlyInboxNoMatch.reason(unread, isAnswered: true, indexStatus: .ready, news: .unknown, requests: 3) == nil)
        // They aren't what the other filters are about.
        #expect(WitlyInboxNoMatch.reason(.init(filters: [.favourites]), isAnswered: true, indexStatus: .ready, news: .none, requests: 3) == .noFavourites)
        
        #expect(WitlyInboxNoMatch.onlyRequests(1).title == "No unread chats")
        #expect(WitlyInboxNoMatch.onlyRequests(1).message == "1 request to answer")
        #expect(WitlyInboxNoMatch.onlyRequests(3).message == "3 requests to answer")
        #expect(WitlyInboxNoMatch.onlyRequestsAndQuiet(1).title == "1 request to answer")
        #expect(WitlyInboxNoMatch.onlyRequestsAndQuiet(3).title == "3 requests to answer")
        #expect(WitlyInboxNoMatch.onlyRequestsAndQuiet(3).message == "New messages are only in chats that don’t notify you.")
    }
    
    // MARK: - Declining
    
    @Test
    func thePageDeclinesAtOnceAlsoWhenAFilterHidesTheInvitation() async throws {
        let (viewModel, clientProxy) = makeViewModel()
        let id = "!invitation-parkrun:example.com"
        let room = InvitedRoomProxyMock(.init())
        room.rejectInvitationReturnValue = .success(())
        clientProxy.roomForIdentifierClosure = { $0 == id ? .invited(room) : nil }
        
        viewModel.context.send(viewAction: .witlyDeclineInviteAtOnce(roomIdentifier: id))
        try await wait { room.rejectInvitationCalled }
        #expect(room.rejectInvitationCallsCount == 1)
        #expect(viewModel.context.alertInfo == nil)
        // Nobody is blocked by it.
        #expect(!clientProxy.ignoreUserCalled)
    }
    
    @Test
    func aFailedDeclineIsSaid() async throws {
        let (viewModel, clientProxy) = makeViewModel()
        let room = InvitedRoomProxyMock(.init())
        room.rejectInvitationReturnValue = .failure(.sdkError(URLError(.timedOut)))
        clientProxy.roomForIdentifierClosure = { _ in .invited(room) }
        
        viewModel.context.send(viewAction: .witlyDeclineInviteAtOnce(roomIdentifier: "!invitation-parkrun:example.com"))
        try await wait { viewModel.context.alertInfo != nil }
        #expect(viewModel.context.alertInfo?.title == "That didn’t work. Try again.")
        #expect(viewModel.context.alertInfo?.message == nil)
    }
    
    @Test
    func aDeclineWithoutItsInvitationIsSaidTheSameWay() async throws {
        let (viewModel, clientProxy) = makeViewModel()
        clientProxy.roomForIdentifierClosure = { _ in nil }
        
        viewModel.context.send(viewAction: .witlyDeclineInviteAtOnce(roomIdentifier: "!invitation-parkrun:example.com"))
        try await wait { viewModel.context.alertInfo != nil }
        #expect(viewModel.context.alertInfo?.title == "That didn’t work. Try again.")
        #expect(viewModel.context.alertInfo?.message == nil)
    }
    
    @Test
    func declineAndBlockHasUndoForTheBlock() async throws {
        let indicators = UserIndicatorControllerMock()
        let (viewModel, clientProxy) = makeViewModel(isBlockOn: true, indicators)
        let room = InvitedRoomProxyMock(.init())
        clientProxy.roomForIdentifierClosure = { _ in .invited(room) }
        
        viewModel.context.send(viewAction: .witlyDeclineAndBlock(userID: WitlyMadeUp.nina.id, roomIdentifier: "!invitation-parkrun:example.com"))
        try await wait { notice(in: indicators) != nil }
        #expect(notice(in: indicators)?.text == "Blocked only in Witly")
        #expect(room.rejectInvitationCallsCount == 1)
        #expect(clientProxy.ignoreUserReceivedInvocations == [WitlyMadeUp.nina.id])
        
        // The invitation stays declined.
        notice(in: indicators)?.onUndo()
        try await wait { clientProxy.unignoreUserCalled }
        #expect(clientProxy.unignoreUserReceivedInvocations == [WitlyMadeUp.nina.id])
        #expect(room.rejectInvitationCallsCount == 1)
    }
    
    @Test
    func aFailedDeclineBlocksNobody() async throws {
        let indicators = UserIndicatorControllerMock()
        let (viewModel, clientProxy) = makeViewModel(isBlockOn: true, indicators)
        let room = InvitedRoomProxyMock(.init())
        room.rejectInvitationReturnValue = .failure(.sdkError(URLError(.timedOut)))
        clientProxy.roomForIdentifierClosure = { _ in .invited(room) }
        
        viewModel.context.send(viewAction: .witlyDeclineAndBlock(userID: WitlyMadeUp.nina.id, roomIdentifier: "!invitation-parkrun:example.com"))
        try await wait { viewModel.context.alertInfo != nil }
        #expect(!clientProxy.ignoreUserCalled)
        #expect(notice(in: indicators) == nil)
    }
    
    @Test
    func withTheSwitchOffDeclineAndBlockOpensThePage() async throws {
        let (viewModel, clientProxy) = makeViewModel()
        let opened = deferFulfillment(viewModel.actions) { action in
            if case .presentDeclineAndBlock(WitlyMadeUp.nina.id, "!invitation-parkrun:example.com") = action { true } else { false }
        }
        viewModel.context.send(viewAction: .witlyDeclineAndBlock(userID: WitlyMadeUp.nina.id, roomIdentifier: "!invitation-parkrun:example.com"))
        try await opened.fulfill()
        #expect(!clientProxy.roomForIdentifierCalled)
        #expect(!clientProxy.ignoreUserCalled)
    }
    
    // MARK: - Words
    
    @Test
    func anInvitationToAChatIsAboutThePerson() {
        let group = WitlyInvitation(room: .init(summary: WitlyMadeUp.invitation(to: "Park run", from: WitlyMadeUp.nina)))
        #expect([group.name, group.message, group.question, group.inviter] == ["Park run", "Nina invited you", "Join Park run?", "Invitation from Nina."])
        
        let chat = WitlyInvitation(room: .init(summary: WitlyMadeUp.invitation(to: "Empty room", from: WitlyMadeUp.nina, isDirect: true)))
        #expect([chat.name, chat.message, chat.question, chat.inviter] == ["Nina", "Invited you to chat", "Chat with Nina?", "Invitation from Nina."])
        
        // From somebody whose name the bridge doesn't know.
        let inviter = RoomMemberProxyMock(with: .init(userID: "@instagram_1001:example.com", displayName: "Unknown user", membership: .join))
        let known = HomeScreenRoom(summary: WitlyMadeUp.invitation(to: "Park run", from: WitlyMadeUp.nina))
        let nameless = WitlyInvitation(room: .init(id: known.id, roomID: known.roomID, type: .invite(inviterDetails: .init(member: inviter)), badges: known.badges,
                                                   name: known.name, isDirect: false, isHighlighted: false, isFavourite: false, timestamp: nil, lastMessage: nil,
                                                   lastMessageState: nil, avatar: known.avatar, statusEmoji: nil, canonicalAlias: nil, isTombstoned: false,
                                                   platform: known.platform))
        #expect(nameless.name == "Park run")
        #expect(nameless.message == nil)
        #expect(nameless.inviter == nil)
        
        #expect(WitlyInvitation.heading(count: 1) == "Invitation")
        #expect(WitlyInvitation.heading(count: 2) == "Invitations")
    }
    
    @Test
    func anInvitationSaysTheNameOnceTheBridgeHasLearnedIt() async throws {
        let id = "@instagram_1001:example.com"
        let bridge = Bridge()
        let requests = bridge.makeRequests(chats: [WitlyMadeUp.invitation(to: "Park run", from: .init(name: "Unknown user", id: id))])
        try await expect(requests) { $0.count == 1 }
        let nameless = try #require(requests.invitations.first)
        #expect(WitlyInvitation(room: nameless).message == nil)
        
        bridge.chats.send([WitlyMadeUp.invitation(to: "Park run", from: .init(name: "Nina", id: id))])
        try await expect(requests) { $0.invitations.first.map { WitlyInvitation(room: $0).message } == "Nina invited you" }
    }
    
    @Test
    func theWordsAreThoseOfTheDrawing() {
        #expect(UntranslatedL10n.screenWitlyRequestsTitle == "Requests")
        #expect(UntranslatedL10n.screenWitlyRequestsWaiting(1) == "1 request")
        #expect(UntranslatedL10n.screenWitlyRequestsWaiting(2) == "2 requests")
        #expect(UntranslatedL10n.screenWitlyRequestsFootnote("Instagram") == "Replying accepts the request on Instagram.")
        #expect(UntranslatedL10n.screenWitlyRequestsAnswerMessage("Instagram") == "A reply accepts the request on Instagram.")
        #expect(UntranslatedL10n.screenWitlyRequestsUnknownTitle == "Couldn’t check for requests")
        #expect(UntranslatedL10n.screenWitlyRequestsIncomplete == "Some requests may be missing.")
    }
    
    // MARK: - Private
    
    private func expect(_ requests: WitlyRequests, _ isRight: (WitlyRequests) -> Bool) async throws {
        try await wait { isRight(requests) }
    }
    
    private func wait(until isRight: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !isRight(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(isRight())
    }
    
    /// With an inbox that doesn't have the invitation in its list.
    private func makeViewModel(isBlockOn: Bool = false,
                               _ indicators: UserIndicatorControllerMock = .init()) -> (HomeScreenViewModel, ClientProxyMock) {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.ignoredUsersPublisher = .init([])
        var blocking = WitlyBlocking(clientProxy: clientProxy)
        blocking.isOn = isBlockOn
        clientProxy.roomSummaryProvider = WitlyMadeUp.roomList(WitlyMadeUp.chats.map(\.summary))
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        let viewModel = HomeScreenViewModel(userSession: userSession,
                                            availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                            selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                            analyticsService: AnalyticsServiceMock(.init()),
                                            bugReportService: BugReportServiceMock(.init()),
                                            userIndicatorController: indicators,
                                            witlyBlocking: blocking)
        return (viewModel, clientProxy)
    }
    
    private func notice(in indicators: UserIndicatorControllerMock) -> WitlyUndoIndicator? {
        indicators.submitIndicatorDelayReceivedInvocations.compactMap(\.indicator.witlyUndo).last
    }
    
    /// Stands in for the homeserver and the bridge, with short delays.
    private final class Bridge {
        let chats = CurrentValueSubject<[RoomSummary], Never>([])
        let openChat = CurrentValueSubject<String?, Never>(nil)
        let returns = PassthroughSubject<Void, Never>()
        var requests: Set<String>
        var isOffline = false
        var unanswered: Set<String> = []
        private(set) var questions: [[String]] = []
        
        init(requests: Set<String> = []) {
            self.requests = requests
        }
        
        func makeRequests(chats: [RoomSummary], delaysAfterAnswer: [Duration] = [.milliseconds(50), .milliseconds(100)]) -> WitlyRequests {
            self.chats.send(chats)
            return WitlyRequests(chats: self.chats, openChat: openChat, returns: returns,
                                 delaysAfterAnswer: delaysAfterAnswer,
                                 delaysAfterFailure: [.milliseconds(50), .milliseconds(50), .milliseconds(50)]) { [weak self] ids in
                guard let self else { return [:] }
                questions.append(ids)
                let answered = isOffline ? [] : ids.filter { !self.unanswered.contains($0) }
                return Dictionary(uniqueKeysWithValues: answered.map { ($0, WitlyBridgeNote(isRequest: self.requests.contains($0))) })
            }
        }
    }
}
#endif
