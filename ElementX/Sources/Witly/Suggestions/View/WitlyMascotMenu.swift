//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What the user picked in the menu of the mascot.
enum WitlyMascotMenuChoice: Equatable {
    case row(WitlyMascotMenuRow)
    /// An idea that says this.
    case hint(String)
}

/// The rows of the menu, in this order. A new one needs its words here and what it does in `mascotMenuClosed()`.
enum WitlyMascotMenuRow: CaseIterable, Identifiable {
    case idea
    /// Popular memes and GIFs. Hidden while the server has them switched off.
    case popular
    case chat
    case ask
    
    var id: Self {
        self
    }
    
    fileprivate func title(hasIdea: Bool) -> String {
        switch self {
        case .idea: hasIdea ? UntranslatedL10n.screenWitlyIdeasRefresh : UntranslatedL10n.screenWitlyIdeasGet
        case .popular: UntranslatedL10n.screenWitlyMessagePopular
        case .chat: UntranslatedL10n.screenWitlyOffSwitchTitle
        case .ask: UntranslatedL10n.screenWitlyAskTitle
        }
    }
    
    func subtitle(hasNoCredits: Bool) -> String? {
        guard self == .idea else { return nil }
        return hasNoCredits ? UntranslatedL10n.screenWitlyCreateSheetNoCreditsTitle : UntranslatedL10n.screenWitlyIdeasUsesCredits
    }
    
    fileprivate var icon: CompoundIcon {
        switch self {
        case .idea: CompoundIcon(\.restart)
        case .popular: CompoundIcon(\.reaction)
        case .chat: CompoundIcon(customImage: Image(asset: Asset.witlyTune))
        case .ask: CompoundIcon(\.search)
        }
    }
    
    /// It opens another page.
    fileprivate var leads: Bool {
        self == .chat || self == .popular
    }
}

extension WitlyRoomSuggestionsViewModel {
    /// Tapping the mascot in the message field where the card can't get room. Holding it opens `WitlyMascotCard`.
    func openMascotMenu() {
        mascotMenuChoice = nil
        mascotMenuIdea = idea
        isMascotMenuPresented = true
        // They may not be known yet, if the phone was offline when the app started.
        Task { await assistant.popular.refresh() }
        Task { await assistant.credits.loadIfNeeded() }
    }
    
    /// Only the first tap counts: the menu can still be tapped while it goes away, and an idea costs credits.
    func choose(_ choice: WitlyMascotMenuChoice) {
        guard isMascotMenuPresented, mascotMenuChoice == nil else { return }
        mascotMenuChoice = choice
        isMascotMenuPresented = false
    }
    
    /// Not before, as a choice can lead to another page or sheet.
    func mascotMenuClosed() {
        let choice = mascotMenuChoice
        mascotMenuChoice = nil
        switch choice {
        case .row(.idea):
            // Another idea that came meanwhile is the one to show, and costs nothing more.
            if let mascotMenuIdea, mascotMenuIdea == idea {
                refreshIdea()
            } else {
                getIdea()
            }
        case .row(.popular): openPopular()
        case .row(.chat): onMenuItem?(.witly)
        case .row(.ask): onMenuItem?(.ask)
        case .hint(let hint): giveHint(hint)
        case nil: break
        }
    }
}

/// "Reply ideas", for a tap on the mascot in the message field where the card can't get room.
struct WitlyMascotMenu: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// There is an idea already, for one more like it.
    let hasIdea: Bool
    var hasPopular = false
    /// A tap on the first row then says so on the card, with "See credits", and asks for nothing.
    var hasNoCredits = false
    let onChoose: (WitlyMascotMenuChoice) -> Void
    
    @State private var hint = ""
    @State private var height: CGFloat = 420
    
    private var writtenHint: String {
        hint.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(UntranslatedL10n.screenWitlyIdeasMascot)
                    .font(WitlyTokens.Fonts.dialogTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4)
                    .padding(.bottom, 12)
                // With large text the icon stands above the words, so the lines start where the rows do.
                WitlyRowGroup(lines: dynamicTypeSize.isAccessibilitySize ? .wholeRow : .afterIcon) {
                    ForEach(WitlyMascotMenuRow.allCases.filter { $0 != .popular || hasPopular }) { row in
                        WitlyMascotMenuButton(row: row, hasIdea: hasIdea, hasNoCredits: hasNoCredits) { onChoose(.row(row)) }
                    }
                }
                WitlyPageField(hint: UntranslatedL10n.screenWitlySuggestionsPlaceholder, text: $hint, isMultiline: true)
                    .lineLimit(1...4)
                    .padding(.top, 14)
                WitlyMainButton(title: UntranslatedL10n.screenWitlySuggestionsReplyAction) { onChoose(.hint(writtenHint)) }
                    .disabled(writtenHint.isEmpty)
                    .padding(.top, 12)
                Text(UntranslatedL10n.screenWitlyIdeasHintNote)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.top, 10)
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, 26)
            .padding(.bottom, 12)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollDismissesKeyboard(.interactively)
        .witlySheetHeight(height)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.Chat.paper)
    }
}

private struct WitlyMascotMenuButton: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let row: WitlyMascotMenuRow
    let hasIdea: Bool
    let hasNoCredits: Bool
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 0) {
                        icon
                        Spacer(minLength: 8)
                        chevron
                    }
                    words
                }
                .modifier(WitlyRowFrame())
            } else {
                HStack(spacing: 11) {
                    icon
                    words
                    chevron
                }
                .modifier(WitlyRowFrame())
            }
        }
        .buttonStyle(.plain)
    }
    
    private var icon: some View {
        row.icon
            .foregroundStyle(accent.text)
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var words: some View {
        let text = WitlyRowText(title: row.title(hasIdea: hasIdea), subtitle: row.subtitle(hasNoCredits: hasNoCredits))
            .foregroundStyle(WitlyTokens.ink)
        if row == .popular {
            text.accessibilityElement(children: .ignore).accessibilityLabel(UntranslatedL10n.screenWitlyDubPopular)
        } else {
            text
        }
    }
    
    @ViewBuilder
    private var chevron: some View {
        if row.leads {
            WitlyBoardChevron()
        }
    }
}

// MARK: - Previews

struct WitlyMascotMenu_Previews: PreviewProvider {
    static var previews: some View {
        WitlyMascotMenu(hasIdea: true, hasPopular: true) { _ in }
            .previewDisplayName("With an idea")
        WitlyMascotMenu(hasIdea: false) { _ in }
            .previewDisplayName("Without an idea")
        WitlyMascotMenu(hasIdea: true, hasNoCredits: true) { _ in }
            .previewDisplayName("Without credits")
    }
}
