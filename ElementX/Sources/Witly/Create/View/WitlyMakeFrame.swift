//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// How much room the phone has for the Make sheet. It comes from the window alone, so the sheet can't change it.
nonisolated struct WitlyMakeRoom: Equatable, Sendable {
    var width: CGFloat = 390
    var height: CGFloat = 844
    /// iOS adds it to the height that a sheet asks for.
    var bottomInset: CGFloat = 34
    
    /// Then the sheet takes all of the height, with smaller pictures.
    var isShort: Bool {
        height < 716
    }
    
    var isNarrow: Bool {
        width < 351
    }
    
    /// All of a page scrolls then, with its title and what is below the form.
    static func scrollsWhole(_ dynamicTypeSize: DynamicTypeSize, _ verticalSizeClass: UserInterfaceSizeClass?) -> Bool {
        dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact
    }
    
    @MainActor static var current: WitlyMakeRoom {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.keyWindow ?? scene?.windows.first else { return .init() }
        return .init(width: window.bounds.width, height: window.bounds.height, bottomInset: window.safeAreaInsets.bottom)
    }
}

extension EnvironmentValues {
    @Entry var witlyMakeRoom = WitlyMakeRoom()
}

/// A page of the Make sheet: its title and what is below the form stay where they are, and only what is between them scrolls. With the
/// largest text, and on an iPhone on its side, nothing would be left between them, so there all of it scrolls.
struct WitlyMakeFrame<Head: View, Content: View, Foot: View>: View {
    /// The keyboard is there. The foot stands on it.
    var isEditing = false
    /// It was on the screen until now. With a hardware keyboard there is none, and nothing that could jump.
    var hasKeyboard = false
    /// What a tap takes out of the content. Once one goes the rest moves up, and for a moment nothing there takes a tap (`witlyRestsWhenRowsGo`).
    var removable: [String] = []
    /// How high the sheet has to be for all of it, or no end of it for a large sheet.
    let onHeight: (CGFloat) -> Void
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @ViewBuilder let foot: Foot
    
    @State private var headHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var footHeight: CGFloat = 0
    @State private var turns = WitlyMakeTurns()
    @Environment(\.witlyMakeRoom) private var room
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitchControlOn
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    private var scrollsWhole: Bool {
        WitlyMakeRoom.scrollsWhole(dynamicTypeSize, verticalSizeClass)
    }
    
    /// Not where the sheet has all of the height: it doesn't move there, and the page stays where one had scrolled to. Nor with VoiceOver,
    /// Switch Control or a hardware keyboard, which would lose their place on the page: Tab goes from a field to the next button.
    private var isNewAfterTyping: Bool {
        hasKeyboard && !room.isShort && !scrollsWhole && !isVoiceOverOn && !isSwitchControlOn
    }
    
    /// The keyboard takes the place of the home indicator, so then iOS adds nothing.
    private var height: CGFloat {
        guard !room.isShort, !scrollsWhole else { return .infinity }
        return headHeight + contentHeight + footHeight - (isEditing ? 0 : room.bottomInset)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if !scrollsWhole {
                head.witlySteadyButtons().witlyTakesPulls().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            }
            WitlyFormScrollView {
                VStack(spacing: 0) {
                    if scrollsWhole {
                        head
                    }
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, WitlyTokens.Make.edge)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                    if scrollsWhole {
                        paddedFoot
                    }
                }
                .witlySteadyButtons()
            }
            .witlyRestsWhenRowsGo(removable)
            if !scrollsWhole {
                // Make costs credits, so a finger that pulls here must not press it.
                paddedFoot.witlySteadyButtons().witlyTakesPulls().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footHeight = $0 }
            }
        }
        // What is at the very bottom counts the room of the home indicator itself. Not that of the keyboard.
        .ignoresSafeArea(.container, edges: .bottom)
        // All that the user filled in is kept outside of the page.
        .id(turns.count(isEditing: isEditing, isNewAfterTyping: isNewAfterTyping))
        // The old one must not fade out over it.
        .transition(.identity)
        .onChange(of: height, initial: true) { onHeight(height) }
    }
    
    private var paddedFoot: some View {
        foot
            .witlyIsFoot(!scrollsWhole)
            .padding(.horizontal, WitlyTokens.Make.edge)
            .padding(.top, 8)
            .padding(.bottom, isEditing ? 10 : room.isShort ? 12 : 24)
    }
}

/// Makes the page a new one each time the typing ends. The sheet gets its lower height at once then, and a page that was there with the keyboard
/// is laid out in that less all of the keyboard, whose room goes only bit by bit. Hardly any height was left, and the foot stood over the title.
/// A new page has its right places from the first picture on. Never new when the typing begins, as the field would lose the focus.
///
/// Not observed: it is asked while the page is drawn.
final class WitlyMakeTurns {
    private var wasEditing = false
    private var turns = 0
    
    func count(isEditing: Bool, isNewAfterTyping: Bool) -> Int {
        if wasEditing, !isEditing, isNewAfterTyping {
            turns += 1
        }
        wasEditing = isEditing
        return turns
    }
}

/// The top of a page of the Make sheet: its title, and the way out at the right.
struct WitlyMakeHead<Title: View>: View {
    /// What VoiceOver says for the ×.
    var closeTitle = L10n.actionClose
    /// Puts the keyboard away, in place of the ×. Nil while nobody types.
    var onDone: (() -> Void)?
    let onClose: () -> Void
    @ViewBuilder let title: Title
    
    @Environment(\.witlyMakeRoom) private var room
    
    var body: some View {
        HStack(spacing: 8) {
            title
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onDone {
                WitlySteadyButton(action: onDone) {
                    Text(L10n.actionDone)
                        .font(WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(WitlyTokens.Make.quiet)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else {
                WitlySteadyButton(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(WitlyTokens.ink)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(closeTitle)
                .accessibilityIdentifier("witly-make-close")
            }
        }
        .frame(minHeight: 48)
        .padding(.leading, WitlyTokens.Make.edge)
        .padding(.trailing, 12)
        .padding(.top, room.isShort ? 6 : 14)
    }
}

/// The title of a page that has nothing to choose in it.
struct WitlyMakeTitle: View {
    let text: String
    
    var body: some View {
        Text(text)
            .font(WitlyTokens.Fonts.message)
            .foregroundStyle(WitlyTokens.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The title of the first page, which is also the button for the kind.
struct WitlyMakeKindTitle: View {
    let kind: WitlyMakeKind
    let isOpen: Bool
    let onTap: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: onTap) {
            HStack(spacing: 8) {
                Text(UntranslatedL10n.screenWitlyCreateSheetTitle(kind.name.lowercased()))
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(WitlyTokens.Make.quiet)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: WitlyTokens.tapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetTitleChange(kind.name.lowercased()))
        .accessibilityValue(isOpen ? L10n.a11yStateExpanded : L10n.a11yStateCollapsed)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("witly-make-kind")
    }
}

/// The kinds to choose from, over the sheet. A tap beside it closes it.
struct WitlyMakeKindMenu: View {
    let kinds: [WitlyMakeKind]
    let selection: WitlyCreationKind
    let onChoose: (WitlyCreationKind) -> Void
    let onClose: () -> Void
    
    @AccessibilityFocusState private var focus: WitlyCreationKind?
    @Environment(\.witlyMakeRoom) private var room
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            // It lies over all that scrolls, so it has to take a pull too (`witlyTakesPulls`).
            ScrollView {
                Color.clear.frame(height: 1)
            }
            .scrollBounceBehavior(.automatic)
            .contentShape(.rect)
            .onTapGesture(perform: onClose)
            .accessibilityHidden(true)
            // As wide as its longest name.
            VStack(spacing: 0) {
                ForEach(kinds) { row($0) }
            }
            .witlySteadyButtons()
            .witlyTakesPulls()
            .fixedSize(horizontal: true, vertical: false)
            .padding(6)
            .background(WitlyTokens.input, in: .rect(cornerRadius: 18))
            .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
            .shadow(color: .black.opacity(0.16), radius: 17, y: 8)
            .padding(.leading, 12)
            .padding(.top, room.isShort ? 54 : 62)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .onAppear { focus = selection }
    }
    
    private func row(_ kind: WitlyMakeKind) -> some View {
        let isSelected = kind.id == selection
        return WitlySteadyButton { onChoose(kind.id) } label: {
            HStack(spacing: 12) {
                WitlyMakeSymbol(image: kind.image)
                    .font(.system(size: 19))
                    .frame(width: 26)
                Text(kind.name)
                    .font(WitlyTokens.Fonts.body)
                    .lineLimit(1)
                Spacer(minLength: 24)
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(WitlyTokens.ink)
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(isSelected ? WitlyTokens.Make.note : .clear, in: .rect(cornerRadius: 13))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityFocused($focus, equals: kind.id)
    }
}
