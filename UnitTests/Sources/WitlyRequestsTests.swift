//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import Foundation
import MatrixRustSDKMocks
import SwiftUI
import Testing

/// Every person, chat and note is invented.
struct WitlyRequestsTests {
    private static let ines = "!request-ines:example.com"
    private static let theo = "!request-theo:example.com"
    
    // MARK: - The rows
    
    /// Between the usual size and 54 it grows as the text does.
    @Test("The round picture of a row grows with the text, up to 54", arguments: [(.large, 33...35), (.xxxLarge, 42...50), (.accessibility1, 53...55),
                                                                                  (.accessibility5, 53...55)] as [(DynamicTypeSize, ClosedRange<Int>)])
    func pictureGrows(size: DynamicTypeSize, expected: ClosedRange<Int>) throws {
        let row = WitlyRequestRow(name: "Ines", message: nil, avatar: .room(id: Self.ines, name: "Ines", avatarURL: nil), button: "Answer",
                                  mediaProvider: nil) { }
            .frame(width: 370)
            .environment(\.dynamicTypeSize, size)
        // At the accessibility sizes it stands at the top, else in the middle.
        let isDrawn = try drawn(row, scale: 1, atTop: size.isAccessibilitySize ? WitlyTokens.Space.insideRowVertical + 27 : nil)
        // Nothing is drawn between the picture and the name.
        #expect(expected.contains(isDrawn.drop { !$0 }.prefix { $0 }.count))
    }
    
    /// Invitations have the same rows and the same line.
    @Test("The line between two rows starts where the words do", arguments: [.large, .xxxLarge] as [DynamicTypeSize])
    func lineStartsWithTheWords(size: DynamicTypeSize) throws {
        let row = WitlyRequestRow(name: "Ines", message: nil, avatar: .room(id: Self.ines, name: "Ines", avatarURL: nil), button: "Answer",
                                  mediaProvider: nil) { }
            .frame(width: 370)
            .environment(\.dynamicTypeSize, size)
        let line = WitlyRequestLine()
            .frame(width: 370)
            .environment(\.dynamicTypeSize, size)
        let rowIsDrawn = try drawn(row, scale: 3)
        let picture = try #require(rowIsDrawn.firstIndex(of: true))
        let gap = try #require(rowIsDrawn[picture...].firstIndex(of: false))
        let words = try #require(rowIsDrawn[gap...].firstIndex(of: true))
        let start = try #require(try drawn(line, scale: 3).firstIndex(of: true))
        // In thirds of a point. A letter has a little room before it.
        #expect((0...9).contains(words - start), "The words start at \(words), the line at \(start)")
    }
    
    /// Which pixels of one row of pixels are drawn: the one in the middle, or the one this many points from the top.
    private func drawn(_ view: some View, scale: CGFloat, atTop top: CGFloat? = nil) throws -> [Bool] {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        let y = top.map { Int($0 * scale) } ?? image.height / 2
        let line = try #require(image.cropping(to: .init(x: 0, y: y, width: image.width, height: 1)))
        var bytes = [UInt8](repeating: 0, count: image.width * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(data: buffer.baseAddress, width: image.width, height: 1, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(line, in: .init(x: 0, y: 0, width: image.width, height: 1))
        }
        return (0..<image.width).map { bytes[$0 * 4 + 3] > 100 }
    }
    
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
    
    @Test("An invitation from the bridge's bot names nobody")
    func anInvitationFromTheBotNamesNobody() {
        var summary = WitlyMadeUp.invitation(to: "Park run", from: WitlyMadeUp.whatsAppBot)
        summary.witlyIsInvitedByBot = true
        let room = HomeScreenRoom(summary: summary)
        let invitation = WitlyInvitation(room: room)
        #expect(invitation.name == "Park run")
        #expect(invitation.message == nil)
        #expect(invitation.inviter == nil)
        #expect(invitation.row(hidesAvatar: false).lastMessage == nil)
        #expect(room.inviter?.id == WitlyMadeUp.whatsAppBot.id, "Declining still needs to know who it was")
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
    private func makeViewModel() -> (HomeScreenViewModel, ClientProxyMock) {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.roomSummaryProvider = WitlyMadeUp.roomList(WitlyMadeUp.chats.map(\.summary))
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        let viewModel = HomeScreenViewModel(userSession: userSession,
                                            availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                            selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                            analyticsService: AnalyticsServiceMock(.init()),
                                            bugReportService: BugReportServiceMock(.init()),
                                            userIndicatorController: UserIndicatorControllerMock())
        return (viewModel, clientProxy)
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
