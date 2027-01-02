//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import os
import SwiftUI
import Testing

/// "Show when I read and type", with a stand-in server.
@Suite(.timeLimit(.minutes(1)))
struct WitlyReadMarksTests {
    private static let on = WitlyReadMarks(reads: true, typing: true, waiting: [])
    private static let off = WitlyReadMarks(reads: false, typing: false, waiting: [])
    private static let onText = "People can see when you’ve read their messages and when you’re typing, if their app shows it. "
        + "This goes for all your chat apps and devices."
    private static let offText = "From now on, people don’t see when you’ve read their messages or when you’re typing. "
        + "This goes for all your chat apps and devices."
    
    private let whatsapp = WitlyBoardModel.Apps.known([.whatsapp: .connected, .instagram: .notConfigured, .slack: .notConfigured])
    private let all = WitlyBoardModel.Apps.known([.whatsapp: .connected, .instagram: .connected, .slack: .connected])
    
    private let pages = OpenPages()
    
    // MARK: - The switch
    
    @Test("On, and nothing is claimed before the server has answered")
    func on() async {
        let model = makeModel(.init(gets: [.success(Self.on)]))
        #expect(model.isOn == nil)
        #expect(!model.canChange)
        #expect(model.line(for: all) == nil)
        
        await open(model)
        #expect(model.isOn == true)
        #expect(model.canChange)
        #expect(model.line(for: all)?.text == Self.onText, "Nothing about Instagram, as it was never off")
    }
    
    @Test("It moves at once, and says that it is off only once the server has answered")
    func switchOff() async throws {
        let server = FakeServer(gets: [.success(Self.on)], puts: [.success(Self.off)])
        let model = makeModel(server)
        await open(model)
        server.isHolding = true
        
        model.set(false)
        #expect(model.isOn == false)
        #expect(model.line(for: all) == nil)
        
        server.isHolding = false
        try await waitUntil { model.line(for: all) != nil }
        #expect(model.isOn == false)
        #expect(model.line(for: whatsapp)?.text == Self.offText)
        #expect(model.line(for: all)?.text == Self.offText + " Chats you read here stay unread in the Instagram app.")
        #expect(server.sent == [false])
    }
    
    @Test("Once it has been off, on says what Instagram may show, also after a new start of the app")
    func switchOnAgain() async throws {
        let defaults = try makeDefaults()
        let model = makeModel(.init(gets: [.success(Self.off)], puts: [.success(Self.on)]), defaults: defaults)
        await open(model)
        model.set(true)
        try await waitUntil { model.line(for: all) != nil }
        
        let text = Self.onText + " On Instagram, this can include older messages you read while it was off."
        #expect(model.line(for: all)?.text == text)
        #expect(model.line(for: whatsapp)?.text == Self.onText)
        
        let restarted = makeModel(.init(gets: [.success(Self.on)]), defaults: defaults)
        await open(restarted)
        #expect(restarted.line(for: all)?.text == text)
    }
    
    @Test("It is off only when neither is told", arguments: [(true, false), (false, true)])
    func different(reads: Bool, typing: Bool) async {
        let model = makeModel(.init(gets: [.success(.init(reads: reads, typing: typing, waiting: []))]))
        await askOnce(model)
        #expect(model.isOn == true)
    }
    
    @Test("A change of mind while the first choice is on its way is sent after it")
    func changeOfMind() async throws {
        let server = FakeServer(gets: [.success(Self.on)], puts: [.success(Self.off), .success(Self.on)])
        let model = makeModel(server)
        await open(model)
        server.isHolding = true
        model.set(false)
        try await waitUntil { server.sent == [false] }
        
        model.set(true)
        server.isHolding = false
        try await waitUntil { model.line(for: whatsapp) != nil }
        #expect(server.sent == [false, true])
        #expect(model.isOn == true)
        #expect(!model.hasFailed)
    }
    
    @Test("An answer from before the change doesn't turn the switch back")
    func lateAnswer() async throws {
        let server = FakeServer(gets: [.success(Self.on), .success(Self.on), .success(Self.off)], puts: [.success(Self.off)])
        let model = makeModel(server, interval: .milliseconds(5))
        server.holdsGetsAfterFirst = true
        await open(model)
        try await waitUntil { server.askCount == 2 }
        
        model.set(false)
        try await waitUntil { model.line(for: whatsapp) != nil }
        var wasTurnedBack = false
        server.isHoldingGets = false
        try await waitUntil {
            wasTurnedBack = wasTurnedBack || model.isOn == true
            return server.answerCount > 2
        }
        #expect(!wasTurnedBack)
        #expect(model.isOn == false)
    }
    
    // MARK: - Still switching
    
    @Test("The apps that don't follow yet are named, in the usual order")
    func waiting() async {
        func text(_ isOn: Bool, _ apps: [String]) async -> String? {
            let model = makeModel(.init(gets: [.success(.init(reads: isOn, typing: isOn, waiting: apps))]))
            await open(model)
            return model.line(for: all)?.text
        }
        let end = ". This can take 5 minutes, and until then people may still see it."
        #expect(await text(false, ["whatsapp"]) == "Still switching off in WhatsApp" + end)
        #expect(await text(false, ["instagram", "whatsapp"]) == "Still switching off in WhatsApp and Instagram" + end)
        #expect(await text(false, ["instagram", "slack", "whatsapp"]) == "Still switching off in WhatsApp, Instagram and Slack" + end)
    }
    
    @Test("A change without an answer says after a while that it is on its way, until the real line comes", arguments: [true, false])
    func slowAnswer(isOn: Bool) async throws {
        let server = FakeServer(gets: [.success(isOn ? Self.off : Self.on)], puts: [.success(isOn ? Self.on : Self.off)])
        let model = makeModel(server, patience: .milliseconds(200))
        await open(model)
        server.isHolding = true
        
        let start = ContinuousClock.now
        model.set(isOn)
        #expect(model.line(for: whatsapp) == nil)
        try await waitUntil { model.line(for: whatsapp) != nil }
        #expect(ContinuousClock.now - start >= .milliseconds(200))
        #expect(model.line(for: whatsapp)?.text == (isOn ? "Switching on…" : "Switching off…"))
        
        server.isHolding = false
        try await waitUntil { model.line(for: whatsapp) != .sending(on: isOn) }
        #expect(model.line(for: whatsapp)?.text == (isOn ? Self.onText : Self.offText))
    }
    
    @Test("On, an app that doesn't answer is named only after the switch was used, until it has followed")
    func silentWhileOn() async throws {
        let silent = WitlyReadMarks(reads: true, typing: true, waiting: ["whatsapp"])
        let untouched = makeModel(.init(gets: [.success(silent)]))
        await open(untouched)
        #expect(untouched.line(for: whatsapp)?.text == Self.onText)
        
        let server = FakeServer(gets: [.success(Self.off), .success(Self.on), .success(silent)], puts: [.success(silent)])
        let model = makeModel(server)
        await open(model)
        model.set(true)
        try await waitUntil { model.line(for: whatsapp) != nil }
        #expect(model.line(for: whatsapp)?.text == "Still switching on in WhatsApp.")
        
        await open(model)
        #expect(model.line(for: whatsapp) == .on(withInstagram: false))
        await open(model)
        #expect(server.askCount == 3)
        #expect(model.line(for: whatsapp) == .on(withInstagram: false), "It had followed, and now only doesn't answer")
    }
    
    @Test("Off, an app that had followed and doesn't answer for a moment changes nothing, also after a new start of the app")
    func silentWhileOff() async throws {
        let defaults = try makeDefaults()
        try await confirmOff(defaults)
        #expect(await silentLine(bridgeID: "first", defaults) == .off(withInstagram: false))
    }
    
    @Test("Off, an app that is connected anew has to follow first, and so has one that may be another")
    func connectedAnew() async throws {
        let defaults = try makeDefaults()
        let switching = WitlyReadMarksModel.Line.switching(on: false, [.whatsapp])
        #expect(await silentLine(bridgeID: "first", defaults) == switching, "It never followed")
        
        try await confirmOff(defaults)
        #expect(await silentLine(bridgeID: "second", defaults) == switching, "Removed and connected again")
        #expect(await silentLine(bridgeID: nil, defaults) == switching, "The server doesn't say which one it is")
        
        try await confirmOff(defaults)
        WitlyRecentConnections(defaults: defaults).record(.whatsapp)
        #expect(await silentLine(bridgeID: "first", defaults) == switching, "Signed in to again")
        
        try await confirmOff(defaults)
        makeModel(.init(gets: [.success(Self.off)]), defaults: defaults).takeApps(.known([.whatsapp: .disconnected]), bridgeIDs: [.whatsapp: "first"])
        #expect(await silentLine(bridgeID: "first", defaults) == switching, "It had stopped")
        
        try await confirmOff(defaults)
        await askOnce(makeModel(.init(gets: [.success(Self.on)]), defaults: defaults))
        #expect(await silentLine(bridgeID: "first", defaults) == switching, "It was on meanwhile")
    }
    
    @Test("An answer from before an app was connected doesn't say that the app has followed")
    func oldAnswer() async {
        let silent = WitlyReadMarks(reads: false, typing: false, waiting: ["whatsapp"])
        let model = makeModel(.init(gets: [.success(Self.off), .success(silent)]))
        await askOnce(model)
        model.takeApps(whatsapp, bridgeIDs: [.whatsapp: "first"])
        await open(model)
        #expect(model.line(for: whatsapp) == .switching(on: false, [.whatsapp]), "Connected while the page was closed")
        
        let other = makeModel(.init(gets: [.success(Self.off), .success(silent)]))
        other.takeApps(whatsapp, bridgeIDs: [.whatsapp: "first"])
        await open(other)
        other.takeApps(whatsapp, bridgeIDs: [.whatsapp: "second"])
        await open(other)
        #expect(other.line(for: whatsapp) == .switching(on: false, [.whatsapp]), "Connected anew while it was open")
    }
    
    @Test("It doesn't matter whether the apps or the answer come first")
    func appsAfterAnswer() async {
        let model = makeModel(.init(gets: [.success(Self.off), .success(.init(reads: false, typing: false, waiting: ["whatsapp"]))]))
        await open(model)
        model.takeApps(whatsapp, bridgeIDs: [.whatsapp: "first"])
        await open(model)
        #expect(model.line(for: whatsapp) == .off(withInstagram: false))
    }
    
    @Test("The ID of an app's bridge comes from the list of apps, if there is just one")
    func bridgeIDs() throws {
        func row(_ service: String, _ id: String) -> String {
            #"{"service": "\#(service)", \#(id) "deploy_status": "READY", "registration_status": "REGISTERED", "login_status": "CONNECTED", "remote_state": "CONNECTED"}"#
        }
        let rows = [row("whatsapp", #""bridge_id": "first","#), row("instagram", ""), row("slack", #""bridge_id": "a","#), row("slack", #""bridge_id": "b","#)]
        let list = try JSONDecoder().decode(WitlyBridgeList.self, from: Data("[\(rows.joined(separator: ","))]".utf8))
        #expect(list.bridgeIDs() == [.whatsapp: "first"])
    }
    
    @Test("Nothing is claimed while an app waits that this version doesn't know")
    func unknownApp() async throws {
        let server = FakeServer(gets: [.success(.init(reads: false, typing: false, waiting: ["invented"]))])
        let model = makeModel(server, interval: .milliseconds(5))
        let page = Task { await model.keepCurrent() }
        // It asks again only once it has taken the first answer.
        try await waitUntil { server.askCount > 1 }
        #expect(model.isOn == false)
        #expect(model.line(for: all) == nil)
        page.cancel()
        await page.value
    }
    
    @Test("A stopped app is never named")
    func stoppedApp() async {
        let model = makeModel(.init(gets: [.success(.init(reads: false, typing: false, waiting: ["instagram"]))]))
        await open(model)
        #expect(model.line(for: .known([.whatsapp: .connected, .instagram: .disconnected]))?.text == Self.offText)
    }
    
    // MARK: - Again and again
    
    @Test("It asks again whatever the last answer was, and for the apps too, as another phone can switch it on")
    func asksAgain() async throws {
        let waiting = WitlyReadMarks(reads: false, typing: false, waiting: ["whatsapp"])
        let server = FakeServer(gets: [.success(waiting), .success(Self.off), .success(Self.off), .success(Self.on)])
        let model = makeModel(server, interval: .milliseconds(5))
        var appsCount = 0
        pages.tasks.append(Task { await model.keepCurrent { appsCount += 1 } })
        try await waitUntil { model.line(for: whatsapp) == .on(withInstagram: false) }
        #expect(server.askCount >= 4)
        #expect(model.isOn == true)
        
        let count = server.askCount
        try await waitUntil { server.askCount > count + 1 && appsCount > 3 }
        await pages.close()
        let end = server.askCount
        try await Task.sleep(for: .milliseconds(50))
        #expect(server.askCount == end, "Nothing once the page is closed")
    }
    
    @Test("When the app comes to the front it asks at once, and nothing in the background")
    func comesToFront() async throws {
        let center = NotificationCenter()
        let server = FakeServer(gets: [.success(Self.off), .success(Self.on)])
        let model = makeModel(server, interval: .milliseconds(300), notificationCenter: center)
        var appsCount = 0
        pages.tasks.append(Task { await model.keepCurrent { appsCount += 1 } })
        try await waitUntil { model.line(for: whatsapp) == .off(withInstagram: false) && appsCount == 1 }
        
        center.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        try await waitUntil { model.line(for: whatsapp) == nil }
        try await Task.sleep(for: .milliseconds(500))
        #expect(server.askCount == 1)
        
        server.isHoldingGets = true
        let start = ContinuousClock.now
        center.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        try await waitUntil { server.askCount == 2 && appsCount == 2 }
        #expect(ContinuousClock.now - start < .milliseconds(300), "It doesn't wait for the next turn")
        #expect(model.line(for: whatsapp) == nil, "The answer from before says nothing about now")
        server.isHoldingGets = false
        try await waitUntil { model.line(for: whatsapp) == .on(withInstagram: false) }
    }
    
    @Test("Opened again, the page says nothing before the new answer, also if that never comes")
    func openedAgain() async throws {
        let server = FakeServer(gets: [.success(Self.off), .failure(URLError(.timedOut))])
        let model = makeModel(server)
        await askOnce(model)
        #expect(model.line(for: whatsapp) == nil)
        
        server.isHoldingGets = true
        pages.tasks.append(Task { await model.keepCurrent() })
        try await waitUntil { server.askCount == 2 }
        #expect(model.isOn == false)
        #expect(model.line(for: whatsapp) == nil)
        server.isHoldingGets = false
        try await waitUntil { model.line(for: whatsapp) != nil }
        #expect(model.line(for: whatsapp) == .offline)
    }
    
    @Test("\"Nothing has changed\" goes once a later answer differs")
    func changedAfterFailure() async throws {
        let server = FakeServer(gets: [.success(Self.on)], puts: [.failure(AGChatAPIError(status: 500, detail: ""))])
        let model = makeModel(server, interval: .milliseconds(5))
        await open(model)
        model.set(false)
        try await waitUntil { model.line(for: whatsapp) == .failed }
        let count = server.answerCount
        try await waitUntil { server.answerCount > count + 2 }
        #expect(model.line(for: whatsapp) == .failed, "The same answer changes nothing")
        
        server.answer(with: Self.off)
        try await waitUntil { model.line(for: whatsapp) != .failed }
        #expect(model.line(for: whatsapp) == .off(withInstagram: false))
    }
    
    // MARK: - Without an answer
    
    @Test("Without a connection the last known state stays, can't be changed, and comes back by itself")
    func noConnection() async throws {
        let defaults = try makeDefaults()
        await open(makeModel(.init(gets: [.success(Self.off)]), defaults: defaults))
        
        let server = FakeServer(gets: [.failure(URLError(.notConnectedToInternet)), .success(Self.off)], puts: [.success(Self.on)])
        server.isHoldingGets = true
        let model = makeModel(server, defaults: defaults, interval: .milliseconds(5))
        #expect(model.isOn == false)
        let page = Task { await model.keepCurrent() }
        try await waitUntil { server.askCount == 1 }
        #expect(model.line(for: all) == nil)
        server.isHoldingGets = false
        try await waitUntil { model.line(for: all) == .off(withInstagram: true) }
        page.cancel()
        await page.value
        
        let offline = makeModel(.init(gets: [.failure(URLError(.notConnectedToInternet))]), defaults: defaults)
        await open(offline)
        #expect(offline.isOn == false)
        #expect(!offline.canChange)
        #expect(offline.line(for: all)?.text == "You can change this once Witly is connected.")
        offline.set(true)
        #expect(offline.isOn == false)
    }
    
    @Test("Without a connection and never known, there is no state to show")
    func neverKnown() async {
        let model = makeModel(.init(gets: [.failure(URLError(.notConnectedToInternet))]))
        await open(model)
        #expect(model.isOn == nil)
        #expect(model.line(for: .unavailable) == .offline)
        #expect(model.isShown(for: .unavailable, hasNoApps: false))
    }
    
    @Test("A change that failed goes back, and can be tried again")
    func failure() async throws {
        let server = FakeServer(gets: [.success(Self.on)], puts: [.failure(AGChatAPIError(status: 500, detail: "")), .success(Self.off)])
        let model = makeModel(server)
        await open(model)
        model.set(false)
        try await waitUntil { model.line(for: all) != nil }
        #expect(model.isOn == true)
        #expect(model.canChange)
        #expect(model.line(for: all)?.text == "That didn’t work. Nothing has changed. Try again.")
        
        model.set(false)
        try await waitUntil { model.line(for: whatsapp) == .off(withInstagram: false) }
        #expect(model.isOn == false)
    }
    
    @Test("A change whose answer was lost, but that was saved, hasn't failed")
    func lostAnswer() async throws {
        let server = FakeServer(gets: [.success(Self.on), .success(Self.off)], puts: [.failure(URLError(.timedOut))])
        let model = makeModel(server)
        await open(model)
        model.set(false)
        try await waitUntil { model.line(for: whatsapp) != nil }
        #expect(model.isOn == false)
        #expect(model.line(for: whatsapp) == .off(withInstagram: false))
    }
    
    @Test("A change without any answer doesn't say that nothing has changed")
    func unknownOutcome() async throws {
        let offline = URLError(.notConnectedToInternet)
        let model = makeModel(.init(gets: [.success(Self.on), .failure(offline)], puts: [.failure(offline)]))
        await open(model)
        model.set(false)
        try await waitUntil { model.isUnreachable }
        #expect(model.isOn == true)
        #expect(model.line(for: all) == .offline)
    }
    
    // MARK: - Where it shows
    
    @Test("It isn't there without an app, before the apps are known, or with a server that doesn't have it")
    func shown() async {
        let model = makeModel(.init(gets: [.success(Self.on)]))
        await askOnce(model)
        #expect(model.isShown(for: whatsapp, hasNoApps: false))
        #expect(model.isShown(for: .known([.slack: .connected]), hasNoApps: false))
        #expect(!model.isShown(for: .known([.slack: .notConfigured]), hasNoApps: true))
        #expect(!model.isShown(for: .checking, hasNoApps: false))
        
        let old = makeModel(.init(gets: [.failure(AGChatAPIError(status: 404, detail: "Not Found"))]))
        await askOnce(old)
        #expect(!old.isShown(for: whatsapp, hasNoApps: false))
        #expect(!old.isUnreachable)
    }
    
    // MARK: - The request
    
    @Test("It asks and tells with the sign-in of Witly, and always sends both")
    func request() async throws {
        ReadMarksURLProtocol.requests.withLock { $0 = [] }
        let client = makeClient()
        #expect(try await client.readMarks() == .init(reads: false, typing: false, waiting: ["instagram"]))
        #expect(try await client.setReadMarks(false).isOn == false)
        #expect(try await client.setReadMarks(true).isOn == false, "What the server says counts")
        
        let requests = ReadMarksURLProtocol.requests.withLock { $0 }
        #expect(requests.map(\.name) == ["GET /account/read-marks", "PUT /account/read-marks", "PUT /account/read-marks"])
        #expect(requests.map(\.body) == [[:], ["reads": false, "typing": false], ["reads": true, "typing": true]])
        #expect(requests.allSatisfy { $0.authorization?.hasPrefix("Bearer ") == true })
    }
    
    // MARK: - Helpers
    
    private func makeModel(_ server: FakeServer, defaults: UserDefaults? = nil, interval: Duration = .seconds(60), patience: Duration = .seconds(60),
                           notificationCenter: NotificationCenter = .init()) -> WitlyReadMarksModel {
        .init(userID: "@sam:example.com", service: server, defaults: defaults, interval: interval, patience: patience,
              notificationCenter: notificationCenter)
    }
    
    /// Opens the page while it is off and WhatsApp follows.
    private func confirmOff(_ defaults: UserDefaults) async throws {
        let model = makeModel(.init(gets: [.success(Self.off)]), defaults: defaults)
        model.takeApps(whatsapp, bridgeIDs: [.whatsapp: "first"])
        await open(model)
        #expect(model.line(for: whatsapp) == .off(withInstagram: false))
    }
    
    /// What the page says after a new start of the app while it is off and WhatsApp doesn't answer.
    private func silentLine(bridgeID: String?, _ defaults: UserDefaults) async -> WitlyReadMarksModel.Line? {
        let model = makeModel(.init(gets: [.success(.init(reads: false, typing: false, waiting: ["whatsapp"]))]), defaults: defaults)
        model.takeApps(whatsapp, bridgeIDs: bridgeID.map { [.whatsapp: $0] } ?? [:])
        await open(model)
        return model.line(for: whatsapp)
    }
    
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "witly.tests.\(UUID().uuidString)"))
    }
    
    private func makeClient() -> AGChatAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReadMarksURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(urlSession: urlSession, baseURL: "https://supabase.example.com", apiKey: "k"),
                                   persistence: WitlyMemorySessionPersistence(identifier: "witly.tests.\(UUID().uuidString)", initial: WitlyMadeUp.account))
        return AGChatAPIClient(session: session, urlSession: urlSession)
    }
    
    /// As when the page opens, and closes after the first answer.
    private func askOnce(_ model: WitlyReadMarksModel) async {
        await open(model)
        await pages.close()
    }
    
    /// Until the test ends, or opens another. Waits for the first answer.
    private func open(_ model: WitlyReadMarksModel) async {
        await pages.close()
        pages.tasks.append(Task { await model.keepCurrent() })
        try? await waitUntil { model.isUnreachable || model.isMissing || model.line(for: .unavailable) != nil }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(10)
        while !condition() {
            try #require(ContinuousClock.now < end, "It never came")
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}

/// Closes its pages when the test ends.
private final class OpenPages {
    var tasks: [Task<Void, Never>] = []
    
    deinit {
        tasks.forEach { $0.cancel() }
    }
    
    func close() async {
        for task in tasks {
            task.cancel()
            await task.value
        }
        tasks = []
    }
}

/// Answers in this order, and then with the last one again.
private final nonisolated class FakeServer: WitlyReadMarksService {
    private struct State {
        var gets: [Result<WitlyReadMarks, any Error>]
        var puts: [Result<WitlyReadMarks, any Error>]
        var sent: [Bool] = []
        var askCount = 0
        var answerCount = 0
        var isHolding = false
        var isHoldingGets = false
        var holdsGetsAfterFirst = false
    }
    
    private let state: OSAllocatedUnfairLock<State>
    
    var sent: [Bool] {
        state.withLock { $0.sent }
    }
    
    var askCount: Int {
        state.withLock { $0.askCount }
    }
    
    /// How many questions were answered.
    var answerCount: Int {
        state.withLock { $0.answerCount }
    }
    
    /// Keeps the answers to a change back.
    var isHolding: Bool {
        get { state.withLock { $0.isHolding } }
        set { state.withLock { $0.isHolding = newValue } }
    }
    
    var isHoldingGets: Bool {
        get { state.withLock { $0.isHoldingGets } }
        set { state.withLock { $0.isHoldingGets = newValue } }
    }
    
    /// Keeps the answers back from the second question on.
    var holdsGetsAfterFirst: Bool {
        get { state.withLock { $0.holdsGetsAfterFirst } }
        set { state.withLock { $0.holdsGetsAfterFirst = newValue } }
    }
    
    init(gets: [Result<WitlyReadMarks, any Error>], puts: [Result<WitlyReadMarks, any Error>] = []) {
        state = .init(initialState: .init(gets: gets, puts: puts))
    }
    
    func answer(with marks: WitlyReadMarks) {
        state.withLock { $0.gets = [.success(marks)] }
    }
    
    func readMarks() async throws -> WitlyReadMarks {
        state.withLock { state in
            state.askCount += 1
            if state.holdsGetsAfterFirst, state.askCount == 2 {
                state.isHoldingGets = true
            }
        }
        while isHoldingGets {
            try await Task.sleep(for: .milliseconds(1))
        }
        return try state.withLock { state in
            state.answerCount += 1
            return state.gets.count > 1 ? state.gets.removeFirst() : state.gets[0]
        }.get()
    }
    
    func setReadMarks(_ isOn: Bool) async throws -> WitlyReadMarks {
        state.withLock { $0.sent.append(isOn) }
        while isHolding {
            try await Task.sleep(for: .milliseconds(1))
        }
        return try state.withLock { $0.puts.count > 1 ? $0.puts.removeFirst() : $0.puts[0] }.get()
    }
}

/// Keeps what was asked. It always says that both are off and Instagram doesn't follow yet.
private final nonisolated class ReadMarksURLProtocol: URLProtocol {
    struct Request {
        let name: String
        let authorization: String?
        let body: [String: Bool]
    }
    
    static let requests = OSAllocatedUnfairLock<[Request]>(initialState: [])
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else { return }
        let asked = Request(name: "\(request.httpMethod ?? "") \(url.path())", authorization: request.value(forHTTPHeaderField: "Authorization"),
                            body: (try? JSONDecoder().decode([String: Bool].self, from: Self.body(of: request))) ?? [:])
        Self.requests.withLock { $0.append(asked) }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"reads": false, "typing": false, "waiting": ["instagram"]}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
    
    /// A request's body reaches a `URLProtocol` as a stream.
    private static func body(of request: URLRequest) -> Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 1024)
        let count = stream.read(&buffer, maxLength: buffer.count)
        return Data(buffer.prefix(max(0, count)))
    }
}
#endif
