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
    @State private var listHeight = CGFloat.infinity
    @State private var groupHeight: CGFloat = 0
    
    private var actions: [WitlyChatAction] {
        WitlyChatAction.all(for: room, canReport: canReport)
    }
    
    var body: some View {
        ZStack {
            Button(action: onClose) { Color.clear.contentShape(.rect) }
                .buttonStyle(.plain)
                .ignoresSafeArea()
                // VoiceOver has "Cancel".
                .accessibilityHidden(true)
            card
                .padding(WitlyTokens.Space.screenEdge)
        }
        // Only these two, not the height of the list, which is known at the same time.
        .animation(reduceMotion ? nil : WitlyTokens.Motion.sheet) { content in
            content
                .opacity(isShown || reduceMotion ? 1 : 0)
                .offset(y: isShown || reduceMotion ? 0 : WitlyTokens.Motion.sheetOffset)
        }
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
        VStack(spacing: 4) {
            // With large text only this scrolls.
            ScrollView {
                VStack(spacing: 10) {
                    title
                    group
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { groupHeight = $0 }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize) // swiftlint:disable:this witly_sheet_bounce
            .frame(maxHeight: listHeight)
            // One and a half rows, as in "Show chats from". The line below the rows counts as one.
            .witlyFadesWhereCut(height: groupHeight / CGFloat(actions.count + 1) * 1.5)
            WitlyTextButton(title: L10n.actionCancel, action: onClose)
        }
        .padding([.top, .horizontal], 14)
        .padding(.bottom, 6)
        .frame(maxWidth: 420)
        .background(WitlyTokens.paper, in: .rect(cornerRadius: WitlyTokens.Radius.dialog))
        // It is no sheet, but with large text a row is so high that a finger can move a lot and still lift over it.
        .witlySteadyButtons()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.heldChat)
    }
    
    private var group: some View {
        WitlyRowGroup(footer: UntranslatedL10n.screenWitlyInboxOnlyWitly) {
            ForEach(actions, id: \.self) { action in
                WitlyBoardRow(icon: .compound(icon(of: action)),
                              title: action.title,
                              note: action == .report ? UntranslatedL10n.screenWitlyInboxReportNote : nil,
                              isDanger: action.isDanger,
                              leads: action == .showInfo) { onAction(action) }
            }
        }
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
        case .remove: \.leave
        }
    }
}
