//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

@Suite(.serialized)
struct WitlySetupConnectionTests {
    @Test("Without an answer the set-up is paused after a while, and with one it goes on")
    func serverThatComesBack() async throws {
        var isThere = false
        let connection = WitlySetupConnection(patience: .milliseconds(300), tick: .milliseconds(20)) { isThere }
        let watching = Task { await connection.watch() }
        defer { watching.cancel() }
        
        try await Task.sleep(for: .milliseconds(60))
        #expect(!connection.isPaused, "Not at once")
        try await wait { connection.isPaused }
        
        isThere = true
        try await wait { !connection.isPaused }
    }
    
    @Test("A server that is only slow doesn't pause the set-up")
    func slowServer() async throws {
        var answers = 0
        let connection = WitlySetupConnection(patience: .milliseconds(900), tick: .milliseconds(20)) {
            // Longer than until it is asked again.
            try? await Task.sleep(for: .milliseconds(200))
            answers += 1
            return true
        }
        let watching = Task { await connection.watch() }
        defer { watching.cancel() }
        
        var wasPaused = false
        let end = ContinuousClock.now.advanced(by: .seconds(2))
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(20))
            wasPaused = wasPaused || connection.isPaused
        }
        #expect(answers > 1)
        #expect(!wasPaused)
    }
    
    @Test("Any answer of the server itself counts", arguments: [200, 401, 404, 500])
    func answer(status: Int) async throws {
        #expect(try await isAnswering(status))
    }
    
    @Test("No connection, and what stands before a server that is away, is no answer", arguments: [nil, 502, 503, 504, 520, 521, 522, 523, 524, 530])
    func noAnswer(status: Int?) async throws {
        #expect(try await !isAnswering(status))
    }
    
    // MARK: - Helpers
    
    private func isAnswering(_ status: Int?) async throws -> Bool {
        StatusURLProtocol.status.withLock { $0 = status }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StatusURLProtocol.self]
        return try await WitlySetupConnection.answers(at: #require(URL(string: "https://hs.example.com")), urlSession: URLSession(configuration: configuration))
    }
    
    private func wait(until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}

/// Without a status there is no connection.
private final nonisolated class StatusURLProtocol: URLProtocol {
    static let status = OSAllocatedUnfairLock<Int?>(initialState: nil)
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let status = Self.status.withLock({ $0 }), let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}
