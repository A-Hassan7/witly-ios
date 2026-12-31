//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Who a chat is with and in which app, in its top bar. Without a connection it says so in place of the app.
struct WitlyChatTitle: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let name: String
    let avatar: RoomAvatar
    let details: RoomHeaderView.DMRecipientDetails
    let mediaProvider: MediaProviderProtocol?
    
    private var line: WitlyChatLine {
        .init(platform: viewModel.platform, hasNoSignal: viewModel.hasNoSignal)
    }
    
    var body: some View {
        HStack(spacing: 10) {
            RoomAvatarImage(avatar: avatar, avatarSize: .custom(40), mediaProvider: mediaProvider)
                .accessibilityHidden(true)
                .accessibilityIdentifier(A11yIdentifiers.roomScreen.avatar)
            
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(name)
                        .font(WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(WitlyTokens.ink)
                    if let statusEmoji = details.statusEmoji {
                        Text(String(statusEmoji))
                            .font(WitlyTokens.Fonts.body)
                    }
                    // Says that somebody's identity is confirmed, or no longer is.
                    if let verification = details.verification {
                        VerificationBadge(verificationState: verification, size: .xSmall, relativeTo: WitlyTokens.Fonts.bodyStrong)
                    }
                }
                if let text = line.text {
                    HStack(spacing: 5) {
                        WitlyAppLogo(platform: viewModel.platform, size: 17)
                        Text(text)
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                            .accessibilityLabel(line.spoken)
                    }
                }
            }
            .lineLimit(1)
        }
        // The bar doesn't grow with the text, so holding it shows the text large.
        .dynamicTypeSize(.large)
        .accessibilityShowsLargeContentViewer {
            Text(line.text.map { "\(name)\n\($0)" } ?? name)
        }
        // One stop for VoiceOver, with the name, the app and "No signal".
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11yIdentifiers.roomScreen.name)
        .background { WitlyChatPlaceView() }
    }
}

@available(iOS 26.0, *)
extension View {
    /// The glass of a chat's top bar. What stands in glass gets brighter in dark mode, and an app's logo has to have the same
    /// colour as in Chats. So with the new look the glass is behind it.
    @ViewBuilder
    func witlyTitleGlass(isBehind: Bool) -> some View {
        if isBehind {
            background {
                Color.clear.glassEffect(.regular.interactive())
            }
        } else {
            glassEffect(.regular.interactive())
        }
    }
}

extension WitlyRoomSuggestionsViewModel {
    /// Itself, once the top bar of a chat has its new look.
    var forChatTitle: WitlyRoomSuggestionsViewModel? {
        WitlyRedesign.chatAccent() == nil ? nil : self
    }
    
    /// Finds out which app the chat is from. Just after the start of the app that may take a moment.
    func followPlatform(in index: WitlyPlatformIndex) {
        index.snapshotPublisher
            .map { [roomID] snapshot in snapshot.roomIDs.first { $0.value.contains(roomID) }?.key ?? .unknown }
            .removeDuplicates()
            .assign(to: &$platform)
    }
}
