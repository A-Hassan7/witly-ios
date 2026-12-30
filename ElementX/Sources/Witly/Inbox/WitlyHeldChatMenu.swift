//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The menu of a chat that is held, over the blurred list.
struct WitlyHeldChatMenu: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let room: HomeScreenRoom
    let mediaProvider: MediaProviderProtocol?
    let canReport: Bool
    let onAction: (WitlyChatAction) -> Void
    let onClose: () -> Void
    
    @State private var isShown = false
    
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                card
                    .padding(WitlyTokens.Space.screenEdge)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    .background {
                        Button(action: onClose) { Color.clear.contentShape(.rect) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.actionClose)
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .opacity(isShown || reduceMotion ? 1 : 0)
        .offset(y: isShown || reduceMotion ? 0 : WitlyTokens.Motion.sheetOffset)
        .animation(reduceMotion ? nil : WitlyTokens.Motion.sheet, value: isShown)
        .onAppear { isShown = true }
        .accessibilityAction(.escape, onClose)
        .presentationBackground {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(WitlyTokens.scrim)
                .ignoresSafeArea()
        }
    }
    
    private var card: some View {
        VStack(spacing: 10) {
            title
            WitlyRowGroup(footer: UntranslatedL10n.screenWitlyInboxOnlyWitly) {
                ForEach(WitlyChatAction.all(for: room, canReport: canReport), id: \.self) { action in
                    WitlyRow(icon: .init(icon(of: action)),
                             title: action.title,
                             subtitle: action == .report ? UntranslatedL10n.screenWitlyInboxReportNote : nil,
                             leads: action == .showInfo) { onAction(action) }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: 420)
        .background(WitlyTokens.paper, in: .rect(cornerRadius: WitlyTokens.Radius.dialog))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.heldChat)
    }
    
    private var title: some View {
        HStack(spacing: 14) {
            WitlyInboxPicture(room: room, mediaProvider: mediaProvider, size: 54, background: WitlyTokens.paper)
            VStack(alignment: .leading, spacing: 2) {
                Text(room.name)
                    .font(WitlyTokens.Fonts.bodyStrong)
                    .foregroundStyle(WitlyTokens.ink)
                    .lineLimit(2)
                // An unknown app isn't named.
                if let app = room.platform.displayName {
                    Text(app)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
    
    private func icon(of action: WitlyChatAction) -> KeyPath<CompoundIcons, Image> {
        switch action {
        case .markAsRead: \.markAsRead
        case .markAsUnread: \.markAsUnread
        case .favourite(true): \.favourite
        case .favourite(false): \.favouriteSolid
        case .mute(true): \.notificationsOff
        case .mute(false): \.notifications
        case .showInfo: \.info
        case .report: \.chatProblem
        }
    }
}
