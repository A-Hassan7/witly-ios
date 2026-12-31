//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Who a chat is with and in which app, in its top bar. The app's logo is on the picture.
struct WitlyChatTitle: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let name: String
    let avatar: RoomAvatar
    let details: RoomHeaderView.DMRecipientDetails
    let mediaProvider: MediaProviderProtocol?
    
    var body: some View {
        // The logo takes 10 of the space beside the picture. A long name gets a little of the rest, and then a second line.
        ViewThatFits(in: .horizontal) {
            row(spacing: 20)
            row(spacing: 17)
            row(spacing: 17, wrapsName: Self.hasRoomForTwoLines && verticalSizeClass != .compact)
        }
        .accessibilityShowsLargeContentViewer {
            Text(viewModel.platform.displayName.map { "\(name)\n\($0)" } ?? name)
        }
        // One stop for VoiceOver, with the name and the app.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11yIdentifiers.roomScreen.name)
    }
    
    /// Apple's bar doesn't grow. From iOS 26 it is 54 high, which is enough for a name of two lines and the app, and before only 44.
    static var hasRoomForTwoLines: Bool {
        if #available(iOS 26.0, *) { true } else { false }
    }
    
    private func row(spacing: CGFloat, wrapsName: Bool = false) -> some View {
        HStack(spacing: spacing) {
            RoomAvatarImage(avatar: avatar, avatarSize: .custom(40), mediaProvider: mediaProvider)
                .witlyAppLogo(of: viewModel.platform, size: 18, on: WitlyTokens.paper, offset: .init(width: 10, height: 4))
                .dynamicTypeSize(.large)
                .accessibilityHidden(true)
                .accessibilityIdentifier(A11yIdentifiers.roomScreen.avatar)
            
            VStack(alignment: .leading, spacing: wrapsName ? 0 : 1) {
                HStack(spacing: 4) {
                    Text(name)
                        .font(wrapsName ? WitlyTokens.Fonts.bodyStrong.leading(.tight) : WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(WitlyTokens.ink)
                        .lineLimit(wrapsName ? 2 : 1)
                        .multilineTextAlignment(.leading)
                    if let statusEmoji = details.statusEmoji {
                        Text(String(statusEmoji))
                            .font(WitlyTokens.Fonts.body)
                    }
                    // Says that somebody's identity is confirmed, or no longer is.
                    if let verification = details.verification {
                        VerificationBadge(verificationState: verification, size: .xSmall, relativeTo: WitlyTokens.Fonts.bodyStrong)
                    }
                }
                if let app = viewModel.platform.displayName {
                    Text(app)
                        .font(wrapsName ? WitlyTokens.Fonts.note.leading(.tight) : WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                        .lineLimit(1)
                }
            }
            // The bar measures a name on one line, and would cut the second one off.
            .fixedSize(horizontal: false, vertical: wrapsName)
            // The name is 19 at most. Holding it shows it large.
            .dynamicTypeSize(DynamicTypeSize.large...(wrapsName || verticalSizeClass == .compact ? .large : .xLarge))
        }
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
