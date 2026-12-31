//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation
import os

/// What a request gets: some JSON, with a status if it isn't 200, or a file.
nonisolated struct WitlyMadeUpAnswer: ExpressibleByStringLiteral, Sendable {
    var status = 200
    let json: String
    /// What to answer instead, by the `kind` that the request asks for.
    var jsonByKind: [String: String] = [:]
    var file: Data?
    /// Never comes, to keep a screen waiting.
    var isMissing = false
    /// As on a phone without a connection.
    var isOffline = false
    /// Opens, and then says nothing until it times out, which takes a second here.
    var isSilent = false
    /// Seconds until it comes.
    var delay: TimeInterval = 0
    /// What other requests get from then on, by method and path.
    var changes: [String: WitlyMadeUpAnswer] = [:]
    
    init(_ json: String, status: Int = 200) {
        self.json = json
        self.status = status
    }
    
    init(stringLiteral value: String) {
        self.init(value)
    }
    
    init(file: Data) {
        json = ""
        self.file = file
    }
    
    /// - Parameter body: what was sent with the request.
    func data(for body: Data?) -> Data {
        struct Order: Decodable { let kind: String }
        if let file { return file }
        guard !jsonByKind.isEmpty, let body, let order = try? JSONDecoder().decode(Order.self, from: body) else { return Data(json.utf8) }
        return Data((jsonByKind[order.kind] ?? json).utf8)
    }
}

/// For `perform(_:with:afterDelay:)`.
private final nonisolated class WitlyMadeUpLateAnswer: NSObject {
    let answer: WitlyMadeUpAnswer
    
    init(_ answer: WitlyMadeUpAnswer) {
        self.answer = answer
    }
}

/// Answers every request to Witly's services in the made-up app, so none leaves the simulator. What has no answer is a 404.
final nonisolated class WitlyMadeUpServer: URLProtocol {
    /// By method and path, such as `GET /ai/credits`. One with the query as well, such as `GET /context/brief?room_id=!mum:example.com`,
    /// goes first. The screen that is shown sets them.
    static let answers = OSAllocatedUnfairLock(initialState: WitlyMadeUp.answers)
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let name = "\(request.httpMethod ?? "GET") \(url.path())"
        let query = url.query(percentEncoded: false) ?? ""
        let answer = Self.answers.withLock { answers in
            let answer = answers["\(name)?\(query)"] ?? answers[name]
            answers.merge(answer?.changes ?? [:]) { $1 }
            return answer
        } ?? .init(#"{"detail": "Not in the made-up data"}"#, status: 404)
        if answer.delay > 0 {
            perform(#selector(sendLate), with: WitlyMadeUpLateAnswer(answer), afterDelay: answer.delay)
        } else {
            send(answer, to: url)
        }
    }
    
    override func stopLoading() { }
    
    private func send(_ answer: WitlyMadeUpAnswer, to url: URL) {
        guard !answer.isOffline else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        guard !answer.isMissing, let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1",
                                                                headerFields: ["Content-Type": "application/json"]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        guard !answer.isSilent else {
            perform(#selector(timeOut), with: nil, afterDelay: 1)
            return
        }
        client?.urlProtocol(self, didLoad: answer.data(for: request.httpBody ?? request.httpBodyStream.map(Self.read)))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    @objc private func sendLate(_ late: Any) {
        guard let late = late as? WitlyMadeUpLateAnswer, let url = request.url else { return }
        send(late.answer, to: url)
    }
    
    @objc private func timeOut() {
        client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
    }
    
    /// The body of a request is a stream by the time it gets here.
    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer[..<count])
        }
        return data
    }
}

/// Keeps a session while the app runs. All with the same identifier share it, as they do in the keychain.
nonisolated struct WitlyMemorySessionPersistence: WitlySessionPersisting {
    private static let sessions = OSAllocatedUnfairLock<[String: WitlySessionData?]>(initialState: [:])
    
    let identifier: String
    /// What is there until something is saved or removed.
    let initial: WitlySessionData?
    
    func load() -> WitlySessionData? {
        Self.sessions.withLock { $0[identifier] } ?? initial
    }
    
    func save(_ data: WitlySessionData) {
        Self.sessions.withLock { $0[identifier] = .some(data) }
    }
    
    func remove() {
        Self.sessions.withLock { $0[identifier] = .some(nil) }
    }
}
#endif
