//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect

// What both pages of the Make sheet show.

/// A symbol of a kind. In dark mode the system would fill `face.smiling`, which is an outline in the drawing.
struct WitlyMakeSymbol: View {
    let image: Image
    
    var body: some View {
        image.hidden().overlay {
            Rectangle().fill(.foreground).mask { image.environment(\.colorScheme, .light) }
        }
    }
}

/// A button of words alone, under the others.
struct WitlyMakeTextButton: View {
    let title: String
    let action: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        WitlySteadyButton(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(accent.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// What is missing, or that the price changed. Nothing if there is nothing to say.
struct WitlyMakeQuietLine: View {
    let form: WitlyMakeForm
    
    var body: some View {
        if let line = form.changedPriceLine, line == form.quietLine {
            text(line).modifier(WitlyMakeComesIntoView(value: line))
        } else if let line = form.quietLine {
            text(line)
        }
    }
    
    private func text(_ line: String) -> some View {
        Text(line)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("witly-make-quiet_line")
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

/// How many letters of how many, near the end.
struct WitlyMakeCounter: View {
    let text: String?
    
    var body: some View {
        if let text {
            Text(text)
                .font(WitlyTokens.Fonts.note)
                .monospacedDigit()
                .foregroundStyle(WitlyTokens.muted)
                .padding(.horizontal, 5)
        }
    }
}

/// The price, and what it means for the credits left. A tap shows the sum.
struct WitlyMakePrice: View {
    /// What it says. The kind also moves it.
    private struct News: Equatable {
        let kind: WitlyCreationKind
        let price: WitlyCreationPrice
        let balance: WitlyMakeForm.Balance
    }
    
    let form: WitlyMakeForm
    let kind: WitlyMakeKind
    var alignment = HorizontalAlignment.leading
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        if let price = form.price {
            VStack(alignment: alignment, spacing: 6) {
                WitlySteadyButton { form.showsSum.toggle() } label: {
                    VStack(alignment: alignment, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(UntranslatedL10n.screenWitlyCreateCredits(price.credits.formatted()))
                                .font(WitlyTokens.Fonts.bodyStrong)
                                .foregroundStyle(WitlyTokens.ink)
                            Image(systemName: "info.circle")
                                .font(WitlyTokens.Fonts.preview)
                                .foregroundStyle(accent.text)
                                .accessibilityHidden(true)
                        }
                        note
                    }
                    .frame(minHeight: WitlyTokens.tapSize)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("witly-make-price")
                if form.showsSum {
                    WitlyTokens.edge.frame(height: 1)
                    Text(sum(price).witlyParts(at: dynamicTypeSize))
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(alignment == .center ? .center : .leading)
            // It has to be read before Make is tapped.
            .witlyFormNote(news: News(kind: kind.id, price: price, balance: form.balance), isOpen: form.showsSum)
        }
    }
    
    @ViewBuilder
    private var note: some View {
        switch form.balance {
        case .unknown:
            EmptyView()
        case .plenty:
            Text(UntranslatedL10n.screenWitlyCreateSheetPlenty)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.muted)
        case .largeShare(let left):
            warning(UntranslatedL10n.screenWitlyCreateSheetLargeShare(left.formatted()))
        case .short(let missing):
            warning(UntranslatedL10n.screenWitlyCreateSheetShort(missing.formatted()))
        }
    }
    
    private func warning(_ text: String) -> some View {
        Text(text.witlyParts(at: dynamicTypeSize))
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.danger)
    }
    
    private func sum(_ price: WitlyCreationPrice) -> String {
        let cost = if let seconds = price.seconds, seconds > 0, price.credits.isMultiple(of: seconds) {
            UntranslatedL10n.screenWitlyCreateSheetSumSeconds(seconds.formatted(), (price.credits / seconds).formatted())
        } else {
            UntranslatedL10n.screenWitlyCreateSheetSum(kind.name, price.credits.formatted())
        }
        let left = form.creditsLeft.map { left in
            left < price.credits
                ? UntranslatedL10n.screenWitlyCreateSheetLeftShort(left.formatted(), kind.name.lowercased())
                : UntranslatedL10n.screenWitlyCreateSheetLeft(left.formatted(), (left - price.credits).formatted())
        }
        return [cost, left].compactMap(\.self).joined(separator: "\n")
    }
}

/// The price with Make beside it, or below it in large text, where the price needs the whole width.
///
/// Make never ends above the price. So whatever is scrolled, the keyboard can't cut the price while Make is whole.
struct WitlyMakePriceRow<Price: View, Make: View>: View {
    @ViewBuilder let price: Price
    @ViewBuilder let make: Make
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var isBelow: Bool {
        dynamicTypeSize >= .xxLarge
    }
    
    var body: some View {
        let layout = isBelow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 10))
        layout {
            price
                // At least as high as the button, so that a short price stays level with its top.
                .frame(maxWidth: .infinity, minHeight: isBelow ? nil : 48, alignment: .topLeading)
            make
                .frame(width: isBelow ? nil : 138)
        }
    }
}

/// The user says that everyone in the photos is fine with it.
struct WitlyMakePhotoTick: View {
    @Bindable var form: WitlyMakeForm
    
    var body: some View {
        Toggle(form.usedPhotos.count > 1 ? UntranslatedL10n.screenWitlyCreateSheetAgreePhotos : UntranslatedL10n.screenWitlyCreateSheetAgreePhoto,
               isOn: $form.content.isAgreed)
            .toggleStyle(WitlyMakeTickStyle())
            .accessibilityIdentifier("witly-make-people_agree")
    }
}

private struct WitlyMakeTickStyle: ToggleStyle {
    @ScaledMetric private var scale: CGFloat = 1
    @Environment(\.witlyAccent) private var accent
    
    /// Grows with the text, up to twice its size.
    private var size: CGFloat {
        23 * min(max(scale, 1), 2)
    }
    
    func makeBody(configuration: Configuration) -> some View {
        WitlySteadyButton { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: WitlyTokens.Radius.tickBox)
                    .fill(configuration.isOn ? accent.text : .clear)
                    .strokeBorder(configuration.isOn ? .clear : WitlyTokens.muted, lineWidth: 1.5)
                    .overlay {
                        if configuration.isOn {
                            Image(systemName: "checkmark")
                                .font(.system(size: size / 2, weight: .bold))
                                .foregroundStyle(WitlyTokens.paper)
                        }
                    }
                    .frame(width: size, height: size)
                configuration.label
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.ink)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Why it isn't being made, or what isn't known about it. What is filled in stays.
struct WitlyMakeNotice: View {
    struct Action {
        let title: String
        var isOn = true
        let perform: () -> Void
    }
    
    let notice: WitlyMakeForm.Notice
    var kind = WitlyCreationKind.image
    /// What helps, if something does.
    var action: Action?
    /// Opens "Your creations", which the text names.
    var onCreations: (() -> Void)?
    /// In a chat it stands on the wallpaper.
    var fill = WitlyTokens.soft
    
    @Environment(\.witlyAccent) private var accent
    
    /// For VoiceOver, once it shows.
    static func spoken(_ notice: WitlyMakeForm.Notice) -> String {
        let texts = Self.texts(of: notice)
        return [texts.title, texts.message].compactMap(\.self).joined(separator: ". ")
    }
    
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
                .disabled(!action.isOn)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(fill, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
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

/// The card of the form, with what helps. It comes into view by itself, as large text can push it out.
struct WitlyMakeFormNotice: View {
    let form: WitlyMakeForm
    let kind: WitlyMakeKind
    let onFindOut: () -> Void
    let onCredits: () -> Void
    let onCreations: () -> Void
    
    var body: some View {
        if let notice = form.notice {
            WitlyMakeNotice(notice: notice, kind: kind.id, action: action(for: notice), onCreations: linksToCreations(notice) ? onCreations : nil)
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
        case .noAnswer: .init(title: L10n.actionTryAgain, isOn: !form.isStarting, perform: onFindOut)
        case .problem(.outOfCredits): .init(title: UntranslatedL10n.screenWitlyCreditsAction, perform: onCredits)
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

/// A row of choices of which one is chosen, below each other when large text needs the room.
struct WitlyMakeChoices<Value: Hashable>: View {
    let choices: [(value: Value, title: String)]
    let selection: Value
    let onSelect: (Value) -> Void
    
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 3) {
                ForEach(choices, id: \.value) { button($0) }
            }
            VStack(spacing: 3) {
                ForEach(choices, id: \.value) { button($0) }
            }
        }
        .padding(4)
        .background(WitlyTokens.field, in: .rect(cornerRadius: 18))
    }
    
    private func button(_ choice: (value: Value, title: String)) -> some View {
        let isSelected = choice.value == selection
        return WitlySteadyButton { onSelect(choice.value) } label: {
            Text(choice.title)
                .font(WitlyTokens.Fonts.heading)
                .lineLimit(1)
                // A long one takes the room that the others don't need.
                .fixedSize()
                .foregroundStyle(isSelected ? WitlyTokens.ink : WitlyTokens.muted)
                .padding(.horizontal, 9)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 15).fill(WitlyTokens.paper).shadow(color: .black.opacity(0.13), radius: 2.5, y: 1)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
