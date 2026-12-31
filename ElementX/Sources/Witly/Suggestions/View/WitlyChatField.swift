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
    /// - Parameters:
    ///   - viewModel: Of the chat.
    ///   - hasField: Whether the user can write in this chat at all.
    ///   - isShown: Whether the field is there now.
    @ViewBuilder
    func witlyMessageField(_ viewModel: WitlyRoomSuggestionsViewModel, hasField: Bool, isShown: Bool) -> some View {
        if let ideaCard = viewModel.ideaCard {
            frame(maxWidth: .infinity)
                .background(WitlyTokens.Chat.paper.ignoresSafeArea())
                .environment(\.witlyMessageField, viewModel)
                .onChange(of: hasField, initial: true) { ideaCard.hasField = hasField }
                .onChange(of: isShown, initial: true) { ideaCard.isFieldShown = isShown }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { ideaCard.fieldHeight = $0 }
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
    
    /// On the x of the message that is replied to or changed: it can be tapped on 44 by 44, however small the sign is.
    /// - Parameter isInCorner: Whether the sign is in the corner of a quoted message, and not on a line with other words.
    func witlyHeaderCloseArea(isInCorner: Bool = false) -> some View {
        modifier(WitlyHeaderCloseArea(isInCorner: isInCorner))
    }
}

private struct WitlyHeaderCloseArea: ViewModifier {
    @Environment(\.witlyMessageField) private var viewModel
    
    let isInCorner: Bool
    
    func body(content: Content) -> some View {
        if viewModel?.ideaCard == nil {
            content
        } else {
            // The button itself is that large. With only a larger shape, taps to the left of the sign didn't reach it.
            content
                .frame(minWidth: WitlyTokens.tapSize,
                       minHeight: isInCorner ? WitlyTokens.tapSize : WitlyHeaderCloseShape.lineHeight,
                       alignment: isInCorner ? .topTrailing : .trailing)
                .contentShape(WitlyHeaderCloseShape())
        }
    }
}

/// All of the button, and at least 44 high.
nonisolated struct WitlyHeaderCloseShape: Shape {
    /// Of a line above the text. The text starts 5 below it, where the area ends, and would take the taps from there on.
    static let lineHeight = WitlyTokens.tapSize - 5
    
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(WitlyTokens.tapSize, rect.height)))
    }
}

/// What stands in place of the message field in a chat that is only for reading. Without the idea card it is Element's.
struct WitlyNoFieldText: View {
    @Environment(\.witlyMessageField) private var viewModel
    
    var body: some View {
        if viewModel?.ideaCard == nil {
            ComposerDisabledView()
        } else {
            Text(UntranslatedL10n.screenWitlyChatNoPermissionToPost)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 22)
        }
    }
}

private struct WitlyMessageFieldStyle<Header: View>: ViewModifier {
    @Environment(\.witlyMessageField) private var viewModel
    
    let header: Header
    let hint: String
    
    func body(content: Content) -> some View {
        if let viewModel, let card = viewModel.ideaCard {
            WitlyChatField(viewModel: viewModel, card: card, hint: hint) { header } text: { content }
        } else {
            content.messageComposerStyle(header: header)
        }
    }
}

/// The frame around Element's text, with the mascot in it.
private struct WitlyChatField<Header: View, Content: View>: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyHasButtonRow) private var hasButtonRow
    @Environment(\.witlyHasLargeText) private var hasLargeText
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    let hint: String
    @ViewBuilder let header: Header
    @ViewBuilder let text: Content
    
    private let shape = RoundedRectangle(cornerRadius: WitlyTokens.tapSize / 2)
    
    /// With large text it is in the row under the field.
    private var hasMascot: Bool {
        viewModel.hasFieldMascot && !hasButtonRow
    }
    
    /// On an iPhone on its side the keyboard leaves no room for the header above a line of large text, but there is some beside it.
    private var hasHeaderBeside: Bool {
        hasLargeText && !hasButtonRow
    }
    
    /// One layout or the other around the same views, so that the text and the keyboard stay when the phone is turned.
    private var layout: AnyLayout {
        hasHeaderBeside ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(alignment: .leading, spacing: -6))
    }
    
    var body: some View {
        layout {
            // The field is narrow, so with larger text the x would touch the name, and little of the message would be left.
            header
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.horizontal, 15)
                // Beside the text the field's own edge is space enough.
                .padding(.vertical, hasHeaderBeside ? -6 : 0)
                .frame(maxWidth: hasHeaderBeside ? 230 : nil)
            
            HStack(alignment: .bottom, spacing: 4) {
                ZStack(alignment: .leading) {
                    // Not a frame with a least height, in which the field would get lower than its line where there is little room.
                    Color.clear.frame(width: 0, height: WitlyTokens.tapSize)
                    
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
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                if hasMascot {
                    WitlyFieldMascotButton(viewModel: viewModel, card: card)
                        // Its middle is on one line with those of the buttons beside the field, which are higher with large text.
                        .padding(.bottom, hasLargeText ? (WitlyFieldMascotButton.sizeInRow - WitlyTokens.tapSize) / 2 : 0)
                }
            }
            .padding(.leading, 15)
            .padding(.trailing, hasMascot ? 6 : 15)
        }
        .background(isEnabled ? WitlyTokens.Chat.field : WitlyTokens.soft, in: shape)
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
    /// As large as the round buttons there.
    static let sizeInRow: CGFloat = 52
    
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    /// Among the buttons under the field, and not in it.
    var isInRow = false
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Each tap, for the hop.
    @State private var taps = 0
    
    private var state: WitlyMascotState {
        viewModel.fieldMascot
    }
    
    var body: some View {
        let size = isInRow ? Self.sizeInRow : WitlyTokens.tapSize
        // Not a `Button`, which would also take the end of a hold for a tap.
        WitlyMascotView(state, size: isInRow ? 34 : 28, isAnimated: state != .idea || card.movesForIdea)
            .keyframeAnimator(initialValue: WitlyDubHop(), trigger: taps) { view, hop in
                view
                    .scaleEffect(x: hop.width, y: hop.height, anchor: .bottom)
                    .offset(y: hop.lift)
            } keyframes: { _ in
                KeyframeTrack(\.width) {
                    CubicKeyframe(1.12, duration: 0.085)
                    CubicKeyframe(1, duration: 0.136)
                }
                KeyframeTrack(\.height) {
                    CubicKeyframe(0.85, duration: 0.085)
                    CubicKeyframe(1, duration: 0.136)
                }
                KeyframeTrack(\.lift) {
                    CubicKeyframe(0, duration: 0.085)
                    CubicKeyframe(-5, duration: 0.136)
                    CubicKeyframe(0, duration: 0.119)
                }
            }
            .frame(width: size, height: size)
            .contentShape(.rect)
            .gesture(LongPressGesture().onEnded { _ in viewModel.fieldMascotHeld() }
                .exclusively(before: TapGesture().onEnded(tapped)))
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(viewModel.fieldMascotLabel)
            .accessibilityValue(value)
            .accessibilityAction(.default, viewModel.fieldMascotTapped)
            .accessibilityAction(named: UntranslatedL10n.screenWitlyIdeasMascot, viewModel.fieldMascotHeld)
    }
    
    private func tapped() {
        if !reduceMotion {
            taps += 1
        }
        viewModel.fieldMascotTapped()
    }
    
    private var value: String {
        if state == .think {
            UntranslatedL10n.screenWitlyAskStepThinking
        } else {
            viewModel.hasWaitingIdea ? UntranslatedL10n.screenWitlyIdeasReady : ""
        }
    }
}

/// The mascot hops when it is tapped: it gets flat, jumps and settles.
private nonisolated struct WitlyDubHop {
    var width: CGFloat = 1
    var height: CGFloat = 1
    var lift: CGFloat = 0
}
