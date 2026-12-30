//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

/// The price that the user agrees to goes with the order, and a new one comes back with the refusal.
@Suite(.serialized)
struct WitlyCreationPriceTests {
    @Test(arguments: [(#""seconds": 5"#, 5), (#""seconds": null"#, nil)] as [(String, Int?)])
    func anotherPriceComesWithTheRefusal(field: String, seconds: Int?) async throws {
        PriceURLProtocol.answer.withLock { $0 = (409, #"{"detail": {"code": "price_first", "message": "m", "credits": 17500, \#(field)}}"#) }
        let refusal = await #expect(throws: AGChatAPIError.self) {
            try await priceService.make(.init(kind: .video, prompt: "Wave", photoIDs: [], agreedCredits: 15000))
        }
        let price = WitlyCreationPrice(credits: 17500, seconds: seconds)
        #expect(try WitlyCreationProblem(#require(refusal)) == .priceFirst(price))
        #expect(!WitlyCreationProblem.priceFirst(price).canTryAgain)
        #expect(PriceURLProtocol.asked.withLock { $0 } == ["POST /create", #"{"agreed_credits":15000,"kind":"video","photo_ids":[],"prompt":"Wave"}"#])
    }
    
    @Test(arguments: [(1000, #"{"agreed_credits":1000}"#), (nil, "")] as [(Int?, String)])
    func anIdeaIsMadeForTheAgreedPrice(credits: Int?, body: String) async throws {
        PriceURLProtocol.answer.withLock { $0 = (202, #"{"id": "c1", "kind": "meme", "status": "queued", "idea_id": "i1", "created_at": "2026-12-30T09:00:00Z"}"#) }
        let made = try await priceService.make(ideaID: "i1", agreedCredits: credits)
        #expect(made.ideaID == "i1")
        #expect(PriceURLProtocol.asked.withLock { $0 } == ["POST /create/ideas/i1", body])
    }
    
    @Test
    func cancelSaysWhatBecameOfIt() async throws {
        PriceURLProtocol.answer.withLock { $0 = (200, #"{"id": "c1", "kind": "image", "status": "done", "credits": 1000, "created_at": "2026-12-30T09:00:00Z"}"#) }
        let creation = try await priceService.cancel(id: "c1")
        #expect(creation.status == .done)
        #expect(creation.credits == 1000)
        #expect(PriceURLProtocol.asked.withLock { $0 }.first == "POST /create/c1/cancel")
    }
    
    // MARK: - Private
    
    private var priceService: WitlyCreationService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PriceURLProtocol.self]
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        return WitlyCreationService(apiClient: AGChatAPIClient(session: session, urlSession: URLSession(configuration: configuration)))
    }
}

/// Gives one answer to everything, and keeps the last request.
private final nonisolated class PriceURLProtocol: URLProtocol {
    static let answer = OSAllocatedUnfairLock(initialState: (status: 200, json: ""))
    static let asked = OSAllocatedUnfairLock<[String]>(initialState: [])
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        // With its keys in order, to compare.
        let body = request.httpBodyStream.map(Self.read).flatMap { try? JSONSerialization.jsonObject(with: $0) }
            .flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .sortedKeys) } ?? Data()
        let asked = ["\(request.httpMethod ?? "") \(url.path())", String(decoding: body, as: UTF8.self)]
        Self.asked.withLock { $0 = asked }
        let answer = Self.answer.withLock { $0 }
        guard let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
    
    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}
