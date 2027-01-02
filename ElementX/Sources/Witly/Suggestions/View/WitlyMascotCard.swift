//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What holding the mascot in the message field offers, in this order.
enum WitlyMascotCardRow: Hashable {
    case make
    case popular
    case chat
    case ask
    /// The field at the end, for an idea that says what the user wants.
    case hint
    
    /// Without the field.
    static func rows(canMake: Bool, hasPopular: Bool) -> [Self] {
        var rows: [Self] = []
        if canMake {
            rows.append(.make)
        }
        if hasPopular {
            rows.append(.popular)
        }
        return rows + [.chat, .ask]
    }
    
    var title: String {
        switch self {
        case .make: UntranslatedL10n.screenWitlyCreateMakeSomething
        case .popular: UntranslatedL10n.screenWitlyMessagePopular
        case .chat: UntranslatedL10n.screenWitlyOffSwitchTitle
        case .ask: UntranslatedL10n.screenWitlyAskTitle
        case .hint: UntranslatedL10n.screenWitlyShortcutsHint
        }
    }
    
    /// What VoiceOver says.
    var spokenTitle: String {
        self == .popular ? UntranslatedL10n.screenWitlyDubPopular : title
    }
    
    fileprivate var icon: WitlyMenuItem<Self>.Icon {
        switch self {
        case .make: .art(Asset.witlyPrintEncore)
        case .popular: .art(Asset.witlyPrintLemons)
        case .chat: .mascot
        case .ask, .hint: .compound(\.search)
        }
    }
}

extension WitlyRoomSuggestionsViewModel {
    var mascotCardRows: [WitlyMascotCardRow] {
        WitlyMascotCardRow.rows(canMake: assistant.creations.isAvailable, hasPopular: assistant.popular.isAvailable)
    }
    
    /// Nothing costs credits before something is chosen.
    func openMascotCard() {
        guard let ideaCard, ideaCard.canTakeIdea, !isOff else { return }
        closeChatMenu()
        WitlyTokens.Motion.play(UIAccessibility.isReduceMotionEnabled ? nil : WitlyTokens.Motion.menu) { ideaCard.openMenu() }
        // They may not be known yet, if the phone was offline when the app started.
        Task { await assistant.popular.refresh() }
        Task { await assistant.creations.loadIfNeeded() }
    }
    
    /// Straight from the mascot, as VoiceOver offers it.
    func openAndChoose(_ row: WitlyMascotCardRow) {
        openMascotCard()
        choose(row)
    }
    
    /// Only the first counts, as the card is closed with it.
    func choose(_ row: WitlyMascotCardRow) {
        guard let ideaCard, ideaCard.isMenuShown else { return }
        if row != .hint {
            ideaCard.closeMenu()
        }
        switch row {
        case .make: isMakePresented = true
        case .popular: openPopular()
        case .chat: onMenuItem?(.witly)
        case .ask: onMenuItem?(.ask)
        case .hint: ideaCard.isHintFocused = true
        }
    }
    
    /// New ideas that say what the user wants, which cost credits. While something is being made it waits in the row under the card. Without any words the user can write them now.
    func sendHint() {
        guard let ideaCard, ideaCard.isMenuShown else { return }
        let hint = ideaCard.menuHint.trimmingCharacters(in: .whitespacesAndNewlines)
        if hint.isEmpty {
            ideaCard.isHintFocused = true
        } else {
            ideaCard.closeMenu()
            giveHint(hint)
        }
    }
}

/// The menu of the mascot when it is held, between the chat and the message field.
struct WitlyMascotCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    
    var body: some View {
        // The stack is there without the menu too, so that it can unfold.
        VStack(spacing: 0) {
            if card.isMenuShown, !viewModel.isOff {
                WitlyMenuCard(items: viewModel.mascotCardRows.map { .init(id: $0, icon: $0.icon, title: $0.title, spokenTitle: $0.spokenTitle) },
                              slide: card.menuSlide,
                              tip: .down(x: card.mascotX),
                              maxHeight: card.maxMenuHeight,
                              identifier: WitlyMascotCardA11yIdentifiers.menu,
                              onChoose: viewModel.choose,
                              onClose: card.closeMenu) {
                    WitlyMascotCardHint(card: card, onSend: viewModel.sendHint)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, WitlyIdeaCard.spaceAboveMenu)
                .padding(.horizontal, WitlyMenuMetrics.edge)
                .padding(.bottom, WitlyIdeaCard.spaceBelowMenu)
                .transition(.witlyMenu(from: .init(x: 0.8, y: 1), reduceMotion: reduceMotion))
            }
        }
    }
}

enum WitlyMascotCardA11yIdentifiers {
    static let menu = "witly-shortcuts"
    static let hint = "witly-shortcuts-hint"
}

private struct WitlyMascotCardHint: View {
    @Environment(\.witlyAccent) private var accent
    @FocusState private var isFocused: Bool
    
    @Bindable var card: WitlyIdeaCard
    let onSend: () -> Void
    
    /// Quiet without words, as it then only opens the field. With words it is full, whether the field is in use or not.
    private var arrow: WitlyHintArrow {
        .init(isReady: !card.menuHint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, isInUse: true)
    }
    
    var body: some View {
        HStack(spacing: 5) {
            TextField(text: $card.menuHint, prompt: Text(UntranslatedL10n.screenWitlyShortcutsHint).foregroundStyle(WitlyTokens.muted)) {
                Text(UntranslatedL10n.screenWitlyShortcutsHint)
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .tint(accent.text)
            .focused($isFocused)
            .submitLabel(.send)
            .onSubmit(onSend)
            .frame(minHeight: WitlyTokens.tapSize)
            .accessibilityIdentifier(WitlyMascotCardA11yIdentifiers.hint)
            
            // precheck:ignore steady-buttons: beside the message field and outside of the ScrollView, where a drag scrolls nothing (§13)
            Button(action: onSend) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(arrow.color(in: accent))
                    .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                    .background(arrow.fill(in: accent), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(UntranslatedL10n.screenWitlyShortcutsSendHint)
        }
        .padding(.leading, 14)
        // The field itself is only as high as its text. Behind it, so that a tap on the text still puts the cursor where it was.
        .background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { isFocused = true }
                .accessibilityHidden(true)
        }
        .background(WitlyTokens.field, in: .rect(cornerRadius: 24))
        .witlyFieldMark(isInUse: isFocused, in: .rect(cornerRadius: 24))
        .overlay {
            // The row under a finger that slides over the menu, as the others show it with their fill.
            if card.menuSlide.highlighted == AnyHashable(WitlyMascotCardRow.hint) {
                RoundedRectangle(cornerRadius: 24).strokeBorder(accent.text, lineWidth: 2)
            }
        }
        .background { WitlyMenuPlace(id: WitlyMascotCardRow.hint, places: card.menuSlide.places) }
        .onChange(of: card.isHintFocused) { isFocused = card.isHintFocused }
        .onChange(of: isFocused) { card.isHintFocused = isFocused }
    }
}
