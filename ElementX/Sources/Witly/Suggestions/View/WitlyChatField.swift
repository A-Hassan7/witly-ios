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
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    // Without it the field would come back at once, and go again.
                    if !ideaCard.isHintInPlaceOfField {
                        ideaCard.fieldHeight = height
                    }
                }
                .modifier(WitlyFieldGivesWay(card: ideaCard))
        } else {
            background { WitlyPillMark { viewModel.assistant.making.travel.add(field: $0) }.allowsHitTesting(false) }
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

/// A view of its own, so that the chat isn't built anew for it.
///
/// The field is taken out, as VoiceOver could still find one that is only transparent. The hint has the keyboard then, and what was typed is in
/// the view model.
private struct WitlyFieldGivesWay: ViewModifier {
    let card: WitlyIdeaCard
    
    func body(content: Content) -> some View {
        if card.isHintInPlaceOfField {
            // Without any view here, the colour behind the field would go too.
            Color.clear.frame(height: 0)
        } else {
            content
        }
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
        Group {
            if let viewModel, let card = viewModel.ideaCard {
                WitlyChatField(viewModel: viewModel, card: card, hint: hint) { header } text: { content }
            } else {
                content.messageComposerStyle(header: header)
            }
        }
        .background { WitlyPillMark { viewModel?.assistant.making.travel.add(field: $0) }.allowsHitTesting(false) }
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
            if !viewModel.hidesQuoteInField {
                header
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(.horizontal, 15)
                    // Beside the text the field's own edge is space enough.
                    .padding(.vertical, hasHeaderBeside ? -6 : 0)
                    .frame(maxWidth: hasHeaderBeside ? 230 : nil)
            }
            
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
                                .witlyGivesWayToVoiceBar()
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
        .clipShape(WitlyChatFieldClip(cornerRadius: WitlyTokens.tapSize / 2, hasMascot: hasMascot))
        .witlyFieldMark(isInUse: card.isFieldFocused, in: shape)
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

/// Everything stays inside the field but the mascot, which can hop a little above it.
nonisolated struct WitlyChatFieldClip: Shape {
    let cornerRadius: CGFloat
    let hasMascot: Bool
    
    func path(in rect: CGRect) -> Path {
        let field = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
        guard hasMascot else { return field }
        // As far as the round corner under it. Nothing else is there.
        let width = min(rect.width, WitlyTokens.tapSize + 6)
        return field.union(Path(CGRect(x: rect.maxX - width, y: rect.minY - WitlyLivelyDrawing.margin,
                                       width: width, height: WitlyLivelyDrawing.margin + rect.height / 2)))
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
    
    @Environment(\.witlyMascot) private var mascot
    /// Goes away by itself when the phone takes the touch.
    @GestureState private var isPressed = false
    /// Goes up each time it is held, for the phone to answer.
    @State private var holds = 0
    /// Goes on from the hold to a row of the menu.
    @State private var finger = WitlyFinger()
    @AccessibilityFocusState private var isFocused: Bool
    
    private var state: WitlyMascotState {
        viewModel.fieldMascot
    }
    
    private var size: CGFloat {
        isInRow ? Self.sizeInRow : WitlyTokens.tapSize
    }
    
    var body: some View {
        // Always this large in the field and in the row, whatever else is on the mascot.
        Color.clear
            .frame(width: size, height: size)
            .overlay { button }
    }
    
    private var button: some View {
        picture
            .background { WitlyFingerMoveWatch(finger: finger) }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { card.mascotX = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(viewModel.fieldMascotLabel(mascot))
            .accessibilityValue(value)
            .accessibilityAction(.default, tapped)
            .accessibilityActions {
                Button(UntranslatedL10n.screenWitlyShortcutsShow, action: held)
                ForEach(viewModel.mascotCardRows, id: \.self) { row in
                    Button(row.spokenTitle) { viewModel.openAndChoose(row) }
                }
            }
            .accessibilityFocused($isFocused)
            .onChange(of: card.isMenuShown) {
                // Not while the user writes.
                if !card.isMenuShown, !card.isFieldFocused {
                    isFocused = true
                }
            }
            .onAppear {
                guard card.takesMascotToFocus() else { return }
                // VoiceOver doesn't know it yet.
                Task { isFocused = true }
            }
    }
    
    private var picture: some View {
        // Not a `Button`, which would also take the end of a hold for a tap.
        WitlyLivelyMascotView(director: card.lively, situation: viewModel.livelySituation, isShown: card.isFieldShown, size: isInRow ? 34 : 28)
            .frame(width: size, height: size)
            .contentShape(.rect)
            .gesture(TapGesture().onEnded(finger.pressing(tapped)))
            // The finger that goes on to a row also times the hold, as for ⋯, and not a gesture beside it.
            .background { WitlyHoldArea(finger: finger, hasFeedback: false, onHold: held) }
            // Only tells the mascot about the finger. What a touch does is up to the two above.
            .simultaneousGesture(DragGesture(minimumDistance: 0)
                .updating($isPressed) { _, isPressed, _ in isPressed = true }
                .onChanged { touch in
                    if hypot(touch.translation.width, touch.translation.height) > WitlyLivelyDirector.holdDistance {
                        card.lively.pressCancelled()
                    }
                })
            .onChange(of: isPressed) {
                if isPressed {
                    card.lively.fingerDown()
                } else {
                    card.lively.fingerLifted()
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: holds)
    }
    
    private func tapped() {
        // A tap that closes the menu brings no idea, but one can wait.
        let showsIdea = card.isMenuShown || card.isPopularShown ? viewModel.hasWaitingIdea : viewModel.idea != nil && !viewModel.isDubShowing
        card.lively.tapped(showsIdea: showsIdea)
        viewModel.fieldMascotTapped()
    }
    
    /// The finger is still down, and can go on to a row.
    private func held() {
        holds += 1
        card.lively.held()
        viewModel.fieldMascotHeld()
        if card.isMenuShown {
            finger.follow(card.menuSlide)
        }
    }
    
    private var value: String {
        // It also thinks while something is made, whether there is an idea or not.
        if viewModel.hasWaitingIdea {
            UntranslatedL10n.screenWitlyIdeasReady
        } else {
            state == .think ? UntranslatedL10n.screenWitlyAskStepThinking : ""
        }
    }
}
