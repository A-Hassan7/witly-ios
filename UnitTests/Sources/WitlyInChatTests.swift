//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import Testing

/// "Witly in this chat" and "Flirting": a switch per chat, kept in the user's account data.
@MainActor
@Suite(.serialized)
struct WitlyInChatTests {
    private let priya = "!priya:example.com"
    private let mum = "!mum:example.com"
    private let account = Account()
    
    // MARK: - Flirting belongs to one chat
    
    @Test
    func flirtingInOneChatChangesNoOther() async throws {
        account.saved = #"{"global": {"boldness": "high"}, "rooms": {"!mum:example.com": {"flirt": "off", "dryness": "low"}}}"#
        let store = makeStore()
        
        #expect(await store.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "on"))
        
        #expect(store.switchValues(inRoom: priya) == ["flirt": "on"])
        #expect(store.switchValues(inRoom: mum) == ["flirt": "off"])
        #expect(store.switchValues(inRoom: "!kofi:example.com").isEmpty)
        // Neither does it touch what is saved for them.
        let written = try #require(account.written.last)
        #expect(written["global"] as? [String: String] == ["boldness": "high"])
        #expect(written["rooms"] as? [String: [String: String]] == [mum: ["flirt": "off", "dryness": "low"], priya: ["flirt": "on"]])
    }
    
    @Test
    func onlyTheChatsOwnValueCounts() async throws {
        // From the panel of today, and from before Flirting was a switch.
        account.saved = #"{"global": {"flirt": "on"}, "rooms": {"!mum:example.com": {"flirt": "medium"}}}"#
        let store = makeStore()
        await store.load()
        let flirting = try #require(WitlyMadeUp.styleControls.first { $0.id == "flirt" })
        
        for chat in [priya, mum] {
            #expect(!store.isOn(flirting, inRoom: chat))
            #expect(store.switchValues(inRoom: chat).isEmpty)
        }
    }
    
    // MARK: - Saving
    
    @Test
    func whatCouldNotBeReadIsNotReplaced() async {
        account.saved = #"{"global": {}, "rooms": {"!mum:example.com": {"flirt": "on"}}}"#
        account.canRead = false
        let store = makeStore()
        
        #expect(await !store.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "on"))
        #expect(account.written.isEmpty)
        #expect(store.switchValues(inRoom: priya).isEmpty)
        
        // It is read again the next time.
        account.canRead = true
        #expect(await store.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "on"))
        #expect(store.switchValues(inRoom: mum) == ["flirt": "on"])
    }
    
    @Test
    func whatCannotBeUnderstoodIsNotReplaced() async {
        account.saved = #"{"global": {}, "rooms": ["a later shape"]}"#
        let store = makeStore()
        
        #expect(await !store.load())
        #expect(await !store.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "on"))
        #expect(account.written.isEmpty)
    }
    
    @Test
    func aSwitchThatCouldNotBeSavedGoesBack() async {
        account.canWrite = false
        let model = makeModel(makeStore())
        
        await model.set(flirting, isOn: true)
        
        #expect(model.saveFailed)
        #expect(!model.styleControls.isOn(flirting, inRoom: priya))
        
        // The alert stays, also when another switch then works.
        account.canWrite = true
        await model.set(flirting, isOn: true)
        #expect(model.saveFailed)
    }
    
    @Test
    func aSecondChangeKeepsTheFirstBeforeTheNextSync() async {
        // Account data returns what was there before until the next sync.
        account.syncsAtOnce = false
        let store = makeStore()
        
        async let first = store.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "on")
        async let second = store.setRoomOverride(roomID: mum, controlID: "flirt", optionID: "on")
        #expect(await [first, second] == [true, true])
        await store.load()
        
        #expect(store.switchValues(inRoom: priya) == ["flirt": "on"])
        #expect(store.switchValues(inRoom: mum) == ["flirt": "on"])
        #expect((account.written.last?["rooms"] as? [String: Any])?.count == 2)
    }
    
    @Test
    func aChangeOnAnotherDeviceIsTaken() async {
        let store = makeStore()
        await store.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "on")
        await store.load()
        
        account.saved = #"{"global": {}, "rooms": {"!priya:example.com": {"flirt": "off"}}}"#
        await store.load()
        
        #expect(store.switchValues(inRoom: priya) == ["flirt": "off"])
    }
    
    @Test
    func aChangeBackOnAnotherDeviceIsTaken() async {
        let store = makeStore()
        await store.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "off")
        let other = makeStore()
        await store.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "on")
        
        // The same values as before this device's last change, which it hasn't read again since.
        await other.setRoomOverride(roomID: priya, controlID: "flirt", optionID: "off")
        await store.load()
        
        #expect(store.switchValues(inRoom: priya) == ["flirt": "off"])
    }
    
    // MARK: - What the server lists
    
    @Test
    func onlySwitchesAreDrawn() async {
        InChatURLProtocol.catalog = WitlyMadeUp.catalogAnswer
        let model = makeModel(makeStore(showsFlirting: true))
        await model.load()
        #expect(model.styleControls.switches.map(\.name) == ["Flirting"])
        #expect(model.chatName == "Priya")
    }
    
    @Test(arguments: [#"{"prompts": []}"#, #"{"prompts": [{"feature": "suggestions/me_wittier", "is_default": true}]}"#])
    func anOlderServerHasNoSwitches(catalog: String) async {
        InChatURLProtocol.catalog = catalog
        let model = makeModel(makeStore(showsFlirting: true))
        await model.load()
        #expect(model.styleControls.switches.isEmpty)
    }
    
    @Test
    func withoutAnAnswerTheLastSwitchesStay() async {
        let model = makeModel(makeStore(showsFlirting: true))
        InChatURLProtocol.catalog = WitlyMadeUp.catalogAnswer
        await model.load()
        InChatURLProtocol.catalog = nil
        await model.load()
        #expect(model.styleControls.switches.count == 1)
    }
    
    // MARK: - Hidden by Developer options
    
    @Test
    func flirtingIsHiddenAtFirst() {
        #expect(!AppSettings.volatile().witlyFlirtingEnabled)
    }
    
    @Test
    func hidingFlirtingCountsAtOnceAndKeepsWhatIsSaved() async {
        account.saved = #"{"global": {}, "rooms": {"!priya:example.com": {"flirt": "on"}}}"#
        InChatURLProtocol.catalog = WitlyMadeUp.catalogAnswer
        let appSettings = AppSettings.volatile()
        let model = makeModel(makeStore(showsFlirting: appSettings.witlyFlirtingEnabledPublisher))
        await model.load()
        let store = model.styleControls
        #expect(store.switches.isEmpty)
        #expect(store.shown(WitlyMadeUp.styleControls).map(\.id) == ["boldness"], "The panel of today keeps the others")
        #expect(store.switchValues(inRoom: priya) == ["flirt": "on"], "It still goes with a request")
        
        appSettings.witlyFlirtingEnabled = true
        #expect(store.switches.map(\.name) == ["Flirting"])
        #expect(store.shown(WitlyMadeUp.styleControls) == WitlyMadeUp.styleControls)
        #expect(store.isOn(flirting, inRoom: priya))
        
        appSettings.witlyFlirtingEnabled = false
        #expect(store.switches.isEmpty)
        #expect(account.written.isEmpty)
    }
    
    // MARK: - Flirting without chats
    
    @Test
    func withoutAnAppFlirtingAsksToConnectOne() {
        #expect(emptyFlirting([:]).empty == .connectFirst)
        #expect(emptyFlirting([.whatsapp: .connected]).empty == .noChats(willArrive: true))
        #expect(emptyFlirting([.instagram: .connectedImportingHistory]).empty == .noChats(willArrive: true))
        #expect(emptyFlirting([.whatsapp: .interrupted]).empty == .noChats(willArrive: true))
        #expect(emptyFlirting([.whatsapp: .connected, .slack: .disconnected]).empty == stopped([.slack]))
        // As on Chats, before a setup that didn't finish.
        #expect(emptyFlirting([.whatsapp: .needsAttention, .instagram: .disconnected, .slack: .disconnected]).empty == stopped([.instagram, .slack]))
        #expect(emptyFlirting([.whatsapp: .connected, .slack: .needsAttention]).empty == .noChats(willArrive: true))
        #expect(emptyFlirting([.whatsapp: .needsAttention]).empty == .noChats(willArrive: false))
        // It isn't known whether there is one.
        #expect(emptyFlirting([.slack: .unknown]).empty == .noChats(willArrive: false))
        #expect(WitlyFlirtingModel(chats: { [] }, apps: .inert(), appsWithChats: Just([]).eraseToAnyPublisher()).empty == nil)
    }
    
    /// Its chats may be none that the page lists.
    @Test
    func anAppWithChatsAndNobodySignedInStopped() {
        #expect(emptyFlirting([.whatsapp: .readyToLink], appsWithChats: [.whatsapp]).empty == stopped([.whatsapp]))
        #expect(emptyFlirting([.whatsapp: .readyToLink]).empty == .connectFirst)
        // Removed in Witly.
        #expect(emptyFlirting([.whatsapp: .notConfigured], appsWithChats: [.whatsapp]).empty == .connectFirst)
    }
    
    @Test
    func reconnectOpensTheSignInOfTheOneAppThatStopped() {
        #expect(emptyFlirting([.whatsapp: .connected, .instagram: .disconnected]).empty?.step == .reconnect(.instagram))
        // Each has its own button in Connected apps.
        #expect(emptyFlirting([.instagram: .disconnected, .slack: .disconnected]).empty?.step == nil)
        #expect(emptyFlirting([:]).empty?.step == nil)
    }
    
    @Test(.timeLimit(.minutes(1)))
    func theFirstChatsShowAsTheyArrive() async {
        var chats: [WitlyKnowsChat] = []
        let model = WitlyFlirtingModel(chats: { chats }, apps: .inert(WitlyEmptyInboxView_Previews.state([:])),
                                       appsWithChats: Just([]).eraseToAnyPublisher(), interval: .milliseconds(5))
        #expect(model.empty == .connectFirst)
        
        async let waiting: Void = model.waitForChats()
        await Task.yield()
        chats = WitlyMadeUp.knownChats
        await waiting
        
        #expect(model.chats.count == WitlyMadeUp.knownChats.count)
        #expect(model.empty == nil)
    }
    
    /// Named as on Chats, see `WitlyAppsReportTests`.
    private func stopped(_ apps: [WitlyPlatform]) -> WitlyFlirtingModel.Empty? {
        WitlyStoppedApps(apps).map { .stopped($0) }
    }
    
    private func emptyFlirting(_ statuses: [WitlyPlatform: WitlyPlatformStatus], appsWithChats: Set<WitlyPlatformIdentity> = []) -> WitlyFlirtingModel {
        .init(chats: { [] }, apps: .inert(WitlyEmptyInboxView_Previews.state(statuses), report: .init(statuses: statuses)),
              appsWithChats: Just(appsWithChats).eraseToAnyPublisher())
    }
    
    // MARK: - The dot
    
    @Test
    func theDotGoesWhenWitlyIsTurnedOff() async {
        let assistant = WitlyMadeUp.assistant()
        let model = WitlyInChatModel(roomID: priya, assistant: assistant, apiClient: makeAPIClient())
        #expect(!model.showsNews)
        await model.load()
        #expect(model.showsNews)
        
        assistant.knows.loader.chatsOff.changed(priya, isOff: true)
        #expect(!model.showsNews)
    }
    
    // MARK: - A chat that is only for reading
    
    @Test("Without a message field the page doesn't offer reply ideas, also when that has to be found out first", arguments: [true, false])
    func hasField(canWrite: Bool) async {
        let assistant = WitlyMadeUp.assistant()
        #expect(WitlyInChatModel(roomID: priya, assistant: assistant, apiClient: makeAPIClient(), hasField: canWrite).hasField == canWrite)
        
        var asked = [String]()
        let model = WitlyInChatModel(roomID: priya, assistant: assistant, apiClient: makeAPIClient()) { roomID in
            asked.append(roomID)
            return canWrite
        }
        await model.load()
        #expect(model.hasField == canWrite)
        
        // It builds the whole chat, so once is enough.
        await model.load()
        #expect(asked == [priya])
    }
    
    // MARK: - Requests
    
    @Test(.timeLimit(.minutes(1)), arguments: [true, false])
    func theFirstRequestHasWhatIsSaved(sendsOnlySwitches: Bool) async throws {
        account.saved = #"{"global": {"boldness": "high"}, "rooms": {"!priya:example.com": {"flirt": "on"}}}"#
        InChatURLProtocol.requested.withLock { $0 = nil }
        // Nothing has opened a panel or a page.
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: priya, timelineController: TimelineControllerMock(.init()), apiClient: makeAPIClient(),
                                                      styleControlsStore: makeStore(), sendsOnlySwitches: sendsOnlySwitches)
        
        viewModel.generate(isAutomatic: true)
        while InChatURLProtocol.requested.withLock({ $0 }) == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        
        let sent = InChatURLProtocol.requested.withLock { $0 }
        #expect(sent == (sendsOnlySwitches ? ["flirt": "on"] : ["flirt": "on", "boldness": "high"]))
    }
    
    @Test(.timeLimit(.minutes(1)), arguments: [true, false])
    func aRoundDoesNotDependOnWhatIsSaved(neverAnswers: Bool) async throws {
        account.canRead = false
        account.neverAnswers = neverAnswers
        InChatURLProtocol.requested.withLock { $0 = nil }
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: priya, timelineController: TimelineControllerMock(.init()), apiClient: makeAPIClient(),
                                                      styleControlsStore: makeStore(), sendsOnlySwitches: true)
        
        viewModel.generate(isAutomatic: true)
        while InChatURLProtocol.requested.withLock({ $0 }) == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        
        // The server then uses its defaults, and that of Flirting is off.
        #expect(InChatURLProtocol.requested.withLock { $0 } == [:])
    }
    
    @Test
    func nothingIsAskedForOnceWitlyIsOff() async throws {
        InChatURLProtocol.requested.withLock { $0 = nil }
        let assistant = WitlyMadeUp.assistant()
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: priya, timelineController: TimelineControllerMock(.init()), apiClient: makeAPIClient(),
                                                      styleControlsStore: makeStore(), assistant: assistant, sendsOnlySwitches: true)
        
        // It is switched off while the style is being read.
        viewModel.generate()
        assistant.knows.loader.chatsOff.changed(priya, isOff: true)
        try await Task.sleep(for: .milliseconds(300))
        
        #expect(InChatURLProtocol.requested.withLock { $0 } == nil)
        #expect(viewModel.state.phase == .idle)
    }
    
    // MARK: - ⋯ and the switch
    
    @Test
    func nobodyAsksAboutAChatThatWitlyDoesNotRead() {
        #expect(WitlyChatMenuItem.items(isOff: false) == [.info, .witly, .media, .ask])
        #expect(WitlyChatMenuItem.items(isOff: true) == [.info, .witly, .media])
    }
    
    @Test
    func thePageReplacesTheSettingsOfThePanel() {
        #expect(WitlyPanelTab.shown(withInChatPage: true) == [.suggestions, .askWitly])
        #expect(WitlyPanelTab.shown(withInChatPage: false) == [.suggestions, .askWitly, .settings])
    }
    
    @Test
    func thePageIsOff() {
        #expect(!WitlyRedesign.showsWitlyInChat)
    }
    
    // MARK: - What Witly knows
    
    @Test("A second quick tap on What Witly knows or Why these replies opens nothing more, also while the lock is open")
    func knowsTappedTwice() {
        let assistant = WitlyAssistant.inert()
        let stack = NavigationStackCoordinator()
        stack.setRootCoordinator(PlaceholderScreenCoordinator(hideBrandChrome: true))
        let flow = WitlyInChatFlowCoordinator(navigationStackCoordinator: stack, assistant: assistant, mediaProvider: nil, apiClient: makeAPIClient()) { _ in }
        assistant.knows.lock.open()
        #expect(stack.stackCoordinators.isEmpty)
        
        flow.openKnows(.card(.chat(roomID: priya)))
        flow.openKnows(.card(.chat(roomID: priya)))
        flow.openKnows(.trace(.replies(roomID: priya)))
        #expect(stack.stackCoordinators.count == 1)
        
        stack.pop(animated: false)
        #expect(stack.stackCoordinators.isEmpty)
        flow.openKnows(.trace(.replies(roomID: priya)))
        #expect(stack.stackCoordinators.count == 1, "It opens again once the page is gone")
    }
    
    // MARK: - Private
    
    private var flirting: WitlyStyleControl {
        .init(id: "flirt", name: "Flirting", description: "", defaultOption: "off", options: [.init(id: "off", label: "Off"), .init(id: "on", label: "On")])
    }
    
    private func makeStore(showsFlirting: Bool) -> WitlyStyleControlsStore {
        makeStore(showsFlirting: Just(showsFlirting).eraseToAnyPublisher())
    }
    
    private func makeStore(showsFlirting: AnyPublisher<Bool, Never> = Just(false).eraseToAnyPublisher()) -> WitlyStyleControlsStore {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.witlyAccountDataEventEventTypeClosure = { [account] _ in await account.read() }
        clientProxy.setWitlyAccountDataEventEventTypeContentClosure = { [account] _, content in account.write(content) }
        return WitlyStyleControlsStore(clientProxy: clientProxy, showsFlirting: showsFlirting)
    }
    
    private func makeModel(_ store: WitlyStyleControlsStore) -> WitlyInChatModel {
        let knows = WitlyKnows.preview(directory: .init(chats: WitlyMadeUp.knownChats))
        return WitlyInChatModel(roomID: priya, assistant: .inert(knows: knows, styleControls: store), apiClient: makeAPIClient())
    }
    
    private func makeAPIClient() -> AGChatAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [InChatURLProtocol.self]
        return AGChatAPIClient(session: WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn()),
                               urlSession: URLSession(configuration: configuration))
    }
}

/// The user's account data.
@MainActor
private final class Account {
    var saved: String?
    var canRead = true
    var neverAnswers = false
    var canWrite = true
    var syncsAtOnce = true
    var written: [[String: Any]] = []
    
    func read() async -> Result<String?, ClientProxyError> {
        while neverAnswers {
            try? await Task.sleep(for: .seconds(3600))
        }
        return canRead ? .success(saved) : .failure(.sdkError(CancellationError()))
    }
    
    func write(_ content: String) -> Result<Void, ClientProxyError> {
        guard canWrite else { return .failure(.sdkError(CancellationError())) }
        written.append((try? JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any]) ?? [:])
        if syncsAtOnce {
            saved = content
        }
        return .success(())
    }
}

/// Has a catalog, and keeps the style that suggestions are asked for in. Nothing else works.
private final nonisolated class InChatURLProtocol: URLProtocol {
    private static let state = OSAllocatedUnfairLock<String?>(initialState: nil)
    static let requested = OSAllocatedUnfairLock<[String: String]?>(initialState: nil)
    
    static var catalog: String? {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let catalog = url.path() == "/ai/catalog" ? Self.catalog : nil
        if url.path() == "/suggestions" {
            let sent = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            let style = sent?["style_controls"] as? [String: String] ?? [:]
            Self.requested.withLock { $0 = style }
        }
        guard let response = HTTPURLResponse(url: url, statusCode: catalog == nil ? 500 : 200, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((catalog ?? "{}").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
    
    /// A request in a protocol has its body as a stream.
    private var body: Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(buffer, count: count)
        }
        return data
    }
}
