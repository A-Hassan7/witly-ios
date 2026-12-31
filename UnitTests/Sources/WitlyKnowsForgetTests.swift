//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import os
import SwiftUI
import Testing

@MainActor
struct WitlyKnowsForgetTests {
    private let sam = "!sam:example.com"
    
    // MARK: - Calls
    
    @Test
    func theCheckNamesTheLineAndTheWholeChatHasNoID() async throws {
        ForgetURLProtocol.answer = (200, #"""
        {"code":"9b1e","things":2,"also":[{"id":"b","section":"tone","title":null,"text":"Also this","date":null}],
        "rewritten":[{"id":"c","section":"history","title":"T","text":"Written again","date":"2026-12-20"}],
        "media":{"photo":1},"about_you":1,"ask_answers":2}
        """#)
        let service = makeService()
        
        let check = try await service.forgetCheck(roomID: "!a:b", id: "a")
        
        #expect(check == .init(code: "9b1e", things: 2, also: [.init(id: "b", text: "Also this")],
                               rewritten: [.init(id: "c", text: "Written again")], media: ["photo": 1], aboutYou: 1, askAnswers: 2))
        #expect(ForgetURLProtocol.last == .init(method: "POST", path: "/context/forget/check", body: ["room_id": "!a:b", "id": "a"]))
        
        _ = try await service.forgetCheck(roomID: "!a:b", id: nil)
        #expect(ForgetURLProtocol.last?.body == ["room_id": "!a:b"])
    }
    
    @Test
    func forgettingSendsTheConfirmedCodeAndNothingElse() async throws {
        ForgetURLProtocol.answer = (204, "")
        let service = makeService()
        
        try await service.forget(roomID: "!a:b", id: "a", code: "9b1e")
        #expect(ForgetURLProtocol.last == .init(method: "POST", path: "/context/forget", body: ["room_id": "!a:b", "id": "a", "code": "9b1e"]))
        
        try await service.forget(roomID: "!a:b", id: nil, code: "9b1e")
        #expect(ForgetURLProtocol.last?.body == ["room_id": "!a:b", "code": "9b1e"])
    }
    
    @Test
    func onlyLinesOfAChatKeepTheirID() async throws {
        let line = #"{"id":"a","title":null,"text":"Likes tea","date":null,"basis":"stated","sources":[],"last_seen":null}"#
        ForgetURLProtocol.answer = (200, #"{"brief":{"sections":{"tone":[\#(line)]}},"summary":{"sections":{"about":[\#(line)]}}}"#)
        let service = makeService()
        
        #expect(try await service.brief(roomID: "!a:b").sections["tone"]?.first?.memoryID == "a")
        #expect(try await service.summary().sections["about"]?.first?.memoryID == nil)
    }
    
    // MARK: - What the check shows
    
    @Test
    func oneThingListsTheOtherLinesAndThenTheCounts() {
        let check = WitlyForgetCheck(code: "1", things: 2, also: [.init(id: "b", text: "Also this")],
                                     media: ["video": 2, "photo": 1, "voice_note": 0], aboutYou: 1, askAnswers: 1)
        
        #expect(check.goes(isWholeChat: false) == ["Also this", "1 saved Ask Witly answer", "What it noted about 1 photo",
                                                   "What it noted about 2 videos", "1 line about you"])
    }
    
    @Test
    func aWholeChatListsHowMuchGoes() {
        #expect(WitlyForgetCheck.sample.goes(isWholeChat: true) == ["12 things Witly learned here", "What it noted about 9 photos",
                                                                    "3 saved Ask Witly answers", "2 lines about you"])
        #expect(WitlyForgetCheck(code: "1", things: 1, media: ["gif": 2, "sticker": 1]).goes(isWholeChat: true)
            == ["1 thing Witly learned here", "What it noted about 1 sticker", "What it noted about 2 GIFs"])
    }
    
    @Test
    func nothingElseGoesMeansNoList() {
        #expect(WitlyForgetCheck(code: "1", things: 1).goes(isWholeChat: false).isEmpty)
        #expect(WitlyForgetCheck(code: "1").goes(isWholeChat: true).isEmpty)
    }
    
    // MARK: - Statuses
    
    @Test
    func nothingIsForgottenBeforeTheUserConfirmsWhatIsOnTheScreen() async {
        let service = ForgetService()
        let model = makeModel(service)
        
        await model.forget()
        #expect(service.calls.isEmpty)
        await model.check()
        #expect(model.phase == .ready(.sample))
        #expect(service.calls == [.check(id: "a")])
        
        await model.forget()
        #expect(service.calls == [.check(id: "a"), .forget(id: "a", code: "1")])
        #expect(model.outcome == .forgotten(memoryIDs: ["a", "2", "3"]))
    }
    
    @Test
    func a409ChecksAgainAndWaitsForTheUser() async {
        let newer = WitlyForgetCheck(code: "2", things: 3)
        let service = ForgetService(checks: [.success(.sample), .success(newer)], forgets: [409])
        let model = makeModel(service)
        await model.check()
        
        await model.forget()
        
        #expect(model.phase == .ready(newer))
        #expect(model.outcome == nil)
        #expect(service.calls == [.check(id: "a"), .forget(id: "a", code: "1"), .check(id: "a")])
        
        await model.forget()
        #expect(service.calls.last == .forget(id: "a", code: "2"))
    }
    
    @Test
    func a404EndsItWhichCallEverItAnswers() async {
        var outcomes = [WitlyKnowsForgetModel.Outcome]()
        let atCheck = makeModel(ForgetService(checks: [.failure(.status(404))])) { outcomes.append($0) }
        await atCheck.check()
        
        let atForget = makeModel(ForgetService(forgets: [404])) { outcomes.append($0) }
        await atForget.check()
        await atForget.forget()
        
        #expect(outcomes == [.gone, .gone])
    }
    
    @Test
    func a429IsTriedAgainInAMoment() async {
        let service = ForgetService(checks: [.failure(.status(429)), .success(.sample)], forgets: [429, 204])
        let model = makeModel(service)
        
        await model.check()
        await model.forget()
        
        #expect(model.outcome != nil)
        #expect(service.calls.count == 4)
        
        let busy = ForgetService(checks: Array(repeating: .failure(.status(429)), count: WitlyKnowsForgetModel.maxAttempts))
        let givenUp = makeModel(busy)
        await givenUp.check()
        #expect(givenUp.phase == .failed(.nothingDone, confirmed: nil))
        #expect(busy.calls.count == WitlyKnowsForgetModel.maxAttempts)
    }
    
    @Test(arguments: [422, 503, 500])
    func aCheckThatFailsCanBeTriedAgain(status: Int) async {
        let model = makeModel(ForgetService(checks: [.failure(.status(status)), .success(.sample)]))
        
        await model.check()
        #expect(model.phase == .failed(.nothingDone, confirmed: nil))
        
        await model.tryAgain()
        #expect(model.phase == .ready(.sample))
    }
    
    @Test(arguments: [422, 503, 500])
    func aForgetThatFailsSendsTheSameCodeWhenTriedAgain(status: Int) async {
        let service = ForgetService(forgets: [status, 204])
        let model = makeModel(service)
        await model.check()
        
        await model.forget()
        #expect(model.phase == .failed(.nothingDone, confirmed: .sample))
        #expect(model.outcome == nil)
        
        await model.tryAgain()
        #expect(service.calls == [.check(id: "a"), .forget(id: "a", code: "1"), .forget(id: "a", code: "1")])
        #expect(model.outcome != nil)
    }
    
    @Test(arguments: [-1, 502, 504, URLError.Code.networkConnectionLost.rawValue, URLError.Code.cancelled.rawValue])
    func aForgetWithNoAnswerMayHaveHappened(status: Int) async {
        var outcomes = [WitlyKnowsForgetModel.Outcome]()
        let service = ForgetService(forgets: [status, 204])
        let model = makeModel(service) { outcomes.append($0) }
        await model.check()
        
        await model.forget()
        #expect(model.phase == .failed(.unconfirmed, confirmed: .sample))
        #expect(model.outcome == nil)
        #expect(outcomes == [.unconfirmed])
        
        await model.tryAgain()
        #expect(service.calls == [.check(id: "a"), .forget(id: "a", code: "1"), .forget(id: "a", code: "1")])
        #expect(outcomes.count == 2)
    }
    
    @Test
    func onceUnconfirmedNothingSaysThatNothingHappened() async {
        let service = ForgetService(checks: [.success(.sample), .failure(.status(503))], forgets: [-1, 503, 409])
        let model = makeModel(service)
        await model.check()
        await model.forget()
        
        await model.tryAgain()
        #expect(model.phase == .failed(.unconfirmed, confirmed: .sample))
        
        // The check after a 409 fails as well.
        await model.tryAgain()
        #expect(model.phase == .failed(.unconfirmed, confirmed: nil))
        
        // Until a check shows that there is still something to forget.
        await model.tryAgain()
        #expect(model.phase == .ready(.sample))
    }
    
    @Test
    func beingOfflineOnALaterTryStillDoesNotSayIt() async {
        let model = makeModel(ForgetService(forgets: [-1, URLError.Code.notConnectedToInternet.rawValue]))
        await model.check()
        await model.forget()
        
        await model.tryAgain()
        
        #expect(model.phase == .failed(.unconfirmed, confirmed: .sample))
    }
    
    @Test(arguments: [[-1, 404], [-1, 409]])
    func goneAfterNoAnswerEndsAsAForgetThatWorked(forgets: [Int]) async {
        var outcomes = [WitlyKnowsForgetModel.Outcome]()
        // After the 409 it is the check that answers 404.
        let checks: [Result<WitlyForgetCheck, ForgetService.Failure>] = forgets.last == 409 ? [.success(.sample), .failure(.status(404))] : []
        let model = makeModel(ForgetService(checks: checks, forgets: forgets)) { outcomes.append($0) }
        await model.check()
        await model.forget()
        
        await model.tryAgain()
        
        let ids = Set(["a"] + (WitlyForgetCheck.sample.also + WitlyForgetCheck.sample.rewritten).map(\.id))
        #expect(outcomes == [.unconfirmed, .forgotten(memoryIDs: ids)])
        #expect(model.outcome == .forgotten(memoryIDs: ids))
    }
    
    @Test
    func beingOfflineIsSaidAsSuch() async {
        var outcomes = [WitlyKnowsForgetModel.Outcome]()
        let model = makeModel(ForgetService(checks: [.failure(.offline)])) { outcomes.append($0) }
        await model.check()
        #expect(model.phase == .failed(.offline, confirmed: nil))
        
        // Never sent, so not one that may have happened.
        let atForget = makeModel(ForgetService(forgets: [URLError.Code.notConnectedToInternet.rawValue])) { outcomes.append($0) }
        await atForget.check()
        await atForget.forget()
        #expect(atForget.phase == .failed(.offline, confirmed: .sample))
        #expect(outcomes.isEmpty)
    }
    
    // MARK: - On the page
    
    @Test
    func onlyALineWithAnIDCanBeForgottenOnItsOwn() {
        let page = makePage(ForgetService())
        let stored = WitlyKnowsLine(id: "a", memoryID: "a", text: "Stored")
        
        #expect(page.forgetModel(for: stored) != nil)
        #expect(page.forgetModel(for: .init(id: "tone-0", text: "From a brief")) == nil)
        // The whole chat can be, whatever its lines are.
        #expect(page.forgetModel() != nil)
        
        let yours = WitlyKnowsCardModel(subject: .you, loader: makeLoader(ForgetService()))
        #expect(yours.forgetModel() == nil)
        #expect(yours.forgetModel(for: stored) == nil)
    }
    
    @Test
    func afterForgettingOneThingEverythingIsLoadedAgain() async throws {
        let service = ForgetService()
        let history = ForgetHistoryService()
        let assistant = makeAssistant(service, history: history)
        let conversation = assistant.conversation(for: .inbox)
        conversation.open(id: "1", roomID: nil, saved: .init(entries: [.init(type: "question", text: "When does Sam land?")]))
        let page = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: assistant.knows.loader, messageDuration: .seconds(60))
        await page.load()
        let line = try #require(page.card.lines.first { $0.memoryID == "a" })
        let changes = assistant.knows.loader.changeCount
        service.reset()
        
        let model = try #require(page.forgetModel(for: line))
        await model.check()
        await model.forget()
        
        #expect(page.message == .forgotten)
        #expect(!page.canUndo)
        #expect(service.calls == [.check(id: "a"), .forget(id: "a", code: "1"), .summary, .brief])
        #expect(history.listed == 1)
        #expect(conversation.isEmpty)
        #expect(assistant.knows.loader.changeCount > changes)
    }
    
    @Test
    func aForgetWithNoAnswerClosesConversationsAndLoadsAgain() async throws {
        let service = ForgetService(forgets: [-1])
        let history = ForgetHistoryService()
        let assistant = makeAssistant(service, history: history)
        let conversation = assistant.conversation(for: .inbox)
        conversation.open(id: "1", roomID: nil, saved: .init(entries: [.init(type: "question", text: "When does Sam land?")]))
        let page = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: assistant.knows.loader, messageDuration: .seconds(60))
        await page.load()
        let line = try #require(page.card.lines.first { $0.memoryID == "a" })
        service.reset()
        
        let model = try #require(page.forgetModel(for: line))
        await model.check()
        await model.forget()
        
        #expect(service.calls == [.check(id: "a"), .forget(id: "a", code: "1"), .summary, .brief])
        #expect(history.listed == 1)
        #expect(conversation.isEmpty)
        // Nothing is taken off the page or said to be forgotten: only the backend knows.
        #expect(page.card.lines.compactMap(\.memoryID) == ["a", "2", "3", "d"])
        #expect(page.message == nil)
        
        // What was asked in the meantime goes too, once the next try finds the line gone.
        conversation.open(id: "2", roomID: nil, saved: .init(entries: [.init(type: "question", text: "When does Sam land?")]))
        service.gone()
        await model.tryAgain()
        
        #expect(page.message == .forgotten)
        #expect(conversation.isEmpty)
    }
    
    @Test
    func theLinesAreGoneEvenWhenLoadingAgainFails() async throws {
        let service = ForgetService()
        let page = makePage(service)
        await page.load()
        #expect(page.card.lines.compactMap(\.memoryID) == ["a", "2", "3", "d"])
        let line = try #require(page.card.lines.first)
        let model = try #require(page.forgetModel(for: line))
        await model.check()
        service.isBroken = true
        
        await model.forget()
        
        #expect(page.card.lines.compactMap(\.memoryID) == ["d"])
        #expect(!page.hasForgottenAll)
    }
    
    @Test
    func afterAWholeChatOnlyTheUsersWordsAreLeft() async throws {
        let service = ForgetService()
        let page = makePage(service)
        await page.load()
        let model = try #require(page.forgetModel())
        await model.check()
        service.isBroken = true
        
        await model.forget()
        
        #expect(page.card.lines.isEmpty)
        #expect(page.card.words == "Old friend")
        #expect(page.hasForgottenAll)
    }
    
    @Test
    func a404LoadsThePageAgainAndSaysNothing() async throws {
        let service = ForgetService(checks: [.failure(.status(404))])
        let page = makePage(service)
        await page.load()
        service.reset()
        
        let model = try #require(page.forgetModel())
        await model.check()
        
        #expect(service.calls == [.check(id: nil), .brief])
        #expect(page.message == nil)
    }
    
    // MARK: - Helpers
    
    private func makeModel(_ service: ForgetService,
                           onEnd: @escaping (WitlyKnowsForgetModel.Outcome) -> Void = { _ in }) -> WitlyKnowsForgetModel {
        .init(roomID: sam, chatName: "Sam", line: .init(id: "a", memoryID: "a", text: "Likes tea"), service: service,
              retryDelay: .zero) { onEnd($0) }
    }
    
    private func makeLoader(_ service: ForgetService) -> WitlyKnowsLoader {
        WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
    }
    
    private func makePage(_ service: ForgetService) -> WitlyKnowsCardModel {
        .init(subject: .chat(roomID: sam), loader: makeLoader(service))
    }
    
    private func makeAssistant(_ service: ForgetService, history: ForgetHistoryService) -> WitlyAssistant {
        let lock = WitlyKnows.preview().lock
        return WitlyAssistant(askService: WitlyPreviewAskService(events: [], error: nil), creationService: WitlyPreviewCreationService(),
                              historyService: history, loadCredits: { throw CancellationError() }, sources: WitlyPreviewSourceLoader(),
                              knows: WitlyKnows(lock: lock, loader: makeLoader(service)))
    }
    
    private func makeService() -> WitlyContextService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ForgetURLProtocol.self]
        return WitlyContextService(apiClient: AGChatAPIClient(session: WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn()),
                                                              urlSession: URLSession(configuration: configuration)))
    }
}

/// Records what is asked of it, and answers as told.
final nonisolated class ForgetService: WitlyContextServiceProtocol {
    enum Call: Equatable {
        case check(id: String?)
        case forget(id: String?, code: String)
        case brief
        case summary
        case offChats
        case offCheck
        case turnOff(code: String)
        case turnOn
    }
    
    enum Failure: Error {
        case status(Int)
        case offline
        
        var error: any Error {
            switch self {
            case .status(let status): AGChatAPIError(status: status, detail: "")
            case .offline: URLError(.notConnectedToInternet)
            }
        }
    }
    
    private struct State {
        var checks: [Result<WitlyForgetCheck, Failure>]
        var forgets: [Int]
        var calls: [Call] = []
        var isBroken = false
        var off: [String] = []
        var turnOns: [Int] = []
        var whileListing: (@Sendable () async -> Void)?
    }
    
    private let state: OSAllocatedUnfairLock<State>
    
    /// Once these run out a check gives the sample and a forget works.
    init(checks: [Result<WitlyForgetCheck, Failure>] = [], forgets: [Int] = []) {
        state = .init(initialState: .init(checks: checks, forgets: forgets))
    }
    
    var calls: [Call] {
        state.withLock { $0.calls }
    }
    
    /// Loading fails from now on.
    var isBroken: Bool {
        get { state.withLock { $0.isBroken } }
        set { state.withLock { $0.isBroken = newValue } }
    }
    
    func reset() {
        state.withLock { $0.calls = [] }
    }
    
    /// What the backend says is switched off.
    var off: [String] {
        get { state.withLock { $0.off } }
        set { state.withLock { $0.off = newValue } }
    }
    
    /// How switching on answers, once each.
    var turnOns: [Int] {
        get { state.withLock { $0.turnOns } }
        set { state.withLock { $0.turnOns = newValue } }
    }
    
    /// Runs once, before the list is answered.
    func whileListing(_ run: @escaping @Sendable () async -> Void) {
        state.withLock { $0.whileListing = run }
    }
    
    func offChats() async throws -> [String] {
        try record(.offChats)
        let listed = off
        let run = state.withLock { state in
            defer { state.whileListing = nil }
            return state.whileListing
        }
        await run?()
        return listed
    }
    
    func offCheck(roomID: String) async throws -> WitlyForgetCheck {
        let result = state.withLock { state in
            state.calls.append(.offCheck)
            return state.checks.isEmpty ? .success(.sample) : state.checks.removeFirst()
        }
        switch result {
        case .success(let check): return check
        case .failure(let failure): throw failure.error
        }
    }
    
    func turnOff(roomID: String, code: String) async throws {
        let status = state.withLock { state in
            state.calls.append(.turnOff(code: code))
            return state.forgets.isEmpty ? 204 : state.forgets.removeFirst()
        }
        switch status {
        case 204: state.withLock { $0.off = [roomID] }
        case 409: throw AGChatAPIError(status: 409, detail: "", code: "changed")
        // The other 409 of the contract.
        case 4090: throw AGChatAPIError(status: 409, detail: "", code: "too_many")
        default: throw status < -1 ? URLError(.init(rawValue: status)) : Failure.status(status).error
        }
    }
    
    func turnOn(roomID: String) async throws {
        let status = state.withLock { state in
            state.calls.append(.turnOn)
            return state.turnOns.isEmpty ? 204 : state.turnOns.removeFirst()
        }
        if status != 204 {
            throw status < -1 ? URLError(.init(rawValue: status)) : Failure.status(status).error
        }
        state.withLock { $0.off.removeAll { $0 == roomID } }
    }
    
    /// The next forget answers 404.
    func gone() {
        state.withLock { $0.forgets = [404] }
    }
    
    func forgetCheck(roomID: String, id: String?) async throws -> WitlyForgetCheck {
        let result = state.withLock { state in
            state.calls.append(.check(id: id))
            return state.checks.isEmpty ? .success(.sample) : state.checks.removeFirst()
        }
        switch result {
        case .success(let check): return check
        case .failure(let failure): throw failure.error
        }
    }
    
    func forget(roomID: String, id: String?, code: String) async throws {
        let status = state.withLock { state in
            state.calls.append(.forget(id: id, code: code))
            return state.forgets.isEmpty ? 204 : state.forgets.removeFirst()
        }
        if status != 204 {
            // Below -1 are URLError codes.
            throw status < -1 ? URLError(.init(rawValue: status)) : Failure.status(status).error
        }
    }
    
    func allBriefs() async throws -> WitlyContextBriefs? {
        nil
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        try record(.brief)
        if off.contains(roomID) {
            return .init()
        }
        let lines = ["a", "2", "3", "d"].map { WitlyContextLine(memoryID: $0, text: "Line \($0)") }
        return .init(sections: ["tone": lines])
    }
    
    func summary() async throws -> WitlyContextSections {
        try record(.summary)
        return .init()
    }
    
    func notes() async throws -> [WitlyContextNote] {
        [.init(kind: .chat, roomID: "!sam:example.com", text: "Old friend")]
    }
    
    func save(_ note: WitlyContextNote) async throws { }
    
    func describe(_ kind: WitlyContextNote.Kind, roomID: String?) async throws -> String {
        if let roomID, off.contains(roomID) {
            throw AGChatAPIError(status: 409, detail: "", code: "witly_off")
        }
        return ""
    }
    
    private func record(_ call: Call) throws {
        let isBroken = state.withLock { state in
            state.calls.append(call)
            return state.isBroken
        }
        if isBroken {
            throw URLError(.notConnectedToInternet)
        }
    }
}

final nonisolated class ForgetHistoryService: WitlyAskHistoryServiceProtocol {
    private let count = OSAllocatedUnfairLock(initialState: 0)
    
    var listed: Int {
        count.withLock { $0 }
    }
    
    func conversations(roomID: String?, before: String?) async throws -> WitlyAskHistoryPage {
        count.withLock { $0 += 1 }
        return .init(conversations: [])
    }
    
    func conversation(id: String) async throws -> WitlyAskSavedConversation {
        .init(entries: [])
    }
    
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws -> Bool {
        false
    }
    
    func delete(id: String) async throws { }
    func deleteAll() async throws { }
}

nonisolated struct ForgetSignedIn: WitlySessionPersisting {
    let identifier = UUID().uuidString
    
    func load() -> WitlySessionData? {
        .init(supabaseToken: "token", supabaseRefreshToken: "refresh", supabaseTokenExpiresAt: Date.distantFuture.timeIntervalSince1970, userId: "user")
    }
    
    func save(_ data: WitlySessionData) throws { }
    func remove() throws { }
}

/// Gives one answer to everything, without a network.
final nonisolated class ForgetURLProtocol: URLProtocol {
    struct Request: Equatable {
        let method: String
        let path: String
        var body: [String: String]?
    }
    
    private static let state = OSAllocatedUnfairLock<(answer: (Int, String), last: Request?)>(initialState: ((200, ""), nil))
    
    static var answer: (Int, String) {
        get { state.withLock { $0.answer } }
        set { state.withLock { $0.answer = newValue } }
    }
    
    static var last: Request? {
        state.withLock { $0.last }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: Self.answer.0, httpVersion: nil, headerFields: nil) else { return }
        let body = request.httpBodyStream.flatMap(Self.read)
        let seen = Request(method: request.httpMethod ?? "", path: url.path(),
                           body: body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] })
        Self.state.withLock { $0.last = seen }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.answer.1.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
    
    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}
