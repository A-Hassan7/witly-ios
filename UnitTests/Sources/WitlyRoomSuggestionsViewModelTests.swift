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
        viewModel.insertSuggestion(.init(id: 0, text: "First", tone: nil))
        // Trying another one doesn't make the first one the draft.
        viewModel.insertSuggestion(.init(id: 1, text: "Second", tone: nil))
        #expect(composer.text == "Second")
        
        viewModel.undoInsertion()
        #expect(composer.text == "My own words")
        #expect(viewModel.replacedDraft == nil)
    }
    
    @Test
    func thereIsNothingToUndoForAnEmptyComposer() {
        viewModel.insertSuggestion(.init(id: 0, text: "First", tone: nil))
        #expect(viewModel.replacedDraft == nil)
    }
    
    @Test
    func editingEndsUndo() {
        composer.text = "My own words"
        viewModel.insertSuggestion(.init(id: 0, text: "First", tone: nil))
        #expect(viewModel.replacedDraft == "My own words")
        
        viewModel.composerTextChanged("First!")
        #expect(viewModel.replacedDraft == nil)
    }
    
    @Test
    func theWayBackOpensThePanelOfThisChat() {
        assistant.open(.init(number: 1, roomID: "!a:b", eventID: "$1"), from: .room(id: "!a:b"))
        viewModel.backToAnswer()
        
        #expect(viewModel.isPanelPresented)
        #expect(viewModel.panelTab == .askWitly)
        #expect(assistant.openedSource == nil)
    }
    
    @Test
    func theWayBackOutlivesTheScreenThatASourceInTheSameChatReplaces() {
        assistant.open(.init(number: 1, roomID: "!a:b", eventID: "$1"), from: .room(id: "!a:b"))
        viewModel.stop()
        #expect(assistant.openedSource?.roomID == "!a:b")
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
    
    private static func makeViewModel(assistant: WitlyAssistant) -> WitlyRoomSuggestionsViewModel {
        WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                      timelineController: TimelineControllerMock(.init()),
                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                      styleControlsStore: WitlyStyleControlsStore(clientProxy: ClientProxyMock(.init())),
                                      assistant: assistant)
    }
}

@MainActor
private final class Composer {
    var text = ""
}
