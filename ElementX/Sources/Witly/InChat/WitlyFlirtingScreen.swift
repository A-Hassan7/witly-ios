//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Flirting" under You: every chat, to choose the one to turn it on for. The switch itself is on the chat's own page.
struct WitlyFlirtingScreen: View {
    static let pictureSize: CGFloat = 34
    static let pictureSpacing: CGFloat = 20
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let model: WitlyFlirtingModel
    @ObservedObject var styleControls: WitlyStyleControlsStore
    let mediaProvider: MediaProviderProtocol?
    let onConnectApp: () -> Void
    let onChoose: (WitlyKnowsChat) -> Void
    
    private var flirting: WitlyStyleControl? {
        styleControls.switches.first { $0.id == WitlyStyleControlsStore.flirtID }
    }
    
    var body: some View {
        WitlyInChatPage(title: UntranslatedL10n.screenWitlyChatFlirting) {
            if let empty = model.empty {
                emptyPage(empty)
            } else if !model.chats.isEmpty {
                WitlyRowGroup(heading: UntranslatedL10n.screenWitlyChatFlirtingChoose, footer: UntranslatedL10n.screenWitlyChatFlirtingFooter,
                              lines: .afterPicture) {
                    ForEach(model.chats) { chat in
                        row(chat)
                    }
                }
                .padding(.top, WitlyTokens.Space.betweenGroups)
            }
        }
        .task { await styleControls.load() }
        .task { await model.waitForChats() }
        .task { await model.loadApps() }
        .onReceive(NotificationCenter.default.publisher(for: .witlyConnectedAppsClosed)) { _ in
            Task { await model.loadApps() }
        }
    }
    
    private func emptyPage(_ empty: WitlyFlirtingModel.Empty) -> some View {
        let isFirst = empty == .connectFirst
        return VStack(spacing: 10) {
            WitlyMascotView(isFirst ? .idea : .rest, size: 96, isAnimated: true)
            Text(isFirst ? UntranslatedL10n.screenWitlyChatFlirtingConnectTitle : UntranslatedL10n.screenWitlyInboxNoChats)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            Text(isFirst ? UntranslatedL10n.screenWitlyChatFlirtingConnectMessage : UntranslatedL10n.screenWitlyChatFlirtingNoChatsMessage)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
            if isFirst {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyInboxConnectApp, action: onConnectApp)
                    .frame(maxWidth: 240)
                    .padding(.top, 12)
                    .accessibilityIdentifier(WitlyInChatA11yIdentifiers.connectApp)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 18)
        .padding(.top, 60)
    }
    
    private func row(_ chat: WitlyKnowsChat) -> some View {
        Button { onChoose(chat) } label: {
            HStack(spacing: Self.pictureSpacing) {
                RoomAvatarImage(avatar: chat.avatar, avatarSize: .custom(Self.pictureSize), mediaProvider: mediaProvider)
                    .overlay(alignment: .bottomTrailing) {
                        if chat.platform != .unknown {
                            WitlyAppLogo(platform: chat.platform, size: 14)
                                .padding(2)
                                .background(WitlyTokens.paper, in: .circle)
                                .offset(x: 3, y: 2)
                        }
                    }
                    // Leaves the room to the names.
                    .dynamicTypeSize(.large)
                    .accessibilityHidden(true)
                // With large text "On" goes below the name.
                let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) : AnyLayout(HStackLayout(spacing: 20))
                layout {
                    WitlyRowText(title: chat.name.isEmpty ? L10n.commonNoRoomName : chat.name, subtitle: chat.platform.displayName)
                        .foregroundStyle(WitlyTokens.ink)
                    if let flirting, styleControls.isOn(flirting, inRoom: chat.id) {
                        Text(UntranslatedL10n.screenWitlyChatFlirtingOn)
                            .font(WitlyTokens.Fonts.preview)
                            .foregroundStyle(accent.text)
                    }
                }
                WitlyRowChevron(color: WitlyTokens.muted)
            }
            .modifier(WitlyRowFrame())
        }
        .buttonStyle(.plain)
    }
}
