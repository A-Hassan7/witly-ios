//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI
import SwiftUIIntrospect

/// The sizes of the pages before the chats. Every page has the mark, the title and the buttons at the same places.
nonisolated enum WitlyWayIn {
    static let edge: CGFloat = 20
    /// Between the title, with the text under it, and what follows.
    static let aboveContent: CGFloat = 24
    static let aboveContentWhenTight: CGFloat = 18
    
    /// Between the navigation bar, which every page has, and the mark.
    static func belowBar(isTight: Bool) -> CGFloat {
        isTight ? 0 : 24
    }
    
    /// Such as an iPhone SE, and a larger one with Display Zoom.
    static func isTight(_ screen: CGSize, isPhone: Bool) -> Bool {
        isPhone && max(screen.width, screen.height) <= 700
    }
    
    @MainActor static let isOnTightScreen = isTight(UIScreen.main.bounds.size, isPhone: UIDevice.current.userInterfaceIdiom == .phone)
    
    /// The square that the mark stands in.
    static func slot(isTight: Bool, textSize: DynamicTypeSize) -> CGFloat {
        isTight || textSize.isAccessibilitySize ? 52 : 96
    }
    
    /// Dub on a coral page. It gives way to large text, but never goes.
    static func coralMascot(isWelcome: Bool, isTight: Bool, textSize: DynamicTypeSize) -> CGFloat {
        if textSize.isAccessibilitySize || isTight && textSize >= .xxLarge {
            96
        } else if isTight {
            isWelcome ? 120 : 108
        } else {
            isWelcome ? 184 : 140
        }
    }
}

extension View {
    /// Coral and Dub on every page before the chats, whatever was chosen on this iPhone before.
    func witlyWayInLook() -> some View {
        environment(\.witlyAccent, .coral)
            .environment(\.witlyMascot, .dub)
            .tint(WitlyAccent.coral.text)
    }
    
    /// From iOS 26 a navigation bar with nothing in it, as on a page without the arrow back, takes no room. What is below it would then be higher
    /// than on the next page. With something in it the first page of a stack, or one on top of a page with a large title, also gets the row for a
    /// large title, 52 points of nothing. So the title is inline.
    func witlyKeepsBar(_ isNeeded: Bool = true) -> some View {
        toolbar {
            if isNeeded {
                ToolbarItem(placement: .principal) {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .accessibilityHidden(true)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - White pages

/// What stands at the top of a white page.
enum WitlyWayInMark {
    case mascot(WitlyMascotState, size: CGFloat = 84)
    case app(WitlyPlatformIdentity)
    /// On a round tint.
    case icon(KeyPath<CompoundIcons, Image>)
}

/// A white page: the mark, the title and the text under it, then `content`, and the buttons at the lower edge. The keyboard, slow drags and
/// notices are looked after by `FullscreenDialog`, so its rules count here too: a text field has `witlyDialogField()`, and buttons are
/// `WitlyMainButton`, `WitlyTextButton` or a `WitlySteadyButton`.
struct WitlyWayInPage<Content: View, Buttons: View>: View {
    let mark: WitlyWayInMark
    let title: String
    var message: String?
    /// The text is why something didn't work.
    var isProblem = false
    var messageIdentifier = ""
    /// `.scroll` for a page with two text fields.
    var buttonsPlace = WitlyDialogButtons.scrollWithLargeText
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons
    
    var body: some View {
        FullscreenDialog(topPadding: WitlyWayIn.belowBar(isTight: WitlyWayIn.isOnTightScreen), horizontalPadding: WitlyWayIn.edge, bottomHorizontalPadding: WitlyWayIn.edge,
                         witlyButtons: buttonsPlace) {
            VStack(spacing: WitlyWayIn.isOnTightScreen ? WitlyWayIn.aboveContentWhenTight : WitlyWayIn.aboveContent) {
                WitlyWayInHeader(mark: mark, title: title, message: message, isProblem: isProblem, messageIdentifier: messageIdentifier)
                content
            }
            .frame(maxWidth: .infinity)
            .witlySteadyButtons()
        } bottomContent: {
            VStack(spacing: 8) {
                buttons
            }
        }
        .background()
        .backgroundStyle(WitlyTokens.paper)
        .witlyKeepsBar()
        .witlyWayInLook()
    }
}

/// The top of a white page.
struct WitlyWayInHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let mark: WitlyWayInMark
    let title: String
    var message: String?
    var isProblem = false
    var messageIdentifier = ""
    /// The small mark of a tight screen, for a page whose buttons would be behind the keyboard. The words stay as they are.
    var hasSmallMark = false
    
    private var isTight: Bool {
        WitlyWayIn.isOnTightScreen
    }
    
    var body: some View {
        VStack(spacing: 0) {
            WitlyWayInMarkView(mark: mark, slot: WitlyWayIn.slot(isTight: isTight || hasSmallMark, textSize: dynamicTypeSize))
                .padding(.bottom, isTight || hasSmallMark ? 10 : 20)
            WitlyWayInTitle(text: title)
                .font(isTight ? .compound.headingMDBold : .compound.headingLGBold)
                .foregroundStyle(WitlyTokens.ink)
            if let message {
                Text(message)
                    .font(isTight ? WitlyTokens.Fonts.preview : WitlyTokens.Fonts.body)
                    .foregroundStyle(isProblem ? WitlyTokens.danger : WitlyTokens.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, isTight ? 6 : 10)
                    .accessibilityIdentifier(messageIdentifier)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The font comes from around it. At the accessibility sizes it gets smaller until its longest word fits.
struct WitlyWayInTitle: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let text: String
    
    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                WitlyWholeWords(text: text, alignment: .center)
            } else {
                Text(text)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct WitlyWayInMarkView: View {
    @Environment(\.witlyAccent) private var accent
    
    let mark: WitlyWayInMark
    let slot: CGFloat
    
    var body: some View {
        content
            .frame(width: slot, height: slot)
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var content: some View {
        switch mark {
        case .mascot(let state, let size):
            WitlyMascotView(state, size: min(size, slot), isAnimated: true)
        case .app(let platform):
            WitlyAppLogo(platform: platform, size: slot)
        case .icon(let icon):
            CompoundIcon(icon, size: .custom(slot * 0.44), relativeTo: WitlyTokens.Fonts.message)
                // It stays in its circle.
                .dynamicTypeSize(.large)
                .foregroundStyle(accent.text)
                .frame(width: min(84, slot), height: min(84, slot))
                .background(accent.tint, in: .circle)
        }
    }
}

// MARK: - Coral pages

/// A page filled with coral: cream Dub, the title and the text in the middle, and the buttons at the lower edge. Everything scrolls together
/// where it doesn't fit. Its buttons are `WitlyWayInCoralButton` and `WitlyWayInCoralLink`. It is the same in dark, with a dark clock.
struct WitlyWayInCoralPage<Content: View, Buttons: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Only Welcome has the large title.
    @ScaledMetric(relativeTo: .largeTitle) private var welcomeTitleSize: CGFloat = 38
    
    let mascot: WitlyMascotState
    let title: String
    var message: String?
    var isWelcome = false
    /// Between the texts and `content`.
    var aboveContent = WitlyWayIn.aboveContent
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons
    
    private var isTight: Bool {
        WitlyWayIn.isOnTightScreen
    }
    
    private var titleFont: Font {
        if isWelcome, !isTight {
            .system(size: welcomeTitleSize, weight: .bold)
        } else {
            isWelcome ? .compound.headingXLBold : .compound.headingLGBold
        }
    }
    
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 16)
                    middle
                    Spacer(minLength: 16)
                    VStack(spacing: 8) {
                        buttons
                    }
                    // As on the white pages.
                    .padding(.bottom, UIConstants.actionButtonBottomPadding + UIConstants.spacerHeight(in: geometry))
                }
                .readableFrame()
                .padding(.horizontal, WitlyWayIn.edge)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                .witlySteadyButtons()
            }
        }
        .foregroundStyle(WitlyAccent.coral.onFill)
        .background(WitlyAccent.coral.fill, ignoresSafeAreaEdges: .all)
        .witlyWayInLook()
        // What scrolls goes behind the bar.
        .toolbarBackground(WitlyAccent.coral.fill, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.light, for: .navigationBar)
        .modifier(WitlyWayInDarkBar())
        // Welcome has its name in the bar.
        .witlyKeepsBar(!isWelcome)
    }
    
    private var middle: some View {
        VStack(spacing: 0) {
            WitlyMascotView(mascot, size: WitlyWayIn.coralMascot(isWelcome: isWelcome, isTight: isTight, textSize: dynamicTypeSize),
                            isAnimated: true, isOnAccent: true)
                .padding(.bottom, isTight ? 10 : 20)
            WitlyWayInTitle(text: title)
                .font(titleFont)
            if let message {
                Text(message)
                    .font(WitlyTokens.Fonts.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            content
                .padding(.top, aboveContent)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The clock would be white on coral in dark, and before iOS 26 the arrow back coral too (`WitlyClock`).
private struct WitlyWayInDarkBar: ViewModifier {
    @State private var page = Page()
    
    func body(content: Content) -> some View {
        content
            .onAppear { WitlyClock.setDark(true, for: page) }
            .onDisappear { WitlyClock.setDark(false, for: page) }
    }
    
    private final class Page {
        isolated deinit {
            WitlyClock.setDark(false, for: self)
        }
    }
}

/// The main button on coral.
struct WitlyWayInCoralButton: View {
    let title: String
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            WitlyMainButtonLabel(title: title)
        }
        .buttonStyle(WitlyWayInCoralButtonStyle())
    }
}

private struct WitlyWayInCoralButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 27)
        configuration.label
            .witlyMainButtonSize()
            .foregroundStyle(.white)
            .background(WitlyAccent.coral.onFill, in: shape)
            .contentShape(shape)
            .witlyPressed(configuration.isPressed, opacity: 0.68)
    }
}

/// The quiet button on coral.
struct WitlyWayInCoralLink: View {
    let title: String
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyAccent.coral.onFill)
                .multilineTextAlignment(.center)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
    }
}

/// On the coral page after an app was connected: its chats are on their way.
struct WitlyWayInImportCard: View {
    let platform: WitlyPlatformIdentity
    let text: String
    
    var body: some View {
        HStack(spacing: 10) {
            WitlyAppLogo(platform: platform, size: 32)
            VStack(alignment: .leading, spacing: 8) {
                Text(text)
                    .font(WitlyTokens.Fonts.heading)
                    .fixedSize(horizontal: false, vertical: true)
                WitlyIndeterminateBar(color: WitlyAccent.coral.onFill, track: WitlyAccent.coral.onFill.opacity(0.17), height: 4)
            }
        }
        .foregroundStyle(WitlyTokens.OnAccent.mascotFace)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WitlyTokens.OnAccent.mascotBody, in: .rect(cornerRadius: WitlyTokens.Radius.quickButton))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Content

/// A name above a text field. The field has `WitlyWayInFieldStyle`.
struct WitlyWayInField<Field: View>: View {
    let title: String
    @ViewBuilder let field: Field
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.compound.bodySMSemibold)
                .foregroundStyle(WitlyTokens.ink)
                .padding(.leading, 4)
                .allowsHitTesting(false)
            field
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// As Compound's own style, which has round ends instead and no way to change that.
struct WitlyWayInFieldStyle: @MainActor TextFieldStyle {
    @FocusState private var isFocused: Bool
    
    /// Of the text field itself.
    let accessibilityIdentifier: String
    
    func _body(configuration: TextField<_Label>) -> some View {
        let shape = RoundedRectangle(cornerRadius: WitlyTokens.Radius.textBox)
        return configuration
            .focused($isFocused)
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .tint(WitlyAccent.coral.text)
            .introspect(.textField, on: .supportedVersions) { textField in
                textField.clearButtonMode = .whileEditing
                textField.attributedPlaceholder = NSAttributedString(string: textField.placeholder ?? "",
                                                                     attributes: [.foregroundColor: UIColor(WitlyTokens.muted)])
                textField.accessibilityIdentifier = accessibilityIdentifier
            }
            .padding(.leading, 14)
            .padding(.trailing, 11)
            .padding(.vertical, 11)
            .frame(minHeight: WitlyWayIn.isOnTightScreen ? 46 : 52)
            .background {
                shape.fill(WitlyTokens.field)
                    // Also for taps beside the text.
                    .onTapGesture { isFocused = true }
            }
            .witlyFieldMark(isInUse: isFocused, in: shape)
    }
}

/// What to do next, one line for each step. VoiceOver says the number with its step.
struct WitlyWayInSteps: View {
    @Environment(\.witlyAccent) private var accent
    
    var title: String?
    let steps: [String]
    
    var body: some View {
        VStack(alignment: .leading, spacing: WitlyWayIn.isOnTightScreen ? 6 : 10) {
            if let title {
                Text(title)
                    .font(WitlyTokens.Fonts.heading)
                    .foregroundStyle(WitlyTokens.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "\(index + 1).")
                        .bold()
                        .foregroundStyle(accent.text)
                    Text(step)
                        .foregroundStyle(WitlyTokens.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(WitlyTokens.Fonts.preview)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(index + 1). \(step)"))
                .accessibilityAddTraits(.isStaticText)
            }
        }
        .padding(WitlyWayIn.isOnTightScreen ? 12 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
    }
}

// MARK: - Previews

struct WitlyWayInParts_Previews: PreviewProvider {
    static var previews: some View {
        WitlyWayInPage(mark: .app(.whatsapp), title: "What’s your WhatsApp number?", message: "You’ll get a code to confirm it’s you.") {
            WitlyWayInField(title: "Phone number") {
                TextField("Phone number", text: .constant(""))
                    .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "example"))
                    .witlyDialogField()
            }
            WitlyWayInSteps(title: "How it works", steps: ["Tap the alert", "Enter this code"])
        } buttons: {
            WitlyMainButton(title: "Continue") { }
            WitlyTextButton(title: "Start over") { }
        }
        .previewDisplayName("White")
        
        WitlyWayInCoralPage(mascot: .read, title: "WhatsApp is connected!", message: "You can carry on while it finishes.") {
            WitlyWayInImportCard(platform: .whatsapp, text: "Bringing in your chats…")
        } buttons: {
            WitlyWayInCoralButton(title: "Take me to my chats") { }
            WitlyWayInCoralLink(title: "Not now") { }
        }
        .previewDisplayName("Coral")
    }
}
