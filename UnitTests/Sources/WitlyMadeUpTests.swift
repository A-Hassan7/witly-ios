//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import Foundation
import Testing
import UIKit

/// Pictures of the made-up app are public, so nothing of the account that the simulator is signed in with may show in it.
@Suite(.serialized)
struct WitlyMadeUpTests {
    // MARK: - The account
    
    @Test
    func theMadeUpAppNeverReadsTheRealSignIn() async throws {
        let service = "witly.tests.made-up"
        let keychain = KeychainWitlySessionPersistence(service: service)
        let real = WitlySessionData(supabaseToken: "real", supabaseRefreshToken: "real", supabaseTokenExpiresAt: Date.distantFuture.timeIntervalSince1970,
                                    userId: "real", email: "real@example.org")
        try keychain.save(real)
        defer { try? keychain.remove() }
        
        // The app finds it, so that the rest of the test means something.
        #expect(WitlySession.persistence(service: service, isRunningUITests: false).load()?.email == "real@example.org")
        
        let persistence = WitlySession.persistence(service: service, isRunningUITests: true)
        #expect(persistence is WitlyMemorySessionPersistence)
        #expect(persistence.load() == nil)
        #expect(await !WitlySession(authService: SupabaseAuthService(), persistence: persistence).isAuthenticated)
        
        // Nor does it change or remove it.
        try persistence.save(WitlyMadeUp.account)
        #expect(persistence.load()?.email == "sam@example.com")
        try persistence.remove()
        #expect(persistence.load() == nil)
        #expect(keychain.load()?.email == "real@example.org")
    }
    
    @Test
    func everySessionSharesTheMadeUpAccount() {
        let identifier = "witly.tests.\(UUID().uuidString)"
        let first = WitlyMemorySessionPersistence(identifier: identifier, initial: WitlyMadeUp.account)
        let second = WitlyMemorySessionPersistence(identifier: identifier, initial: WitlyMadeUp.account)
        #expect(first.load()?.email == "sam@example.com")
        first.remove()
        #expect(second.load() == nil)
    }
    
    // MARK: - The switch
    
    @Test
    func aLaunchArgumentCountsOnlyWithMadeUpData() {
        func setting(_ name: String, _ arguments: [String], environment: [String: String] = [:]) -> String? {
            ProcessInfo.witlySetting(name, environment: environment, arguments: arguments)
        }
        let madeUp = ["App", "UI_TESTS_SCREEN=witlyMadeUp", "WITLY_SCREEN=chat", "WITLY_BAR=1"]
        #expect(setting("UI_TESTS_SCREEN", madeUp) == "witlyMadeUp")
        #expect(setting("WITLY_SCREEN", madeUp) == "chat")
        #expect(setting("WITLY_BAR", madeUp) == "1")
        #expect(setting("WITLY_SCREEN", madeUp, environment: ["WITLY_SCREEN": "parts"]) == "parts")
        
        // The app of somebody who is signed in, and Element's own test screens.
        #expect(setting("WITLY_BAR", ["App", "WITLY_BAR=1"]) == nil)
        #expect(setting("UI_TESTS_SCREEN", ["App", "UI_TESTS_SCREEN=userSessionScreen"]) == nil)
        #expect(setting("WITLY_BAR", ["App", "UI_TESTS_SCREEN=userSessionScreen", "WITLY_BAR=1"]) == nil)
    }
    
    // MARK: - The server
    
    @Test
    func theAccountAndItsAnswersAreMadeUp() async throws {
        let (session, client) = signedIn()
        #expect(try await session.authenticatedUser().email == "sam@example.com")
        #expect(try await client.getCatalog().replies?.moods == WitlyMadeUp.manyMoods)
        #expect(try await client.getCredits().tokensRemaining == 1_981_816)
        let bridges = try await client.bridgeList().entries
        #expect(bridges.count == 3)
        for bridge in bridges {
            guard case .platform(_, .some) = bridge else {
                Issue.record("The app can't read \(bridge)")
                continue
            }
        }
        #expect(try await WitlyCreationService(apiClient: client).creations().makeKinds == WitlyMadeUp.kinds)
    }
    
    /// Not passed on to the real server.
    @Test
    func aRequestWithoutAnAnswerIsNotFound() async throws {
        let (data, response) = try await urlSession.data(from: #require(URL(string: "https://api.example.com/nothing/here")))
        #expect((response as? HTTPURLResponse)?.statusCode == 404)
        #expect(String(decoding: data, as: UTF8.self).contains("made-up"))
    }
    
    @Test
    func whatWitlyMadeAndKnowsIsReadAsTheAppReadsIt() async throws {
        let madeUp = WitlyMadeUpAppScreen().answers
        let answers = WitlyMadeUpServer.answers.withLock { answers in
            let before = answers
            answers = madeUp
            return before
        }
        defer { WitlyMadeUpServer.answers.withLock { $0 = answers } }
        let (_, client) = signedIn()
        
        let creations = WitlyCreationService(apiClient: client)
        let list = try await creations.creations()
        #expect(list.creations.map(\.id) == WitlyMadeUp.creations.map(\.id))
        #expect(list.makeKinds == WitlyMadeUp.kinds)
        for creation in list.creations {
            #expect(try await creations.creation(id: creation.id).status == creation.status)
        }
        #expect(try await UIImage(data: creations.file(id: "file-done")) != nil)
        
        let context = WitlyContextService(apiClient: client)
        #expect(try await context.notes().count == 3)
        #expect(try await !context.summary().sections.isEmpty)
        #expect(try await context.brief(roomID: "!mum:example.com").sections["now"]?.count == 1)
        #expect(try await context.brief(roomID: "!kofi:example.com").sections.isEmpty, "Each chat has its own page")
        let all = try #require(try await context.allBriefs())
        #expect(try await all.briefs["!mum:example.com"] == context.brief(roomID: "!mum:example.com"))
        #expect(all.briefs["!kofi:example.com"] == nil)
        
        let history = WitlyAskHistoryService(apiClient: client)
        for conversation in try await history.conversations(roomID: nil, before: nil).conversations {
            #expect(try await history.conversation(id: conversation.id).entries.count == 2)
        }
        let stream = WitlyAskService(apiClient: client, streamClient: WitlyAIStreamClient(urlSession: urlSession)).ask("Who tells Jonah?", ids: .init(conversationID: "c"), roomID: nil, history: [], area: nil)
        var events: [WitlyAskEvent] = []
        for try await event in stream {
            events.append(event)
        }
        guard case .answer(let answer) = events.last else {
            Issue.record("There is no answer")
            return
        }
        // Behind each number is a message that the app can open.
        let messages = WitlyMadeUp.chats.flatMap(\.messages).map(\.id)
        #expect(answer.sources.count == 2 && answer.sources.allSatisfy { messages.contains($0.eventID) })
    }
    
    // MARK: - The screens
    
    @Test("The app can read the made-up reply ideas, from the answer to its request to the last event")
    func theReplyIdeasAreReadAsTheAppReadsThem() throws {
        let ideas = ["six minutes. someone warn the neighbours", "💀"]
        // The second has no mood.
        let moods = Array(WitlyMadeUp.manyMoods.prefix(1))
        let answers = WitlyMadeUp.ideaAnswers(ideas, moods: moods)
        let request = try #require(answers["POST /suggestions"])
        let round = try AGChatAPIClient.jsonDecoder.decode(SuggestionsResponse.self, from: Data(request.json.utf8))
        
        let stream = try #require(answers["GET /ai/stream/\(round.streamKey)"])
        var texts: [String] = []
        var readMoods: [WitlyMood] = []
        var isDone = false
        for event in stream.json.components(separatedBy: "\n\n") where !event.isEmpty {
            let lines = event.components(separatedBy: "\n")
            try #require(lines.count == 2)
            let raw = WitlyAIRawStreamEvent(name: String(lines[0].dropFirst("event: ".count)), data: Data(lines[1].dropFirst("data: ".count).utf8))
            switch WitlyAIStreamClient.parse(raw) {
            case .suggestion(let suggestion):
                texts.append(suggestion.text)
                readMoods += [suggestion.mood].compactMap(\.self)
            case .done: isDone = true
            default: Issue.record("An event that the app can't use: \(event)")
            }
        }
        #expect(texts == ideas)
        #expect(moods.count == 1 && readMoods == moods)
        #expect(isDone)
    }
    
    @Test("The app can read the made-up stickers, and what Make starts from each")
    func theStickersAreReadAsTheAppReadsThem() throws {
        let answers = WitlyMadeUpStickersScreen().answers
        let stream = try #require(answers["GET /ai/stream/made-up-stickers"])
        let ideas = stream.json.components(separatedBy: "\n\n").compactMap { event -> WitlyIdea? in
            let lines = event.components(separatedBy: "\n")
            guard lines.count == 2 else { return nil }
            return WitlyIdea(.init(name: String(lines[0].dropFirst("event: ".count)), data: Data(lines[1].dropFirst("data: ".count).utf8)))
        }
        #expect(ideas.map(\.words) == WitlyMadeUp.ideas.map(\.words))
        #expect(ideas.map(\.prompt) == WitlyMadeUp.ideas.map(\.prompt))
        for idea in ideas {
            #expect(idea.expiresAt != nil)
            let answer = try #require(answers["POST /create/ideas/\(idea.id)"])
            let creation = try AGChatAPIClient.jsonDecoder.decode(WitlyCreation.self, from: Data(answer.json.utf8))
            #expect(creation.ideaID == idea.id)
            #expect(creation.isInProgress)
            #expect(answers["GET /create/\(creation.id)"] != nil)
        }
    }
    
    @Test("Make starts the kind that was ordered", arguments: WitlyCreationKind.allCases)
    func theOrderedKindIsMade(kind: WitlyCreationKind) throws {
        let answers = WitlyMadeUpStickersScreen().answers
        let order = Data(#"{"kind": "\#(kind.rawValue)", "prompt": "A cat"}"#.utf8)
        let started = try AGChatAPIClient.jsonDecoder.decode(WitlyCreation.self, from: #require(answers["POST /create"]).data(for: order))
        #expect(started.kind == kind)
        
        let later = try #require(answers["GET /create/\(started.id)"])
        #expect(try AGChatAPIClient.jsonDecoder.decode(WitlyCreation.self, from: later.data(for: nil)).kind == kind)
    }
    
    @Test
    func theScreensAreFoundAndHaveNamesOfTheirOwn() {
        let names = WitlyMadeUpScreen.all.map(\.name)
        #expect(Set(names).count == names.count, "Two screens have the same name: \(names)")
        #expect(Set(names).isSuperset(of: ["app", "chat", "parts", "settings"]))
        for screen in WitlyMadeUpScreen.all {
            let answers = screen.init().answers
            #expect(answers["GET /auth/v1/user"]?.json.contains("sam@example.com") == true, "\(screen.name)")
        }
    }
    
    /// Else Unread without a chat looks as if it loads forever.
    @Test
    func theAppKnowsThatAllChatsAreThere() async throws {
        let clientProxy = WitlyMadeUp.clientProxy
        let news = clientProxy.staticRoomSummaryProvider.witlyNews(index: clientProxy.platformIndex.snapshotPublisher)
        let known = deferFulfillment(news) { $0 != .unknown }
        try await known.fulfill()
        #expect(clientProxy.platformIndex.snapshotPublisher.value.status == .ready)
    }
    
    @Test
    func theDataFitsTogether() {
        #expect(WitlyMadeUp.moods.count == 5)
        #expect(WitlyMadeUp.replies.map(\.mood) == WitlyMadeUp.manyMoods)
        #expect(WitlyMadeUp.kinds.map(\.name) == ["Meme", "Picture", "Video"])
        #expect(WitlyMadeUp.styleControls.last.map { $0.id == "flirt" && $0.isSwitch } == true)
        #expect(Set(WitlyMadeUp.chats.map(\.id)).count == WitlyMadeUp.chats.count)
        #expect(WitlyMadeUp.chats.allSatisfy { $0.id.hasSuffix(":example.com") && $0.timelineItems.count == $0.messages.count + 1 })
        #expect(WitlyMadeUp.chats.first?.summary.lastMessage.map { String($0.characters) } == "ok but who's telling him 😭")
    }
    
    // MARK: - Private
    
    private let urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WitlyMadeUpServer.self]
        return URLSession(configuration: configuration)
    }()
    
    private func signedIn() -> (WitlySession, AGChatAPIClient) {
        let session = WitlySession(authService: SupabaseAuthService(urlSession: urlSession, baseURL: "https://supabase.example.com", apiKey: "k"),
                                   persistence: WitlyMemorySessionPersistence(identifier: "witly.tests.\(UUID().uuidString)", initial: WitlyMadeUp.account))
        return (session, AGChatAPIClient(session: session, urlSession: urlSession))
    }
}
#endif
