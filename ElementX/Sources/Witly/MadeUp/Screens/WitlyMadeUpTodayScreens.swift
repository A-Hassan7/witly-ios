//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

// Sheets of today's look that no other made-up screen leads to, for `WitlySlowDragUITests` and `WitlySheetHeightUITests`. Start them with
// `WITLY_REDESIGN=0`.

/// The panel with replies to something the user asked for. The next round fails, so that a test sees that one was asked for.
final class WitlyMadeUpTodayPanelScreen: WitlyMadeUpScreen {
    override class var name: String {
        "today-panel"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var round = WitlyMadeUp.ideaAnswers(WitlyMadeUp.replies.prefix(3).map(\.text))
        round["POST /suggestions"]?.changes = ["POST /suggestions": .init("{}", status: 500)]
        return super.answers.merging(round) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpTodayPanelView())
    }
}

private struct WitlyMadeUpTodayPanelView: View {
    @State private var viewModel: WitlyRoomSuggestionsViewModel = {
        let assistant = WitlyMadeUp.assistant(clientProxy: WitlyMadeUp.clientProxy)
        // Without messages, or a round would start by itself.
        return WitlyRoomSuggestionsViewModel(roomID: WitlyMadeUp.chats[0].id,
                                             timelineController: TimelineControllerMock(.init(timelineItems: [])),
                                             apiClient: AGChatAPIClient(session: WitlySession()),
                                             styleControlsStore: assistant.styleControls,
                                             assistant: assistant)
    }()
    
    var body: some View {
        WitlyMadeUpSheet { _ in
            WitlyPanelView(viewModel: viewModel)
        }
        .task { viewModel.generate(customIntent: "i can bring snacks") }
    }
}

/// Ask Witly over the inbox. Every question gets the same answer.
class WitlyMadeUpTodayAskScreen: WitlyMadeUpScreen {
    private lazy var assistant = WitlyMadeUp.askAssistant(events: [.answer(answer)])
    
    fileprivate var answer: WitlyAskAnswer {
        WitlyMadeUp.mixedAnswer
    }
    
    override class var name: String {
        "today-ask"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [assistant] close in
            WitlyAskScreen(conversation: assistant.conversation(for: .inbox), assistant: assistant, mediaProvider: nil, onClose: close)
        })
    }
}

/// The answer comes with the tool to make a picture.
final class WitlyMadeUpTodayAskToolScreen: WitlyMadeUpTodayAskScreen {
    override class var name: String {
        "today-ask-tool"
    }
    
    override fileprivate var answer: WitlyAskAnswer {
        WitlyMadeUp.makeAnswer
    }
}

/// The past questions, from the inbox.
final class WitlyMadeUpTodayQuestionsScreen: WitlyMadeUpScreen {
    private let assistant = WitlyMadeUp.askAssistant(past: WitlyMadeUp.pastQuestions)
    
    override class var name: String {
        "today-questions"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [assistant] _ in
            WitlyAskHistoryView(list: .init(conversation: assistant.conversation(for: .inbox), assistant: assistant))
        })
    }
}

/// The tool to make something, with all it needs for a video. Making one closes it.
class WitlyMadeUpTodayToolScreen: WitlyMadeUpScreen {
    private let assistant = WitlyAssistant.preview()
    
    override class var name: String {
        "today-tool"
    }
    
    var draft: WitlyCreationDraft {
        .init(scope: .inbox, kind: .video, prompt: "They wave at the camera", photos: [.preview(.systemTeal)])
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [assistant, draft] _ in
            WitlyCreateScreen(assistant: assistant, onMade: { _ in }, draft: draft)
        })
    }
}

/// The same for a picture from three photos.
final class WitlyMadeUpTodayToolPhotosScreen: WitlyMadeUpTodayToolScreen {
    override class var name: String {
        "today-tool-photos"
    }
    
    override var draft: WitlyCreationDraft {
        .init(scope: .inbox, prompt: "All of them on a bigger stage", photos: [.preview(.systemTeal), .preview(.systemOrange), .preview(.systemIndigo)])
    }
}

/// Something from a photo in a chat.
final class WitlyMadeUpTodayPhotoScreen: WitlyMadeUpScreen {
    private let assistant = WitlyAssistant.preview()
    
    override class var name: String {
        "today-photo"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [assistant] _ in
            WitlyMakeSomethingScreen(assistant: assistant, roomID: WitlyMadeUp.chats[0].id, recipientName: WitlyMadeUp.chats[0].name) {
                UIImage.witlyPreview(.systemTeal).jpegData(compressionQuality: 0.8)
            }
        })
    }
}

/// Everything made in the last 7 days, of which one picture is finished.
final class WitlyMadeUpTodayCreationsScreen: WitlyMadeUpScreen {
    private let assistant = WitlyAssistant.preview()
    
    override class var name: String {
        "today-creations"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [assistant] close in
            WitlyCreationsScreen(assistant: assistant, onClose: close)
        })
    }
}

/// A finished picture on its own page. Send closes it, and sends nothing.
class WitlyMadeUpTodayCreationScreen: WitlyMadeUpScreen {
    private let assistant = WitlyAssistant.preview()
    
    override class var name: String {
        "today-creation"
    }
    
    /// One of `WitlyPreviewCreationService.samples`.
    fileprivate var id: WitlyCreation.ID {
        "done"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [assistant, id] close in
            WitlyCreationDetailView(id: id, assistant: assistant, roomID: WitlyMadeUp.chats[0].id, recipientName: WitlyMadeUp.chats[0].name,
                                    onClose: close) { _ in close() }
                .onReceive(assistant.actions) { _ in close() }
        })
    }
}

/// One that is being made. Cancel deletes it, which closes the page.
final class WitlyMadeUpTodayCreationMakingScreen: WitlyMadeUpTodayCreationScreen {
    override class var name: String {
        "today-creation-making"
    }
    
    override fileprivate var id: WitlyCreation.ID {
        "making"
    }
}
#endif
