//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
@testable import MatrixRustSDK
import os
import Testing

/// Everything here is invented, and nothing asks the real KLIPY.
@MainActor @Suite(.serialized)
struct WitlyKlipyClientTests {
    private let client: WitlyKlipyClient
    
    init() {
        KlipyURLProtocol.reset()
        client = Self.makeClient()
    }
    
    // MARK: - Results
    
    @Test
    func resultsKeepTheirOrder() async throws {
        KlipyURLProtocol.klipy = [(200, Self.results([Self.gif("zebra"), Self.gif("apple"), Self.gif("mango")], hasNext: true))]
        
        let page = try await client.search("  monday mood ", in: .gif, page: 2)
        #expect(page.items.map(\.id) == ["zebra", "apple", "mango"])
        #expect(page.hasMore)
        #expect(page.items.allSatisfy { $0.kind == .gif && $0.title == "A title" })
        
        let file = try #require(page.items.first?.file(.hd, .gif))
        #expect(file == .init(url: "https://static.klipy.com/ii/a/zebra.gif?tr=1&x=%20", width: 498, height: 280, size: 90568))
        #expect(page.items.first?.file(.xs, .mp4) == nil)
        
        let request = try #require(KlipyURLProtocol.klipyRequests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/api/v1/key-1/gifs/search")
        #expect(request.query == ["q": "monday mood", "page": "2", "content_filter": "high"])
    }
    
    @Test
    func trendingMemes() async throws {
        KlipyURLProtocol.klipy = [(200, Self.results([Self.gif("cat")]))]
        let page = try await client.trending(.meme)
        #expect(page.items.map(\.kind) == [.meme])
        #expect(!page.hasMore)
        #expect(KlipyURLProtocol.klipyRequests.map(\.path) == ["/api/v1/key-1/static-memes/trending"])
        #expect(KlipyURLProtocol.klipyRequests.first?.query == ["page": "1", "content_filter": "high"])
    }
    
    @Test
    func nothingFound() async throws {
        KlipyURLProtocol.klipy = [(200, Self.results([]))]
        #expect(try await client.search("qqqq", in: .meme) == .init())
        
        // Without words there is nothing to ask.
        #expect(try await client.search(" \n", in: .meme) == .init())
        #expect(KlipyURLProtocol.klipyRequests.count == 1)
    }
    
    @Test
    func advertisementsAndUnreadableResultsAreLeftOut() async throws {
        let ad = #"{"type":"ad","content":"<html></html>","width":300,"height":250}"#
        KlipyURLProtocol.klipy = [(200, Self.results([Self.gif("one"), ad, #"{"slug":"broken","file":null}"#, Self.gif("two")]))]
        #expect(try await client.trending(.gif).items.map(\.id) == ["one", "two"])
    }
    
    @Test
    func wordsArriveAsTheyWereTyped() async throws {
        KlipyURLProtocol.klipy = [(200, Self.results([]))]
        let words = "1+1=2 & más? 😂 #/%"
        _ = try await client.search(words, in: .gif)
        #expect(KlipyURLProtocol.klipyRequests.first?.query["q"] == words)
        #expect(KlipyURLProtocol.klipyRequests.first?.url.contains("1%2B1") == true)
    }
    
    // MARK: - Pictures
    
    @Test("A picture is loaded from its own address, unchanged, and once")
    func pictureIsLoadedOnce() async throws {
        let file = try #require(try await item("cat").file(.hd, .gif))
        KlipyURLProtocol.pictures = [(200, "the picture"), (500, "")]
        #expect(try await client.data(of: file) == Data("the picture".utf8))
        #expect(try await client.data(of: file) == Data("the picture".utf8))
        #expect(KlipyURLProtocol.pictureRequests == ["https://static.klipy.com/ii/a/cat.gif?tr=1&x=%20"])
    }
    
    @Test("A picture that doesn't come is a failure, and can be asked for again", arguments: [(404, "gone", WitlyKlipyError.failed), (200, "", .failed),
                                                                                              (KlipyURLProtocol.noConnection, "", .noConnection)])
    func pictureFails(status: Int, body: String, error: WitlyKlipyError) async throws {
        let file = try #require(try await item("cat").file(.hd, .gif))
        KlipyURLProtocol.pictures = [(status, body), (200, "the picture")]
        await #expect(throws: error) { try await client.data(of: file) }
        #expect(try await client.data(of: file) == Data("the picture".utf8))
    }
    
    // MARK: - Whether it is on
    
    @Test("Only our server is asked whether it is on, once", arguments: [(KlipyURLProtocol.access("key-1"), true),
                                                                         (#"{"enabled":false,"api_key":null,"content_filter":null}"#, false),
                                                                         (#"{"enabled":true,"api_key":"key-1","content_filter":null}"#, false)])
    func isOn(answer: String, isOn: Bool) async throws {
        KlipyURLProtocol.server = [(200, answer)]
        #expect(try await client.isOn() == isOn)
        #expect(try await client.isOn() == isOn)
        #expect(KlipyURLProtocol.serverRequestCount == 1)
        #expect(KlipyURLProtocol.klipyRequests.isEmpty)
    }
    
    @Test("It is off once KLIPY has refused the key")
    func isOffAfterRefusal() async throws {
        KlipyURLProtocol.klipy = [(404, KlipyURLProtocol.refusal)]
        #expect(try await client.isOn())
        await #expect(throws: WitlyKlipyError.unavailable) { try await client.trending(.gif) }
        #expect(try await !client.isOn())
    }
    
    // MARK: - Shared and reported
    
    @Test
    func sharedAndReported() async throws {
        let item = try await item("cat/../dog")
        KlipyURLProtocol.klipy = [(200, #"{"result":true}"#)]
        try await client.shared(item, foundWith: "monday mood")
        try await client.shared(item, foundWith: nil)
        try await client.report(item, reason: .hateSpeech)
        
        let requests = KlipyURLProtocol.klipyRequests.dropFirst()
        #expect(requests.allSatisfy { $0.method == "POST" && $0.query == ["content_filter": "high"] })
        #expect(requests.map(\.body) == [["q": "monday mood"], [:], ["reason": "hate_speech"]])
        // An id can't lead anywhere else.
        #expect(requests.first?.url.contains("/gifs/share/cat%2F..%2Fdog?") == true)
        #expect(requests.last?.url.contains("/gifs/report/cat%2F..%2Fdog?") == true)
        #expect(KlipyURLProtocol.serverRequestCount == 1)
    }
    
    @Test
    func sharingOneThatIsGoneIsNotARefusedKey() async throws {
        let item = try await item("cat")
        KlipyURLProtocol.klipy = [(404, #"{"result":false,"errors":{"message":["Not found."]}}"#)]
        await #expect(throws: WitlyKlipyError.failed) { try await client.shared(item, foundWith: nil) }
        #expect(KlipyURLProtocol.serverRequestCount == 1)
    }
    
    // MARK: - When it doesn't work
    
    @Test
    func limitReached() async throws {
        KlipyURLProtocol.klipy = [(429, "")]
        await #expect(throws: WitlyKlipyError.limitReached) { try await client.trending(.gif) }
        #expect(KlipyURLProtocol.serverRequestCount == 1)
        
        // It works again later.
        KlipyURLProtocol.klipy = [(200, Self.results([Self.gif("cat")]))]
        #expect(try await client.trending(.gif).items.count == 1)
    }
    
    @Test(arguments: [(500, "oops"), (200, "oops"), (200, #"{"result":false}"#), (200, #"{"result":true}"#)])
    func otherAnswersAreAFailure(status: Int, body: String) async {
        KlipyURLProtocol.klipy = [(status, body)]
        await #expect(throws: WitlyKlipyError.failed) { try await client.trending(.gif) }
    }
    
    @Test("Only a connection that failed counts as none, to KLIPY and to our server")
    func noConnection() async throws {
        KlipyURLProtocol.klipy = [(KlipyURLProtocol.noConnection, "")]
        await #expect(throws: WitlyKlipyError.noConnection) { try await client.trending(.gif) }
        KlipyURLProtocol.server = [(KlipyURLProtocol.noConnection, "")]
        let another = Self.makeClient()
        await #expect(throws: WitlyKlipyError.noConnection) { try await another.trending(.gif) }
        
        #expect(WitlyKlipyError(noAnswer: URLError(.timedOut)) == .noConnection)
        #expect(WitlyKlipyError(noAnswer: URLError(.badServerResponse)) == .failed)
        #expect(WitlyKlipyError(noAnswer: CocoaError(.coderReadCorrupt)) == .failed)
    }
    
    @Test
    func switchedOffAsksKlipyNothing() async {
        KlipyURLProtocol.server = [(200, #"{"enabled":false,"api_key":null,"content_filter":null}"#)]
        await #expect(throws: WitlyKlipyError.unavailable) { try await client.search("monday mood", in: .gif) }
        await #expect(throws: WitlyKlipyError.unavailable) { try await client.trending(.meme) }
        #expect(KlipyURLProtocol.klipyRequests.isEmpty)
        #expect(KlipyURLProtocol.serverRequestCount == 1)
    }
    
    @Test
    func neverAskedWithoutTheFilter() async {
        KlipyURLProtocol.server = [(200, #"{"enabled":true,"api_key":"key-1","content_filter":null}"#)]
        await #expect(throws: WitlyKlipyError.unavailable) { try await client.trending(.gif) }
        #expect(KlipyURLProtocol.klipyRequests.isEmpty)
    }
    
    @Test(arguments: [(404, KlipyURLProtocol.refusal), (401, ""), (403, "")])
    func refusedKeyAsksNothingMore(status: Int, body: String) async {
        KlipyURLProtocol.klipy = [(status, body)]
        for _ in 0..<3 {
            await #expect(throws: WitlyKlipyError.unavailable) { try await client.trending(.gif) }
        }
        // Our server still has the same key, so KLIPY isn't asked with it again.
        #expect(KlipyURLProtocol.klipyRequests.count == 1)
        #expect(KlipyURLProtocol.serverRequestCount == 2)
    }
    
    @Test
    func aChangedKeyIsUsedAtOnce() async throws {
        KlipyURLProtocol.server = [(200, KlipyURLProtocol.access("key-1")), (200, KlipyURLProtocol.access("key-2"))]
        KlipyURLProtocol.klipy = [(404, KlipyURLProtocol.refusal), (200, Self.results([Self.gif("cat")]))]
        #expect(try await client.trending(.gif).items.map(\.id) == ["cat"])
        #expect(KlipyURLProtocol.klipyRequests.map(\.path) == ["/api/v1/key-1/gifs/trending", "/api/v1/key-2/gifs/trending"])
        
        _ = try await client.trending(.gif)
        #expect(KlipyURLProtocol.serverRequestCount == 2)
    }
    
    @Test
    func aNewKeyThatIsRefusedTooEndsIt() async {
        KlipyURLProtocol.server = [(200, KlipyURLProtocol.access("key-1")), (200, KlipyURLProtocol.access("key-2"))]
        KlipyURLProtocol.klipy = [(404, KlipyURLProtocol.refusal)]
        await #expect(throws: WitlyKlipyError.unavailable) { try await client.trending(.gif) }
        await #expect(throws: WitlyKlipyError.unavailable) { try await client.trending(.gif) }
        #expect(KlipyURLProtocol.klipyRequests.count == 2)
        #expect(KlipyURLProtocol.serverRequestCount == 2)
    }
    
    @Test
    func ourServerIsAskedAgainAfterAFailure() async throws {
        KlipyURLProtocol.server = [(503, ""), (200, KlipyURLProtocol.access("key-1"))]
        KlipyURLProtocol.klipy = [(200, Self.results([]))]
        await #expect(throws: WitlyKlipyError.failed) { try await client.trending(.gif) }
        #expect(KlipyURLProtocol.klipyRequests.isEmpty)
        #expect(try await client.trending(.gif) == .init())
    }
    
    // MARK: - Privacy
    
    @Test
    func klipyIsNotToldWhoAsks() async throws {
        let item = try await item("cat")
        KlipyURLProtocol.klipy = [(200, Self.results([]))]
        _ = try await client.search("monday mood", in: .gif)
        _ = try await client.trending(.meme)
        try await client.shared(item, foundWith: "monday mood")
        try await client.report(item, reason: .spam)
        
        let requests = KlipyURLProtocol.klipyRequests
        #expect(requests.count == 5)
        for request in requests {
            // Only these, so nothing about the user and no advertisements. iOS adds the language and the app's name later.
            #expect(Set(request.query.keys).isSubset(of: ["q", "page", "content_filter"]))
            #expect(request.query["content_filter"] == "high")
            #expect(Set(request.body.keys).isSubset(of: ["q", "reason"]))
            #expect(Set(request.headers.keys.map { $0.lowercased() }).isSubset(of: ["content-type", "content-length"]))
            // The stand-in user's id and token.
            for secret in ["user", "token", "refresh", "customer"] {
                #expect(!"\(request.url) \(request.body) \(request.headers)".contains(secret))
            }
        }
    }
    
    @Test
    func neitherTheKeyNorTheWordsAreLogged() async throws {
        let directory = URL.temporaryDirectory.appending(component: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try reloadTracingFileWriter(configuration: Self.logs(in: directory))
        defer {
            // As `LoggingTests` leaves it.
            try? reloadTracingFileWriter(configuration: Self.logs(in: .appGroupLogsDirectory, prefix: "console-tests"))
            try? FileManager.default.removeItem(at: directory)
        }
        let key = "secret-key-1", newKey = "secret-key-2", words = "embarrassing words"
        
        // Each way a call can go, with whatever it throws written down as a careless caller would.
        let answers: [(Int, String)] = [(200, Self.results([Self.gif("cat")])), (200, "not json \(key) \(words)"), (429, words), (500, key),
                                        (KlipyURLProtocol.noConnection, ""), (404, KlipyURLProtocol.refusal)]
        for answer in answers {
            KlipyURLProtocol.server = [(200, KlipyURLProtocol.access(key)), (200, KlipyURLProtocol.access(newKey))]
            KlipyURLProtocol.klipy = [answer]
            let client = Self.makeClient()
            let item = WitlyKlipyPage.item("cat")
            let file = try #require(item.file(.hd, .gif))
            KlipyURLProtocol.pictures = [answer]
            for call in [{ _ = try await client.search(words, in: .gif) }, { try await client.shared(item, foundWith: words) },
                         { _ = try await client.data(of: file) }] as [() async throws -> Void] {
                do {
                    try await call()
                } catch {
                    MXLog.error("Failed: \(error) \(String(reflecting: error)) \(error.localizedDescription) \((error as NSError).userInfo)")
                }
            }
        }
        // What the page does with it, and an idea whose words are too long to show.
        KlipyURLProtocol.server = [(200, KlipyURLProtocol.access(key))]
        KlipyURLProtocol.klipy = [(500, words)]
        let search = WitlyPopularSearch(popular: .init(client: Self.makeClient()), kind: .gif, words: words)
        search.start()
        try await waitUntil { search.feed.phase == .failed(.failed) }
        let longWords = Array(repeating: words, count: 5).joined(separator: " ")
        #expect(WitlyIdea(.init(name: "suggestion", data: Data(#"{"id":"i1","format":"popular_gif","search":"\#(longWords)"}"#.utf8))) == nil)
        
        MXLog.info("\(WitlyKlipyAccess(isEnabled: true, key: key, contentFilter: "high"))")
        
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let log = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        for expected in ["klipy: 200 for gifs/search", "klipy: 429 for gifs/share", "klipy: no answer to gifs/search", "klipy: 429 for a picture",
                         "klipy: no answer to a picture", "skipped a popularGIF", "the key was refused", "Failed: "] {
            #expect(log.contains(expected), "The log has to be the one that is written to.")
        }
        for secret in [key, newKey, words, "embarrassing", "klipy.com", "api/v1", "cat.gif"] {
            #expect(!log.contains(secret))
        }
    }
    
    // MARK: - Helpers
    
    private static func makeClient() -> WitlyKlipyClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [KlipyURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        return .init(apiClient: AGChatAPIClient(session: session, urlSession: urlSession), urlSession: urlSession)
    }
    
    private static func logs(in directory: URL, prefix: String = "console") -> TracingFileConfiguration {
        .init(path: directory.path(percentEncoded: false), filePrefix: prefix, fileSuffix: ".log", maxTotalSizeBytes: 1_000_000, maxAgeSeconds: 1000)
    }
    
    private func item(_ slug: String) async throws -> WitlyKlipyItem {
        KlipyURLProtocol.klipy = [(200, Self.results([Self.gif(slug)]))]
        return try #require(try await client.trending(.gif).items.first)
    }
    
    fileprivate static func gif(_ slug: String) -> String {
        """
        {"id":1,"slug":"\(slug)","title":"A title","type":"gif","tags":[],"blur_preview":"data:","file":{"hd":{"gif":
        {"url":"https://static.klipy.com/ii/a/\(slug).gif?tr=1&x=%20","width":498,"height":280,"size":90568}}}}
        """
    }
    
    fileprivate static func results(_ items: [String], hasNext: Bool = false) -> String {
        #"{"result":true,"data":{"data":[\#(items.joined(separator: ","))],"current_page":1,"per_page":24,"has_next":\#(hasNext)}}"#
    }
}

private extension WitlyKlipyPage {
    static func item(_ slug: String) -> WitlyKlipyItem {
        let answer = WitlyKlipyClientTests.results([WitlyKlipyClientTests.gif(slug)])
        // swiftlint:disable:next force_try force_unwrapping
        return try! JSONDecoder().decode(WitlyKlipyResponse.self, from: Data(answer.utf8)).page(of: .gif)!.items[0]
    }
}

/// Stands in for our server's `GET /klipy` and for KLIPY. Each gives its answers in turn, and the last one again and again.
private final nonisolated class KlipyURLProtocol: URLProtocol {
    struct Request: Sendable {
        let method: String
        let url: String
        let path: String
        let query: [String: String]
        let headers: [String: String]
        let body: [String: String]
    }
    
    private struct State {
        var server: [(Int, String)] = []
        var klipy: [(Int, String)] = []
        var serverRequestCount = 0
        var klipyRequests: [Request] = []
        var pictures: [(Int, String)] = []
        var pictureRequests: [String] = []
    }
    
    static let noConnection = 0
    /// What KLIPY really says to a wrong key, with a 404.
    static let refusal = #"{"result":false,"errors":{"message":["The provided API key is invalid."]}}"#
    
    private static let state = OSAllocatedUnfairLock(uncheckedState: State())
    
    static var server: [(Int, String)] {
        get { state.withLockUnchecked { $0.server } }
        set { state.withLockUnchecked { $0.server = newValue } }
    }
    
    static var klipy: [(Int, String)] {
        get { state.withLockUnchecked { $0.klipy } }
        set { state.withLockUnchecked { $0.klipy = newValue } }
    }
    
    static var pictures: [(Int, String)] {
        get { state.withLockUnchecked { $0.pictures } }
        set { state.withLockUnchecked { $0.pictures = newValue } }
    }
    
    static var pictureRequests: [String] {
        state.withLockUnchecked { $0.pictureRequests }
    }
    
    static var serverRequestCount: Int {
        state.withLockUnchecked { $0.serverRequestCount }
    }
    
    static var klipyRequests: [Request] {
        state.withLockUnchecked { $0.klipyRequests }
    }
    
    static func access(_ key: String) -> String {
        #"{"enabled":true,"api_key":"\#(key)","content_filter":"high"}"#
    }
    
    static func reset() {
        state.withLockUnchecked { $0 = State(server: [(200, access("key-1"))]) }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let recorded = Self.record(request, url: url)
        let (status, body) = Self.state.withLockUnchecked { state in
            if url.host() == "api.klipy.com" {
                state.klipyRequests.append(recorded)
                return state.klipy.count > 1 ? state.klipy.removeFirst() : state.klipy[0]
            }
            if url.host() == "static.klipy.com" {
                state.pictureRequests.append(url.absoluteString)
                return state.pictures.count > 1 ? state.pictures.removeFirst() : state.pictures[0]
            }
            state.serverRequestCount += 1
            return state.server.count > 1 ? state.server.removeFirst() : state.server[0]
        }
        guard status != Self.noConnection,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            // As iOS does, with the address in it.
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet, userInfo: [NSURLErrorFailingURLErrorKey: url]))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
    
    private static func record(_ request: URLRequest, url: URL) -> Request {
        var data = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 1024)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
                data.append(contentsOf: buffer[..<count])
            }
        }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return .init(method: request.httpMethod ?? "", url: url.absoluteString, path: url.path(),
                     query: Dictionary(items.map { ($0.name, $0.value ?? "") }) { $1 },
                     headers: request.allHTTPHeaderFields ?? [:],
                     body: (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:])
    }
}
