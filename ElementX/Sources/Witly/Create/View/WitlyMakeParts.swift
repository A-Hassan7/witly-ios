//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

// What both pages of the Make sheet show.

/// The filled button.
struct WitlyMakeButton: View {
    let title: String
    var isBusy = false
    let action: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isBusy {
                    ProgressView().tint(accent.onFill)
                }
                Text(title).font(WitlyTokens.Fonts.bodyStrong)
            }
            .foregroundStyle(accent.onFill)
            .padding(.vertical, 9)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(accent.fill, in: .capsule)
            .opacity(isEnabled ? 1 : 0.46)
            .contentShape(.capsule)
        }
        .buttonStyle(WitlyMakeButtonStyle())
    }
}

/// `.plain` would dim a button that is off once more, and its title could hardly be read then.
private struct WitlyMakeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A button of words alone, under the others.
struct WitlyMakeTextButton: View {
    let title: String
    let action: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        Button(action: action) {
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
        if let line = form.quietLine {
            Text(line)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("witly-make-quiet_line")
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
    let form: WitlyMakeForm
    let kind: WitlyMakeKind
    var alignment = HorizontalAlignment.leading
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        if let price = form.price {
            VStack(alignment: alignment, spacing: 6) {
                Button { form.showsSum.toggle() } label: {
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
                    Text(sum(price))
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(alignment == .center ? .center : .leading)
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
        Text(text)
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
        Button { configuration.isOn.toggle() } label: {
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

/// Why it wasn't made. What is filled in stays, and Make tries again.
struct WitlyMakeNotice: View {
    let problem: WitlyCreationProblem
    
    private var texts: (title: String, message: String) {
        switch problem {
        case .failed, .modelError: (UntranslatedL10n.screenWitlyCreateSheetFailedTitle, UntranslatedL10n.screenWitlyCreateSheetFailedMessage)
        case .stillUploading: (UntranslatedL10n.screenWitlyCreateSheetBusyTitle, UntranslatedL10n.screenWitlyCreateSheetBusyMessage)
        default: (problem.title, problem.message)
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(texts.title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.ink)
            Text(texts.message)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("witly-make-problem")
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
        return Button { onSelect(choice.value) } label: {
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
