//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// The whole app on the invented chats, in the bottom bar with `WITLY_BAR=1`. A subclass opens it on one of its screens.
///
/// Ask Witly, Make and What Witly knows are the real ones. `WitlyMadeUpServer` answers them, with `WitlyMadeUp.assistantAnswers`.
class WitlyMadeUpAppScreen: WitlyMadeUpScreen {
    private static var session: UserSessionFlowCoordinator?
    
    override class var name: String {
        "app"
    }
    
    /// What to open. Nil for the inbox.
    var route: AppRoute? {
        nil
    }
    
    /// What of Witly's own to open over that, such as `.showConversation(.inbox)` or `.showKnows(.list)`.
    var assistantAction: WitlyAssistantAction? {
        nil
    }
    
    var clientProxy: ClientProxyMock {
        WitlyMadeUp.clientProxy
    }
    
    /// How the recovery of the account is. Set up, unless a screen is about that.
    var recoveryState: SecureBackupRecoveryState {
        .enabled
    }
    
    /// The words that "Ask Witly instead" takes from the search in `route`, and what Ask Witly had in its field before.
    var askedInstead: (words: String, draft: String)? {
        nil
    }
    
    /// The questions to Ask Witly whose answers were still to come when the app was closed.
    var keptQuestions: [WitlyKeptQuestion] {
        []
    }
    
    /// What was typed to Ask Witly and not sent.
    var askDrafts: WitlyAskDrafts {
        .init()
    }
    
    /// How long the made-up Face ID looks before it passes. What Witly knows shows its lock until then.
    var checkDuration: Duration {
        .zero
    }
    
    var isOffline: Bool {
        false
    }
    
    /// The connection of the iPhone, for a screen on which it changes.
    var network: CurrentValuePublisher<NetworkMonitorReachability, Never> {
        .init(isOffline ? .unreachable : .reachable)
    }
    
    /// What makes the list of messages of each chat.
    var timelineControllerFactory: TimelineControllerFactoryMock {
        WitlyMadeUp.timelineControllerFactory
    }
    
    /// Once the app is there.
    func didStart(_ assistant: WitlyAssistant) { }
    
    /// Whether Element's messages over the app show, such as the one with a wheel.
    var showsIndicators: Bool {
        isOffline
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.assistantAnswers) { $1 }
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        let appSettings = context.appSettings
        appSettings.hasRunNotificationPermissionsOnboarding = true
        appSettings.analyticsConsentState = .optedOut
        
        let appMediator = AppMediatorMock(.init())
        appMediator.windowManager = context.windowManager
        appMediator.networkMonitor = NetworkMonitorMock(.init(reachabilityPublisher: network))
        let clientProxy = clientProxy
        clientProxy.roomSummaryForIdentifierClosure = { id in WitlyMadeUp.chats.first { $0.id == id }?.summary }
        let assistant = WitlyMadeUp.assistant(clientProxy: clientProxy, checkDuration: checkDuration,
                                              showsFlirting: appSettings.witlyFlirtingEnabledPublisher, keptQuestions: keptQuestions,
                                              askDrafts: askDrafts)
        // With what Witly adds to Element's screens, as `UserSessionStore` does it.
        let appHooks = AppHooks()
        WitlyAppHooks.install(into: appHooks)
        let userSession = UserSessionMock(.init(clientProxy: clientProxy, userSettings: appSettings.userSettings(for: WitlyMadeUp.me.id),
                                                userHooks: appHooks.userSessionHook.makeUserHooks(for: clientProxy)))
        userSession.sessionSecurityStatePublisher = .init(SessionSecurityState(verificationState: .verified, recoveryState: recoveryState))
        userSession.userSettings.account.hasRunIdentityConfirmationOnboarding = true
        let flowParameters = CommonFlowParameters(userSession: userSession,
                                                  availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                                  bugReportService: BugReportServiceMock(.init()),
                                                  timelineControllerFactory: timelineControllerFactory,
                                                  emojiProvider: EmojiProvider(userSettings: userSession.userSettings),
                                                  linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                                  appMediator: appMediator,
                                                  analytics: context.analytics,
                                                  userIndicatorController: showsIndicators ? context.userIndicatorController : UserIndicatorControllerMock(),
                                                  stateMachineFactory: StateMachineFactory(),
                                                  witlyAssistant: assistant)
        // Without a PIN. The Board asks for it.
        let keychainController = KeychainControllerMock()
        keychainController.containsPINCodeReturnValue = false
        let session = UserSessionFlowCoordinator(isNewLogin: false, navigationRootCoordinator: context.navigationRootCoordinator,
                                                 appLockService: AppLockService(keychainController: keychainController, appSettings: appSettings),
                                                 flowParameters: flowParameters)
        Self.session = session
        session.start()
        if let route {
            session.handleAppRoute(route, animated: false)
        }
        switch assistantAction {
        case .showKnows(let destination): assistant.openKnows(destination)
        case .showIdeas(let roomID): assistant.showIdeas(in: roomID)
        case .some(let action): assistant.actions.send(action)
        case nil: break
        }
        if let askedInstead {
            assistant.conversation(for: .inbox).text = askedInstead.draft
            assistant.ask(askedInstead.words)
        }
        didStart(assistant)
        return nil
    }
}

/// With an invitation that waits, and can be answered. Requests need a real homeserver.
class WitlyMadeUpAppRequestsScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "app_requests"
    }
    
    /// Whether it comes only after some seconds, such as while a chat is open.
    var comesLater: Bool {
        false
    }
    
    override var showsIndicators: Bool {
        true
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        let chats = WitlyMadeUp.chats.map(\.summary)
        let all = [WitlyMadeUp.invitation(to: "Park run", from: WitlyMadeUp.nina)] + chats
        let list = CurrentValueSubject<[RoomSummary], Never>(comesLater ? chats : all)
        clientProxy.answerInvitations(in: list)
        if comesLater {
            Task {
                try? await Task.sleep(for: .seconds(WitlyMadeUp.laterDelay))
                list.send(all)
            }
        }
        return clientProxy
    }
}

final class WitlyMadeUpAppRequestsComeScreen: WitlyMadeUpAppRequestsScreen {
    override class var name: String {
        "app_requests_come"
    }
    
    override var comesLater: Bool {
        true
    }
}

final class WitlyMadeUpAppOfflineScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "app_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

// MARK: - Ask Witly, Make and What Witly knows

extension WitlyMadeUp {
    /// The app's own, signed in with the made-up account. Only what would leave the app is replaced: the check that it's the
    /// user, which always passes, the user's place, pictures from the web, and the messages behind an answer.
    static func assistant(clientProxy: ClientProxyProtocol, checkDuration: Duration = .zero,
                          showsFlirting: AnyPublisher<Bool, Never> = Just(false).eraseToAnyPublisher(),
                          keptQuestions: [WitlyKeptQuestion] = [], askDrafts: WitlyAskDrafts = .init()) -> WitlyAssistant {
        let apiClient = AGChatAPIClient(session: WitlySession())
        let appLockService = AppLockServiceMock.mock(pinCode: nil)
        appLockService.verifyDeviceOwnerReasonClosure = { _ in
            try? await Task.sleep(for: checkDuration)
            return .verified
        }
        let sources = WitlyMadeUpSourceLoader()
        let knows = WitlyKnows(lock: WitlyKnowsLock(appLockService: appLockService),
                               loader: WitlyKnowsLoader(service: WitlyContextService(apiClient: apiClient), directory: WitlyKnowsDirectory(clientProxy: clientProxy)),
                               sources: sources)
        let assistant = WitlyAssistant(askService: WitlyAskService(apiClient: apiClient),
                                       creationService: WitlyCreationService(apiClient: apiClient),
                                       historyService: WitlyAskHistoryService(apiClient: apiClient),
                                       loadCredits: { try await apiClient.getCredits() },
                                       sources: sources,
                                       knows: knows,
                                       styleControls: .init(showsFlirting: showsFlirting),
                                       thumbnails: WitlyPreviewThumbnailLoader(),
                                       creationMemory: creationMemory,
                                       // Off unless the screen has an answer for `GET /klipy`.
                                       popular: .init(client: WitlyKlipyClient()),
                                       keptQuestions: .init(questions: keptQuestions),
                                       askDrafts: askDrafts)
        // As the app does: at the start, and when it comes to the front.
        knows.loader.chatsOff.keepCurrent()
        // For a page by itself. In the whole app `WitlyAssistantNavigator` sets the app's own.
        assistant.makeChatPicker = {
            .picker(userSession: UserSessionMock(.init(clientProxy: clientProxy, userSettings: .mock())), appMediator: AppMediatorMock(.init()),
                    userIndicatorController: UserIndicatorControllerMock())
        }
        return assistant
    }
    
    /// Enough for the list of past questions to scroll with the largest text.
    private static let olderQuestions = [(text: "Which film did we pick for movie night?", answer: "The one about the lighthouse."),
                                         (text: "Who offered to bring the speakers?", answer: "Jonah, if someone picks him up."),
                                         (text: "What time does the market open on Sunday?", answer: "At nine, and it’s busy from ten."),
                                         (text: "Did anyone find my blue scarf?", answer: "Yes, it’s at Priya’s.")]
    
    private static var pastQuestionRows: [[String: String]] {
        let older = olderQuestions.enumerated().map { index, question in
            ["id": "ask-older-\(index)", "title": question.text, "updated_at": Date.now.addingTimeInterval(-86400 * Double(index + 3)).formatted(.iso8601)]
        }
        return [["id": "ask-karaoke", "title": "What did Priya say about karaoke?", "updated_at": Date.now.addingTimeInterval(-1800).formatted(.iso8601)],
                ["id": "ask-mum", "title": "When does Mum expect me?", "room_id": "!mum:example.com",
                 "updated_at": Date.now.addingTimeInterval(-86400).formatted(.iso8601)]] + older
    }
    
    /// What `WitlyMadeUpServer` answers in the whole app, besides `answers`.
    static var assistantAnswers: [String: WitlyMadeUpAnswer] {
        var all: [String: WitlyMadeUpAnswer] = [
            "GET /create": .init(createAnswer.replacing(#"{"creations": []"#, with: #"{"creations": \#(json(creations.map(object)))"#)),
            "GET /create/files/file-done": .init(file: picture),
            "POST /create/photos": .init(json(["photo_id": "photo-new", "expires_at": Date.now.addingTimeInterval(86400).formatted(.iso8601)])),
            "POST /create": newCreationAnswer,
            
            "POST /ask": #"{"stream_key": "made-up", "request_id": "ask-new"}"#,
            "GET /ai/stream/made-up": .init("event: answer\ndata: \(askAnswer)\n\n"),
            "GET /ask/conversations": .init(json(["conversations": pastQuestionRows])),
            "GET /ask/conversations/ask-karaoke": .init("""
            {"entries": [{"type": "question", "text": "What did Priya say about karaoke?"},
                         {"type": "answer", "text": "It's on Friday [1], and Jonah has told everyone he's doing Bohemian Rhapsody [2].", "found": true,
                          "sources": [{"number": 1, "room_id": "!priya:example.com", "event_id": "$priya-0"},
                                      {"number": 2, "room_id": "!priya:example.com", "event_id": "$priya-2"}]}]}
            """),
            "GET /ask/conversations/ask-mum": .init("""
            {"entries": [{"type": "question", "text": "When does Mum expect me?"},
                         {"type": "answer", "text": "Tonight. You told her you'd be home by 8 [1].", "found": true,
                          "sources": [{"number": 1, "room_id": "!mum:example.com", "event_id": "$mum-1"}]}]}
            """),
            
            "GET /context/off": #"{"chats": []}"#,
            "GET /context/notes": .init(notesAnswer),
            "PUT /context/notes": "{}",
            "GET /context/summary": .init(summaryAnswer),
            "POST /context/describe": #"{"text": "A close friend. You tease each other a lot, mostly about Jonah."}"#
        ]
        for (index, question) in olderQuestions.enumerated() {
            let entries: [[String: Any]] = [["type": "question", "text": question.text], ["type": "answer", "text": question.answer, "found": true, "sources": []]]
            all["GET /ask/conversations/ask-older-\(index)"] = .init(json(["entries": entries]))
        }
        for creation in creations + WitlyCreationKind.allCases.map(newCreation) {
            all["GET /create/\(creation.id)"] = .init(json(object(creation)))
        }
        for (roomID, sections) in briefs {
            all["GET /context/brief?room_id=\(roomID)"] = .init(#"{"brief": {"sections": \#(sections)}}"#)
        }
        let allBriefs = briefs.map { #"{"room_id": "\#($0.key)", "brief": {"sections": \#($0.value)}}"# }
        all["GET /context/briefs"] = .init(#"{"briefs": [\#(allBriefs.joined(separator: ", "))], "not_included": []}"#)
        return all
    }
    
    private static let askAnswer = #"""
    {"text": "Karaoke is on Friday [1]. Nobody has told Jonah yet, and Priya wants to know who will [2].", "found": true, "sources": [{"number": 1, "room_id": "!priya:example.com", "event_id": "$priya-0"}, {"number": 2, "room_id": "!priya:example.com", "event_id": "$priya-4"}]}
    """#
    
    // MARK: Make
    
    /// What Make starts: always the same scene, as the kind that was ordered.
    private static func newCreation(_ kind: WitlyCreationKind) -> WitlyCreation {
        .init(id: "creation-new-\(kind.rawValue)", kind: kind, status: .queued, prompt: "Jonah on stage at karaoke, tiny crowd, huge red cape.",
              aspectRatio: kind == .video ? "9:16" : "1:1", createdAt: .now)
    }
    
    private static var newCreationAnswer: WitlyMadeUpAnswer {
        var answer = WitlyMadeUpAnswer(json(object(newCreation(.image))))
        for kind in WitlyCreationKind.allCases {
            answer.jsonByKind[kind.rawValue] = json(object(newCreation(kind)))
        }
        return answer
    }
    
    /// As the server sends it.
    static func object(_ creation: WitlyCreation) -> [String: Any] {
        var object: [String: Any] = ["id": creation.id, "kind": creation.kind.rawValue, "status": creation.status.rawValue,
                                     "created_at": creation.createdAt.formatted(.iso8601)]
        object["prompt"] = creation.prompt
        object["lettering"] = creation.lettering
        object["reason"] = creation.reason
        object["seconds"] = creation.seconds
        object["credits"] = creation.credits
        object["aspect_ratio"] = creation.aspectRatio
        object["photo_ids"] = creation.photoIDs
        object["room_id"] = creation.roomID
        object["idea_id"] = creation.ideaID
        object["finished_at"] = creation.finishedAt?.formatted(.iso8601)
        if let refusal = creation.refusal {
            var words = ["said": refusal.said]
            words["maker"] = refusal.maker
            words["why"] = refusal.why
            words["try_instead"] = refusal.tryInstead
            object["refusal"] = words
        }
        if let result = creation.result {
            var output: [String: Any] = ["file_id": result.fileID, "media_type": result.mediaType, "expires_at": result.expiresAt.formatted(.iso8601)]
            output["width"] = result.width
            output["height"] = result.height
            object["result"] = output
        }
        return object
    }
    
    static func json(_ object: Any) -> String {
        (try? JSONSerialization.data(withJSONObject: object)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
    
    /// A drawn one stands in for what a model would make.
    private static let picture: Data = {
        let size = CGSize(width: 1024, height: 1024)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.systemIndigo.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            ("🎤" as NSString).draw(at: CGPoint(x: 230, y: 200), withAttributes: [.font: UIFont.systemFont(ofSize: 480)])
        }
    }()
    
    // MARK: What Witly knows
    
    private static let notesAnswer = """
    {"notes": [{"kind": "about_me", "room_id": null, "text": "I sing badly and I know it"},
               {"kind": "instructions", "room_id": null, "text": "Never agree to plans before asking me\\nKeep it short"},
               {"kind": "chat", "room_id": "!priya:example.com", "text": "My oldest friend, we met at school"}]}
    """
    
    private static let summaryAnswer = """
    {"summary": {"sections": {
      "about": [{"title": "Lives in Flat 4", "text": "With Tess, and a lot of oat milk", "basis": "stated", "sources": [["!flatnodrama:example.com", "$flatnodrama-2"]]}],
      "people": [{"title": "Priya", "text": "The friend you write to most", "basis": "stated", "sources": [["!priya:example.com", "$priya-4"]]}],
      "style": [{"title": "Short, dry, kind", "text": "Hardly ever with a full stop", "basis": "inferred", "sources": [["!flatnodrama:example.com", "$flatnodrama-1"]]}]
    }}}
    """
    
    /// The sections of a chat's page. Witly knows nothing yet about a chat that isn't here.
    private static let briefs = [
        "!priya:example.com": """
        {"relationship": [{"id": "p1", "title": "Your oldest friend", "text": "You met at school", "basis": "stated", "sources": ["$priya-0"]}],
         "tone": [{"id": "p2", "title": null, "text": "Quick, teasing, all lower case", "basis": "inferred", "sources": ["$priya-3"]}],
         "in_jokes": [{"id": "p3", "title": "The WHOLE thing", "text": "Jonah never sings half a song", "basis": "stated", "sources": ["$priya-3"]}],
         "open": [{"id": "p4", "title": "Who tells Jonah?", "text": "Priya asked, with no answer yet", "basis": "stated", "sources": ["$priya-4"]}]}
        """,
        "!mum:example.com": """
        {"relationship": [{"id": "m1", "title": "Your mum", "text": "She likes to know if you've eaten", "basis": "stated", "sources": ["$mum-0"]}],
         "now": [{"id": "m2", "title": "Dinner tonight", "text": "You said you'd be home by 8", "basis": "stated", "sources": ["$mum-1"]}]}
        """,
        "!sundayfiveaside:example.com": """
        {"group": [{"id": "s1", "title": "Five-a-side", "text": "You play on Sundays", "basis": "stated", "sources": ["$sundayfiveaside-0"]}],
         "members": [{"id": "s2", "title": "Jonah", "text": "Finds the players", "basis": "stated", "sources": ["$sundayfiveaside-1"]}]}
        """
    ]
}

/// Finds the messages behind an answer in the invented chats.
private struct WitlyMadeUpSourceLoader: WitlyAskSourceLoaderProtocol {
    func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview? {
        if let song = WitlyMadeUp.song(source.eventID), let chat = WitlyMadeUp.chats.first(where: { $0.id == source.roomID }) {
            return .init(name: chat.name, avatar: .room(id: chat.id, name: chat.name, avatarURL: nil), platform: chat.platform, date: .mock, text: song, sender: chat.name)
        }
        guard let chat = WitlyMadeUp.chats.first(where: { $0.id == source.roomID }),
              let message = chat.messages.first(where: { $0.id == source.eventID }) else { return nil }
        return .init(name: WitlyAskSourceLoader.name(sender: message.sender?.name ?? L10n.commonYou, room: chat.name, isDirect: !chat.isGroup, isOwn: message.sender == nil),
                     avatar: .room(id: chat.id, name: chat.name, avatarURL: nil), platform: chat.platform, date: message.date, text: message.text,
                     sender: message.sender?.name ?? L10n.commonYou)
    }
    
    func roomName(for roomID: String) -> String? {
        WitlyMadeUp.chats.first { $0.id == roomID }?.name
    }
}
#endif
