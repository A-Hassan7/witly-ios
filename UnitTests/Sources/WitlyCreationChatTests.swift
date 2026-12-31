//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

/// An image or video belongs to the chat it was made for. Every id and name here is invented.
@MainActor
struct WitlyCreationChatTests {
    private let sam = "!sam:one.example"
    private let gym = "!gym:one.example"
    
    // MARK: - What is sent and read
    
    @Test
    func anOrderSaysWhereItBelongs() {
        let order = WitlyCreationOrder(kind: .image, prompt: "Moon", photoIDs: [], roomID: sam, requestID: "r1", afterEventID: "$9").jsonObject
        #expect(order["room_id"] as? String == sam)
        #expect(order["request_id"] as? String == "r1")
        #expect(order["after_event_id"] as? String == "$9")
        
        // The backend refuses a message without its chat.
        let inbox = WitlyCreationOrder(kind: .image, prompt: "Moon", photoIDs: [], requestID: "r1", afterEventID: "$9").jsonObject
        #expect(inbox["request_id"] as? String == "r1")
        #expect(inbox["room_id"] == nil)
        #expect(inbox["after_event_id"] == nil)
    }
    
    @Test
    func theAnswerSaysWhereItBelongsUnlessItIsFromAnOlderServer() throws {
        let start = #"{"id": "1", "kind": "image", "status": "done", "created_at": "2026-12-29T01:29:41""#
        func decode(_ rest: String) throws -> WitlyCreation {
            try AGChatAPIClient.jsonDecoder.decode(WitlyCreation.self, from: Data((start + rest).utf8))
        }
        
        let creation = try decode(#", "room_id": "!sam:one.example", "request_id": "r1", "after_event_id": "$9"}"#)
        #expect(creation.roomID == sam)
        #expect(creation.requestID == "r1")
        #expect(creation.afterEventID == "$9")
        #expect(try decode("}").roomID == nil)
        #expect(try decode(#", "room_id": null, "request_id": null, "after_event_id": null}"#).roomID == nil)
    }
    
    // MARK: - Where it is offered
    
    @Test
    func switchingChatsWhileItIsBeingMade() async throws {
        let server = StandInServer(rooms: [sam, gym])
        let assistant = makeAssistant(server)
        assistant.creations.newestEventID = { [sam] in $0 == sam ? "$9" : nil }
        let creation = try await make(in: assistant, scope: .room(id: sam))
        
        // The user is in the other chat when it is ready.
        assistant.creations.newestEventID = { [gym] in $0 == gym ? "$20" : nil }
        try await finish(creation, on: server, in: assistant)
        
        #expect(await server.orders.map(\.afterEventID) == ["$9"])
        expectOnlyInSamsChat(creation.id, in: assistant)
    }
    
    @Test
    func aRestartWhileItIsBeingMade() async throws {
        let server = StandInServer(rooms: [sam, gym])
        let creation = try await make(in: makeAssistant(server), scope: .room(id: sam))
        
        let assistant = makeAssistant(server)
        await assistant.creations.refresh()
        #expect(assistant.creations.creation(id: creation.id)?.isInProgress == true)
        try await finish(creation, on: server, in: assistant)
        
        expectOnlyInSamsChat(creation.id, in: assistant)
    }
    
    @Test
    func twoAccountsOnOnePhone() async throws {
        let server = StandInServer(rooms: [sam, gym])
        let otherServer = StandInServer(rooms: ["!sam:two.example"])
        let creation = try await make(in: makeAssistant(server), scope: .room(id: sam))
        await server.finishAll()
        
        // The other account signs in: it sees nothing of the first, and can't make anything for its chats.
        let other = makeAssistant(otherServer)
        await other.creations.refresh()
        #expect(other.creations.creations.isEmpty)
        await #expect(throws: WitlyCreationProblem.failed) { try await make(in: other, scope: .room(id: sam)) }
        #expect(await otherServer.made.isEmpty)
        
        let first = makeAssistant(server)
        await first.creations.refresh()
        expectOnlyInSamsChat(creation.id, in: first)
    }
    
    @Test
    func anOlderServerOnlyKnowsUntilTheRestart() async throws {
        let server = StandInServer(rooms: [sam, gym], isOlder: true)
        let assistant = makeAssistant(server)
        let creation = try await make(in: assistant, scope: .room(id: sam))
        try await finish(creation, on: server, in: assistant)
        expectOnlyInSamsChat(creation.id, in: assistant)
        
        let restarted = makeAssistant(server)
        await restarted.creations.refresh()
        try expectAnywhere(creation.id, in: restarted)
    }
    
    @Test
    func madeWithoutAChatItIsOfferedAnywhere() async throws {
        let server = StandInServer(rooms: [sam, gym])
        let creation = try await make(in: makeAssistant(server), scope: .inbox)
        await server.finishAll()
        
        let assistant = makeAssistant(server)
        await assistant.creations.refresh()
        try expectAnywhere(creation.id, in: assistant)
    }
    
    @Test
    func theUserPicksAChatOnceTheyLeftTheOneItWasMadeFor() {
        let creation = WitlyCreation(id: "1", kind: .image, status: .done, roomID: "!left:one.example", createdAt: .now)
        let assistant = makeAssistant(StandInServer(rooms: []))
        #expect(assistant.destination(of: creation, shownIn: .init()) == .init())
        #expect(assistant.destination(of: creation, shownIn: .init(roomID: gym, name: "Gym")) == .init())
        #expect(!assistant.offersAnotherChat(for: creation, shownIn: .init(roomID: gym, name: "Gym")))
    }
    
    @Test
    func sendGoesToItsOwnChatOrToOneTheUserPicks() async throws {
        var routes: [AppRoute] = []
        let assistant = makeAssistant(StandInServer(rooms: [sam, gym]))
        let navigator = WitlyAssistantNavigator(assistant: assistant,
                                                userSession: UserSessionMock(.init(clientProxy: ClientProxyMock(.init()))),
                                                navigationTabCoordinator: NavigationTabCoordinator<Int>(),
                                                userIndicatorController: UserIndicatorControllerMock(),
                                                appMediator: AppMediatorMock(.init()),
                                                diagnosticsURL: nil,
                                                makeReport: nil,
                                                openRoute: { routes.append($0) },
                                                showCredits: { },
                                                forceLogout: { })
        navigator.start()
        
        let file = URL(filePath: "/moon.jpg")
        for roomID in [sam, nil] {
            routes = []
            assistant.actions.send(.send(file: file, roomID: roomID))
            try await waitUntil { !routes.isEmpty }
            // Without a chat this opens the picker, see `WitlySignOutFlowTests.sendingWithoutAChatOpensTheChatPicker`.
            #expect(routes == [.share(.mediaFiles(roomID: roomID, mediaFiles: [.init(url: file, suggestedName: nil)]))])
        }
        
        // With the chat on its button, it takes the same way.
        routes = []
        assistant.actions.send(.sendAtOnce(file: file, roomID: sam))
        try await waitUntil { !routes.isEmpty }
        #expect(routes == [.share(.mediaFiles(roomID: sam, mediaFiles: [.init(url: file, suggestedName: nil)]))])
        #expect(assistant.makeChatPicker != nil)
    }
    
    @Test("A chat that opens under a sheet that is still closing can stay an empty page")
    func aMessageOpensOnceWitlysSheetIsGone() async throws {
        var routes: [AppRoute] = []
        let assistant = makeAssistant(StandInServer(rooms: [sam]))
        let tabs = NavigationTabCoordinator<Int>()
        let navigator = WitlyAssistantNavigator(assistant: assistant,
                                                userSession: UserSessionMock(.init(clientProxy: ClientProxyMock(.init()))),
                                                navigationTabCoordinator: tabs,
                                                userIndicatorController: UserIndicatorControllerMock(),
                                                appMediator: AppMediatorMock(.init()),
                                                diagnosticsURL: nil,
                                                makeReport: nil,
                                                openRoute: { routes.append($0) },
                                                showCredits: { },
                                                forceLogout: { })
        navigator.start()
        assistant.actions.send(.showConversation(.room(id: sam)))
        let presence = try #require(tabs.sheetCoordinator as? WitlyAssistantSheetCoordinator).presence
        presence.isOnScreen = true
        
        assistant.actions.send(.openMessage(roomID: sam, eventID: "$1"))
        #expect(tabs.sheetCoordinator == nil)
        try await Task.sleep(for: .seconds(1))
        #expect(routes.isEmpty)
        
        presence.isOnScreen = false
        try await waitUntil { !routes.isEmpty }
        #expect(routes == [.event(eventID: "$1", roomID: sam, via: [])])
    }
    
    // MARK: - Refused ids
    
    @Test
    func anUnknownChatIsAFailureThatKeepsTheDraft() async {
        let server = StandInServer(rooms: [gym])
        let draft = WitlyCreationDraft(scope: .room(id: sam), prompt: "Moon")
        #expect(await draft.make(in: makeAssistant(server).creations) == nil)
        
        #expect(draft.problem == .failed)
        #expect(draft.canMake)
        // Not made without its chat, as it could turn up in any other then.
        #expect(await server.orders.count == 1)
        #expect(await server.made.isEmpty)
    }
    
    @Test
    func anUnknownRequestIsLeftOut() async throws {
        let server = StandInServer(rooms: [sam])
        let draft = WitlyCreationDraft(scope: .room(id: sam), prompt: "Moon", requestID: "gone")
        let creation = try #require(await draft.make(in: makeAssistant(server).creations))
        
        #expect(creation.roomID == sam)
        #expect(await server.orders.map(\.requestID) == ["gone", nil])
    }
    
    // MARK: - Where the ids come from
    
    @Test
    func theToolFromAnAnswerKnowsItsRequestAndChat() async throws {
        var answer = WitlyAskAnswer(text: "Here you go.", create: .init(kind: .image, prompt: "Moon"))
        answer.requestID = "r1"
        let assistant = makeAssistant(StandInServer(rooms: [sam]), events: [.answer(answer)])
        
        // One about a chat, opened again over the inbox.
        let conversation = assistant.conversation(for: .inbox)
        conversation.open(id: "1", roomID: sam, saved: .init(entries: []))
        conversation.ask("Draw the moon")
        try await waitUntil { !conversation.isAnswering }
        
        guard case let .tool(draft) = conversation.entries.last?.content else {
            Issue.record("The tool isn't there")
            return
        }
        #expect(draft.requestID == "r1")
        #expect(draft.scope == .room(id: sam))
    }
    
    @Test(arguments: [(#"{"stream_key":"key","request_id":"r1"}"#, "r1"), (#"{"stream_key":"key"}"#, nil)] as [(String, String?)])
    func theAnswerOfAskWitlyCarriesItsRequest(reply: String, requestID: String?) async throws {
        AskURLProtocol.reply = reply
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AskURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        let service = WitlyAskService(apiClient: AGChatAPIClient(session: session, urlSession: urlSession), streamClient: .init(urlSession: urlSession))
        
        var events: [WitlyAskEvent] = []
        for try await event in service.ask("Hi", ids: .init(conversationID: "c"), roomID: nil, history: [], area: nil) {
            events.append(event)
        }
        #expect(events.last == .answer(.init(text: "Hello", requestID: requestID)))
    }
    
    @Test
    func theNewestMessageIsOneThatTheServerHas() {
        let sent = message(.event(uniqueID: .init("1"), eventOrTransactionID: .eventID("$1")))
        let sending = message(.event(uniqueID: .init("2"), eventOrTransactionID: .transactionID("t2")))
        #expect(newestEventID(of: sam, in: .live, items: [sent, sending]) == "$1")
        #expect(newestEventID(of: sam, in: .live, items: []) == nil)
        // An older part of the chat, or another chat.
        #expect(newestEventID(of: sam, in: .detached, items: [sent]) == nil)
        #expect(newestEventID(of: gym, in: .live, items: [sent]) == nil)
    }
    
    // MARK: - Helpers
    
    private func expectOnlyInSamsChat(_ id: WitlyCreation.ID, in assistant: WitlyAssistant, sourceLocation: SourceLocation = #_sourceLocation) {
        let store = assistant.creations
        #expect(store.creations(offeredIn: sam).map(\.id) == [id], sourceLocation: sourceLocation)
        #expect(store.creations(offeredIn: gym).isEmpty, sourceLocation: sourceLocation)
        #expect(store.creations(offeredIn: nil).map(\.id) == [id], sourceLocation: sourceLocation)
        // Also from the list over the inbox it goes to its own chat, unless the user picks another one.
        let destination = store.creation(id: id).map { assistant.destination(of: $0, shownIn: .init()) }
        #expect(destination == .init(roomID: sam, name: "Sam"), sourceLocation: sourceLocation)
        let named = store.creation(id: id).map { assistant.destination(of: $0, shownIn: .init(roomID: sam)) }
        #expect(named == destination, sourceLocation: sourceLocation)
        for place in [WitlyAssistant.Destination(), .init(roomID: sam, name: "Sam")] {
            #expect(store.creation(id: id).map { assistant.offersAnotherChat(for: $0, shownIn: place) } == true, sourceLocation: sourceLocation)
        }
    }
    
    private func expectAnywhere(_ id: WitlyCreation.ID, in assistant: WitlyAssistant, sourceLocation: SourceLocation = #_sourceLocation) throws {
        for roomID in [sam, gym, nil] {
            #expect(assistant.creations.creations(offeredIn: roomID).map(\.id) == [id], sourceLocation: sourceLocation)
        }
        let creation = try #require(assistant.creations.creation(id: id), sourceLocation: sourceLocation)
        #expect(assistant.destination(of: creation, shownIn: .init()) == .init(), sourceLocation: sourceLocation)
        #expect(assistant.destination(of: creation, shownIn: .init(roomID: gym, name: "Gym")) == .init(roomID: gym, name: "Gym"), sourceLocation: sourceLocation)
        #expect(!assistant.offersAnotherChat(for: creation, shownIn: .init()), sourceLocation: sourceLocation)
        #expect(!assistant.offersAnotherChat(for: creation, shownIn: .init(roomID: gym, name: "Gym")), sourceLocation: sourceLocation)
    }
    
    /// One start of the app, signed in to the account of this server.
    private func makeAssistant(_ server: StandInServer, events: [WitlyAskEvent] = []) -> WitlyAssistant {
        WitlyAssistant(askService: WitlyPreviewAskService(events: events),
                       creationService: server,
                       historyService: WitlyPreviewAskHistoryService(),
                       loadCredits: { throw CancellationError() },
                       sources: StandInSourceLoader(names: [sam: "Sam", gym: "Gym"]),
                       creationPollingInterval: { _ in .milliseconds(5) })
    }
    
    @discardableResult
    private func make(in assistant: WitlyAssistant, scope: WitlyAskScope) async throws -> WitlyCreation {
        try await assistant.creations.make(kind: .image, prompt: "Moon", origin: .init(photos: [], scope: scope))
    }
    
    private func finish(_ creation: WitlyCreation, on server: StandInServer, in assistant: WitlyAssistant) async throws {
        var ready: [WitlyCreation.ID] = []
        let cancellable = assistant.creations.readyPublisher.sink { ready.append($0.id) }
        defer { cancellable.cancel() }
        await server.finishAll()
        try await waitUntil { ready == [creation.id] }
    }
    
    private func newestEventID(of roomID: String, in kind: TimelineKind, items: [RoomTimelineItemProtocol]) -> String? {
        let assistant = WitlyAssistant.inert()
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: sam,
                                                      timelineController: TimelineControllerMock(.init(timelineKind: kind, timelineItems: items)),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: WitlyStyleControlsStore(clientProxy: ClientProxyMock(.init())),
                                                      assistant: assistant)
        viewModel.openWitly()
        return withExtendedLifetime(viewModel) { assistant.creations.newestEventID(roomID) }
    }
    
    private func message(_ id: TimelineItemIdentifier) -> TextRoomTimelineItem {
        .init(id: id, timestamp: .mock, isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: "@sam:one.example"),
              content: .init(body: "Hello"))
    }
}

/// The backend of one account, which outlives a restart of the app.
private actor StandInServer: WitlyCreationServiceProtocol {
    private(set) var orders: [WitlyCreationOrder] = []
    private(set) var made: [WitlyCreation] = []
    private let rooms: Set<String>
    /// Takes the ids without a word and never returns them.
    private let isOlder: Bool
    
    init(rooms: Set<String>, isOlder: Bool = false) {
        self.rooms = rooms
        self.isOlder = isOlder
    }
    
    func finishAll() {
        for index in made.indices {
            made[index].status = .done
            made[index].result = .init(fileID: "file", mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(3600))
        }
    }
    
    func creations() async throws -> WitlyCreationList {
        .init(creations: made)
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        guard let creation = made.first(where: { $0.id == id }) else { throw AGChatAPIError(status: 404, detail: "") }
        return creation
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        .init(photoID: "photo", expiresAt: .now.addingTimeInterval(3600))
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        orders.append(order)
        if !isOlder {
            if let roomID = order.roomID, !rooms.contains(roomID) {
                throw AGChatAPIError(status: 404, detail: "", code: "unknown_chat")
            }
            if order.requestID != nil {
                throw AGChatAPIError(status: 404, detail: "", code: "unknown_request")
            }
        }
        let creation = WitlyCreation(id: UUID().uuidString, kind: order.kind, status: .queued, prompt: order.prompt,
                                     roomID: isOlder ? nil : order.roomID, afterEventID: isOlder ? nil : order.afterEventID, createdAt: .now)
        made.append(creation)
        return creation
    }
    
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "", code: "idea_gone")
    }
    
    func cancel(id: String) async throws -> WitlyCreation {
        try await creation(id: id)
    }
    
    func delete(id: String) async throws {
        made.removeAll { $0.id == id }
    }
    
    func file(id: String) async throws -> Data {
        Data()
    }
}

private struct StandInSourceLoader: WitlyAskSourceLoaderProtocol {
    let names: [String: String]
    
    func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview? {
        nil
    }
    
    func roomName(for roomID: String) -> String? {
        names[roomID]
    }
}

/// Takes every question with `reply`, and answers it when its stream is opened.
private final nonisolated class AskURLProtocol: URLProtocol {
    private static let state = OSAllocatedUnfairLock(initialState: "")
    
    static var reply: String {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else { return }
        let body = url.path().contains("/ai/stream/") ? "event: answer\ndata: {\"text\":\"Hello\"}\n\nevent: done\ndata: {}\n\n" : Self.reply
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}
