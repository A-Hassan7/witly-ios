//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks

/// The invented chats as Element's own screens take them, on top of Element's mocks.
extension WitlyMadeUp.Chat {
    var summary: RoomSummary {
        let last = messages.last
        let sender = last?.sender.map { isGroup ? $0.name : nil } ?? "You"
        let room = RoomSDKMock(.init(membership: .joined))
        room.loadComposerDraftThreadRootReturnValue = draft.map { ComposerDraft(plainText: $0, htmlText: nil, draftType: .newMessage, attachments: []) }
        return RoomSummary(room: room,
                           id: id,
                           joinRequestType: nil,
                           isJoined: true,
                           name: name,
                           isDirect: !isGroup,
                           isSpace: false,
                           avatarURL: nil,
                           heroes: isGroup ? [] : people.map { UserProfile(userID: $0.id, displayName: $0.name) },
                           // With the user and, in a chat from another app, the bridge's bot.
                           activeMembersCount: UInt(people.count + (platform == .unknown ? 1 : 2)),
                           lastMessage: last.map { AttributedString([sender, $0.text].compactMap(\.self).joined(separator: ": ")) },
                           lastMessageDate: last?.date,
                           lastMessageState: nil,
                           unreadMessagesCount: UInt(unread),
                           unreadMentionsCount: 0,
                           unreadNotificationsCount: isMuted ? 0 : UInt(unread),
                           notificationMode: isMuted ? .mute : .allMessages,
                           canonicalAlias: nil,
                           alternativeAliases: [],
                           hasOngoingCall: false,
                           activeCallIntent: nil,
                           isMarkedUnread: false,
                           isFavourite: isFavourite,
                           isTombstoned: false,
                           platform: platform)
    }
    
    var timelineItems: [RoomTimelineItemProtocol] {
        [SeparatorRoomTimelineItem(id: .virtual(uniqueID: .init("\(id)-today")), timestamp: messages.first?.date ?? .now)] + messages.map { message in
            TextRoomTimelineItem(id: .event(uniqueID: .init(message.id), eventOrTransactionID: .eventID(message.id)),
                                 timestamp: message.date,
                                 isOutgoing: message.sender == nil,
                                 isEditable: message.sender == nil,
                                 canBeRepliedTo: true,
                                 sender: .init(id: (message.sender ?? WitlyMadeUp.me).id, displayName: (message.sender ?? WitlyMadeUp.me).name),
                                 content: .init(body: message.text))
        }
    }
    
    /// With `WITLY_CHAT=reading` the first chat is only for reading.
    var roomProxy: JoinedRoomProxyMock {
        infoRoomProxy(canWrite: id != WitlyMadeUp.chats[0].id || ProcessInfo.witlySetting("WITLY_CHAT") != "reading")
    }
    
    /// - Parameters:
    ///   - isAdmin: whether the user may change the chat, which anyone can ask to join.
    ///   - hasPins: whether the first messages are pinned.
    ///   - hasPhotos: whether somebody sent some.
    ///   - hasPoll: whether somebody made one.
    ///   - canWrite: whether the user may send messages.
    func infoRoomProxy(isAdmin: Bool = false, hasPins: Bool = false, hasPhotos: Bool = true, hasPoll: Bool = false, canWrite: Bool = true) -> JoinedRoomProxyMock {
        let me = RoomMemberProxyMock(with: .init(userID: WitlyMadeUp.me.id, displayName: WitlyMadeUp.me.name, membership: .join,
                                                 powerLevel: .init(value: isAdmin ? 100 : 0)))
        let members = [me] + people.map { RoomMemberProxyMock(with: .init(userID: $0.id, displayName: $0.name, membership: .join)) }
        members.forEach { $0.isServiceMember = false }
        let pinned = hasPins ? messages.prefix(3) : []
        let roomProxy = JoinedRoomProxyMock(.init(id: id, name: name, topic: isGroup ? WitlyMadeUp.topic : nil, isDirect: !isGroup, hasOngoingCall: false, pinnedEventIDs: Set(pinned.map(\.id)),
                                                  timelineStartReached: true, members: members, heroes: isGroup ? [] : Array(members.dropFirst()),
                                                  ownUserID: WitlyMadeUp.me.id, joinRule: isAdmin ? .knock : .invite,
                                                  powerLevelsConfiguration: .init(canUserSendMessage: canWrite)))
        (roomProxy.infoPublisher.value as? RoomInfoProxyMock)?.isFavourite = isFavourite
        if platform != .unknown {
            // The bridge's bot makes the chats from its app.
            (roomProxy.infoPublisher.value as? RoomInfoProxyMock)?.creators = ["@\(platform.rawValue)bot:example.com"]
        }
        // Element's mock has no answer for it, and stops the app once something is typed.
        roomProxy.saveDraftThreadRootEventIDReturnValue = .success(())
        // Nor for this one, which is asked before a chat opens at a message. `ClientProxyMock` gives its own chats the same.
        roomProxy.loadOrFetchEventDetailsForReturnValue = .success(TimelineEventSDKMock())
        roomProxy.answerChatInfo(pins: Array(pinned), hasPhotos: hasPhotos)
        if hasPoll {
            roomProxy.timeline = TimelineProxyMock(.init(timelineItemProvider: SignallingTimelineItemProviderMock(itemProxies: [WitlyMadeUp.pollMessage])))
        }
        return roomProxy
    }
}

@MainActor
extension JoinedRoomProxyMock {
    /// The pins and photos that chat info asks a chat for. Without an answer to that the mock stops the app.
    func answerChatInfo(pins: [WitlyMadeUp.Message] = [], hasPhotos: Bool = true) {
        let pins = SignallingTimelineItemProviderMock(itemProxies: pins.map { .mockOwnMessage($0.text) })
        pinnedEventsTimelineReturnValue = .success(TimelineProxyMock(.init(timelineItemProvider: pins)))
        let photos = SignallingTimelineItemProviderMock(itemProxies: hasPhotos ? WitlyMadeUp.photoMessages : [],
                                                        paginationState: .init(backward: .endReached, forward: .endReached))
        messageFilteredTimelineFocusAllowedMessageTypesPresentationReturnValue = .success(TimelineProxyMock(.init(timelineItemProvider: photos)))
    }
}

extension WitlyMadeUp.Message {
    var date: Date {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: .now) ?? .now
    }
}

extension WitlyMadeUp {
    /// As on the phone, what was typed in a chat is there again when it is opened the next time.
    private final class KeptDrafts {
        private var drafts: [String: ComposerDraft] = [:]
        
        func keep(for roomProxy: JoinedRoomProxyMock) -> JoinedRoomProxyMock {
            let id = roomProxy.id
            roomProxy.saveDraftThreadRootEventIDClosure = { draft, _ in
                self.drafts[id] = draft
                return .success(())
            }
            roomProxy.loadDraftThreadRootEventIDClosure = { _ in .success(self.drafts[id]) }
            roomProxy.clearDraftThreadRootEventIDClosure = { _ in
                self.drafts[id] = nil
                return .success(())
            }
            return roomProxy
        }
    }
    
    static var clientProxy: ClientProxyMock {
        let provider = { RoomSummaryProviderMock(.init(state: .loaded(chats.map(\.summary)))) }
        let clientProxy = ClientProxyMock(.init(userID: me.id, deviceID: "MADEUP", displayName: me.name, roomSummaryProvider: provider()))
        clientProxy.alternateRoomSummaryProvider = provider()
        clientProxy.staticRoomSummaryProvider = provider()
        clientProxy.globalSearchSummaryProvider = roomList(chats.map(\.summary))
        // The mock's own never finishes, as if chats were still coming in.
        clientProxy.platformIndex = platformIndex(chats.map(\.summary))
        let drafts = KeptDrafts()
        clientProxy.roomForIdentifierClosure = { id in chats.first { $0.id == id }.map { .joined(drafts.keep(for: $0.roomProxy)) } }
        return clientProxy
    }
    
    /// Opens each chat on its own messages.
    static var timelineControllerFactory: TimelineControllerFactoryMock {
        let factory = TimelineControllerFactoryMock(.init())
        factory.buildTimelineControllerRoomProxyInitialFocussedEventIDTimelineItemFactoryMediaProviderClosure = { roomProxy, _, _, _ in
            let hasFiles = roomProxy.id == chats[0].id && ProcessInfo.witlySetting("WITLY_CHAT") == "files"
            let items = hasFiles ? messagesWithFiles : chats.first { $0.id == roomProxy.id }?.timelineItems ?? []
            let timelineController = TimelineControllerMock(.init(roomProxy: roomProxy, timelineItems: items,
                                                                  paginationState: .init(backward: .endReached, forward: .endReached)))
            showSentPictures(of: roomProxy, in: timelineController)
            return timelineController
        }
        factory.buildPinnedEventsTimelineControllerRoomProxyTimelineItemFactoryMediaProviderClosure = { roomProxy, _, _ in
            let items = chats.first { $0.id == roomProxy.id }.map(pinnedItems) ?? []
            return .success(timelineController(kind: .pinned, items: items, roomProxy: roomProxy))
        }
        factory.buildMessageFilteredTimelineControllerFocusAllowedMessageTypesPresentationRoomProxyTimelineItemFactoryMediaProviderClosure = { _, types, _, roomProxy, _, _ in
            .success(timelineController(kind: .media(.mediaFilesScreen), items: types.contains(.image) ? mediaItems : fileItems, roomProxy: roomProxy))
        }
        return factory
    }
    
    /// A picture that is sent shows at the end of its chat. With `WITLY_SEND=failed` it says "Not sent".
    private static func showSentPictures(of roomProxy: JoinedRoomProxyProtocol, in timelineController: TimelineControllerMock) {
        let isFailed = ProcessInfo.witlySetting("WITLY_SEND") == "failed"
        timelineController.pendingSendTargetForReturnValue = .event
        let timeline = roomProxy.timeline as? TimelineProxyMock
        let show = { [weak timelineController, roomID = roomProxy.id] (url: URL, imageInfo: ImageInfo, heldID: String?) in
            guard let timelineController, let source = try? MediaSourceProxy(url: .mockMXCImage, mimeType: "image/jpeg") else { return }
            let held = heldID.flatMap { id in timelineController.timelineItems.first { $0.id.eventID == id } as? EventBasedTimelineItemProtocol }
            let id = "sent-\(timelineController.timelineItems.count)"
            let item = ImageRoomTimelineItem(id: .event(uniqueID: .init(id), eventOrTransactionID: isFailed ? .transactionID(id) : .eventID("$\(id)")),
                                             timestamp: .now, isOutgoing: true, isEditable: false, canBeRepliedTo: !isFailed,
                                             sender: .init(id: me.id, displayName: me.name),
                                             content: .init(filename: url.lastPathComponent, source: source, imageInfo: imageInfo),
                                             properties: .init(replyDetails: held.flatMap { WitlyPopularReply(to: $0, in: roomID)?.details },
                                                               deliveryStatus: isFailed ? .sendingFailed(.unknown(reason: nil)) : .sent))
            timelineController.timelineItems.append(item)
            timelineController.callbacks.send(.updatedTimelineItems(timelineItems: timelineController.timelineItems, isSwitchingTimelines: false))
        }
        timeline?.sendImageUrlThumbnailURLImageInfoCaptionRequestHandleClosure = { url, _, imageInfo, _, _ in
            show(url, imageInfo, nil)
            return .success(())
        }
        timeline?.witlySendImageUrlThumbnailURLImageInfoCaptionInReplyToEventIDClosure = { url, _, imageInfo, _, heldID in
            show(url, imageInfo, heldID)
            return .success(())
        }
    }
}
#endif
