//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Network
import Testing

/// The tests run inside the app, so the shared cache here is the app's own, with its files.
@MainActor
@Suite(.serialized)
struct WitlyURLSessionTests {
    // MARK: Clients
    
    @Test
    func theClientsUseTheSessionWithoutACache() throws {
        #expect(URLSession.witly.configuration.urlCache == nil)
        
        let session = WitlySession(authService: SupabaseAuthService(), keychainService: "witly.tests.urlsession")
        let clients: [Any] = [AGChatAPIClient(session: session),
                              SupabaseAuthService(),
                              WitlyAIStreamClient(),
                              WitlyAccountDeletionService(session: session) { _ in .failure(.init(message: "", status: 0)) }]
        for client in clients {
            let urlSession = try #require(Mirror(reflecting: client).descendant("urlSession") as? URLSession, "\(type(of: client))")
            #expect(urlSession === URLSession.witly, "\(type(of: client))")
        }
    }
    
    @Test
    func answersAreNotKept() async throws {
        let server = try await LocalServer()
        defer { server.stop() }
        
        // What the shared session does with the same answer, so that the rest of the test means something.
        _ = try await URLSession.shared.data(from: server.url("shared"))
        try await waitUntil { Self.cacheFiles(contain: server.marker("shared")) }
        
        _ = try await URLSession.witly.data(from: server.url("witly"))
        await WitlyInstallationSessionProvisioning.logOut(.init(userID: "@user:example.com",
                                                                accessToken: "token",
                                                                homeserverURL: server.url("homeserver").absoluteString,
                                                                deviceID: "device",
                                                                isFirstInstall: false))
        #expect(server.paths.contains("/homeserver/_matrix/client/v3/logout"))
        
        // Long enough for the shared session to have written its own answer above.
        try await Task.sleep(for: .seconds(2))
        #expect(!Self.cacheFiles(contain: server.marker("witly")))
        #expect(!Self.cacheFiles(contain: server.marker("homeserver/_matrix/client/v3/logout")))
        
        WitlySharedCache().clear()
    }
    
    // MARK: Clearing
    
    @Test
    func clearingEmptiesTheFiles() async throws {
        let marker = UUID().uuidString
        try storeAnswers(marker)
        try await waitUntil { Self.cacheFiles(contain: marker) }
        
        WitlySharedCache().clear()
        try await waitUntil { !Self.cacheFiles(contain: marker) }
        
        for index in 0..<Self.answerSizes.count {
            #expect(try URLCache.shared.cachedResponse(for: request(marker, index)) == nil)
        }
    }
    
    @Test
    func theFirstStartClearsOnce() async throws {
        let defaults = try makeDefaults()
        let cache = RecordingCache()
        let sharedCache = WitlySharedCache(cache: cache, defaults: defaults, settlingTime: .zero)
        
        await sharedCache.clearOnce()?.value
        #expect(cache.clearCount == 1)
        #expect(sharedCache.clearOnce() == nil)
        #expect(cache.clearCount == 1)
        
        sharedCache.clear()
        #expect(cache.clearCount == 2, "a logout clears it every time")
    }
    
    @Test
    func aStartCutShortClearsAgain() async throws {
        let defaults = try makeDefaults()
        let cache = RecordingCache()
        let sharedCache = WitlySharedCache(cache: cache, defaults: defaults, settlingTime: .seconds(60))
        
        let task = try #require(sharedCache.clearOnce())
        task.cancel()
        await task.value
        
        sharedCache.clearOnce()?.cancel()
        #expect(cache.clearCount == 2)
    }
    
    // MARK: Provisioning answers
    
    @Test
    func provisioningNeedsNoMatrixToken() throws {
        let required = #""homeserver_id": "h", "status": "READY", "doublepuppet_registered": true, "matrix_user_id": "@user:example.com""#
        for body in ["{\(required)}", "{\(required), \"matrix_access_token\": \"unused\"}"] {
            let response = try JSONDecoder().decode(ProvisionStatusResponse.self, from: Data(body.utf8))
            #expect(response.status == .ready)
            #expect(response.matrixUserId == "@user:example.com")
            #expect(try !String(decoding: JSONEncoder().encode(response), as: UTF8.self).contains("unused"))
        }
    }
    
    // MARK: Helpers
    
    /// Small answers go into the database, large ones into files of their own.
    private static let answerSizes = [200, 60000, 400, 90000]
    
    private func request(_ marker: String, _ index: Int) throws -> URLRequest {
        try URLRequest(url: #require(URL(string: "https://example.invalid/\(marker)/\(index)")))
    }
    
    private func storeAnswers(_ marker: String) throws {
        for (index, size) in Self.answerSizes.enumerated() {
            let request = try request(marker, index)
            let response = try HTTPURLResponse(url: #require(request.url), statusCode: 200, httpVersion: "HTTP/1.1",
                                               headerFields: ["Cache-Control": "max-age=3600"])
            try URLCache.shared.storeCachedResponse(.init(response: #require(response),
                                                          data: Data((marker + String(repeating: "x", count: size)).utf8)),
                                                    for: request)
        }
    }
    
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "witly.tests.\(UUID().uuidString)"))
    }
    
    /// Reads every file of the shared cache: `Cache.db`, its `-wal` and `-shm`, and `fsCachedData`.
    private static func cacheFiles(contain text: String) -> Bool {
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let folder = URL.cachesDirectory.appending(path: bundleID)
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        return files.contains { file in
            (try? Data(contentsOf: file))?.range(of: Data(text.utf8)) != nil
        }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("Timed out waiting")
    }
}

private final nonisolated class RecordingCache: URLCache, @unchecked Sendable {
    private(set) var clearCount = 0
    
    override func removeAllCachedResponses() {
        clearCount += 1
    }
}

/// Answers every request on this device with something that may be cached.
@MainActor
private final class LocalServer {
    private let listener: NWListener
    private let id = UUID().uuidString
    private(set) var paths = [String]()
    
    init() async throws {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.answer(connection) }
        }
        listener.start(queue: .main)
        for _ in 0..<100 where (listener.port?.rawValue ?? 0) == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
    }
    
    func stop() {
        listener.cancel()
    }
    
    func url(_ path: String) -> URL {
        URL(string: "http://localhost:\(listener.port?.rawValue ?? 0)/\(path)")! // swiftlint:disable:this force_unwrapping
    }
    
    /// What the answer for this path holds, and nothing else does.
    func marker(_ path: String) -> String {
        "\(id)<\(path)>"
    }
    
    private func answer(_ connection: NWConnection) {
        connection.start(queue: .main)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
            MainActor.assumeIsolated {
                guard let self, let path = data.flatMap({ String(decoding: $0, as: UTF8.self) })?.split(separator: " ").dropFirst().first else {
                    connection.cancel()
                    return
                }
                self.paths.append(String(path))
                let body = self.marker(String(path.dropFirst()))
                let head = "HTTP/1.1 200 OK\r\nCache-Control: max-age=3600\r\nContent-Type: text/plain\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
    }
}
