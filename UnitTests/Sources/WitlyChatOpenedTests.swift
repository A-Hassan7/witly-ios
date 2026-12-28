//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import Testing

/// `POST /context/opened`. Every request goes to a stubbed `URLProtocol` and every id is made up.
@Suite(.serialized)
@MainActor
struct WitlyChatOpenedTests {
    init() {
        OpenedURLProtocol.reset(status: 204)
    }
    
    @Test
    func sendsOnlyTheRoomID() async throws {
        await assistant().chatOpened(roomID: "!abc:example.com").value
        
        let requests = OpenedURLProtocol.requests
        #expect(requests.count == 1)
        #expect(requests.first?.method == "POST")
        #expect(requests.first?.path == "/context/opened")
        #expect(requests.first?.query == nil)
        let body = try JSONSerialization.jsonObject(with: #require(requests.first?.body)) as? [String: String]
        #expect(body == ["room_id": "!abc:example.com"])
    }
    
    @Test
    func openingAgainSendsOneMore() async {
        let assistant = assistant()
        await assistant.chatOpened(roomID: "!abc:example.com").value
        await assistant.chatOpened(roomID: "!abc:example.com").value
        
        #expect(OpenedURLProtocol.requests.count == 2)
    }
    
    @Test(arguments: [401, 422, 500])
    func aFailureIsNotRetried(status: Int) async {
        OpenedURLProtocol.reset(status: status)
        
        await assistant().chatOpened(roomID: "!abc:example.com").value
        
        #expect(OpenedURLProtocol.requests.count == 1)
    }
    
    @Test
    func nothingIsSentWhenSignedOut() async {
        await assistant(isSignedIn: false).chatOpened(roomID: "!abc:example.com").value
        
        #expect(OpenedURLProtocol.requests.isEmpty)
    }
    
    @Test
    func theAppReportsEachOpeningOfAChatOnce() async throws {
        let opened = OSAllocatedUnfairLock<[String]>(initialState: [])
        let inert = WitlyAssistant.inert()
        let assistant = WitlyAssistant(askService: WitlyAskService(apiClient: apiClient(isSignedIn: false)),
                                       creationService: WitlyCreationService(apiClient: apiClient(isSignedIn: false)),
                                       historyService: WitlyAskHistoryService(apiClient: apiClient(isSignedIn: false)),
                                       loadCredits: { throw CancellationError() },
                                       sources: inert.sources,
                                       reportChatOpened: { roomID in opened.withLock { $0.append(roomID) } })
        let navigationStackCoordinator = NavigationStackCoordinator()
        let flowCoordinator = makeRoomFlowCoordinator(assistant: assistant, navigationStackCoordinator: navigationStackCoordinator)
        
        flowCoordinator.handleAppRoute(.room(roomID: "1", via: []), animated: false)
        try await deferFulfillment(navigationStackCoordinator.observe(\.rootCoordinatorID)) { $0 != nil }.fulfill()
        try await Task.sleep(for: .milliseconds(100))
        #expect(opened.withLock { $0.count } == 1)
        
        // The chat is already on the screen, so this isn't another opening.
        flowCoordinator.handleAppRoute(.room(roomID: "1", via: []), animated: false)
        try await Task.sleep(for: .milliseconds(500))
        #expect(opened.withLock { $0.count } == 1)
    }
    
    // MARK: - Helpers
    
    private func apiClient(isSignedIn: Bool) -> AGChatAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OpenedURLProtocol.self]
        let session = WitlySession(authService: SupabaseAuthService(), persistence: Persistence(isSignedIn: isSignedIn))
        return AGChatAPIClient(session: session, urlSession: URLSession(configuration: configuration))
    }
    
    private func assistant(isSignedIn: Bool = true) -> WitlyAssistant {
        let apiClient = apiClient(isSignedIn: isSignedIn)
        return WitlyAssistant(askService: WitlyAskService(apiClient: apiClient),
                              creationService: WitlyCreationService(apiClient: apiClient),
                              historyService: WitlyAskHistoryService(apiClient: apiClient),
                              loadCredits: { throw CancellationError() },
                              sources: WitlyAssistant.inert().sources,
                              reportChatOpened: { try await WitlyContextService(apiClient: apiClient).chatOpened(roomID: $0) })
    }
    
    private func makeRoomFlowCoordinator(assistant: WitlyAssistant,
                                         navigationStackCoordinator: NavigationStackCoordinator) -> RoomFlowCoordinator {
        let clientProxy = ClientProxyMock(.init(userID: "@me:example.com",
                                                roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms)))))
        let appSettings = AppSettings.volatile()
        var flowParameters = CommonFlowParameters(userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  elementCallService: ElementCallServiceMock(.init()),
                                                  timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                  emojiProvider: EmojiProvider(appSettings: appSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(),
                                                  appMediator: AppMediatorMock(.init()),
                                                  appSettings: appSettings,
                                                  appHooks: AppHooks(),
                                                  analytics: AnalyticsServiceMock(.init()),
                                                  userIndicatorController: UserIndicatorControllerMock(),
                                                  notificationManager: NotificationManagerMock(),
                                                  stateMachineFactory: StateMachineFactory())
        flowParameters.witlyAssistant = assistant
        return RoomFlowCoordinator(roomID: "1",
                                   isChildFlow: false,
                                   navigationStackCoordinator: navigationStackCoordinator,
                                   flowParameters: flowParameters)
    }
}

private nonisolated struct Persistence: WitlySessionPersisting {
    let isSignedIn: Bool
    var identifier: String {
        "witly-chat-opened-tests-\(isSignedIn)"
    }
    
    func load() -> WitlySessionData? {
        guard isSignedIn else { return nil }
        return WitlySessionData(supabaseToken: "token",
                                supabaseRefreshToken: "refresh",
                                supabaseTokenExpiresAt: Date.distantFuture.timeIntervalSince1970,
                                userId: "user")
    }
    
    func save(_ data: WitlySessionData) throws { }
    func remove() throws { }
}

private final nonisolated class OpenedURLProtocol: URLProtocol {
    struct Sent {
        let method: String?
        let path: String
        let query: String?
        let body: Data?
    }
    
    private static let state = OSAllocatedUnfairLock<(status: Int, requests: [Sent])>(initialState: (204, []))
    
    static var requests: [Sent] {
        state.withLock { $0.requests }
    }
    
    static func reset(status: Int) {
        state.withLock { $0 = (status, []) }
    }
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let sent = Sent(method: request.httpMethod, path: url.path, query: url.query, body: Self.body(of: request))
        let status = Self.state.withLock { state in
            state.requests.append(sent)
            return state.status
        }
        if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
    
    /// A request's body reaches a `URLProtocol` as a stream.
    private static func body(of request: URLRequest) -> Data? {
        guard let stream = request.httpBodyStream else { return request.httpBody }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
