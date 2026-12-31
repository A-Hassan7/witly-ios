//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

@MainActor
struct WitlyRoomSuggestionsViewModelTests {
    private let viewModel: WitlyRoomSuggestionsViewModel
    private let assistant = WitlyAssistant.inert()
    private let composer = Composer()
    
    init() {
        let composer = composer
        viewModel = Self.makeViewModel(assistant: assistant)
        viewModel.composerDraftTextProvider = { composer.text }
        let viewModel = viewModel
        viewModel.onInsertSuggestion = { [weak viewModel] in
            composer.text = $0
            viewModel?.composerTextChanged($0)
        }
    }
    
    @Test
    func undoBringsTheDraftBack() {
        composer.text = "My own words"
        viewModel.insertSuggestion(.init(id: "0", text: "First", tone: nil))
        // Trying another one doesn't make the first one the draft.
        viewModel.insertSuggestion(.init(id: "1", text: "Second", tone: nil))
        #expect(composer.text == "Second")
        
        viewModel.undoInsertion()
        #expect(composer.text == "My own words")
        #expect(viewModel.replacedDraft == nil)
    }
    
    @Test
    func thereIsNothingToUndoForAnEmptyComposer() {
        viewModel.insertSuggestion(.init(id: "0", text: "First", tone: nil))
        #expect(viewModel.replacedDraft == nil)
    }
    
    @Test
    func editingEndsUndo() {
        composer.text = "My own words"
        viewModel.insertSuggestion(.init(id: "0", text: "First", tone: nil))
        #expect(viewModel.replacedDraft == "My own words")
        
        viewModel.composerTextChanged("First!")
        #expect(viewModel.replacedDraft == nil)
    }
    
    @Test
    func theWayBackOpensThePanelOfThisChat() {
        assistant.open(.init(number: 1, roomID: "!a:b", eventID: "$1"), from: .room(id: "!a:b"))
        viewModel.backToAnswer(isOnAskPage: false)
        
        #expect(viewModel.isPanelPresented)
        #expect(viewModel.panelTab == .askWitly)
        #expect(assistant.openedSource == nil)
    }
    
    @Test("With the new page, the way back opens this chat's conversation and not the panel")
    func theWayBackOpensTheNewPage() {
        var shown = [WitlyAskScope]()
        let subscription = assistant.actions.sink { action in
            if case .showConversation(let scope) = action {
                shown.append(scope)
            }
        }
        defer { subscription.cancel() }
        
        assistant.open(.init(number: 1, roomID: "!a:b", eventID: "$1"), from: .room(id: "!a:b"))
        viewModel.backToAnswer(isOnAskPage: true)
        
        #expect(shown == [.room(id: "!a:b")])
        #expect(!viewModel.isPanelPresented)
        #expect(assistant.openedSource == nil)
    }
    
    @Test
    func theWayBackOutlivesTheScreenThatASourceInTheSameChatReplaces() {
        assistant.open(.init(number: 1, roomID: "!a:b", eventID: "$1"), from: .room(id: "!a:b"))
        viewModel.stop()
        #expect(assistant.openedSource?.roomID == "!a:b")
    }
    
    @Test("The chat that was open shows the message itself, so no other screen of it needs the way back")
    func leavingTheChatThatWasOpenAlreadyEndsTheWayBack() {
        assistant.open(.init(number: 1, roomID: "!a:b", eventID: "$1"), from: .room(id: "!a:b"))
        assistant.openedSourceInOpenChat("!other:b")
        #expect(assistant.openedSource?.isInOpenChat == false)
        assistant.openedSourceInOpenChat("!a:b")
        #expect(assistant.openedSource?.isInOpenChat == true)
        viewModel.stop()
        #expect(assistant.openedSource == nil)
    }
    
    @Test
    func leavingTheChatEndsTheWayBack() {
        assistant.open(.init(number: 1, roomID: "!a:b", eventID: "$1"), from: .inbox)
        Self.makeViewModel(assistant: assistant).stop()
        #expect(assistant.openedSource == nil)
    }
    
    @Test
    func goingSomewhereClosesThePanel() {
        viewModel.openWitly()
        #expect(assistant.isPanelPresented)
        
        assistant.actions.send(.showCredits)
        #expect(!viewModel.isPanelPresented)
        #expect(!assistant.isPanelPresented)
    }
    
    @Test
    func replyingOffersSuggestionsForThatMessage() {
        let viewModel = Self.makeViewModel(assistant: assistant, timelineItems: [Self.makeMessage("$1", "Keys?")])
        viewModel.composerReplyChanged(eventID: "$1")
        // Nothing is made until the user asks for it.
        #expect(viewModel.state == .init(replyTo: .init(eventID: "$1", senderID: "@sam:b", body: "Keys?")))
        
        viewModel.suggestReply(toEventID: "$1")
        #expect(viewModel.state.phase == .generating)
        #expect(viewModel.state.replyTo?.eventID == "$1")
        
        viewModel.composerReplyChanged(eventID: nil)
        #expect(viewModel.state == .idle)
    }
    
    @Test
    func suggestionsAboutTheChatComeBackAfterTheReply() {
        let viewModel = Self.makeViewModel(assistant: assistant, timelineItems: [Self.makeMessage("$1", "Keys?")])
        viewModel.generate()
        viewModel.composerReplyChanged(eventID: "$1")
        #expect(viewModel.state.phase == .idle)
        
        viewModel.composerReplyChanged(eventID: nil)
        #expect(viewModel.state.phase == .generating)
    }
    
    @Test
    func theUsersOwnMessagesGetNoSuggestedReplies() {
        let viewModel = Self.makeViewModel(assistant: assistant, timelineItems: [Self.makeMessage("$1", "Keys?", isOutgoing: true)])
        viewModel.suggestReply(toEventID: "$1")
        #expect(viewModel.state == .idle)
    }
    
    private static func makeMessage(_ eventID: String, _ body: String, isOutgoing: Bool = false) -> TextRoomTimelineItem {
        .init(id: .event(uniqueID: .init(eventID), eventOrTransactionID: .eventID(eventID)),
              timestamp: .mock,
              isOutgoing: isOutgoing,
              isEditable: false,
              canBeRepliedTo: true,
              sender: .init(id: "@sam:b"),
              content: .init(body: body))
    }
    
    private static func makeViewModel(assistant: WitlyAssistant, timelineItems: [RoomTimelineItemProtocol] = []) -> WitlyRoomSuggestionsViewModel {
        let timelineController = TimelineControllerMock(.init())
        timelineController.timelineItems = timelineItems
        return WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                             timelineController: timelineController,
                                             apiClient: AGChatAPIClient(session: WitlySession()),
                                             styleControlsStore: WitlyStyleControlsStore(clientProxy: ClientProxyMock(.init())),
                                             assistant: assistant)
    }
}

@MainActor
private final class Composer {
    var text = ""
}
