//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// A chat in the inbox.
struct WitlyInboxRow: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let room: HomeScreenRoom
    let mediaProvider: MediaProviderProtocol?
    var isSelected = false
    /// Its buttons take the end of the row, so only the picture and the start of the words are left.
    var isShort = false
    /// It stands by itself over the list, with its menu.
    var isHeld = false
    /// The finger comes down on the row, and goes.
    var onPress: (Bool) -> Void = { _ in }
    let action: () -> Void
    
    @ScaledMetric(relativeTo: .footnote) private var countHeight = 22
    @ScaledMetric(relativeTo: .footnote) private var dotSize = 10
    
    private var isTextHuge: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
    
    /// New messages in a muted chat are marked, but don't stand out.
    private var isUnread: Bool {
        room.isHighlighted
    }
    
    private var background: Color {
        isHeld ? WitlyTokens.input : isSelected ? accent.tint : WitlyTokens.paper
    }
    
    private var count: String? {
        guard isUnread, room.badges.notificationCount > 0 else { return nil }
        return room.badges.notificationCount > 99 ? "99+" : "\(room.badges.notificationCount)"
    }
    
    var body: some View {
        Button(action: action) {
            HStack(alignment: isTextHuge ? .top : .center, spacing: isShort ? 10 : 14) {
                WitlyInboxPicture(room: room, mediaProvider: mediaProvider, size: isShort ? 42 : 54, background: background)
                    .padding(.vertical, WitlyTokens.Space.insideRowVertical)
                
                summary
                    .padding(.vertical, WitlyTokens.Space.insideRowVertical)
                    .padding(.trailing, WitlyTokens.Space.screenEdge)
                    .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
                    .overlay(alignment: .bottom) {
                        if !isHeld {
                            WitlyInboxDivider()
                        }
                    }
            }
            .padding(.leading, isHeld ? 12 : WitlyTokens.Space.screenEdge)
            .accessibilityElement(children: .combine)
            // An unknown app isn't named.
            .accessibilityValue(room.platform.displayName ?? "")
        }
        .buttonStyle(WitlyInboxRowStyle(background: background, onPress: onPress))
        .accessibilityIdentifier(A11yIdentifiers.homeScreen.roomName(room.name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    @ViewBuilder
    private var summary: some View {
        if isShort {
            VStack(alignment: .leading, spacing: 4) {
                name.lineLimit(1)
                preview
            }
        } else if isTextHuge {
            VStack(alignment: .leading, spacing: 4) {
                name.lineLimit(2)
                HStack(spacing: 7) {
                    time
                    marks
                    badge
                }
                preview
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    name.lineLimit(1)
                    marks
                    Spacer(minLength: 0)
                    time
                }
                HStack(spacing: 7) {
                    preview
                    Spacer(minLength: 0)
                    badge
                }
            }
        }
    }
    
    private var name: some View {
        // Beside the name, as in today's inbox.
        Text(room.statusEmoji.map { "\(room.name) \($0)" } ?? room.name)
            .font(WitlyTokens.Fonts.bodyStrong)
            .foregroundStyle(WitlyTokens.ink)
            .multilineTextAlignment(.leading)
    }
    
    @ViewBuilder
    private var marks: some View {
        if room.isFavourite {
            CompoundIcon(\.favouriteSolid, size: .custom(15), relativeTo: WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(accent.text)
                .accessibilityLabel(L10n.commonFavourited)
        }
        if room.badges.isMuteShown {
            CompoundIcon(\.notificationsOff, size: .custom(15), relativeTo: WitlyTokens.Fonts.bodyStrong)
                // In the accent it would look like an error.
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityLabel(L10n.a11yNotificationsMuted)
        }
    }
    
    @ViewBuilder
    private var time: some View {
        if let timestamp = room.timestamp {
            Text(timestamp)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(isUnread ? accent.text : WitlyTokens.muted)
                .lineLimit(1)
                .fixedSize()
        }
    }
    
    @ViewBuilder
    private var preview: some View {
        if let draft = room.witlyDraft {
            Text(draftLine(draft))
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(isUnread ? WitlyTokens.ink : WitlyTokens.muted)
                .lineLimit(previewLines)
                .multilineTextAlignment(.leading)
        } else {
            lastMessage
        }
    }
    
    private var previewLines: Int {
        isShort ? 1 : isTextHuge ? 3 : 2
    }
    
    private var lastMessage: some View {
        HStack(alignment: .top, spacing: 4) {
            switch room.lastMessageState {
            case .sending:
                CompoundIcon(\.time, size: .custom(16), relativeTo: WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.muted)
                    .accessibilityLabel(L10n.commonSending)
            case .failed:
                CompoundIcon(\.errorSolid, size: .custom(16), relativeTo: WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.danger)
                    // The text says it.
                    .accessibilityHidden(true)
            case nil:
                EmptyView()
            }
            
            if let message = room.displayedLastMessage {
                Text(message)
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(room.lastMessageState == .failed ? WitlyTokens.danger : isUnread ? WitlyTokens.ink : WitlyTokens.muted)
                    .lineLimit(previewLines)
                    .multilineTextAlignment(.leading)
            }
        }
    }
    
    @ViewBuilder
    private var badge: some View {
        if let count {
            Text(count)
                .font(WitlyTokens.Fonts.count)
                .foregroundStyle(accent.onFill)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6)
                .frame(minWidth: countHeight, minHeight: countHeight)
                .background(accent.fill, in: .capsule)
                .accessibilityLabel(WitlyInbox.unreadCountLabel(Int(room.badges.notificationCount)))
        } else if room.badges.isDotShown {
            // Unread without a number: marked by hand, or muted.
            Circle()
                .fill(isUnread ? accent.fill : WitlyTokens.muted)
                .frame(width: dotSize, height: dotSize)
                .accessibilityLabel(L10n.a11yNotificationsNewMessages)
        }
    }
    
    private func draftLine(_ draft: String) -> AttributedString {
        var line = AttributedString(UntranslatedL10n.screenWitlyInboxDraft)
        line.foregroundColor = accent.text
        return line + AttributedString(" \(draft)")
    }
}

/// The picture of a chat, with the logo of its app.
struct WitlyInboxPicture: View {
    let room: HomeScreenRoom
    let mediaProvider: MediaProviderProtocol?
    let size: CGFloat
    /// What it stands on.
    let background: Color
    
    var body: some View {
        RoomAvatarImage(avatar: room.avatar, avatarSize: .custom(size), mediaProvider: mediaProvider)
            // The words need the room when they are large.
            .dynamicTypeSize(.large)
            .witlyAppLogo(of: room.platform, on: background)
            .accessibilityHidden(true)
    }
}

/// A chat that hasn't been loaded yet.
struct WitlyInboxPlaceholderRow: View {
    var body: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(WitlyTokens.soft)
                .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 10) {
                Capsule().frame(width: 130, height: 12)
                Capsule().frame(width: 210, height: 10)
            }
            .foregroundStyle(WitlyTokens.soft)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .overlay(alignment: .bottom) { WitlyInboxDivider() }
        }
        .padding(.leading, WitlyTokens.Space.screenEdge)
    }
}

private struct WitlyInboxDivider: View {
    @Environment(\.pixelLength) private var pixelLength
    
    var body: some View {
        WitlyTokens.edge.frame(height: pixelLength)
    }
}

private struct WitlyInboxRowStyle: ButtonStyle {
    let background: Color
    let onPress: (Bool) -> Void
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? WitlyTokens.soft : background)
            .contentShape(.rect)
            .onChange(of: configuration.isPressed) { _, isPressed in onPress(isPressed) }
    }
}
