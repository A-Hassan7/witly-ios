//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Foundation
import IntentsUI
import MatrixRustSDK
import UIKit

class TimelineController: TimelineControllerProtocol {
    private let roomProxy: JoinedRoomProxyProtocol
    private let liveTimeline: TimelineProxyProtocol
    private let liveTimelineItemProvider: TimelineItemProviderProtocol
    private let timelineItemFactory: RoomTimelineItemFactoryProtocol
    private let mediaProvider: MediaProviderProtocol
    private let userSettings: UserSettings
    
    let callbacks = PassthroughSubject<TimelineControllerCallback, Never>()
    
    private var activeTimeline: TimelineProxyProtocol
    private var activeTimelineItemProvider: TimelineItemProviderProtocol {
        didSet {
            configureActiveTimelineItemProvider()
        }
    }
    
    private(set) var timelineItems = [RoomTimelineItemProtocol]()
    
    private(set) var paginationState: TimelinePaginationState = .initial {
        didSet {
            callbacks.send(.paginationState(paginationState))
        }
    }
    
    var roomID: String {
        roomProxy.id
    }
    
    var timelineKind: TimelineKind {
        activeTimelineItemProvider.kind
    }
    
    let allowedGalleryItemTypes: [TimelineAllowedGalleryItemType]?
    
    init(roomProxy: JoinedRoomProxyProtocol,
         timelineProxy: TimelineProxyProtocol,
         initialFocussedEventID: String?,
         timelineItemFactory: RoomTimelineItemFactoryProtocol,
         mediaProvider: MediaProviderProtocol,
         userSettings: UserSettings,
         allowedGalleryItemTypes: [TimelineAllowedGalleryItemType]? = nil) {
        self.allowedGalleryItemTypes = allowedGalleryItemTypes
        self.roomProxy = roomProxy
        liveTimeline = timelineProxy
        liveTimelineItemProvider = timelineProxy.timelineItemProvider
        self.timelineItemFactory = timelineItemFactory.witlyMaking(rowsOf: roomProxy) // WITLY SEAM (bridge notices)
        self.mediaProvider = mediaProvider
        self.userSettings = userSettings
        
        activeTimeline = timelineProxy
        activeTimelineItemProvider = liveTimelineItemProvider
        
        // No need for a detached timeline when the live one has already loaded the event.
        guard let initialFocussedEventID, !liveTimelineItemProvider.containsEvent(initialFocussedEventID) else {
            configureActiveTimelineItemProvider()
            return
        }
        
        Task {
            paginationState = TimelinePaginationState(backward: .paginating, forward: .paginating)
            
            switch await focusOnEvent(initialFocussedEventID, timelineSize: 100) {
            case .success:
                break
            case .failure:
                // Setup the live timeline as a fallback.
                configureActiveTimelineItemProvider()
            }
        }
    }
    
    func focusOnEvent(_ eventID: String, timelineSize: UInt16) async -> Result<Void, TimelineControllerError> {
        switch await roomProxy.timelineFocusedOnEvent(eventID: eventID, numberOfEvents: timelineSize) {
        case .success(let timeline):
            await timeline.subscribeForUpdates()
            activeTimeline = timeline
            activeTimelineItemProvider = timeline.timelineItemProvider
            return .success(())
        case .failure(let error):
            if case .eventNotFound = error {
                return .failure(.eventNotFound)
            } else {
                return .failure(.generic)
            }
        }
    }
    
    func focusLive() {
        activeTimeline = liveTimeline
        activeTimelineItemProvider = liveTimelineItemProvider
    }
    
    func paginateBackwards(requestSize: UInt16) async -> Result<Void, TimelineControllerError> {
        MXLog.info("Started back pagination request")
        switch await activeTimeline.paginateBackwards(requestSize: requestSize) {
        case .success:
            // WITLY SEAM (newest update): both states, as a chat that stays short is one whose list didn't get the last update.
            MXLog.info("Finished back pagination request, loaded: \(activeTimelineItemProvider.itemProxies.count) \(activeTimelineItemProvider.paginationState.backward), in the list: \(timelineItems.count) \(paginationState.backward)")
            return .success(())
        case .failure(let error):
            MXLog.error("Failed back pagination request with error: \(error)")
            return .failure(.generic)
        }
    }
    
    func paginateForwards(requestSize: UInt16) async -> Result<Void, TimelineControllerError> {
        MXLog.info("Started forward pagination request")
        switch await activeTimeline.paginateForwards(requestSize: requestSize) {
        case .success:
            MXLog.info("Finished forward pagination request")
            return .success(())
        case .failure(let error):
            MXLog.error("Failed forward pagination request with error: \(error)")
            return .failure(.generic)
        }
    }
    
    func sendReadReceipt(for itemID: TimelineItemIdentifier) async {
        let receiptType: MatrixRustSDK.ReceiptType = userSettings.account.sharePresence ? .read : .readPrivate
        
        guard let eventID = itemID.eventID else {
            return
        }
        
        _ = await activeTimeline.sendReadReceipt(for: eventID, type: receiptType)
    }
    
    var fullyReadEventID: String? {
        witlyShownEventID(at: activeTimeline.fullyReadEventID) // WITLY SEAM (hidden rows)
    }
    
    func processItemAppearance(_ itemID: TimelineItemIdentifier) async {
        guard let timelineItem = timelineItems.firstUsingStableID(itemID) else {
            return
        }
        
        if let messageTimelineItem = timelineItem as? EventBasedMessageTimelineItemProtocol {
            fetchEventDetails(for: messageTimelineItem,
                              refetchOnError: true,
                              activeTimeline: activeTimeline)
        }
    }
    
    func processItemDisappearance(_ itemID: TimelineItemIdentifier) { }
    
    func toggleReaction(_ reaction: String, to eventOrTransactionID: TimelineItemIdentifier.EventOrTransactionID) async {
        // WITLY SEAM (bridge notices): sent again it could never be removed.
        if case .eventID(let eventID) = eventOrTransactionID,
           let item = timelineItems.first(where: { $0.id.eventID == eventID }) as? EventBasedTimelineItemProtocol,
           let mark = item.properties.witlyKeptReactions.first(where: { WitlyKeptReaction.isSame($0.key, reaction) })?.value {
            callbacks.send(.witlyReactionFailed(words: mark.title, question: mark.canTryAgain ? .witlyUndelivered(mark, itemID: item.id) : nil))
            return
        }
        
        MXLog.info("Toggle reaction \(reaction) to \(eventOrTransactionID)")
        
        switch await activeTimeline.toggleReaction(reaction, to: eventOrTransactionID) {
        case .success:
            MXLog.info("Finished toggling reaction")
        case .failure(let error):
            MXLog.error("Failed toggling reaction with error: \(error)")
        }
    }
    
    func edit(_ eventOrTransactionID: TimelineItemIdentifier.EventOrTransactionID,
              message: String,
              html: String?,
              intentionalMentions: IntentionalMentions) async {
        MXLog.info("Edit message in \(roomID)")
        MXLog.info("Editing timeline item: \(eventOrTransactionID)")
        
        let messageContent = activeTimeline.buildMessageContentFor(message,
                                                                   html: html,
                                                                   intentionalMentions: intentionalMentions.toRustMentions())
        
        switch await activeTimeline.edit(eventOrTransactionID, newContent: .roomMessage(content: messageContent)) {
        case .success:
            MXLog.info("Finished editing message by event")
            callbacks.send(.messageSentOrEdited)
        case let .failure(error):
            MXLog.error("Failed editing message by event with error: \(error)")
        }
    }
    
    func editCaption(_ eventOrTransactionID: TimelineItemIdentifier.EventOrTransactionID,
                     message: String,
                     html: String?,
                     intentionalMentions: IntentionalMentions) async {
        MXLog.info("Editing timeline item caption: \(eventOrTransactionID) in \(roomID)")
        
        // When formattedCaption is nil, caption will be parsed as markdown and generate the HTML for us.
        let newContent = createCaptionEdit(caption: message,
                                           formattedCaption: html.map { .init(format: .html, body: $0) },
                                           mentions: intentionalMentions.toRustMentions())
        switch await activeTimeline.edit(eventOrTransactionID, newContent: newContent) {
        case .success:
            callbacks.send(.messageSentOrEdited)
            MXLog.info("Finished editing caption")
        case let .failure(error):
            MXLog.error("Failed editing caption with error: \(error)")
        }
    }
    
    func removeCaption(_ eventOrTransactionID: TimelineItemIdentifier.EventOrTransactionID) async {
        // Set a `nil` caption to remove it from the event.
        let newContent = createCaptionEdit(caption: nil, formattedCaption: nil, mentions: nil)
        switch await activeTimeline.edit(eventOrTransactionID, newContent: newContent) {
        case .success:
            MXLog.info("Finished removing caption.")
        case let .failure(error):
            MXLog.error("Failed removing caption with error: \(error)")
        }
    }
    
    func redact(_ eventOrTransactionID: TimelineItemIdentifier.EventOrTransactionID, reason: String?) async {
        MXLog.info("Send redaction in \(roomID)")
        
        switch await activeTimeline.redact(eventOrTransactionID, reason: reason) {
        case .success:
            MXLog.info("Finished redacting message")
        case .failure(let error):
            MXLog.error("Failed redacting message with error: \(error)")
            callbacks.send(.witlyFailedRedacting) // WITLY SEAM (message-menu)
        }
    }
    
    func pin(eventID: String) async {
        MXLog.info("Pinning event \(eventID) in \(roomID)")
        
        switch await activeTimeline.pin(eventID: eventID) {
        case .success(let value):
            if value {
                MXLog.info("Finished pinning event \(eventID)")
            } else {
                MXLog.error("Failed pinning event \(eventID) because is already pinned")
            }
        case .failure(let error):
            MXLog.error("Failed pinning event \(eventID) with error: \(error)")
        }
    }
    
    func unpin(eventID: String) async {
        MXLog.info("Unpinning event \(eventID) in \(roomID)")
        
        switch await activeTimeline.unpin(eventID: eventID) {
        case .success(let value):
            if value {
                MXLog.info("Finished unpinning event \(eventID)")
            } else {
                MXLog.error("Failed unpinning event \(eventID) because is not pinned")
            }
        case .failure(let error):
            MXLog.error("Failed unpinning event \(eventID) with error: \(error)")
        }
    }
    
    func messageEventContent(for timelineItemID: TimelineItemIdentifier) async -> RoomMessageEventContentWithoutRelation? {
        await activeTimeline.messageEventContent(for: timelineItemID)
    }
    
    /// Handle this parallel to the timeline items so we're not forced
    /// to bundle the Rust side objects within them
    func debugInfo(for itemID: TimelineItemIdentifier) -> TimelineItemDebugInfo {
        for timelineItemProxy in activeTimelineItemProvider.itemProxies {
            switch timelineItemProxy {
            case .event(let item):
                if item.id == itemID {
                    return item.debugInfo(roomID: roomID)
                }
            default:
                continue
            }
        }
        
        return .init(roomID: roomID, eventID: itemID.eventID, model: "Unknown item", originalJSON: nil, latestEditJSON: nil)
    }
    
    func sendHandle(for itemID: TimelineItemIdentifier) -> SendHandleProxy? {
        for timelineItemProxy in activeTimelineItemProvider.itemProxies {
            switch timelineItemProxy {
            case .event(let item):
                if item.id == itemID {
                    return item.sendHandle.map { .init(itemID: itemID, underlyingHandle: $0) }
                }
            default:
                continue
            }
        }
        
        return nil
    }
    
    func pendingSendTarget(for itemID: TimelineItemIdentifier) -> SendTarget? {
        for timelineItemProxy in activeTimelineItemProvider.itemProxies {
            switch timelineItemProxy {
            case .event(let item):
                if item.id == itemID {
                    return item.pendingSend?.target
                }
            default:
                continue
            }
        }
        
        return nil
    }
    
    func retrySend(_ itemID: TimelineItemIdentifier, target: SendTarget) async {
        guard let eventOrTransactionID = itemID.eventOrTransactionID else {
            MXLog.error("Cannot retry sending on \(itemID).")
            return
        }
        
        MXLog.info("Retry \(target) send in \(roomID)")
        
        switch await activeTimeline.retrySend(eventOrTransactionID, target: target) {
        case .success(let hadPendingSend):
            MXLog.info("Finished retrying send, had one pending: \(hadPendingSend)")
        case .failure(let error):
            MXLog.error("Failed retrying send with error: \(error)")
        }
    }
    
    func abortSend(_ itemID: TimelineItemIdentifier, target: SendTarget) async {
        guard let eventOrTransactionID = itemID.eventOrTransactionID else {
            MXLog.error("Cannot abort sending on \(itemID).")
            return
        }
        
        MXLog.info("Abort \(target) send in \(roomID)")
        
        switch await activeTimeline.abortSend(eventOrTransactionID, target: target) {
        case .success(let hadPendingSend):
            MXLog.info("Finished aborting send, had one pending: \(hadPendingSend)")
        case .failure(let error):
            MXLog.error("Failed aborting send with error: \(error)")
        }
    }
    
    // MARK: - Sending
    
    func sendMessage(_ message: String,
                     html: String?,
                     inReplyToEventID: String?,
                     intentionalMentions: IntentionalMentions) async {
        MXLog.info("Send message in \(roomID)")
        
        switch await activeTimeline.sendMessage(message,
                                                html: html,
                                                inReplyToEventID: inReplyToEventID,
                                                intentionalMentions: intentionalMentions) {
        case .success:
            MXLog.info("Finished sending message")
            callbacks.send(.messageSentOrEdited)
            await donateSendMessageIntent()
        case .failure(let error):
            MXLog.error("Failed sending message with error: \(error)")
        }
    }
    
    func sendMedia(_ mediaInfos: [MediaInfo],
                   caption: String?,
                   galleryEnabled: Bool) async -> Result<Int, TimelineProxyError> {
        let result = await activeTimeline.sendMedia(mediaInfos, caption: caption, galleryEnabled: galleryEnabled)
        
        if case .success = result {
            callbacks.send(.messageSentOrEdited)
            callbacks.send(.witlySent) // WITLY SEAM (stays there)
        }
        
        return result
    }
    
    func sendLocation(body: String,
                      geoURI: GeoURI,
                      description: String?,
                      zoomLevel: UInt8?,
                      assetType: AssetType?) async -> Result<Void, TimelineControllerError> {
        switch await activeTimeline.sendLocation(body: body, geoURI: geoURI, description: description, zoomLevel: zoomLevel, assetType: assetType).mapError(TimelineControllerError.timelineProxyError) {
        case .success:
            callbacks.send(.messageSentOrEdited)
            callbacks.send(.witlySent) // WITLY SEAM (stays there)
            return .success(())
        case .failure(let error):
            return .failure(error)
        }
    }
    
    func sendVoiceMessage(url: URL,
                          audioInfo: MatrixRustSDK.AudioInfo,
                          waveform: [Float],
                          inReplyToEventID: String?,
                          requestHandle: @MainActor (SendAttachmentJoinHandleProtocol) -> Void) async -> Result<Void, TimelineControllerError> {
        switch await activeTimeline.sendVoiceMessage(url: url,
                                                     audioInfo: audioInfo,
                                                     waveform: waveform,
                                                     inReplyToEventID: inReplyToEventID,
                                                     requestHandle: requestHandle).mapError(TimelineControllerError.timelineProxyError) {
        case .success:
            // WITLY SEAM (typed text): no `.messageSentOrEdited`, which clears the message field. Nothing in there was sent.
            callbacks.send(.witlySent) // WITLY SEAM (stays there)
            return .success(())
        case .failure(let error):
            return .failure(error)
        }
    }
    
    // MARK: - Polls
    
    func sendSticker(_ image: ImagePack.Image) async -> Result<Void, TimelineControllerError> {
        switch await activeTimeline.sendSticker(image).mapError(TimelineControllerError.timelineProxyError) {
        case .success:
            callbacks.send(.messageSentOrEdited)
            callbacks.send(.witlySent) // WITLY SEAM (stays there)
            return .success(())
        case .failure(let error):
            return .failure(error)
        }
    }
    
    func createPoll(question: String, answers: [String], maxSelections: Int, pollKind: Poll.Kind) async -> Result<Void, TimelineControllerError> {
        switch await activeTimeline.createPoll(question: question, answers: answers, maxSelections: maxSelections, pollKind: pollKind).mapError(TimelineControllerError.timelineProxyError) {
        case .success:
            callbacks.send(.messageSentOrEdited)
            callbacks.send(.witlySent) // WITLY SEAM (stays there)
            return .success(())
        case .failure(let error):
            return .failure(error)
        }
    }
    
    func editPoll(original eventID: String, question: String, answers: [String], maxSelections: Int, pollKind: Poll.Kind) async -> Result<Void, TimelineControllerError> {
        await activeTimeline.editPoll(original: eventID, question: question, answers: answers, maxSelections: maxSelections, pollKind: pollKind).mapError(TimelineControllerError.timelineProxyError)
    }
    
    func sendPollResponse(pollStartID: String, answers: [String]) async -> Result<Void, TimelineControllerError> {
        await activeTimeline.sendPollResponse(pollStartID: pollStartID, answers: answers).mapError(TimelineControllerError.timelineProxyError)
    }
    
    func endPoll(pollStartID: String, text: String) async -> Result<Void, TimelineControllerError> {
        await activeTimeline.endPoll(pollStartID: pollStartID, text: text).mapError(TimelineControllerError.timelineProxyError)
    }
    
    // MARK: - Private
    
    /// The cancellable used to update the timeline items.
    private var updateTimelineItemsCancellable: AnyCancellable?
    private var witlyUpdatesSubscription: AnyCancellable? // WITLY SEAM (newest update)
    private var fullyReadEventIDCancellable: AnyCancellable?
    /// The controller is switching the `activeTimelineItemProvider`.
    private var isSwitchingTimelines = false
    
    /// Configures the controller to listen to `activeTimeline` for events.
    /// - Parameter clearExistingItems: Whether or not to clear any existing items before loading the timeline's contents.
    private func configureActiveTimelineItemProvider() {
        updateTimelineItemsCancellable = nil
        witlyUpdatesSubscription = nil // WITLY SEAM (newest update)
        
        fullyReadEventIDCancellable = activeTimeline.fullyReadEventIDPublisher
            .prepend(activeTimeline.fullyReadEventID)
            .removeDuplicates()
            .sink { [weak self] eventID in
                self?.witlySendFullyReadEventID(eventID) // WITLY SEAM (hidden rows)
            }
        
        isSwitchingTimelines = true
        
        // Inform the world that the initial items are loading from the store
        paginationState = TimelinePaginationState(backward: .paginating, forward: .paginating)
        callbacks.send(.isLive(activeTimelineItemProvider.kind == liveTimelineItemProvider.kind))
        
        let contentSizeChangePublisher = NotificationCenter.default.publisher(for: UIContentSizeCategory.didChangeNotification)
        let sentAgainPublisher = NotificationCenter.default.publisher(for: WitlySentAgain.changed) // WITLY SEAM (bridge notices)
        let newStartPublisher = WitlyNewStart.changes(for: roomProxy.ownUserID) // WITLY SEAM (locked-messages)
        let timelineUpdates = activeTimelineItemProvider.updatePublisher.merge(with: contentSizeChangePublisher.merge(with: sentAgainPublisher, newStartPublisher).compactMap { [weak self] _ in
            guard let activeTimelineProvider = self?.activeTimelineItemProvider else {
                return nil
            }
            
            return (activeTimelineProvider.itemProxies, activeTimelineProvider.paginationState)
        })
        
        // WITLY SEAM (newest update): with `timelineUpdates.values`, `combineLatest` drops what comes while the list is still
        // being made, and the last update may be among that. The chat then stays as it was before, until something else happens.
        let (newestUpdates, continuation) = AsyncStream<([TimelineItemProxy], TimelinePaginationState)>.makeStream(bufferingPolicy: .bufferingNewest(1))
        witlyUpdatesSubscription = timelineUpdates.sink { continuation.yield($0) }
        updateTimelineItemsCancellable = Task { [weak self] in
            for await (items, paginationState) in newestUpdates {
                // The stream still hands out what waits in it after the switch to another timeline.
                guard !Task.isCancelled else { return }
                await self?.updateTimelineItems(itemProxies: items, paginationState: paginationState)
            }
        }.asCancellable()
    }
    
    /// WITLY SEAM (hidden rows): what the last `fullyReadEventID` callback said.
    private var witlySentFullyReadEventID: String?
    
    private func witlySendFullyReadEventID(_ eventID: String?) {
        witlySentFullyReadEventID = witlyShownEventID(at: eventID)
        callbacks.send(.fullyReadEventID(witlySentFullyReadEventID))
    }
    
    private func witlyShownEventID(at eventID: String?) -> String? {
        guard let eventID else { return nil }
        return WitlyTimelineRules(ownUserID: roomProxy.ownUserID)
            .shownEventID(at: eventID, in: activeTimelineItemProvider.itemProxies, isDM: roomProxy.infoPublisher.value.isDM,
                          alsoHidden: witlyPlacedNotices.union(witlyHiddenChanges))
    }
    
    /// WITLY SEAM (bridge notices): those that stand on a message.
    private var witlyPlacedNotices = Set<String>()
    /// WITLY SEAM (no bot): its changes of people that have no row.
    private var witlyHiddenChanges = Set<String>()
    
    private func updateTimelineItems(itemProxies: [TimelineItemProxy], paginationState: TimelinePaginationState) async {
        let isNewTimeline = isSwitchingTimelines
        isSwitchingTimelines = false
        
        let isDM = roomProxy.infoPublisher.value.isDM
        let displayName = roomProxy.infoPublisher.value.displayName
        let hasPredecessor = roomProxy.predecessorRoom != nil
        
        let ownUserID = roomProxy.ownUserID
        
        // WITLY SEAM (bridge notices)
        let sentAgain = WitlySentAgain(userID: ownUserID)
        let (unanswered, answered) = (sentAgain.unanswered, sentAgain.answered)
        let (builtItems, undelivered, hiddenChanges) = await Task.detached { [timelineItemFactory, activeTimeline] in
            var newTimelineItems = [RoomTimelineItemProtocol]()
            let hiddenChanges = WitlyTimelineRules(ownUserID: ownUserID).hiddenChangesByBot(in: itemProxies) // WITLY SEAM (no bot)
            
            let collapsibleChunks = itemProxies.groupBy { $0.isItemCollapsible }
            
            for (index, collapsibleChunk) in collapsibleChunks.enumerated() {
                let isLastItem = index == collapsibleChunks.indices.last
                
                let items = collapsibleChunk.compactMap { itemProxy -> RoomTimelineItemProtocol? in
                    // WITLY SEAM (no bot)
                    if case .event(let event) = itemProxy, let eventID = event.id.eventID, hiddenChanges.contains(eventID) { return nil }
                    return self.buildTimelineItem(for: itemProxy,
                                                  isDM: isDM,
                                                  hasPredecessor: hasPredecessor,
                                                  roomDisplayName: displayName,
                                                  timelineItemFactory: timelineItemFactory,
                                                  activeTimeline: activeTimeline)
                }
                
                if items.isEmpty {
                    continue
                }
                
                if items.count == 1, let timelineItem = items.first {
                    // Don't show the read marker if it's the last item in the timeline
                    // https://github.com/matrix-org/matrix-rust-sdk/issues/1546
                    guard !(timelineItem is ReadMarkerRoomTimelineItem && isLastItem) else {
                        continue
                    }
                    
                    newTimelineItems.append(timelineItem)
                } else {
                    newTimelineItems.append(CollapsibleTimelineItem(items: items))
                }
            }
            
            let undelivered = WitlyUndeliveredNotices(in: itemProxies, ownUserID: ownUserID, unanswered: unanswered, answered: answered)
            return (WitlyTimelineRules.withoutEmptyDays(undelivered.marked(newTimelineItems)), undelivered, hiddenChanges) // WITLY SEAM (hidden rows)
        }.value
        guard !Task.isCancelled else { return } // WITLY SEAM (newest update): the chat has switched to another timeline meanwhile.
        var newTimelineItems = builtItems
        
        // Kept while idle too, so the indicator doesn't flash between pages until the start of the timeline.
        switch paginationState.backward {
        case .idle, .paginating:
            newTimelineItems.insert(PaginationIndicatorRoomTimelineItem(position: .start), at: 0)
        case .endReached:
            break
        }
        
        switch paginationState.forward {
        case .paginating:
            newTimelineItems.insert(PaginationIndicatorRoomTimelineItem(position: .end), at: newTimelineItems.count)
        case .idle, .endReached:
            break
        }
        
        timelineItems = newTimelineItems
        witlyPlacedNotices = undelivered.placed // WITLY SEAM (bridge notices)
        witlyHiddenChanges = hiddenChanges // WITLY SEAM (no bot)
        
        callbacks.send(.updatedTimelineItems(timelineItems: newTimelineItems, isSwitchingTimelines: isNewTimeline))
        // WITLY SEAM (hidden rows): the event may only be known to be hidden now that it has loaded.
        if witlySentFullyReadEventID != fullyReadEventID {
            witlySendFullyReadEventID(activeTimeline.fullyReadEventID)
        }
        self.paginationState = paginationState
        witlyTakeBackReactions(undelivered.reactions)
        witlySayWhatWasNotRemoved(undelivered.keptReactions)
    }
    
    /// WITLY SEAM (bridge notices)
    private let witlyOpenedAt = Date.now
    private var witlySaidNoticeIDs = Set<String>()
    
    /// Only what happens while the chat is open, and each once. The minute is for a phone whose clock is ahead.
    private func witlySayWhatWasNotRemoved(_ reactions: [WitlyKeptReaction]) {
        for reaction in reactions where reaction.noticedAt > witlyOpenedAt.addingTimeInterval(-60) && witlySaidNoticeIDs.insert(reaction.noticeID).inserted {
            callbacks.send(.witlyReactionFailed(words: reaction.mark.title))
        }
    }
    
    /// WITLY SEAM (bridge notices)
    private func witlyTakeBackReactions(_ eventIDs: Set<String>) {
        guard !eventIDs.isEmpty else { return }
        Task { [weak self, reactions = WitlyUndeliveredReactions(roomProxy: roomProxy, timeline: activeTimeline)] in
            if await reactions.takeBack(eventIDs) {
                self?.callbacks.send(.witlyReactionFailed(words: UntranslatedL10n.screenWitlyUndeliveredReaction))
            }
        }
    }
    
    private nonisolated func buildTimelineItem(for itemProxy: TimelineItemProxy,
                                               isDM: Bool,
                                               hasPredecessor: Bool,
                                               roomDisplayName: String?,
                                               timelineItemFactory: RoomTimelineItemFactoryProtocol,
                                               activeTimeline: TimelineProxyProtocol) -> RoomTimelineItemProtocol? {
        switch itemProxy {
        case .event(let eventTimelineItem):
            let timelineItem = timelineItemFactory.buildTimelineItem(for: eventTimelineItem, isDM: isDM)
            
            if let messageTimelineItem = timelineItem as? EventBasedMessageTimelineItemProtocol {
                // Avoid fetching this over and over again as it changes states if it keeps failing to load
                // Errors will be handled again on appearance
                fetchEventDetails(for: messageTimelineItem,
                                  refetchOnError: false,
                                  activeTimeline: activeTimeline)
            }
            
            return timelineItem
        case .virtual(let virtualItem, let uniqueID):
            switch virtualItem {
            case .dateDivider(let timestamp):
                let date = Date(timeIntervalSince1970: TimeInterval(timestamp / 1000))
                return SeparatorRoomTimelineItem(id: .virtual(uniqueID: uniqueID), timestamp: date)
            case .readMarker:
                return ReadMarkerRoomTimelineItem(id: .virtual(uniqueID: uniqueID))
            case .timelineStart:
                // We always display the timeline start item, if there is a predecessor room.
                guard !hasPredecessor else {
                    return TimelineStartRoomTimelineItem(name: roomDisplayName)
                }
                // If not we only display the timeline start item if this is not a DM.
                return isDM ? nil : TimelineStartRoomTimelineItem(name: roomDisplayName)
            }
        case .unknown:
            return nil
        }
    }
    
    private nonisolated func fetchEventDetails(for timelineItem: EventBasedMessageTimelineItemProtocol,
                                               refetchOnError: Bool,
                                               activeTimeline: TimelineProxyProtocol) {
        guard let eventID = timelineItem.id.eventID else {
            return
        }
        
        switch timelineItem.properties.replyDetails {
        case .notLoaded:
            Task { @MainActor in
                activeTimeline.fetchDetails(for: eventID)
            }
        case .error:
            if refetchOnError {
                Task { @MainActor in
                    activeTimeline.fetchDetails(for: eventID)
                }
            }
        default:
            break
        }
    }
    
    func eventTimestamp(for itemID: TimelineItemIdentifier) -> Date? {
        for itemProxy in activeTimelineItemProvider.itemProxies {
            switch itemProxy {
            case .event(let eventTimelineItemProxy):
                if eventTimelineItemProxy.id == itemID {
                    return eventTimelineItemProxy.timestamp
                }
            case .virtual:
                break
            case .unknown:
                break
            }
        }
        return nil
    }
    
    private func donateSendMessageIntent() async {
        guard let displayName = roomProxy.details.name ?? roomProxy.details.canonicalAlias, !displayName.isEmpty else {
            MXLog.error("Failed donating send message intent, room missing name or alias.")
            return
        }
        
        let groupName = INSpeakableString(spokenPhrase: displayName)
        
        // The sender tells a share made from this suggestion which account the room was used with.
        let sender = INPerson(personHandle: INPersonHandle(value: roomProxy.ownUserID, type: .unknown),
                              nameComponents: nil,
                              displayName: nil,
                              image: nil,
                              contactIdentifier: nil,
                              customIdentifier: nil,
                              isMe: true)
        
        let sendMessageIntent = INSendMessageIntent(recipients: nil,
                                                    outgoingMessageType: .outgoingMessageText,
                                                    content: nil,
                                                    speakableGroupName: groupName,
                                                    conversationIdentifier: roomProxy.id,
                                                    serviceName: nil,
                                                    sender: sender,
                                                    attachments: nil)
        
        let avatarURL: URL? = switch roomProxy.details.avatar {
        case .room(_, _, let avatarURL),
             .space(_, _, let avatarURL):
            avatarURL
        case .heroes(let userProfiles):
            userProfiles.first?.avatarURL
        case .tombstoned:
            nil
        }
        
        func addPlacehoder() {
            if let imageData = Avatars.generatePlaceholderAvatarImageData(name: displayName, id: roomProxy.id, size: .init(width: 100, height: 100)) {
                sendMessageIntent.setImage(INImage(imageData: imageData), forParameterNamed: \.speakableGroupName)
            }
        }
        
        if let avatarURL, let mediaSource = try? MediaSourceProxy(url: avatarURL, mimeType: nil) {
            // Request a generous size so the square crop of a non-square avatar keeps enough resolution.
            if case let .success(avatarData) = await mediaProvider.loadThumbnailForSource(source: mediaSource, size: .init(width: 256, height: 256)) {
                if let squareAvatarData = Self.squareAvatarImageData(from: avatarData) {
                    sendMessageIntent.setImage(INImage(imageData: squareAvatarData), forParameterNamed: \.speakableGroupName)
                } else {
                    MXLog.error("Failed processing the room avatar for the send message intent, using a placeholder.")
                    addPlacehoder()
                }
            } else {
                addPlacehoder()
            }
        } else {
            addPlacehoder()
        }
        
        let interaction = INInteraction(intent: sendMessageIntent, response: nil)
        
        do {
            try await interaction.donate()
        } catch {
            MXLog.error("Failed donating send message intent with error: \(error)")
        }
    }
}

private extension TimelineController {
    /// Media repo thumbnails are scaled, not cropped, so they keep the source's aspect
    /// ratio. The share sheet's conversation suggestions stretch the donated image to fill
    /// their circle, so centre-crop it to a square first.
    static func squareAvatarImageData(from data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        
        let side = min(image.size.width, image.size.height)
        guard side > 0 else { return nil }
        
        if image.size.width == image.size.height {
            return data
        }
        
        let format = UIGraphicsImageRendererFormat()
        // UIImage(data:) decodes at scale 1; pin the renderer to that so the
        // output isn't silently multiplied by the device's screen scale.
        format.scale = image.scale
        
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
            .pngData { _ in
                // Round the offsets to pixel boundaries so the crop is a straight
                // copy rather than resampling (and softening) the whole image.
                image.draw(at: CGPoint(x: ((side - image.size.width) / 2).rounded(),
                                       y: ((side - image.size.height) / 2).rounded()))
            }
    }
}

private nonisolated extension TimelineItemProxy {
    var isItemCollapsible: Bool {
        if case let .event(eventItem) = self {
            switch eventItem.content {
            case .profileChange, .roomMembership, .state:
                return true
            default:
                return false
            }
        }
        
        return false
    }
}

private extension TimelineItemProviderProtocol {
    func containsEvent(_ eventID: String) -> Bool {
        itemProxies.contains { item in
            guard case let .event(eventItem) = item else { return false }
            return eventItem.id.eventID == eventID
        }
    }
}
