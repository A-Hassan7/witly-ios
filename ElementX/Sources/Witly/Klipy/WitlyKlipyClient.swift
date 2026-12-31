//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What the screens for popular memes and GIFs need from KLIPY. Everything throws a `WitlyKlipyError`, or a `CancellationError`.
nonisolated protocol WitlyKlipyProtocol: Sendable {
    /// Whether our server has it switched on. Doesn't ask KLIPY.
    func isOn() async throws -> Bool
    func search(_ words: String, in kind: WitlyKlipyKind, page: Int) async throws -> WitlyKlipyPage
    func trending(_ kind: WitlyKlipyKind, page: Int) async throws -> WitlyKlipyPage
    /// The picture itself.
    func data(of file: WitlyKlipyItem.File) async throws -> Data
    func shared(_ item: WitlyKlipyItem, foundWith words: String?) async throws
    func report(_ item: WitlyKlipyItem, reason: WitlyKlipyReportReason) async throws
}

/// Asks KLIPY for popular memes and GIFs, straight from the phone (docs/witly/gifs.md in AGChat). One per signed-in user.
///
/// The key and the search words are part of KLIPY's addresses, so those are never logged, and no error from here holds one.
/// KLIPY takes a `customer_id` with every call: it is never sent.
actor WitlyKlipyClient: WitlyKlipyProtocol {
    private struct Call {
        let kind: WitlyKlipyKind
        let path: [String]
        var query: [URLQueryItem] = []
        /// Makes it a `POST`.
        var body: [String: String]?
        
        /// All that is logged about it.
        var name: String {
            "\(kind.rawValue)/\(path[0])"
        }
    }
    
    private static let off = WitlyKlipyAccess(isEnabled: false)
    
    private let apiClient: AGChatAPIClient
    private let urlSession: URLSession
    /// Asked for once per start, and again when KLIPY refuses the key.
    private var access: Task<WitlyKlipyAccess, Error>?
    /// The pictures of the last results, in memory only: KLIPY allows no stored copies.
    private let pictures = NSCache<NSURL, NSData>()
    
    init(apiClient: AGChatAPIClient, urlSession: URLSession) {
        self.apiClient = apiClient
        self.urlSession = urlSession
        pictures.totalCostLimit = 40 * 1024 * 1024
    }
    
    init(session: WitlySession = WitlySession()) {
        // The shared session keeps answers and addresses on disk, and would let KLIPY recognise the phone by a cookie.
        let configuration = URLSessionConfiguration.witly
        configuration.httpCookieStorage = nil
        let urlSession = URLSession(configuration: configuration)
        self.init(apiClient: AGChatAPIClient(session: session, urlSession: urlSession), urlSession: urlSession)
    }
    
    func isOn() async throws -> Bool {
        try await currentAccess().canBeUsed
    }
    
    /// Nothing found is an empty page. Throws a `WitlyKlipyError`, or a `CancellationError`.
    func search(_ words: String, in kind: WitlyKlipyKind, page: Int = 1) async throws -> WitlyKlipyPage {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return .init() }
        return try await results(.init(kind: kind, path: ["search"], query: [.init(name: "q", value: words), .init(name: "page", value: "\(page)")]))
    }
    
    func trending(_ kind: WitlyKlipyKind, page: Int = 1) async throws -> WitlyKlipyPage {
        try await results(.init(kind: kind, path: ["trending"], query: [.init(name: "page", value: "\(page)")]))
    }
    
    func data(of file: WitlyKlipyItem.File) async throws -> Data {
        if let data = pictures.object(forKey: file.url as NSURL) {
            return data as Data
        }
        guard file.url.scheme == "https" else { throw WitlyKlipyError.failed }
        let data: Data
        let status: Int
        do {
            let (body, response) = try await urlSession.data(for: URLRequest(url: file.url, timeoutInterval: 30))
            data = body
            status = (response as? HTTPURLResponse)?.statusCode ?? -1
        } catch {
            if Task.isCancelled {
                throw CancellationError()
            }
            WitlyLog.warning("klipy: no answer to a picture (\((error as? URLError)?.code.rawValue ?? 0))")
            throw WitlyKlipyError(noAnswer: error)
        }
        guard (200..<300).contains(status), !data.isEmpty else {
            WitlyLog.warning("klipy: \(status) for a picture")
            throw WitlyKlipyError.failed
        }
        pictures.setObject(data as NSData, forKey: file.url as NSURL, cost: data.count)
        return data
    }
    
    /// Tells KLIPY that someone sent it, not who. `words` are the search that found it, if any.
    func shared(_ item: WitlyKlipyItem, foundWith words: String?) async throws {
        _ = try await send(.init(kind: item.kind, path: ["share", item.id], body: words.map { ["q": $0] } ?? [:]))
    }
    
    func report(_ item: WitlyKlipyItem, reason: WitlyKlipyReportReason) async throws {
        _ = try await send(.init(kind: item.kind, path: ["report", item.id], body: ["reason": reason.rawValue]))
    }
    
    // MARK: - Private
    
    private func results(_ call: Call) async throws -> WitlyKlipyPage {
        guard let page = try await send(call).page(of: call.kind) else { throw WitlyKlipyError.failed }
        return page
    }
    
    private func send(_ call: Call) async throws -> WitlyKlipyResponse {
        let access = try await currentAccess()
        if let response = try await send(call, with: access) {
            return response
        }
        // Our server may have a new key by now.
        let newAccess = try await replaceAccess(refused: access)
        if let response = try await send(call, with: newAccess) {
            return response
        }
        self.access = Task { Self.off }
        throw WitlyKlipyError.unavailable
    }
    
    /// Nil if KLIPY refuses the key.
    private func send(_ call: Call, with access: WitlyKlipyAccess) async throws -> WitlyKlipyResponse? {
        // Never asked without the filter.
        guard access.canBeUsed, let key = access.key, let filter = access.contentFilter else {
            throw WitlyKlipyError.unavailable
        }
        guard let request = Self.request(for: call, key: key, filter: filter) else { throw WitlyKlipyError.failed }
        
        let data: Data
        let status: Int
        do {
            let (body, response) = try await urlSession.data(for: request)
            data = body
            status = (response as? HTTPURLResponse)?.statusCode ?? -1
        } catch {
            // The error holds the address.
            if Task.isCancelled {
                throw CancellationError()
            }
            WitlyLog.warning("klipy: no answer to \(call.name) (\((error as? URLError)?.code.rawValue ?? 0))")
            throw WitlyKlipyError(noAnswer: error)
        }
        WitlyLog.info("klipy: \(status) for \(call.name)")
        
        if Self.isRefusal(status, data, of: call) {
            return nil
        }
        guard status != 429 else { throw WitlyKlipyError.limitReached }
        guard (200..<300).contains(status), let response = try? JSONDecoder().decode(WitlyKlipyResponse.self, from: data), response.result else {
            throw WitlyKlipyError.failed
        }
        return response
    }
    
    /// KLIPY answers 404 to a wrong key, which its documentation doesn't say. A meme or GIF that is gone may be a 404 too.
    private static func isRefusal(_ status: Int, _ data: Data, of call: Call) -> Bool {
        switch status {
        case 401, 403: true
        case 404: call.body == nil || String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("api key")
        default: false
        }
    }
    
    private static func request(for call: Call, key: String, filter: String) -> URLRequest? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.klipy.com"
        components.percentEncodedPath = (["/api/v1", AGChatAPIClient.pathComponent(key), call.kind.rawValue]
            + call.path.map(AGChatAPIClient.pathComponent)).joined(separator: "/")
        components.queryItems = call.query + [.init(name: "content_filter", value: filter)]
        // Servers read a plus as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { return nil }
        
        var request = URLRequest(url: url, timeoutInterval: 15)
        if let body = call.body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONEncoder().encode(body)
        }
        return request
    }
    
    private func currentAccess() async throws -> WitlyKlipyAccess {
        let task = access ?? Task { [apiClient] in try await apiClient.request("/klipy", method: "GET") }
        access = task
        return try await value(of: task)
    }
    
    private func replaceAccess(refused: WitlyKlipyAccess) async throws -> WitlyKlipyAccess {
        // Another call may have replaced it already, also while this one waits.
        let known = access
        if let known, let current = try? await known.value, current != refused {
            return current
        }
        if let access, access != known {
            return try await value(of: access)
        }
        WitlyLog.warning("klipy: the key was refused, asking for a new one")
        let task = Task { [apiClient] in
            let new: WitlyKlipyAccess = try await apiClient.request("/klipy", method: "GET")
            return new.key == refused.key ? Self.off : new
        }
        access = task
        return try await value(of: task)
    }
    
    private func value(of task: Task<WitlyKlipyAccess, Error>) async throws -> WitlyKlipyAccess {
        do {
            return try await task.value
        } catch {
            // Our server couldn't be asked, so the next call tries again.
            if access == task {
                access = nil
            }
            // The client of our server says a timeout this way.
            throw (error as? AGChatAPIError)?.status == -1 ? WitlyKlipyError.noConnection : WitlyKlipyError(noAnswer: error)
        }
    }
}
