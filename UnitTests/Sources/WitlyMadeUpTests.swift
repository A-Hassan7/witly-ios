//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import Foundation
import Testing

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
    
    // MARK: - The screens
    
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
