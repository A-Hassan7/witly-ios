//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Compound
import HTMLParser
import SwiftUI
import WysiwygComposer

struct RoomScreenCoordinatorParameters {
    let userSession: UserSessionProtocol
    let roomProxy: JoinedRoomProxyProtocol
    var focussedEvent: FocusEvent?
    var sharedText: String?
    let timelineController: TimelineControllerProtocol
    let mediaPlayerProvider: MediaPlayerProviderProtocol
    let emojiProvider: EmojiProviderProtocol
    let linkMetadataProvider: LinkMetadataProviderProtocol
    let completionSuggestionService: CompletionSuggestionServiceProtocol
    let appMediator: AppMediatorProtocol
    let analytics: AnalyticsServiceProtocol
    let composerDraftService: ComposerDraftServiceProtocol
    let timelineControllerFactory: TimelineControllerFactoryProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    // WITLY SEAM (assistant)
    var witlyAssistant = WitlyAssistant.inert()
}

enum RoomScreenCoordinatorAction {
    case presentReportContent(itemID: TimelineItemIdentifier, senderID: String)
    case presentMediaUploadPicker(mode: MediaPickerScreenMode, caption: NSAttributedString)
    case presentMediaUploadPreviewScreen(mediaURLs: [URL], caption: NSAttributedString)
    case presentRoomDetails
    case presentLocationPicker
    case presentPollForm(mode: PollFormMode)
    case presentLocationViewer(StaticLocationData)
    case presentLiveLocationViewer(sender: TimelineItemSender?, initialLiveLocationShare: LiveLocationShare?)
    case presentExpressionPicker(mode: ExpressionPickerScreenMode, selectedEmojis: Set<String>, continuation: ExpressionPickerScreenContinuation)
    case presentRoomMemberDetails(userID: String)
    case presentMessageForwarding(forwardingPayload: MessageForwardingPayload)
    case presentPinnedEventsTimeline
    case presentResolveSendFailure(failure: TimelineItemSendFailure.VerifiedUser, sendHandle: SendHandleProxy)
    case presentKnockRequestsList
    case presentThreadList
    case presentThread(threadRootEventID: String, focussedEventID: String?)
    case presentRoom(roomID: String, via: [String])
    case presentWitlyMenuItem(WitlyChatMenuItem, showIdeas: (() -> Void)?) // WITLY SEAM (in-chat)
}

final class RoomScreenCoordinator: CoordinatorProtocol {
    private var roomViewModel: RoomScreenViewModelProtocol
    private var timelineViewModel: TimelineViewModelProtocol
    private var composerViewModel: ComposerToolbarViewModelProtocol
    private let userSettings: UserSettings
    // WITLY SEAM: per-room suggestion state/orchestration, mounted above the composer in RoomScreen.
    let witlySuggestionsViewModel: WitlyRoomSuggestionsViewModel
    private let witlyPlusChat: @MainActor () -> WitlyPlusChat // WITLY SEAM (plus menu)
    
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject: PassthroughSubject<RoomScreenCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<RoomScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: RoomScreenCoordinatorParameters) {
        userSettings = parameters.userSession.userSettings
        // WITLY SEAM (plus menu)
        witlyPlusChat = { [roomProxy = parameters.roomProxy, clientProxy = parameters.userSession.clientProxy] in
            .init(roomProxy: roomProxy, clientProxy: clientProxy)
        }
        
        var selectedPinnedEventID: String?
        if let focussedEvent = parameters.focussedEvent {
            selectedPinnedEventID = focussedEvent.shouldSetPin ? focussedEvent.eventID : nil
        }
        
        roomViewModel = RoomScreenViewModel(userSession: parameters.userSession,
                                            roomProxy: parameters.roomProxy,
                                            initialSelectedPinnedEventID: selectedPinnedEventID,
                                            analyticsService: parameters.analytics,
                                            userIndicatorController: parameters.userIndicatorController)
        
        timelineViewModel = TimelineViewModel(roomProxy: parameters.roomProxy,
                                              focussedEventID: parameters.focussedEvent?.eventID,
                                              timelineController: parameters.timelineController,
                                              userSession: parameters.userSession,
                                              mediaPlayerProvider: parameters.mediaPlayerProvider,
                                              userIndicatorController: parameters.userIndicatorController,
                                              appMediator: parameters.appMediator,
                                              analyticsService: parameters.analytics,
                                              emojiProvider: parameters.emojiProvider,
                                              linkMetadataProvider: parameters.linkMetadataProvider,
                                              timelineControllerFactory: parameters.timelineControllerFactory)
        
        let wysiwygViewModel = WysiwygComposerViewModel(minHeight: ComposerConstant.minHeight,
                                                        maxCompressedHeight: ComposerConstant.maxHeight,
                                                        maxExpandedHeight: ComposerConstant.maxHeight,
                                                        parserStyle: .elementX)
        let composerViewModel = ComposerToolbarViewModel(initialText: parameters.sharedText,
                                                         roomProxy: parameters.roomProxy,
                                                         wysiwygViewModel: wysiwygViewModel,
                                                         completionSuggestionService: parameters.completionSuggestionService,
                                                         mediaProvider: parameters.userSession.mediaProvider,
                                                         mentionDisplayHelper: ComposerMentionDisplayHelper(timelineContext: timelineViewModel.context),
                                                         userSettings: parameters.userSession.userSettings,
                                                         analyticsService: parameters.analytics,
                                                         composerDraftService: parameters.composerDraftService,
                                                         imagePackProvider: parameters.userSession.clientProxy.imagePackProvider(roomID: parameters.roomProxy.id))
        self.composerViewModel = composerViewModel
        
        // WITLY SEAM (message field): a chat that is only for reading can be opened for its reply ideas too.
        let ideaCard: WitlyIdeaCard? = WitlyRedesign.showsIdeaCard ? .init(composer: composerViewModel.context,
                                                                           hasField: WitlyIdeaCard.canTakeIdea(in: parameters.roomProxy.infoPublisher.value)) : nil
        
        ideaCard?.onPutAway = { [weak composerViewModel] in composerViewModel?.process(timelineAction: .witlyIdeasPutAway) } // WITLY SEAM (reply stays)
        ideaCard?.onBringBack = { [weak composerViewModel] in composerViewModel?.process(timelineAction: .witlyIdeasBroughtBack) } // WITLY SEAM (reply stays)
        
        // WITLY SEAM: independent of the composer/timeline view models above — see
        // ElementX/Sources/Witly/AGENTS.md and PATCHES.md for why this reuses `timelineController`
        // and `shareText(_:)` rather than adding further core seams.
        witlySuggestionsViewModel = WitlyRoomSuggestionsViewModel(roomID: parameters.roomProxy.id,
                                                                  timelineController: parameters.timelineController,
                                                                  apiClient: AGChatAPIClient(session: WitlySession()),
                                                                  styleControlsStore: parameters.witlyAssistant.styleControls, // WITLY SEAM (in-chat)
                                                                  assistant: parameters.witlyAssistant,
                                                                  mediaProvider: parameters.userSession.mediaProvider,
                                                                  ideaCard: ideaCard) { [roomProxy = parameters.roomProxy] in
            let info = roomProxy.infoPublisher.value
            return .init(id: roomProxy.id, name: info.displayName ?? "", isDirect: info.isDirect)
        }
        
        witlySuggestionsViewModel.followPlatform(in: parameters.userSession.clientProxy.platformIndex)
        witlySuggestionsViewModel.followConnection(network: parameters.appMediator.networkMonitor, clientProxy: parameters.userSession.clientProxy) // WITLY SEAM (chat-signal)
        witlySuggestionsViewModel.onInsertSuggestion = { [weak self] text in self?.insertWitlySuggestion(text) }
        // WITLY SEAM (in-chat)
        witlySuggestionsViewModel.onMenuItem = { [weak self] item in
            self?.actionsSubject.send(.presentWitlyMenuItem(item, showIdeas: self?.witlySuggestionsViewModel.ideasAction))
        }
        witlySuggestionsViewModel.composerDraftTextProvider = { [weak composerViewModel] in
            composerViewModel?.context.plainComposerText.string ?? ""
        }
        composerViewModel.context.$viewState
            .map(\.bindings.plainComposerText.string)
            .removeDuplicates()
            .sink { [weak self] text in self?.witlySuggestionsViewModel.composerTextChanged(text) }
            .store(in: &cancellables)
        composerViewModel.context.$viewState
            .map(\.composerMode.replyEventID)
            .removeDuplicates()
            .sink { [weak self] eventID in self?.witlySuggestionsViewModel.composerReplyChanged(eventID: eventID) }
            .store(in: &cancellables)
    }
    
    // MARK: - Public
    
    func start() {
        timelineViewModel.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .displayExpressionPicker(let mode, let selectedEmojis, let continuation):
                    actionsSubject.send(.presentExpressionPicker(mode: mode, selectedEmojis: selectedEmojis, continuation: continuation))
                case .displayReportContent(let itemID, let senderID):
                    actionsSubject.send(.presentReportContent(itemID: itemID, senderID: senderID))
                case .displayCameraPicker:
                    actionsSubject.send(.presentMediaUploadPicker(mode: .init(source: .camera, selectionType: .multiple(galleryEnabled: userSettings.app.galleryEnabled)),
                                                                  caption: composerViewModel.context.plainComposerText))
                case .displayMediaPicker:
                    actionsSubject.send(.presentMediaUploadPicker(mode: .init(source: .photoLibrary, selectionType: .multiple(galleryEnabled: userSettings.app.galleryEnabled)),
                                                                  caption: composerViewModel.context.plainComposerText))
                case .displayDocumentPicker:
                    actionsSubject.send(.presentMediaUploadPicker(mode: .init(source: .documents(), selectionType: .multiple(galleryEnabled: userSettings.app.galleryEnabled)),
                                                                  caption: composerViewModel.context.plainComposerText))
                case .displayMediaPreview(let mediaPreviewViewModel):
                    roomViewModel.displayMediaPreview(mediaPreviewViewModel)
                case .displayLocationPicker:
                    actionsSubject.send(.presentLocationPicker)
                case .displayNewPollForm:
                    actionsSubject.send(.presentPollForm(mode: .new(topic: composerViewModel.context.plainComposerText.string)))
                case .displayEditPollForm(let eventID, let poll):
                    actionsSubject.send(.presentPollForm(mode: .edit(eventID: eventID, poll: poll)))
                case .displayMediaUploadPreviewScreen(let mediaURLs):
                    actionsSubject.send(.presentMediaUploadPreviewScreen(mediaURLs: mediaURLs,
                                                                         caption: composerViewModel.context.plainComposerText))
                case .displaySenderDetails(let userID):
                    actionsSubject.send(.presentRoomMemberDetails(userID: userID))
                case .displayMessageForwarding(let forwardingPayload):
                    actionsSubject.send(.presentMessageForwarding(forwardingPayload: forwardingPayload))
                case .displayLocation(let location):
                    actionsSubject.send(.presentLocationViewer(location))
                case .displayLiveLocation(let sender, let initialLiveLocationShare):
                    actionsSubject.send(.presentLiveLocationViewer(sender: sender, initialLiveLocationShare: initialLiveLocationShare))
                case .displayResolveSendFailure(let failure, let sendHandle):
                    actionsSubject.send(.presentResolveSendFailure(failure: failure, sendHandle: sendHandle))
                case .displayThread(let itemID):
                    guard let eventID = itemID.eventID else {
                        fatalError("A thread root has always an eventID")
                    }
                    actionsSubject.send(.presentThread(threadRootEventID: eventID, focussedEventID: nil))
                case .composer(let action):
                    composerViewModel.process(timelineAction: action)
                case .hasScrolled(let direction):
                    roomViewModel.timelineHasScrolled(direction: direction)
                case .displayRoom(let roomID, let via):
                    actionsSubject.send(.presentRoom(roomID: roomID, via: via))
                case .makeSomething(let item): // WITLY SEAM (create)
                    witlySuggestionsViewModel.makeSomething(from: item)
                case .suggestReply(let eventID): // WITLY SEAM (suggestions)
                    witlySuggestionsViewModel.suggestReply(toEventID: eventID)
                case .viewInRoomTimeline, .displayMediaDetails:
                    fatalError("The action: \(action) should not be sent to this coordinator")
                }
            }
            .store(in: &cancellables)
        
        composerViewModel.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                timelineViewModel.process(composerAction: action)
            }
            .store(in: &cancellables)
        
        roomViewModel.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .focusEvent(let eventID):
                    focusOnEvent(FocusEvent(eventID: eventID, shouldSetPin: false))
                case .displayPinnedEventsTimeline:
                    actionsSubject.send(.presentPinnedEventsTimeline)
                case .displayRoomDetails:
                    actionsSubject.send(.presentRoomDetails)
                case .removeComposerFocus:
                    composerViewModel.process(timelineAction: .removeFocus)
                case .displayKnockRequests:
                    actionsSubject.send(.presentKnockRequestsList)
                case .displayRoom(let roomID, let via):
                    actionsSubject.send(.presentRoom(roomID: roomID, via: via))
                case .displayMessageForwarding(let forwardingPayload):
                    actionsSubject.send(.presentMessageForwarding(forwardingPayload: forwardingPayload))
                case .displayThreadList:
                    actionsSubject.send(.presentThreadList)
                case .displayThread(let threadRootEventID, let focussedEventID):
                    actionsSubject.send(.presentThread(threadRootEventID: threadRootEventID, focussedEventID: focussedEventID))
                case .stopLiveLocationSharing:
                    Task { [weak self] in await self?.timelineViewModel.stopLiveLocationSharing() }
                case .displayLiveLocation:
                    actionsSubject.send(.presentLiveLocationViewer(sender: nil, initialLiveLocationShare: nil))
                }
            }
            .store(in: &cancellables)
        
        // Loading the draft requires the subscriptions to be set up first otherwise
        // the room won't be be able to propagate the information to the composer.
        composerViewModel.start()
    }
    
    func focusOnEvent(_ focussedEvent: FocusEvent) {
        let eventID = focussedEvent.eventID
        if focussedEvent.shouldSetPin {
            roomViewModel.setSelectedPinnedEventID(eventID)
        }
        Task { await timelineViewModel.focusOnEvent(eventID: eventID) }
    }
    
    /// Sets the banner to selection to a specific event ID, even if not visible in the main timeline (like a threaded event).
    func setSelectedPin(eventID: String) {
        roomViewModel.setSelectedPinnedEventID(eventID)
    }
    
    func shareText(_ string: String) {
        composerViewModel.process(timelineAction: .setMode(mode: .default)) // Make sure we're not e.g. replying.
        composerViewModel.process(timelineAction: .setMode(mode: .default)) // WITLY SEAM (typed text): the first one may go back to an edit or a reply under a voice message.
        composerViewModel.process(timelineAction: .setText(plainText: string, htmlText: nil))
        composerViewModel.process(timelineAction: .setFocus)
    }
    
    func showWitlyIdeas() { // WITLY SEAM (chat-info)
        witlySuggestionsViewModel.showIdeas()
    }
    
    func showWitlyEnd() { // WITLY SEAM (send-at-once)
        timelineViewModel.context.send(viewAction: .scrollToBottom)
    }
    
    func clearMessageSelection() {
        timelineViewModel.clearMessageSelection()
    }
    
    // WITLY SEAM (suggestions)
    private func insertWitlySuggestion(_ text: String) {
        guard witlySuggestionsViewModel.state.replyTo != nil else {
            shareText(text)
            return
        }
        // Stays a reply to the message that the suggestion answers.
        composerViewModel.process(timelineAction: .setText(plainText: text, htmlText: nil))
        composerViewModel.process(timelineAction: .setFocus)
    }
    
    func stop() {
        composerViewModel.stop()
        roomViewModel.stop(witlyHasUnseen: timelineViewModel.context.viewState.witlyHasNewBelow) // WITLY SEAM (read once seen)
        witlySuggestionsViewModel.stop()
    }
    
    func toPresentable() -> AnyView {
        let composerToolbar = ComposerToolbar(context: composerViewModel.context)
        
        return AnyView(RoomScreen(context: roomViewModel.context,
                                  timelineContext: timelineViewModel.context,
                                  composerToolbar: composerToolbar,
                                  witlySuggestionsViewModel: witlySuggestionsViewModel)
                .environment(\.witlyPlusChat, witlyPlusChat)) // WITLY SEAM (plus menu)
    }
}

// WITLY SEAM (covered page)
extension RoomScreenCoordinator: WitlyCoveredPage {
    var witlyComposer: ComposerToolbarViewModelProtocol {
        composerViewModel
    }
}

enum ComposerConstant {
    static let minHeight: CGFloat = 22
    static let maxHeight: CGFloat = 250
    static let allowedHeightRange = minHeight...maxHeight
    static let translationThreshold: CGFloat = 60
}
