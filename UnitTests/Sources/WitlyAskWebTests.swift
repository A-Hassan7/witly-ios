//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreLocation
@testable import ElementX
import Foundation
import Testing
import UIKit

@MainActor
struct WitlyAskWebTests {
    // MARK: - Decoding
    
    @Test
    func anAnswerFromTheWebDecodes() throws {
        let answer = try decode("""
        {"text":"Try Dishoom.","sources":[],"found":true,"create":null,
         "web_sources":[{"number":1,"title":"Dishoom Leeds","url":"https://dishoom.com/leeds","site":"dishoom.com"}],
         "images":[{"title":"Sofa","url":"https://shop.example/sofa","thumbnail_url":"https://img.example/1.jpg","site":"shop.example"}],
         "searches":["Dishoom Leeds"],"wants_area":true}
        """)
        
        #expect(try answer.webSources == [.init(number: 1, title: "Dishoom Leeds", url: #require(URL(string: "https://dishoom.com/leeds")), site: "dishoom.com")])
        #expect(answer.images.map(\.thumbnailURL.absoluteString) == ["https://img.example/1.jpg"])
        #expect(answer.searches == ["Dishoom Leeds"])
        #expect(answer.wantsArea)
        #expect(!answer.showsNotFromChatsNote)
    }
    
    @Test
    func anAnswerWithoutTheWebFieldsDecodes() throws {
        let answer = try decode(#"{"text":"51.","sources":[],"found":true}"#)
        
        #expect(answer.webSources.isEmpty)
        #expect(answer.images.isEmpty)
        #expect(answer.searches.isEmpty)
        #expect(!answer.wantsArea)
        #expect(answer.showsNotFromChatsNote)
    }
    
    @Test(arguments: ["javascript:alert(1)", "file:///etc/hosts", "ftp://example.com/a", "tel:123", "https://user:pw@example.com", "https://", "example.com"])
    func unsafeLinksAreLeftOut(address: String) throws {
        let answer = try decode("""
        {"text":"x","web_sources":[{"number":1,"title":"A","url":"\(address)","site":"a"},{"number":2,"url":"http://example.com","site":"b"}],
         "images":[{"url":"\(address)","thumbnail_url":"https://img.example/1.jpg"},{"url":"https://shop.example","thumbnail_url":"\(address)"},
                   {"url":"https://shop.example","thumbnail_url":"http://img.example/2.jpg"}]}
        """)
        
        #expect(answer.webSources.map(\.number) == [2])
        #expect(answer.images.isEmpty)
    }
    
    @Test
    func searchingTheWebIsAStep() throws {
        let event = try WitlyAskEvent(.init(name: "step", data: Data(#"{"kind":"searching_web"}"#.utf8)))
        
        #expect(event == .step(.searchingWeb))
    }
    
    // MARK: - The quiet line
    
    @Test
    func theLineNamesMessagesAndWebsites() {
        var answer = WitlyAskAnswer.webPreview
        #expect(WitlyAskAnswerView.referencesTitle(for: answer) == "3 websites")
        
        answer.webSources = Array(answer.webSources.prefix(1))
        answer.sources = WitlyAskAnswer.preview.sources
        #expect(WitlyAskAnswerView.referencesTitle(for: answer) == "2 messages, 1 website")
    }
    
    // MARK: - Saving
    
    @Test
    func onlyTheNumberAddressAndSiteOfAWebsiteAreSaved() throws {
        let saved = WitlyAskConversation.savedEntries(from: [.init(content: .question("Sofas?", photo: nil)),
                                                             .init(content: .answer(.picturesPreview))])
        let json = try #require(String(data: JSONEncoder().encode(saved), encoding: .utf8))
        
        #expect(json.contains("web_sources"))
        for notKept in ["title", "Mustard sofa", "images", "thumbnail", "searches", "velvet", "wants_area"] {
            #expect(!json.contains(notKept), "\(notKept) was saved")
        }
        
        let loaded = try JSONDecoder().decode([WitlyAskSavedEntry].self, from: Data(json.utf8))
        let entries = WitlyAskConversation.entries(from: loaded, scope: .inbox)
        guard case let .answer(answer) = entries.last?.content else {
            Issue.record("No answer")
            return
        }
        #expect(answer.webSources.map(\.site) == ["example.com"])
        #expect(answer.webSources.map(\.title) == [""])
        #expect(!answer.wantsArea)
    }
    
    // MARK: - Thumbnails
    
    @Test
    func aThumbnailIsLoadedOverHTTPSWithoutCookiesOrADiskCache() async throws {
        let configuration = try #require(WitlyAskThumbnailLoader.configuration.copy() as? URLSessionConfiguration)
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.urlCredentialStorage == nil)
        configuration.protocolClasses = [PictureProtocol.self]
        let loader = WitlyAskThumbnailLoader(configuration: configuration)
        
        let thumbnail = try await loader.thumbnail(at: #require(URL(string: "https://img.example/sofa.png")))
        #expect(try #require(thumbnail).size == .init(width: 400, height: 200))
        #expect(try await loader.thumbnail(at: #require(URL(string: "http://img.example/sofa.png"))) == nil)
        #expect(try await loader.thumbnail(at: #require(URL(string: "https://img.example/missing.png"))) == nil)
    }
    
    // MARK: - Area
    
    @Test
    func theAreaIsRoundedAndOnlyATwoLetterCountryIsSent() {
        let area = WitlyArea(latitude: 53.79964, longitude: -1.54912, country: "gb")
        
        #expect(area.latitude == 53.8)
        #expect(area.longitude == -1.55)
        #expect(area.country == "GB")
        #expect(WitlyArea(latitude: 0, longitude: 0, country: "001").country == nil)
        
        let data = try? JSONSerialization.data(withJSONObject: area.jsonObject, options: .sortedKeys)
        #expect(data.flatMap { String(data: $0, encoding: .utf8) } == #"{"country":"GB","latitude":53.8,"longitude":-1.55}"#)
    }
    
    @Test
    func yesAsksTheQuestionAgainWithTheArea() async throws {
        let locator = FakeLocator(access: .notAsked, answer: .allowed)
        let (conversation, service) = make(locator)
        
        conversation.ask("Somewhere for dinner?")
        try await waitUntil { !conversation.isAnswering }
        let id = try #require(conversation.entries.last?.id)
        #expect(conversation.showsAreaPrompt(under: id))
        #expect(service.areas == [nil])
        #expect(locator.accessRequests == 0)
        
        await conversation.useArea(for: id)
        try await waitUntil { !conversation.isAnswering && service.areas.count == 2 }
        
        #expect(locator.accessRequests == 1)
        #expect(service.areas.last == .init(latitude: 53.8, longitude: -1.55, country: "GB"))
        #expect(conversation.entries.count == 2)
    }
    
    @Test
    func notNowIsNotAskedAgainInTheConversation() async throws {
        let (conversation, service) = make(FakeLocator(access: .notAsked, answer: .allowed))
        
        conversation.ask("Somewhere for dinner?")
        try await waitUntil { !conversation.isAnswering }
        let first = try #require(conversation.entries.last?.id)
        conversation.declineArea()
        #expect(!conversation.showsAreaPrompt(under: first))
        
        conversation.ask("And for lunch?")
        try await waitUntil { !conversation.isAnswering && service.areas.count == 2 }
        #expect(try !conversation.showsAreaPrompt(under: #require(conversation.entries.last?.id)))
        
        // A new conversation may ask.
        conversation.startOver()
        conversation.ask("Somewhere for dinner?")
        try await waitUntil { !conversation.isAnswering }
        #expect(try conversation.showsAreaPrompt(under: #require(conversation.entries.last?.id)))
    }
    
    @Test
    func beingAllowedForChatsIsNotAYes() async throws {
        let locator = FakeLocator(access: .allowed)
        let (conversation, service) = make(locator)
        
        conversation.ask("Somewhere for dinner?")
        try await waitUntil { !conversation.isAnswering }
        let id = try #require(conversation.entries.last?.id)
        #expect(service.areas == [nil])
        #expect(locator.coordinateRequests == 0)
        #expect(conversation.showsAreaPrompt(under: id))
        
        await conversation.useArea(for: id)
        try await waitUntil { !conversation.isAnswering && service.areas.count == 2 }
        #expect(locator.accessRequests == 0)
        #expect(service.areas.last != .some(nil))
    }
    
    @Test
    func aNoFromTheIPhoneLeavesItOff() async throws {
        let area = makeArea(FakeLocator(access: .notAsked, answer: .refused))
        let (conversation, service) = make(area)
        
        conversation.ask("Somewhere for dinner?")
        try await waitUntil { !conversation.isAnswering }
        let id = try #require(conversation.entries.last?.id)
        await conversation.useArea(for: id)
        
        #expect(!area.isOn)
        #expect(area.isRefused)
        #expect(conversation.showsAreaPrompt(under: id))
        #expect(service.areas == [nil])
    }
    
    @Test
    func anAreaThatTakesTooLongIsLeftOut() async throws {
        let locator = FakeLocator(access: .allowed, isSlow: true)
        let area = makeArea(locator, timeout: .milliseconds(50))
        await area.turnOn()
        let (conversation, service) = make(area)
        
        conversation.ask("Somewhere for dinner?")
        try await waitUntil { !conversation.isAnswering }
        
        #expect(locator.coordinateRequests == 1)
        #expect(service.areas == [nil])
        locator.release()
    }
    
    @Test
    func theChoiceIsKeptForTheUserAndCanBeTurnedOff() async throws {
        let defaults = try #require(UserDefaults(suiteName: "WitlyAskWebTests-\(UUID())"))
        let area = makeArea(FakeLocator(access: .allowed), defaults: defaults)
        #expect(await area.current() == nil)
        
        await area.turnOn()
        #expect(makeArea(FakeLocator(access: .allowed), defaults: defaults).isOn)
        #expect(!makeArea(FakeLocator(access: .allowed), userID: "@bob:example.com", defaults: defaults).isOn)
        #expect(await area.current() != nil)
        
        makeArea(FakeLocator(access: .allowed), defaults: defaults).turnOff()
        #expect(await area.current() == nil)
    }
    
    // MARK: - Helpers
    
    private func decode(_ json: String) throws -> WitlyAskAnswer {
        try JSONDecoder().decode(WitlyAskAnswer.self, from: Data(json.utf8))
    }
    
    private func makeArea(_ locator: FakeLocator, userID: String = "@alice:example.com", defaults: UserDefaults? = nil,
                          timeout: Duration = .seconds(3)) -> WitlyAskArea {
        .init(userID: userID, locator: locator, defaults: defaults, country: "GB", timeout: timeout)
    }
    
    private func make(_ locator: FakeLocator) -> (WitlyAskConversation, AreaAskService) {
        make(makeArea(locator))
    }
    
    /// Every answer would like the area.
    private func make(_ area: WitlyAskArea) -> (WitlyAskConversation, AreaAskService) {
        let service = AreaAskService()
        let conversation = WitlyAskConversation(scope: .inbox, service: service, credits: .init { throw CancellationError() },
                                                creations: .init(service: WitlyPreviewCreationService()),
                                                history: .init(service: WitlyPreviewAskHistoryService()), area: area)
        return (conversation, service)
    }
}

/// Serves a picture of 800 by 400 pixels for every address but `missing.png`.
private final nonisolated class PictureProtocol: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let status = url.lastPathComponent == "missing.png" ? 404 : 200
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: .init(width: 800, height: 400), format: format).pngData { context in
            UIColor.systemYellow.setFill()
            context.fill(.init(x: 0, y: 0, width: 800, height: 400))
        }
        if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: picture)
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

@MainActor
private final class AreaAskService: WitlyAskServiceProtocol {
    private(set) var areas: [WitlyArea?] = []
    
    nonisolated func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                areas.append(area)
                continuation.yield(.answer(.init(text: "Here are some.", wantsArea: area == nil)))
                continuation.finish()
            }
        }
    }
}

private final class FakeLocator: WitlyLocating {
    private(set) var access: WitlyLocationAccess
    private let answer: WitlyLocationAccess
    private let isSlow: Bool
    private var waiting: CheckedContinuation<CLLocationCoordinate2D?, Never>?
    private(set) var accessRequests = 0
    private(set) var coordinateRequests = 0
    
    init(access: WitlyLocationAccess, answer: WitlyLocationAccess = .refused, isSlow: Bool = false) {
        self.access = access
        self.answer = answer
        self.isSlow = isSlow
    }
    
    func requestAccess() async -> WitlyLocationAccess {
        accessRequests += 1
        access = answer
        return access
    }
    
    func coordinate() async -> CLLocationCoordinate2D? {
        coordinateRequests += 1
        guard !isSlow else {
            return await withCheckedContinuation { waiting = $0 }
        }
        return .init(latitude: 53.79964, longitude: -1.54912)
    }
    
    func release() {
        waiting?.resume(returning: nil)
        waiting = nil
    }
}
