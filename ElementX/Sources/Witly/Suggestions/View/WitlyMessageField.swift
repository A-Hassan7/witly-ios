//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// Of the chat whose message field gets the new look. Nil everywhere else, such as in threads, which have Element's.
    @Entry var witlyMessageField: WitlyRoomSuggestionsViewModel?
}

extension View {
    /// Gives the composer inside the new look, if this chat has the idea card.
    @ViewBuilder
    func witlyMessageField(_ viewModel: WitlyRoomSuggestionsViewModel) -> some View {
        if viewModel.ideaCard != nil {
            background(WitlyTokens.Chat.paper.ignoresSafeArea())
                .environment(\.witlyMessageField, viewModel)
        } else {
            self
        }
    }
    
    /// Element's `messageComposerStyle`, or the field with the mascot.
    /// - Parameters:
    ///   - header: The message that is replied to or changed.
    ///   - hint: What an empty field says.
    func witlyMessageFieldStyle(header: some View, hint: String) -> some View {
        modifier(WitlyMessageFieldStyle(header: header, hint: hint))
    }
}

private struct WitlyMessageFieldStyle<Header: View>: ViewModifier {
    @Environment(\.witlyMessageField) private var viewModel
    
    let header: Header
    let hint: String
    
    func body(content: Content) -> some View {
        if let viewModel, let card = viewModel.ideaCard {
            WitlyMessageField(viewModel: viewModel, card: card, hint: hint) { header } text: { content }
        } else {
            content.messageComposerStyle(header: header)
        }
    }
}

/// The frame around Element's text, with the mascot in it.
private struct WitlyMessageField<Header: View, Content: View>: View {
    @Environment(\.witlyAccent) private var accent
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    let hint: String
    @ViewBuilder let header: Header
    @ViewBuilder let text: Content
    
    private let shape = RoundedRectangle(cornerRadius: WitlyTokens.tapSize / 2)
    
    /// Not while a sent message is changed, where an idea would take its place.
    private var hasMascot: Bool {
        !viewModel.isOff && card.isFieldFree
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: -6) {
            header.padding(.horizontal, 15)
            
            HStack(alignment: .bottom, spacing: 4) {
                ZStack(alignment: .topLeading) {
                    if card.needsHint {
                        hintText
                            .font(WitlyTokens.Fonts.body)
                            .foregroundStyle(WitlyTokens.muted)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    text.tint(accent.text)
                }
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, alignment: .leading)
                
                if hasMascot {
                    WitlyFieldMascotButton(state: viewModel.fieldMascot, isWaiting: viewModel.hasWaitingIdea,
                                           isAnimated: viewModel.fieldMascot != .idea || card.movesForIdea,
                                           action: viewModel.fieldMascotTapped)
                }
            }
            .padding(.leading, 15)
            .padding(.trailing, hasMascot ? 6 : 15)
        }
        .background(WitlyTokens.Chat.field, in: shape)
        .clipShape(shape)
        .overlay {
            if card.isFieldFocused {
                shape.stroke(accent.text, lineWidth: 2)
            }
        }
    }
    
    /// A single word gets smaller until it fits, as it must not be broken. A longer hint takes the lines it needs.
    @ViewBuilder
    private var hintText: some View {
        if hint == L10n.richTextEditorComposerPlaceholder {
            Text(L10n.commonMessage)
                .lineLimit(1)
                .minimumScaleFactor(0.2)
        } else {
            Text(hint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The mascot that shows the idea card and puts it away.
struct WitlyFieldMascotButton: View {
    let state: WitlyMascotState
    /// There is an idea, but not on a card yet.
    let isWaiting: Bool
    let isAnimated: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            WitlyMascotView(state, size: 28, isAnimated: isAnimated)
                .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state == .idea && !isWaiting ? UntranslatedL10n.screenWitlyIdeasPutAway : UntranslatedL10n.screenWitlyIdeasMascot)
        .accessibilityValue(value)
    }
    
    private var value: String {
        if isWaiting {
            UntranslatedL10n.screenWitlyIdeasReady
        } else {
            state == .think ? UntranslatedL10n.screenWitlyAskStepThinking : ""
        }
    }
}
