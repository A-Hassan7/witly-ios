//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// The page Requests with two requests and an invitation.
class WitlyMadeUpRequestsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "requests"
    }
    
    /// Of the running app, so that what is shown above the page is there too.
    private var userIndicatorController: UserIndicatorControllerProtocol = UserIndicatorControllerMock()
    
    var waiting: [RoomSummary] {
        WitlyMadeUp.waiting
    }
    
    var question: WitlyRequestsScreen.Question? {
        nil
    }
    
    var isAnswered: Bool {
        true
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpRequestsView(waiting: waiting, question: question, isAnswered: isAnswered, userIndicatorController: userIndicatorController))
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        userIndicatorController = context.userIndicatorController
        return super.start(in: context)
    }
}

final class WitlyMadeUpRequestsEmptyScreen: WitlyMadeUpRequestsScreen {
    override class var name: String {
        "requests_empty"
    }
    
    override var waiting: [RoomSummary] {
        []
    }
}

/// Without an answer from the homeserver, and nothing to show.
final class WitlyMadeUpRequestsUnknownScreen: WitlyMadeUpRequestsScreen {
    override class var name: String {
        "requests_unknown"
    }
    
    override var waiting: [RoomSummary] {
        []
    }
    
    override var isAnswered: Bool {
        false
    }
}

/// Without an answer from the homeserver, and with an invitation, which needs none.
final class WitlyMadeUpRequestsIncompleteScreen: WitlyMadeUpRequestsScreen {
    override class var name: String {
        "requests_incomplete"
    }
    
    override var isAnswered: Bool {
        false
    }
}

/// "Answer this request?"
final class WitlyMadeUpRequestsAnswerScreen: WitlyMadeUpRequestsScreen {
    override class var name: String {
        "requests_answer"
    }
    
    override var question: WitlyRequestsScreen.Question? {
        .answer(HomeScreenRoom(summary: waiting[0]))
    }
}

/// "Join Park run?"
final class WitlyMadeUpRequestsJoinScreen: WitlyMadeUpRequestsScreen {
    override class var name: String {
        "requests_join"
    }
    
    override var question: WitlyRequestsScreen.Question? {
        .join(HomeScreenRoom(summary: waiting[2]))
    }
}

/// Two invitations, one of them to a chat between two people.
class WitlyMadeUpRequestsInvitationsScreen: WitlyMadeUpRequestsScreen {
    override class var name: String {
        "requests_invitations"
    }
    
    override var waiting: [RoomSummary] {
        super.waiting + [WitlyMadeUp.invitation(to: "Nina", from: WitlyMadeUp.nina, isDirect: true)]
    }
}

/// "Chat with Nina?"
final class WitlyMadeUpRequestsChatScreen: WitlyMadeUpRequestsInvitationsScreen {
    override class var name: String {
        "requests_chat"
    }
    
    override var question: WitlyRequestsScreen.Question? {
        .join(HomeScreenRoom(summary: waiting[3]))
    }
}

private struct WitlyMadeUpRequestsView: View {
    @State private var viewModel: HomeScreenViewModel
    private let requests: WitlyRequests
    private let question: WitlyRequestsScreen.Question?
    
    init(waiting: [RoomSummary], question: WitlyRequestsScreen.Question? = nil, isAnswered: Bool = true,
         userIndicatorController: UserIndicatorControllerProtocol = UserIndicatorControllerMock()) {
        let summaries = waiting + WitlyMadeUp.chats.map(\.summary)
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.roomSummaryProvider = WitlyMadeUp.roomList(summaries)
        clientProxy.staticRoomSummaryProvider = WitlyMadeUp.roomList(summaries)
        clientProxy.roomForIdentifierClosure = { id in
            waiting.contains { $0.id == id } ? .invited(InvitedRoomProxyMock(.init(id: id))) : nil
        }
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        _viewModel = .init(initialValue: HomeScreenViewModel(userSession: userSession,
                                                             availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                                             selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                                             analyticsService: AnalyticsServiceMock(.init()),
                                                             bugReportService: BugReportServiceMock(.init()),
                                                             userIndicatorController: userIndicatorController))
        requests = WitlyMadeUp.requests(in: summaries, isAnswered: isAnswered)
        self.question = question
    }
    
    var body: some View {
        ElementNavigationStack {
            // Below another page, so that the arrow back is there.
            WitlyTokens.paper
                .navigationDestination(isPresented: .constant(true)) {
                    WitlyRequestsScreen(requests: requests, context: viewModel.context, question: question)
                }
        }
    }
}

struct WitlyRequestsScreen_Previews: PreviewProvider {
    static var previews: some View {
        WitlyMadeUpRequestsView(waiting: WitlyMadeUp.waiting).previewDisplayName("Requests")
        WitlyMadeUpRequestsView(waiting: WitlyMadeUp.waiting).preferredColorScheme(.dark).previewDisplayName("Requests, dark")
        WitlyMadeUpRequestsView(waiting: WitlyMadeUp.waiting).dynamicTypeSize(.accessibility5).previewDisplayName("Requests, largest text")
        WitlyMadeUpRequestsView(waiting: []).previewDisplayName("No requests")
        WitlyMadeUpRequestsView(waiting: [], isAnswered: false).previewDisplayName("Not checked")
        WitlyMadeUpRequestsView(waiting: WitlyMadeUp.waiting, isAnswered: false).previewDisplayName("Not all checked")
    }
}
#endif
