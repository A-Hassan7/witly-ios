//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Who a chat is with and in which app, in its top bar. What is wrong with the connection stands there in place of the app.
struct WitlyChatTitle: View {
    @ObservedObject private var viewModel: WitlyRoomSuggestionsViewModel
    @ObservedObject private var connection: WitlyChatConnection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private let name: String
    private let avatar: RoomAvatar
    private let details: RoomHeaderView.DMRecipientDetails
    private let mediaProvider: MediaProviderProtocol?
    
    init(viewModel: WitlyRoomSuggestionsViewModel, name: String, avatar: RoomAvatar, details: RoomHeaderView.DMRecipientDetails,
         mediaProvider: MediaProviderProtocol?) {
        self.viewModel = viewModel
        connection = viewModel.connection
        self.name = name
        self.avatar = avatar
        self.details = details
        self.mediaProvider = mediaProvider
    }
    
    private var line: WitlyChatLine {
        .init(platform: viewModel.platform, trouble: connection.shown)
    }
    
    var body: some View {
        // On its side an iPhone has a lower bar.
        let sizes = verticalSizeClass == .compact ? WitlyChatTitleSizes(name: .large, line: .large) : .init(for: dynamicTypeSize)
        HStack(spacing: 10) {
            RoomAvatarImage(avatar: avatar, avatarSize: .custom(40), mediaProvider: mediaProvider)
                .dynamicTypeSize(.large)
                .accessibilityHidden(true)
                .accessibilityIdentifier(A11yIdentifiers.roomScreen.avatar)
            
            VStack(alignment: .leading, spacing: WitlyChatTitleSizes.spacing) {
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
                .dynamicTypeSize(sizes.name)
                if let text = line.text {
                    HStack(spacing: 5) {
                        if line.showsLogo {
                            WitlyAppLogo(platform: viewModel.platform, size: 17)
                        }
                        Text(text)
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                            .accessibilityLabel(line.spoken)
                    }
                    .dynamicTypeSize(sizes.line)
                }
            }
            .lineLimit(1)
        }
        // The menu of the chat shows it too.
        .onChange(of: avatar, initial: true) { viewModel.avatar = avatar }
        // The bar doesn't grow with the text, so at the accessibility sizes holding it shows the text large.
        .accessibilityShowsLargeContentViewer {
            Text(line.text.map { "\(name)\n\($0)" } ?? name)
        }
        // One stop for VoiceOver, with the name, the app and what is wrong with the connection.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11yIdentifiers.roomScreen.name)
        .background { WitlyChatPlaceView(place: connection.place) }
    }
}

/// How large the two lines in a chat's top bar are. They grow with the text until the bar is full. The name goes first: the line
/// below it only gets what is left, but never less than its usual size.
struct WitlyChatTitleSizes: Equatable {
    static let spacing: CGFloat = 1
    /// What the bar leaves for the two lines.
    static var barHeight: CGFloat {
        if #available(iOS 26.0, *) { 50 } else { 44 }
    }
    
    let name: DynamicTypeSize
    let line: DynamicTypeSize
    
    init(name: DynamicTypeSize, line: DynamicTypeSize) {
        self.name = name
        self.line = line
    }
    
    init(for size: DynamicTypeSize, height: CGFloat = barHeight) {
        let sizes = DynamicTypeSize.allCases.filter { $0 > .large && $0 <= min(size, .xxxLarge) }
        let name = sizes.last { Self.height(name: $0, line: .large) <= height } ?? .large
        self.name = name
        line = sizes.last { $0 <= name && Self.height(name: name, line: $0) <= height } ?? .large
    }
    
    static func height(name: DynamicTypeSize, line: DynamicTypeSize) -> CGFloat {
        lineHeight(.body, name) + spacing + lineHeight(.footnote, line)
    }
    
    /// Of the styles behind `WitlyTokens.Fonts.bodyStrong` and `note`.
    private static func lineHeight(_ style: UIFont.TextStyle, _ size: DynamicTypeSize) -> CGFloat {
        UIFont.preferredFont(forTextStyle: style, compatibleWith: .init(preferredContentSizeCategory: .init(size))).lineHeight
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
