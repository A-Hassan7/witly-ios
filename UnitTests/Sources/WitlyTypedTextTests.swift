//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing
import WysiwygComposer

/// What was typed stays the draft of the chat under a voice message, also when the chat is left or another message is edited.
@MainActor
struct WitlyTypedTextTests {
    private let draftService = ComposerDraftServiceMock(.init())
    private let viewModel: ComposerToolbarViewModel
    
    init() {
        viewModel = ComposerToolbarViewModel(roomProxy: JoinedRoomProxyMock(.init()),
                                             wysiwygViewModel: WysiwygComposerViewModel(),
                                             completionSuggestionService: CompletionSuggestionServiceMock(configuration: .init()),
                                             mediaProvider: MediaProviderMock(.init()),
                                             mentionDisplayHelper: ComposerMentionDisplayHelper.mock,
                                             userSettings: .mock(),
                                             analyticsService: AnalyticsServiceMock(.init()),
                                             composerDraftService: draftService)
    }
    
    @Test(arguments: [nil, false, true] as [Bool?])
    func leavingUnderVoiceMessageKeepsTypedText(isUploading: Bool?) async {
        viewModel.context.plainComposerText = .init(string: "Typed before")
        let mode: ComposerMode = isUploading.map { review(isUploading: $0) } ?? recording
        viewModel.process(timelineAction: .setMode(mode: mode))
        
        let draft = await savedDraft()
        
        #expect(draft == ComposerDraftProxy(plainText: "Typed before", htmlText: nil, draftType: .newMessage))
        #expect(viewModel.state.composerMode == mode, "The voice message stays as it is")
        #expect(viewModel.context.plainComposerText.string == "Typed before")
    }
    
    @Test(arguments: [true, false])
    func editingUnderVoiceMessageKeepsTypedText(isReply: Bool) {
        keepVolatileDraft()
        if isReply {
            draftService.getReplyEventIDReturnValue = .failure(.failedToLoadReply)
            viewModel.process(timelineAction: .setMode(mode: replyMode))
        }
        viewModel.context.plainComposerText = .init(string: "Typed before")
        viewModel.process(timelineAction: .setMode(mode: recording))
        
        startEdit("first")
        #expect(viewModel.context.plainComposerText.string == "Text of first")
        viewModel.process(viewAction: .cancelEdit)
        
        #expect(viewModel.context.plainComposerText.string == "Typed before")
        #expect(viewModel.state.composerMode.replyEventID == (isReply ? "testID" : nil))
        #expect(!viewModel.state.composerMode.isEdit)
    }
    
    /// A recording that ends by itself during an edit, as with a phone call, comes back over the text of that edit.
    @Test
    func voiceMessageOverEditKeepsTextTypedBeforeTheEdit() async {
        keepVolatileDraft()
        viewModel.context.plainComposerText = .init(string: "Typed before")
        startEdit("first")
        viewModel.process(timelineAction: .setMode(mode: review(isUploading: false)))
        
        let draft = await savedDraft()
        #expect(draft == ComposerDraftProxy(plainText: "Typed before", htmlText: nil, draftType: .newMessage), "Not the text of the edit")
        
        startEdit("second")
        viewModel.process(viewAction: .cancelEdit)
        #expect(viewModel.context.plainComposerText.string == "Typed before")
    }
    
    /// A draft can't say that it is a caption. Only `clearDraftForNonTextMode` checked this before, with a text under a voice message.
    @Test
    func leavingWhileEditingCaptionClearsDraft() async {
        viewModel.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("testID"), type: .editCaption)))
        viewModel.process(timelineAction: .setText(plainText: "Caption", htmlText: nil))
        
        let draft = await savedDraft()
        
        #expect(draft == nil)
        #expect(!draftService.saveDraftCalled)
        #expect(draftService.clearDraftCallsCount == 1)
    }
    
    /// `nil` is the bin while it records, `true` the end of sending. With the timeline: `sentVoiceMessageKeepsWhatWasTyped`.
    @Test(arguments: [nil, false, true] as [Bool?])
    func editIsBackAfterVoiceMessage(isUploading: Bool?) {
        keepVolatileDraft()
        viewModel.context.plainComposerText = .init(string: "Typed before")
        startEdit("first")
        let edit = viewModel.state.composerMode
        viewModel.context.plainComposerText = .init(string: "Changed")
        viewModel.process(timelineAction: .setMode(mode: recording))
        if let isUploading {
            viewModel.process(timelineAction: .setMode(mode: review(isUploading: isUploading)))
        }
        
        viewModel.process(timelineAction: .witlyVoiceMessageEnded)
        
        #expect(viewModel.state.composerMode == edit)
        #expect(viewModel.context.plainComposerText.string == "Changed")
        viewModel.process(viewAction: .cancelEdit)
        #expect(viewModel.state.composerMode == .default)
        #expect(viewModel.context.plainComposerText.string == "Typed before")
    }
    
    /// Send on an edit without a change cancels it, also after the bin.
    @Test
    func unchangedEditIsStillUnchangedAfterTheBin() {
        startEdit("first")
        viewModel.process(timelineAction: .setMode(mode: recording))
        // The reply was for the voice message.
        viewModel.process(timelineAction: .setMode(mode: replyMode))
        viewModel.process(timelineAction: .witlyVoiceMessageEnded)
        #expect(viewModel.state.composerMode.isEdit)
        #expect(viewModel.state.voiceMessageReply == nil)
        
        viewModel.process(viewAction: .sendMessage)
        #expect(viewModel.state.composerMode == .default)
    }
    
    /// Else a shared text or what was typed before would go out as the edit.
    @Test
    func anotherTextDoesNotBecomeTheEdit() {
        keepVolatileDraft()
        viewModel.context.plainComposerText = .init(string: "Typed before")
        startEdit("first")
        viewModel.process(timelineAction: .setMode(mode: recording))
        viewModel.process(timelineAction: .clear)
        #expect(viewModel.state.composerMode == .default)
        #expect(viewModel.context.plainComposerText.string == "Typed before")
        
        startEdit("second")
        viewModel.process(timelineAction: .setMode(mode: recording))
        // As `RoomScreenCoordinator.shareText(_:)` does.
        viewModel.process(timelineAction: .setMode(mode: .default))
        #expect(viewModel.state.composerMode == .default)
    }
    
    // MARK: - With the timeline
    
    @Test(arguments: [true, false])
    func sentVoiceMessageKeepsWhatWasTyped(isEdit: Bool) async throws {
        keepVolatileDraft()
        let chat = Chat(composer: viewModel)
        viewModel.context.plainComposerText = .init(string: "Typed before")
        if isEdit {
            startEdit("first")
            viewModel.context.plainComposerText = .init(string: "Changed")
        }
        let mode = viewModel.state.composerMode
        viewModel.process(timelineAction: .setMode(mode: recording))
        viewModel.process(timelineAction: .setMode(mode: review(isUploading: false)))
        
        await chat.handler.sendCurrentVoiceMessage(inReplyToEventID: nil)
        try await chat.settle()
        
        #expect(chat.timeline.sendVoiceMessageUrlAudioInfoWaveformInReplyToEventIDRequestHandleCallsCount == 1)
        #expect(viewModel.state.composerMode == mode)
        #expect(viewModel.context.plainComposerText.string == (isEdit ? "Changed" : "Typed before"))
    }
    
    @Test
    func editStartedWhileVoiceMessageIsSentStays() async throws {
        keepVolatileDraft()
        let chat = Chat(composer: viewModel)
        chat.whileSending = { startEdit("first") }
        viewModel.process(timelineAction: .setMode(mode: review(isUploading: false)))
        
        await chat.handler.sendCurrentVoiceMessage(inReplyToEventID: nil)
        try await chat.settle()
        
        #expect(viewModel.state.composerMode.isEdit)
        #expect(viewModel.context.plainComposerText.string == "Text of first")
    }
    
    /// Also shows that `Chat` hands on what the timeline says.
    @Test
    func sentTextStillClearsTheField() async throws {
        let chat = Chat(composer: viewModel)
        viewModel.context.plainComposerText = .init(string: "Sent")
        
        await chat.controller.sendMessage("Sent", html: nil, inReplyToEventID: nil, intentionalMentions: .empty)
        try await chat.settle()
        
        #expect(viewModel.context.plainComposerText.string.isEmpty)
    }
    
    @Test(arguments: [true, false])
    func secondTapOnTheBinChangesNothing(isReply: Bool) async throws {
        let chat = Chat(composer: viewModel)
        if isReply {
            viewModel.process(timelineAction: .setMode(mode: replyMode))
        } else {
            startEdit("first")
        }
        viewModel.context.plainComposerText = .init(string: "Changed")
        let mode = viewModel.state.composerMode
        viewModel.process(timelineAction: .setMode(mode: recording))
        
        await chat.handler.deleteCurrentVoiceMessage()
        await chat.handler.deleteCurrentVoiceMessage()
        try await chat.settle()
        
        #expect(viewModel.state.composerMode == mode)
        #expect(viewModel.context.plainComposerText.string == "Changed")
    }
    
    // MARK: - Helpers
    
    private let recording = ComposerMode.recordVoiceMessage(state: AudioRecorderState())
    
    private let replyMode = ComposerMode.reply(eventID: "testID", replyDetails: .loading(eventID: "testID"), isThread: false)
    
    private func review(isUploading: Bool) -> ComposerMode {
        .previewVoiceMessage(state: AudioPlayerState(id: .recorderPreview, title: "", duration: 10), waveform: .data([1]), isUploading: isUploading)
    }
    
    private func startEdit(_ eventID: String) {
        viewModel.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID(eventID), type: .default)))
        viewModel.process(timelineAction: .setText(plainText: "Text of \(eventID)", htmlText: nil))
    }
    
    /// What leaving the chat keeps. `nil` if it clears the draft.
    private func savedDraft() async -> ComposerDraftProxy? {
        var savedDraft: ComposerDraftProxy?
        await waitForConfirmation("Save or clear draft") { confirmation in
            draftService.saveDraftClosure = { draft in
                savedDraft = draft
                confirmation()
                return .success(())
            }
            draftService.clearDraftClosure = {
                confirmation()
                return .success(())
            }
            viewModel.stop()
        }
        return savedDraft
    }
    
    /// The mock keeps nothing by itself.
    private func keepVolatileDraft() {
        var volatileDraft: ComposerDraftProxy?
        draftService.saveVolatileDraftClosure = { volatileDraft = $0 }
        draftService.loadVolatileDraftClosure = { volatileDraft }
        draftService.clearVolatileDraftClosure = { volatileDraft = nil }
    }
}

/// The message field with the app's own timeline behind it. Only the recorder and the SDK are made up.
@MainActor
private final class Chat {
    let timeline: TimelineProxyMock
    let controller: TimelineController
    let handler: TimelineInteractionHandler
    var whileSending: () -> Void = { }
    
    private let timelineViewModel: TimelineViewModel
    private var cancellables = Set<AnyCancellable>()
    
    init(composer: ComposerToolbarViewModel) {
        let provider = TimelineItemProviderMock()
        provider.kind = .live
        provider.itemProxies = []
        provider.paginationState = .init(backward: .endReached, forward: .endReached)
        provider.updatePublisher = Empty().eraseToAnyPublisher()
        timeline = TimelineProxyMock(.init(timelineItemProvider: provider))
        timeline.sendVoiceMessageUrlAudioInfoWaveformInReplyToEventIDRequestHandleReturnValue = .success(())
        
        let roomProxy = JoinedRoomProxyMock(.init())
        let userID = "@alice:matrix.org"
        let attributedStringBuilder = AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock)
        controller = TimelineController(roomProxy: roomProxy,
                                        timelineProxy: timeline,
                                        initialFocussedEventID: nil,
                                        timelineItemFactory: RoomTimelineItemFactory(userID: userID,
                                                                                     attributedStringBuilder: attributedStringBuilder,
                                                                                     stateEventStringBuilder: RoomStateEventStringBuilder(userID: userID)),
                                        mediaProvider: MediaProviderMock(.init()),
                                        userSettings: .mock())
        
        let recorder = VoiceMessageRecorderMock()
        recorder.isRecording = false
        recorder.previewAudioPlayerState = AudioPlayerState(id: .recorderPreview, title: "", duration: 10)
        recorder.recordingURL = URL("file:///voice-message.m4a")
        
        let userSession = UserSessionMock(.init())
        handler = TimelineInteractionHandler(roomProxy: roomProxy,
                                             timelineController: controller,
                                             userSession: userSession,
                                             mediaPlayerProvider: MediaPlayerProviderMock(),
                                             voiceMessageRecorder: recorder,
                                             userIndicatorController: UserIndicatorControllerMock(),
                                             appMediator: AppMediatorMock(.init()),
                                             analyticsService: AnalyticsServiceMock(.init()),
                                             emojiProvider: EmojiProvider(userSettings: .mock()),
                                             linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                             timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        timelineViewModel = TimelineViewModel(roomProxy: roomProxy,
                                              focussedEventID: nil,
                                              timelineController: controller,
                                              userSession: userSession,
                                              mediaPlayerProvider: MediaPlayerProviderMock(),
                                              userIndicatorController: UserIndicatorControllerMock(),
                                              appMediator: AppMediatorMock(.init()),
                                              analyticsService: AnalyticsServiceMock(.init()),
                                              emojiProvider: EmojiProvider(userSettings: .mock()),
                                              linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                              timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        
        recorder.sendVoiceMessageTimelineControllerAudioConverterInReplyToEventIDClosure = { [weak self] controller, _, inReplyToEventID in
            self?.whileSending()
            let result = await controller.sendVoiceMessage(url: URL("file:///voice-message.ogg"),
                                                           audioInfo: AudioInfo(duration: 10, size: 1, mimetype: "audio/ogg"),
                                                           waveform: [1],
                                                           inReplyToEventID: inReplyToEventID) { _ in }
            return result.mapError { _ in .failedSendingVoiceMessage }
        }
        
        // As `RoomScreenCoordinator` does.
        timelineViewModel.actions
            .sink { action in
                if case .composer(let action) = action {
                    composer.process(timelineAction: action)
                }
            }
            .store(in: &cancellables)
        handler.actions
            .sink { action in
                if case .composer(let action) = action {
                    composer.process(timelineAction: action)
                }
            }
            .store(in: &cancellables)
    }
    
    /// The timeline hands on a moment later what was sent.
    func settle() async throws {
        try await Task.sleep(for: .milliseconds(200))
    }
}
