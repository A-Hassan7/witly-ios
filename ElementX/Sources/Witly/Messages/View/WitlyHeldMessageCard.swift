//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What was chosen for a held message.
enum WitlyHeldMessageChoice: Equatable {
    case action(TimelineItemMenuAction)
    case reaction(String)
    case moreReactions
    /// Who has to be verified before it is sent.
    case sendInfo
    case tryAgain
    /// A GIF or meme as a reply.
    case popular
}

/// A row of the card.
struct WitlyHeldMessageRow: Identifiable {
    enum Kind: Hashable {
        case sendInfo, tryAgain, more, back
        case action(TimelineItemMenuAction)
    }
    
    let id: Kind
    let icon: KeyPath<CompoundIcons, Image>
    let title: String
    /// Grey, at the end of the line.
    var note: String?
    /// What VoiceOver says after the title.
    var hint: String?
    var isDanger = false
}

/// The card with everything to do with a held message: three tiles for what Witly does, and the usual actions as rows. "More" puts other rows
/// in the same card.
struct WitlyHeldMessageCard: View {
    enum Page {
        case main, more
    }
    
    let plan: WitlyHeldMessagePlan
    let rows: [WitlyHeldMessageRow]
    let more: [WitlyHeldMessageRow]
    let metrics: WitlyHeldMessageCardMetrics
    /// The finger that holds the message can go on to a tile or a row.
    let slide: WitlyMenuSlide
    /// The rows scroll where they need more.
    let maxHeight: (Page) -> CGFloat
    @Binding var page: Page
    /// Of the main page, with all its rows.
    @Binding var height: CGFloat?
    /// Of the rows behind "More". Nil until it is measured.
    @Binding var moreHeight: CGFloat?
    let onChoose: (WitlyHeldMessageChoice) -> Void
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyOpensMore) private var opensMore
    /// A quick second tap on "More" or "Back" deletes nothing.
    @State private var rest = WitlyTapRest()
    @AccessibilityFocusState private var focused: Focus?
    
    private enum Focus: Hashable {
        case tile(WitlyHeldMessagePlan.Tile)
        case row(WitlyHeldMessageRow.Kind)
    }
    
    private var back: WitlyHeldMessageRow {
        .init(id: .back, icon: \.chevronLeft, title: UntranslatedL10n.screenWitlyDubMore, hint: L10n.actionBack)
    }
    
    private var fullHeight: CGFloat {
        switch page {
        case .main: height ?? metrics.height(tiles: plan.tiles.count, rows: rows.count)
        case .more: moreHeight ?? metrics.height(tiles: 0, rows: more.count + 1)
        }
    }
    
    private var firstFocus: Focus? {
        switch page {
        case .main: plan.tiles.first.map { Focus.tile($0) } ?? rows.first.map { Focus.row($0.id) }
        case .more: .row(.back)
        }
    }
    
    var body: some View {
        ScrollView {
            content.witlySteadyButtons()
        }
        .scrollIndicators(.hidden)
        .witlyFadesWhereCut(height: WitlyTokens.tapSize)
        .frame(height: max(0, min(fullHeight, maxHeight(page)) - 2 * WitlyHeldMessageCardMetrics.padding))
        .padding(WitlyHeldMessageCardMetrics.padding)
        .frame(width: WitlyHeldMessageCardMetrics.width)
        .background { WitlyMenuSurface() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11yIdentifiers.roomScreen.timelineItemActionMenu)
        .sensoryFeedback(.selection, trigger: slide.highlighted) { _, place in place != nil }
        .onAppear {
            if opensMore {
                page = .more
            }
            slide.onChoose = { place in
                if let tile = place.base as? WitlyHeldMessagePlan.Tile {
                    onChoose(choice(of: tile))
                } else if let row = place.base as? WitlyHeldMessageRow.Kind {
                    press(row)
                }
            }
        }
        .onDisappear {
            slide.cancelled()
            // It holds on to the card, and so to the pictures of the chat. The slide stays as long as the chat does.
            slide.onChoose = nil
        }
        .task(id: page) {
            rest.shown()
            // Until the card stands, or VoiceOver stays where it was.
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled {
                focused = firstFocus
            }
        }
    }
    
    @ViewBuilder
    private var content: some View {
        // The one that goes leaves at once, so that the two never stand below each other.
        switch page {
        case .main:
            VStack(spacing: 0) {
                tiles
                ForEach(rows) { row($0) }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + 2 * WitlyHeldMessageCardMetrics.padding }
            .transition(.asymmetric(insertion: .opacity, removal: .identity))
        case .more:
            VStack(spacing: 0) {
                row(back)
                ForEach(more) { row($0) }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { moreHeight = $0 + 2 * WitlyHeldMessageCardMetrics.padding }
            .transition(.asymmetric(insertion: .opacity, removal: .identity))
        }
    }
    
    @ViewBuilder
    private var tiles: some View {
        if !plan.tiles.isEmpty {
            HStack(spacing: 6) {
                ForEach(plan.tiles, id: \.self) { tile in
                    WitlyHeldMessageTile(tile: tile, isAlone: plan.tiles.count == 1, metrics: metrics, slide: slide) { onChoose(choice(of: tile)) }
                        .accessibilityFocused($focused, equals: .tile(tile))
                }
            }
            // All are as high as the highest.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, WitlyHeldMessageCardMetrics.belowTiles)
        }
    }
    
    private func row(_ row: WitlyHeldMessageRow) -> some View {
        WitlyHeldMessageRowView(row: row, height: metrics.measures.rowHeight, slide: slide) { press(row.id) }
            .environment(\.witlyTapRest, row.isDanger ? rest : nil)
            .accessibilityFocused($focused, equals: .row(row.id))
    }
    
    private func press(_ id: WitlyHeldMessageRow.Kind) {
        switch id {
        case .more: open(.more)
        case .back: open(.main)
        case .sendInfo: onChoose(.sendInfo)
        case .tryAgain: onChoose(.tryAgain)
        case .action(let action): onChoose(.action(action))
        }
    }
    
    private func open(_ page: Page) {
        rest.began()
        withAnimation(reduceMotion ? nil : WitlyTokens.Motion.menu) { self.page = page }
    }
    
    private func choice(of tile: WitlyHeldMessagePlan.Tile) -> WitlyHeldMessageChoice {
        switch tile {
        case .suggest: .action(.suggestReply)
        case .make: .action(.makeSomething)
        case .popular: .popular
        }
    }
}

extension EnvironmentValues {
    /// For pictures: the card opens with the rows behind "More".
    @Entry var witlyOpensMore = false
}

/// What Witly does with the message. One alone is a row.
private struct WitlyHeldMessageTile: View {
    @Environment(\.witlyAccent) private var accent
    /// How much larger the text is than usual.
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    
    let tile: WitlyHeldMessagePlan.Tile
    let isAlone: Bool
    let metrics: WitlyHeldMessageCardMetrics
    let slide: WitlyMenuSlide
    let action: () -> Void
    
    private var title: String {
        switch tile {
        case .suggest: UntranslatedL10n.screenWitlyMessageSuggest
        case .make: UntranslatedL10n.screenWitlyCreateSheetMake
        case .popular: UntranslatedL10n.screenWitlyMessagePopular
        }
    }
    
    var body: some View {
        WitlySteadyButton(action: action) {
            Group {
                if isAlone {
                    HStack(spacing: 13) {
                        icon
                        word(size: 17)
                    }
                    .padding(.horizontal, 13)
                    .frame(maxWidth: .infinity, minHeight: metrics.measures.rowHeight, alignment: .leading)
                } else {
                    VStack(spacing: 5) {
                        icon.frame(height: 28 * textScale)
                        word(size: 12)
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: metrics.tileHeight, maxHeight: .infinity)
                }
            }
            .foregroundStyle(accent.text)
            .background(accent.tint, in: .rect(cornerRadius: 16))
            .contentShape(.rect)
            .background { WitlyMenuPlace(id: tile, places: slide.places).accessibilityHidden(true) }
        }
        .buttonStyle(WitlyHeldMessageTileStyle(isHighlighted: slide.highlighted == AnyHashable(tile)))
        .accessibilityLabel(tile == .popular ? UntranslatedL10n.screenWitlyDubPopular : title)
    }
    
    private func word(size: CGFloat) -> some View {
        Text(title)
            .font(.system(size: size * textScale, weight: .semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
    
    @ViewBuilder
    private var icon: some View {
        switch tile {
        case .suggest: WitlyMascotView(.idea, size: 28 * textScale)
        case .make: CompoundIcon(\.image, size: .custom(25), relativeTo: WitlyTokens.Fonts.body)
        // 44 wide.
        case .popular: WitlyPopularTiles(tileHeight: 19.8 * textScale, edge: accent.tint)
        }
    }
}

private struct WitlyHeldMessageTileStyle: ButtonStyle {
    let isHighlighted: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(isHighlighted || configuration.isPressed ? 0.75 : 1)
    }
}

private struct WitlyHeldMessageRowView: View {
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    
    let row: WitlyHeldMessageRow
    let height: CGFloat
    let slide: WitlyMenuSlide
    let action: () -> Void
    
    private var isBack: Bool {
        row.id == .back
    }
    
    var body: some View {
        // precheck:ignore red-button-rest: the card sets its `witlyTapRest`.
        WitlySteadyButton(role: row.isDanger ? .destructive : nil, action: action) {
            HStack(spacing: 13) {
                CompoundIcon(row.icon, size: .small, relativeTo: WitlyTokens.Fonts.body)
                    .foregroundStyle(row.isDanger ? WitlyTokens.danger : isBack ? WitlyTokens.muted : accent.text)
                    .accessibilityHidden(true)
                Text(row.title)
                    .font(.system(size: (isBack ? 15 : 17) * textScale, weight: .medium))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .witlyTitleOfButton()
                Spacer(minLength: 0)
                if let note = row.note {
                    Text(note)
                        .font(.system(size: 14 * textScale))
                        .foregroundStyle(WitlyTokens.muted)
                        .fixedSize()
                }
                if row.id == .more {
                    CompoundIcon(\.chevronRight, size: .small, relativeTo: WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: height)
            // In the button, where it knows of the title.
            .background { WitlyMenuPlace(id: row.id, places: slide.places).accessibilityHidden(true) }
        }
        .buttonStyle(WitlyHeldMessageRowStyle(accent: accent, isDanger: row.isDanger, isQuiet: isBack, isHighlighted: slide.highlighted == AnyHashable(row.id)))
        .accessibilityHint(row.hint ?? "")
        .accessibilityIdentifier(row.id == .action(.edit) ? A11yIdentifiers.roomScreen.timelineItemActionMenuAction.edit : "")
    }
}

private struct WitlyHeldMessageRowStyle: ButtonStyle {
    let accent: WitlyAccent
    let isDanger: Bool
    let isQuiet: Bool
    let isHighlighted: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        let isPressed = isHighlighted || configuration.isPressed
        configuration.label
            .foregroundStyle(isDanger ? WitlyTokens.danger : isPressed ? accent.text : isQuiet ? WitlyTokens.muted : WitlyTokens.ink)
            .background(isPressed ? (isDanger ? WitlyTokens.soft : accent.tint) : .clear, in: .rect(cornerRadius: 16))
            .contentShape(.rect)
    }
}
