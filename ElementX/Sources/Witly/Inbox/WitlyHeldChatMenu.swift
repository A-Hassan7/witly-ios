//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// A chat as it was when it was held.
struct WitlyHeldChat: Identifiable {
    let room: HomeScreenRoom
    /// In the coordinates of the window. Nil if it has just left the list.
    let frame: CGRect?
    /// The screen behind the menu.
    let background: UIImage?
    
    var id: String {
        room.id
    }
}

/// Where a held chat and its menu stand, from the top of the window. The chat stays where it was, unless the two don't fit there.
nonisolated struct WitlyHeldChatPlace: Equatable {
    static let gap: CGFloat = 8
    /// The menu keeps this much, also below a chat that is very high with large text.
    private static let leastMenuHeight: CGFloat = 132
    
    let rowY: CGFloat
    let menuY: CGFloat
    let maxRowHeight: CGFloat
    let maxMenuHeight: CGFloat
    /// Below a chat low on the screen there is no room.
    let isMenuAbove: Bool
    
    /// - Parameters:
    ///   - rowY: where the chat was. Nil for as high as it can be.
    ///   - height: of the window.
    ///   - top: what is not to be used there, as `bottom`.
    init(rowY: CGFloat?, rowHeight: CGFloat, menuHeight: CGFloat, height: CGFloat, top: CGFloat, bottom: CGFloat) {
        let start = top + 8
        let end = height - max(bottom, 10)
        maxRowHeight = max(0, end - start - Self.gap - Self.leastMenuHeight)
        let row = min(rowHeight, maxRowHeight)
        maxMenuHeight = max(0, end - start - Self.gap - row)
        let menu = min(menuHeight, maxMenuHeight)
        let pair = row + Self.gap + menu
        
        let rowY = rowY ?? start
        isMenuAbove = rowY + pair > end && rowY > height / 2
        let y = max(start, min(end - pair, isMenuAbove ? rowY - menu - Self.gap : rowY))
        self.rowY = isMenuAbove ? y + menu + Self.gap : y
        menuY = isMenuAbove ? y : y + row + Self.gap
    }
}

/// The menu of a chat that is held, over the blurred list. The chat itself stays to be seen.
struct WitlyHeldChatMenu: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let held: WitlyHeldChat
    let mediaProvider: MediaProviderProtocol?
    let canReport: Bool
    let slide: WitlyMenuSlide
    let onAction: (WitlyChatAction) -> Void
    let onClose: () -> Void
    
    @State private var isShown = false
    @State private var rowHeight: CGFloat = 74
    /// Nil until it is measured.
    @State private var menuHeight: CGFloat?
    
    private var items: [WitlyMenuItem<WitlyChatAction>] {
        WitlyChatAction.all(for: held.room, canReport: canReport).map {
            .init(id: $0, icon: .compound(icon(of: $0)), title: $0.title, isDanger: $0.isDanger, hint: $0.hint)
        }
    }
    
    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let place = WitlyHeldChatPlace(rowY: held.frame?.minY, rowHeight: rowHeight, menuHeight: menuHeight ?? 0,
                                           height: geometry.size.height + insets.top + insets.bottom, top: insets.top, bottom: insets.bottom)
            // On an iPad the list is only a part of the screen.
            let x = (held.frame.map { max(0, $0.minX - insets.leading) } ?? 0) + WitlyMenuMetrics.edge
            let width = max(0, min(held.frame?.width ?? .infinity, geometry.size.width) - 2 * WitlyMenuMetrics.edge)
            
            ZStack(alignment: .topLeading) {
                backdrop
                row
                    .frame(width: width)
                    .frame(maxHeight: place.maxRowHeight, alignment: .top)
                    .fixedSize(horizontal: false, vertical: true)
                    .clipShape(.rect(cornerRadius: 20))
                    .shadow(color: .black.opacity(0.09), radius: 15, y: 12)
                    .offset(x: x, y: place.rowY - insets.top)
                menu(place)
                    .frame(width: width, alignment: .leading)
                    .offset(x: x, y: place.menuY - insets.top)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // Turned, or in another window: nothing is where it was.
            .onChange(of: geometry.size.width) { onClose() }
        }
        // Not for the keyboard of a search, which goes at the same time.
        .ignoresSafeArea(.keyboard)
        .onAppear { isShown = true }
        .accessibilityAction(.escape, onClose)
        .presentationBackground { background }
    }
    
    private var backdrop: some View {
        Button(action: onClose) { Color.clear.contentShape(.rect) }
            .buttonStyle(.plain)
            .ignoresSafeArea()
            // It is as large as the screen, and must not lie over the rows for VoiceOver. The chat has "Close" as an action.
            .accessibilityHidden(true)
    }
    
    /// Only to be seen. VoiceOver says which chat the menu is for.
    private var row: some View {
        WitlyInboxRow(room: held.room, mediaProvider: mediaProvider, isHeld: true) { }
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(held.room.name)
            .accessibilityAddTraits(.isHeader)
            .accessibilityAction(named: L10n.actionClose, onClose)
            .accessibilityIdentifier(WitlyInboxA11yIdentifiers.heldRow)
    }
    
    private func menu(_ place: WitlyHeldChatPlace) -> some View {
        WitlyMenuCard(items: items, slide: slide, maxHeight: place.maxMenuHeight, identifier: WitlyInboxA11yIdentifiers.heldChat,
                      onChoose: onAction, onClose: onClose)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { menuHeight = $0 }
            // Only these, not the place, which is known at the same time.
            .animation(reduceMotion ? nil : WitlyTokens.Motion.menu) { content in
                content.modifier(WitlyMenuUnfolding(isOpen: isShown || reduceMotion, anchor: place.isMenuAbove ? .bottomLeading : .topLeading))
            }
            .opacity(menuHeight == nil ? 0 : 1)
    }
    
    private var background: some View {
        ZStack {
            if let picture = held.background {
                Image(uiImage: picture)
                    .resizable()
                    .blur(radius: 3, opaque: true)
            } else {
                Rectangle().fill(.ultraThinMaterial)
            }
            WitlyTokens.scrim
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
    
    private func icon(of action: WitlyChatAction) -> KeyPath<CompoundIcons, Image> {
        switch action {
        case .markAsRead: \.check
        case .markAsUnread: \.chat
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
