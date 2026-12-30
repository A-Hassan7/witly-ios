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
    let onConnectApp: (WitlyConnectedAppsStep?) -> Void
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
        .task { await model.keepAppsCurrent() }
        .onReceive(NotificationCenter.default.publisher(for: .witlyConnectedAppsClosed)) { _ in
            Task { await model.loadApps() }
        }
    }
    
    private func emptyPage(_ empty: WitlyFlirtingModel.Empty) -> some View {
        let (title, message, actionTitle): (String, String?, String?) = switch empty {
        case .connectFirst:
            (UntranslatedL10n.screenWitlyChatFlirtingConnectTitle, UntranslatedL10n.screenWitlyChatFlirtingConnectMessage, UntranslatedL10n.screenWitlyInboxConnectApp)
        case .stopped(let stopped):
            (stopped.title, stopped.message, stopped.buttonTitle)
        case .noChats(let willArrive):
            (UntranslatedL10n.screenWitlyInboxNoChats, willArrive ? UntranslatedL10n.screenWitlyChatFlirtingNoChatsMessage : nil, nil)
        }
        let mascot: WitlyMascotState = switch empty {
        case .connectFirst: .idea
        case .stopped: .off
        case .noChats: .rest
        }
        let isLarge = dynamicTypeSize.isAccessibilitySize
        return WitlyInboxMessage(title: title, message: message) {
            WitlyMascotView(mascot, size: 96, isAnimated: true)
        } buttons: {
            if let actionTitle {
                WitlyMainButton(title: actionTitle) { onConnectApp(empty.step) }
                    // With the largest text a word needs all of the width.
                    .frame(width: isLarge ? nil : 240)
                    .accessibilityIdentifier(WitlyInChatA11yIdentifiers.connectApp)
            }
        }
        // The page has a margin of its own.
        .padding(.horizontal, -12)
        // With the largest text the button needs this room.
        .padding(.top, isLarge ? -20 : 40)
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
