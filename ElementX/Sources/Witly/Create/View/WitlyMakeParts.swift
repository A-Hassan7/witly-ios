//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect

// What the pages of the Make sheet are made of.

/// A symbol of a kind. In dark mode the system would fill `face.smiling`, which is an outline in the drawing.
struct WitlyMakeSymbol: View {
    let image: Image
    
    var body: some View {
        image.hidden().overlay {
            Rectangle().fill(.foreground).mask { image.environment(\.colorScheme, .light) }
        }
    }
}

/// The message it is made from.
struct WitlyMakeQuote: View {
    let text: String
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        Text(text)
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .lineLimit(5)
            .padding(.vertical, 9)
            .padding(.horizontal, 12)
            .overlay(alignment: .leading) {
                Rectangle().fill(accent.fill).frame(width: 3)
            }
    }
}

/// Why it isn't being made, or what isn't known about it. What is filled in stays.
struct WitlyMakeNotice: View {
    struct Action {
        let title: String
        let perform: () -> Void
    }
    
    let notice: WitlyMakeForm.Notice
    var kind = WitlyCreationKind.image
    /// What helps, if something does.
    var action: Action?
    /// Opens "Your creations", which the text names.
    var onCreations: (() -> Void)?
    var background = WitlyTokens.soft
    
    @Environment(\.witlyAccent) private var accent
    
    static func texts(of notice: WitlyMakeForm.Notice, kind: WitlyCreationKind = .image) -> (title: String, message: String?) {
        switch notice {
        case .problem(.failed), .problem(.modelError): (UntranslatedL10n.screenWitlyCreateSheetFailedTitle, UntranslatedL10n.screenWitlyCreateSheetFailedMessage)
        case .problem(.stillUploading), .problem(.notNow): (UntranslatedL10n.screenWitlyCreateSheetBusyTitle, UntranslatedL10n.screenWitlyCreateSheetBusyMessage)
        case .problem(.unavailable): (WitlyCreationProblem.unavailable.title, UntranslatedL10n.screenWitlyCreateSheetUnavailableMessage)
        case .problem(let problem): (problem.title.withCurlyApostrophes, problem.message(for: kind).withCurlyApostrophes)
        case .noSignal: (UntranslatedL10n.screenWitlyCreateSheetNoSignal, nil)
        case .noAnswer: (UntranslatedL10n.screenWitlyCreateSheetNoSignal, UntranslatedL10n.screenWitlyCreateSheetNoAnswerMessage)
        case .notCancelled: (UntranslatedL10n.screenWitlyCreateSheetNotCancelledTitle, UntranslatedL10n.screenWitlyCreateSheetNotCancelledMessage)
        case .alreadyMade(let isCharged): (UntranslatedL10n.screenWitlyCreateSheetAlreadyMadeTitle,
                                           isCharged ? UntranslatedL10n.screenWitlyCreateSheetAlreadyMadeMessageCharged : UntranslatedL10n.screenWitlyCreateSheetAlreadyMadeMessage)
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let onCreations {
                // All of the text, as two words are too small to tap.
                WitlySteadyButton(action: onCreations) {
                    texts.frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else {
                texts
            }
            if let action {
                WitlySteadyButton(action: action.perform) {
                    Text(action.title)
                        .font(WitlyTokens.Fonts.heading)
                        .foregroundStyle(accent.text)
                        .frame(minHeight: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(background, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
    }
    
    // MARK: - Private
    
    private var texts: some View {
        let texts = Self.texts(of: notice, kind: kind)
        return VStack(alignment: .leading, spacing: 3) {
            Text(texts.title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.ink)
            if let message = texts.message {
                Text(styled(message))
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .multilineTextAlignment(.leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("witly-make-problem")
    }
    
    private func styled(_ message: String) -> AttributedString {
        var text = AttributedString(message)
        if onCreations != nil, let range = text.range(of: UntranslatedL10n.screenWitlyCreationsTitle) {
            text[range].foregroundColor = accent.text
            text[range].font = WitlyTokens.Fonts.note.weight(.semibold)
        }
        return text
    }
}

/// The card of the form, with what helps. It comes into view by itself, as large text can push it out. What fits on a line stands above
/// the price instead: see `WitlyMakeNews`.
struct WitlyMakeFormNotice: View {
    let form: WitlyMakeForm
    let kind: WitlyMakeKind
    /// Nil on a page that only says what is wrong.
    let onCredits: (() -> Void)?
    let onCreations: (() -> Void)?
    
    var body: some View {
        if let notice = form.notice, !WitlyMakeNews.says(notice) {
            WitlyMakeNotice(notice: notice, kind: kind.id, action: action(for: notice), onCreations: linksToCreations(notice) ? onCreations : nil,
                            background: WitlyTokens.Make.note)
                .modifier(WitlyMakeComesIntoView(value: notice))
        }
    }
    
    private func linksToCreations(_ notice: WitlyMakeForm.Notice) -> Bool {
        switch notice {
        case .notCancelled, .alreadyMade: true
        default: false
        }
    }
    
    private func action(for notice: WitlyMakeForm.Notice) -> WitlyMakeNotice.Action? {
        switch notice {
        case .problem(.outOfCredits): onCredits.map { .init(title: UntranslatedL10n.screenWitlyCreditsAction, perform: $0) }
        default: nil
        }
    }
}

extension String {
    /// With large text the parts between dots get a line each, so that no line ends in a dot.
    func witlyParts(at size: DynamicTypeSize) -> String {
        size.isAccessibilitySize ? replacing(" · ", with: "\n") : self
    }
}

extension View {
    /// How many lines a field shows. At the accessibility sizes it is as many as the text needs, so that it is never cut.
    /// - Parameter most: at the usual sizes, where more scroll inside the field. Nil is as many as the text needs there too.
    func witlyMakeLines(_ least: Int, upTo most: Int? = nil) -> some View {
        modifier(WitlyMakeLines(least: least, most: most))
    }
}

private struct WitlyMakeLines: ViewModifier {
    /// More than any text here has.
    private static let all = 1000
    
    let least: Int
    let most: Int?
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var showsAll: Bool {
        most == nil || dynamicTypeSize.isAccessibilitySize
    }
    
    func body(content: Content) -> some View {
        content
            .lineLimit(least...(showsAll ? Self.all : most ?? Self.all))
            // A field can take a drag for itself even with nothing to scroll in it, as the words on a meme did. Then the sheet stays.
            // `scrollDisabled` doesn't reach the text view. Only its drags are off, so that the cursor is followed as before.
            .introspect(.textField(axis: .vertical), on: .iOS(.v18...)) { [showsAll] in
                $0.panGestureRecognizer.isEnabled = !showsAll
            }
    }
}

/// Scrolls to something once it is there, and whenever it says something else.
struct WitlyMakeComesIntoView<Value: Equatable>: ViewModifier {
    let value: Value
    
    @State private var id = UUID()
    @Environment(\.witlyScrollTo) private var scrollTo
    
    func body(content: Content) -> some View {
        content
            .id(id)
            .task(id: value) {
                // A made-up screen that shows the end stays there.
                guard !WitlyRedesign.isOn("WITLY_END") else { return }
                withAnimation(.easeOut(duration: 0.2)) { scrollTo(id) }
            }
    }
}
