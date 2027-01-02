//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Foundation
import Intents
import MatrixRustSDK
import SwiftUI
import UserNotifications
import Version

nonisolated struct NotificationContentBuilder {
    let messageEventStringBuilder: RoomMessageEventStringBuilder
    let userSession: NSEUserSessionProtocol
    /// Whether another signed in account has joined the notification's room too.
    let isRoomJoinedByOtherAccounts: Bool
    
    /// Process the given notification item proxy
    /// - Parameters:
    ///   - notificationItem: The notification item
    ///   - mediaProvider: Media provider to process also media. May be passed nil to ignore media operations.
    ///   - witlySentAt: When the message was sent, for one that couldn't be read.
    /// - Returns: A notification content object if the notification should be displayed. Otherwise nil.
    func process(notificationContent: inout UNMutableNotificationContent,
                 notificationItem: NotificationItemProxyProtocol,
                 mediaProvider: MediaProviderProtocol,
                 witlySentAt: Date? = nil) async {
        notificationContent.receiverID = notificationItem.receiverID
        notificationContent.roomID = notificationItem.roomID
        notificationContent.threadRootEventID = notificationItem.threadRootEventID
        
        switch notificationItem.event {
        case .timeline(let event):
            notificationContent.eventID = event.eventId()
            notificationContent.eventDate = Date(timeIntervalSince1970: TimeInterval(event.timestamp()) / 1000)
        case .invite:
            notificationContent.eventID = nil
        case .none:
            // WITLY SEAM (alerts): keeps the ID from the push, so that it goes away once the message is read or deleted.
            notificationContent.eventDate = witlySentAt
        }
        
        // So that the UI groups notification that are received for the same room but also for the same user
        // WITLY SEAM (alerts): one stack for each chat, also with threads.
        let threadIdentifier = "\(notificationItem.receiverID)\(notificationItem.roomID)"
        // Removing the @ fixes an iOS bug where the notification crashes if the mute button is tapped
        notificationContent.threadIdentifier = threadIdentifier.replacingOccurrences(of: "@", with: "")
        
        MXLog.info("isNoisy: \(notificationItem.isNoisy)")
        // WITLY SEAM (alerts): no sound for an old message, nor for Instagram's own lines.
        let isOld = notificationContent.eventDate.map { WitlyAlert.isSilent(sentAt: $0) } ?? false
        notificationContent.sound = notificationItem.isNoisy && !isOld && !witlyIsInstagramLine(notificationItem) ? userSession.userSettings.account.notificationSound : nil
        
        switch notificationItem.event {
        case .none:
            await witlyProcess(&notificationContent, notificationItem, text: nil, mediaProvider: mediaProvider)
        case .invite:
            await processInvited(notificationContent: &notificationContent,
                                 notificationItem: notificationItem,
                                 mediaProvider: mediaProvider)
        case .timeline(let event):
            switch try? event.content() {
            case .messageLike(let messageContent):
                // WITLY SEAM (alerts): the words first, as a picture can take longer than the extension has.
                await witlyProcess(&notificationContent, notificationItem, text: witlyText(of: messageContent, from: notificationItem), mediaProvider: mediaProvider)
                
                if case .roomMessage(let messageType, _) = messageContent, userSession.userSettings.account.witlyShowsMessageText {
                    await processRoomMessage(notificationContent: &notificationContent,
                                             notificationItem: notificationItem,
                                             messageType: messageType,
                                             mediaProvider: mediaProvider)
                }
            case .state(let stateContent):
                switch stateContent {
                case .beaconInfo:
                    await witlyProcess(&notificationContent, notificationItem, text: L10n.notificationLiveLocationStartedBody, mediaProvider: mediaProvider)
                default:
                    await witlyProcess(&notificationContent, notificationItem, text: nil, mediaProvider: mediaProvider)
                }
            case .none:
                await witlyProcess(&notificationContent, notificationItem, text: nil, mediaProvider: mediaProvider)
            }
        }
        
        switch notificationItem.event {
        case .invite:
            break // Its receiver hasn't joined the room yet.
        case .timeline, .none:
            if isRoomJoinedByOtherAccounts {
                // The room alone doesn't tell which of the accounts in it received the notification.
                notificationContent.body = "(\(notificationItem.receiverID))\n\(notificationContent.body)"
            }
        }
    }
    
    // MARK: - Private
    
    /// WITLY SEAM (alerts): title, text and picture of every notification but an invitation's.
    /// - Parameter text: Nil for a message that can't be read.
    private func witlyProcess(_ notificationContent: inout UNMutableNotificationContent,
                              _ notificationItem: NotificationItemProxyProtocol,
                              text: String?,
                              mediaProvider: MediaProviderProtocol) async {
        let alert = WitlyAlert(of: notificationItem, text: text, showsText: userSession.userSettings.account.witlyShowsMessageText,
                               isInstagramLine: witlyIsInstagramLine(notificationItem))
        notificationContent.title = alert.title
        notificationContent.subtitle = ""
        notificationContent.body = alert.body
        notificationContent.categoryIdentifier = NotificationConstants.Category.message
        
        // Without a chat there is no picture.
        guard notificationItem.event != nil || !notificationItem.roomDisplayName.isEmpty else { return }
        
        // iOS puts the name of who sent it where the title was, and that of a group below. So a group is who sent it.
        let isPerson = notificationItem.isDM && !notificationItem.senderID.isEmpty && !WitlyAlert.isFromBot(notificationItem)
        await addCommunicationContext(notificationContent: &notificationContent,
                                      senderID: isPerson ? notificationItem.senderID : notificationItem.roomID,
                                      senderAvatarDisplayName: alert.title,
                                      senderDisplayName: alert.title,
                                      icon: .init(mediaSource: isPerson ? notificationItem.senderAvatarMediaSource : notificationItem.roomAvatarMediaSource,
                                                  groupInfo: nil),
                                      mediaProvider: mediaProvider)
    }
    
    /// WITLY SEAM (alerts)
    private func witlyIsInstagramLine(_ item: NotificationItemProxyProtocol) -> Bool {
        guard case .timeline(let event) = item.event,
              case let .messageLike(.roomMessage(message, _)) = try? event.content() else { return false }
        return WitlyAlert.isInstagramLine(message, from: item.senderID, ownUserID: item.receiverID)
    }
    
    /// WITLY SEAM (alerts): nil for a message that can't be read.
    private func witlyText(of content: MessageLikeEventContent, from item: NotificationItemProxyProtocol) -> String? {
        switch content {
        case .roomMessage(let message, _):
            let name = WitlyPersonName.shown(item.senderDisplayName, of: item.senderID)
            let message = WitlyAlert.isFromBot(item) ? message.witlyWithoutSender : message
            return WitlyAlert.noticeText(of: message, from: item)
                ?? String(messageEventStringBuilder.buildAttributedString(for: message, senderDisplayName: name, isOutgoing: false).characters)
        case .sticker: return L10n.commonSticker
        case .poll(let question): return L10n.commonPollSummary(question)
        case .callInvite: return L10n.commonUnsupportedCall
        case .rtcNotification: return L10n.notificationIncomingCall
        default: return nil
        }
    }
    
    private func processInvited(notificationContent: inout UNMutableNotificationContent,
                                notificationItem: NotificationItemProxyProtocol,
                                mediaProvider: MediaProviderProtocol) async {
        notificationContent.categoryIdentifier = NotificationConstants.Category.invite
        
        notificationContent.body = if notificationItem.isDM {
            L10n.notificationInviteBody
        } else if notificationItem.isRoomSpace {
            L10n.notificationSpaceInviteBody
        } else {
            L10n.notificationRoomInviteBody
        }
        
        let name = notificationItem.senderDisplayName ?? notificationItem.roomDisplayName
        let groupInfo = NotificationIcon.GroupInfo(avatarDisplayName: notificationItem.roomDisplayName,
                                                   displayName: notificationItem.roomDisplayName,
                                                   id: notificationItem.roomID)
        await addCommunicationContext(notificationContent: &notificationContent,
                                      senderID: notificationItem.senderID,
                                      senderAvatarDisplayName: name,
                                      senderDisplayName: name,
                                      icon: .init(mediaSource: notificationItem.isDM ? notificationItem.senderAvatarMediaSource : notificationItem.roomAvatarMediaSource,
                                                  groupInfo: notificationItem.isDM ? nil : groupInfo),
                                      forcePlaceholder: userSession.inviteAvatarsVisibility == .off,
                                      mediaProvider: mediaProvider)
    }
    
    /// WITLY SEAM (alerts): only the attachment, as `witlyProcess` has set the words.
    private func processRoomMessage(notificationContent: inout UNMutableNotificationContent,
                                    notificationItem: NotificationItemProxyProtocol,
                                    messageType: MessageType,
                                    mediaProvider: MediaProviderProtocol) async {
        let timelineMediaVisibility = await userSession.mediaPreviewVisibility
        guard timelineMediaVisibility == .on ||
            (timelineMediaVisibility == .private && notificationItem.isRoomPrivate)
        else {
            return
        }
        
        switch messageType {
        case .image(content: let content):
            await addMediaAttachment(notificationContent: &notificationContent,
                                     using: mediaProvider,
                                     mediaSource: .init(source: content.source,
                                                        mimeType: content.info?.mimetype))
        case .audio(content: let content):
            await addMediaAttachment(notificationContent: &notificationContent,
                                     using: mediaProvider,
                                     mediaSource: .init(source: content.source,
                                                        mimeType: content.info?.mimetype))
        case .video(content: let content):
            await addMediaAttachment(notificationContent: &notificationContent,
                                     using: mediaProvider,
                                     mediaSource: .init(source: content.source,
                                                        mimeType: content.info?.mimetype))
        case .gallery(content: let content):
            // A notification can only show one attachment, so the gallery is represented by its first.
            if let mediaSource = content.itemtypes.firstPreviewableMediaSource {
                await addMediaAttachment(notificationContent: &notificationContent,
                                         using: mediaProvider,
                                         mediaSource: mediaSource)
            }
        default:
            break
        }
    }
    
    private func addMediaAttachment(notificationContent: inout UNMutableNotificationContent,
                                    using mediaProvider: MediaProviderProtocol,
                                    mediaSource: MediaSourceProxy) async {
        switch await mediaProvider.loadFileFromSource(mediaSource) {
        case .success(let file):
            do {
                guard let url = file.url else {
                    MXLog.error("Couldn't add media attachment: URL is nil")
                    return
                }
                
                let identifier = ProcessInfo.processInfo.globallyUniqueString
                let newURL = try FileManager.default.copyFileToTemporaryDirectory(file: url, with: "\(identifier).\(url.pathExtension)")
                let attachment = try UNNotificationAttachment(identifier: identifier,
                                                              url: newURL,
                                                              options: nil)
                
                notificationContent.attachments.append(attachment)
            } catch {
                MXLog.error("Couldn't add media attachment:: \(error)")
                return
            }
        case .failure(let error):
            MXLog.error("Couldn't load the file for media attachment: \(error)")
        }
    }
    
    private func addCommunicationContext(notificationContent: inout UNMutableNotificationContent,
                                         senderID: String,
                                         senderAvatarDisplayName: String,
                                         senderDisplayName: String,
                                         icon: NotificationIcon,
                                         forcePlaceholder: Bool = false,
                                         mediaProvider: MediaProviderProtocol) async {
        var fetchedImage: INImage?
        let image: INImage
        if !forcePlaceholder,
           let mediaSource = icon.mediaSource {
            switch await mediaProvider.loadThumbnailForSource(source: mediaSource, size: .init(width: 100, height: 100)) {
            case .success(let data):
                fetchedImage = INImage(imageData: data)
            case .failure(let error):
                MXLog.error("Couldn't add sender icon: \(error)")
            }
        }
        
        if let fetchedImage {
            image = fetchedImage
        } else if let data = await Self.getPlaceholderAvatarImageData(name: icon.groupInfo?.avatarDisplayName ?? senderAvatarDisplayName,
                                                                      id: icon.groupInfo?.id ?? senderID) {
            image = INImage(imageData: data)
        } else {
            image = INImage(named: "")
        }
        
        let senderHandle = INPersonHandle(value: senderID, type: .unknown)
        let sender = INPerson(personHandle: senderHandle,
                              nameComponents: nil,
                              displayName: senderDisplayName,
                              image: !icon.shouldDisplayAsGroup ? image : nil,
                              contactIdentifier: nil,
                              customIdentifier: nil)
        
        // The account that received the notification, so a share made from its suggestion uses that account.
        let meHandle = INPersonHandle(value: notificationContent.receiverID, type: .unknown)
        let me = INPerson(personHandle: meHandle, nameComponents: nil, displayName: nil, image: nil, contactIdentifier: nil, customIdentifier: nil, isMe: true)
        
        // A group name and a second recipient are required to show the group name as subtitle.
        var speakableGroupName: INSpeakableString?
        var recipients = [me]
        if let groupInfo = icon.groupInfo {
            speakableGroupName = INSpeakableString(spokenPhrase: groupInfo.displayName)
            recipients = [sender, me]
        }
        
        let intent = INSendMessageIntent(recipients: recipients,
                                         outgoingMessageType: .outgoingMessageText,
                                         content: nil,
                                         speakableGroupName: speakableGroupName,
                                         conversationIdentifier: notificationContent.roomID,
                                         serviceName: nil,
                                         sender: sender,
                                         attachments: nil)
        if speakableGroupName != nil {
            intent.setImage(image, forParameterNamed: \.speakableGroupName)
        }
        
        // Use the intent to initialize the interaction.
        let interaction = INInteraction(intent: intent, response: nil)
        
        // Interaction direction is incoming because the user is
        // receiving this message.
        interaction.direction = .incoming
        
        // Donate the interaction before updating notification content.
        if !ProcessInfo.isRunningTests {
            try? await interaction.donate()
        }
        
        // Update notification content before displaying the
        // communication notification.
        if let updatedContent = try? notificationContent.updating(from: intent) {
            // swiftlint:disable:next force_cast
            let content = updatedContent.mutableCopy() as! UNMutableNotificationContent
            notificationContent = content
        }
    }
    
    @MainActor
    static func getPlaceholderAvatarImageData(name: String, id: String) async -> Data? {
        // The version value is used in case the design of the placeholder is updated to force a replacement
        let prefix = "notification_placeholderV9"
        
        let fileName = "\(prefix)_\(name)_\(id).png"
        if let data = try? Data(contentsOf: URL.temporaryDirectory.appendingPathComponent(fileName)) {
            MXLog.info("Found existing notification icon placeholder")
            return data
        }
        
        MXLog.info("Generating notification icon placeholder")
        
        let data = Avatars.generatePlaceholderAvatarImageData(name: name, id: id, size: .init(width: 50, height: 50))
        
        if let data {
            do {
                // cache image data
                try FileManager.default.writeDataToTemporaryDirectory(data: data, fileName: fileName)
            } catch {
                MXLog.error("Could not store placeholder image")
                return data
            }
        }
        
        return data
    }
}

private nonisolated struct NotificationIcon {
    struct GroupInfo {
        let avatarDisplayName: String
        let displayName: String
        let id: String
    }
    
    let mediaSource: MediaSourceProxy?
    /// Required as the key to set images for groups
    let groupInfo: GroupInfo?
    
    var shouldDisplayAsGroup: Bool {
        groupInfo != nil
    }
}

private nonisolated extension [GalleryItemType] {
    /// The media source of the first attachment that a notification is able to show, skipping the
    /// types that it can't such as documents.
    var firstPreviewableMediaSource: MediaSourceProxy? {
        for itemType in self {
            switch itemType {
            case .image(let content):
                return .init(source: content.source, mimeType: content.info?.mimetype)
            case .video(let content):
                return .init(source: content.source, mimeType: content.info?.mimetype)
            case .audio(let content):
                return .init(source: content.source, mimeType: content.info?.mimetype)
            case .file, .other:
                continue
            }
        }
        
        return nil
    }
}
