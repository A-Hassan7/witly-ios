//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What stays below the form: a line of news, the price, Make, and who gets the words.
struct WitlyMakeFoot: View {
    let form: WitlyMakeForm
    let kind: WitlyMakeKind
    /// Before anything else happens, while the keyboard is still there.
    let onTap: () -> Void
    let onGap: (WitlyMakeForm.Gap) -> Void
    let onMake: () -> Void
    let onFindOut: () -> Void
    let onBill: () -> Void
    let onCredits: () -> Void
    let onMaking: () -> Void
    let onPhotoUse: () -> Void
    /// Where the pill about it starts.
    var pillStart: WitlyPillStart?
    
    /// Nil where the price can't be cut, as it doesn't scroll.
    @Environment(\.witlyFormNote) private var priceNote
    
    /// The first tap may have been lost on the way, or nothing was sent.
    private var triesAgain: Bool {
        form.notice == .noAnswer || form.notice == .noSignal
    }
    
    private var isOn: Bool {
        form.notice == .noAnswer ? !form.isStarting && !form.isCancelling : form.canTry
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if let notice = form.notice, WitlyMakeNews.says(notice) {
                WitlyMakeNews(notice: notice, kind: kind.id, onCredits: onCredits, onMaking: onMaking)
            } else if let line = form.changeLine {
                WitlyMakeNewsText(title: line)
            }
            WitlyMakePrice(form: form, onTap: onBill)
            WitlyMainButton(title: triesAgain ? L10n.actionTryAgain : UntranslatedL10n.screenWitlyCreateSheetMake,
                            isBusy: form.isStarting || form.isReadingPhoto || form.isDone, isIncomplete: isOn && form.notice != .noAnswer && form.gap != nil, action: tap)
                .disabled(!isOn)
                .accessibilityIdentifier("witly-make-order")
                .background { WitlyPillMark { pillStart?.view = $0 }.allowsHitTesting(false) }
            WitlyMakePrivacy(hasPhoto: !form.usedPhotos.isEmpty, onPhotoUse: onPhotoUse)
        }
    }
    
    private func tap() {
        if form.notice == .noAnswer {
            onTap()
            onFindOut()
        } else if let gap = form.explainGap() {
            onGap(gap)
        } else {
            let canOrder = form.canOrder(whilePriceIsCut: priceNote?.isCut == true)
            onTap()
            if canOrder {
                onMake()
            }
        }
    }
}

/// What stands above the price: why the server or a photo said no, that two are being made, or that there is no connection. Only what
/// came of Cancel has a card in the form.
struct WitlyMakeNews: View {
    let notice: WitlyMakeForm.Notice
    var kind = WitlyCreationKind.image
    /// Nil on a page that only says what is wrong.
    var onCredits: (() -> Void)?
    /// Opens what is being made.
    var onMaking: (() -> Void)?
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    static func says(_ notice: WitlyMakeForm.Notice) -> Bool {
        switch notice {
        case .problem, .noSignal, .noAnswer: true
        case .notCancelled, .alreadyMade: false
        }
    }
    
    var body: some View {
        let texts = WitlyMakeNotice.texts(of: notice, kind: kind)
        // "View" is all that two being made need.
        let message = notice == .problem(.busy) ? nil : texts.message
        let isBeside = message == nil && !dynamicTypeSize.isAccessibilitySize
        let layout = isBeside ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            WitlyMakeNewsText(title: texts.title, message: message)
            if let action {
                WitlySteadyButton(action: action.perform) {
                    Text(action.title)
                        .font(WitlyTokens.Fonts.heading)
                        .foregroundStyle(accent.text)
                        .padding(.horizontal, 6)
                        .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    private var action: WitlyMakeNotice.Action? {
        switch notice {
        case .problem(.busy): onMaking.map { .init(title: L10n.actionView, perform: $0) }
        case .problem(.outOfCredits): onCredits.map { .init(title: UntranslatedL10n.screenWitlyCreditsAction, perform: $0) }
        default: nil
        }
    }
}

/// It comes into view by itself where all of the sheet scrolls.
struct WitlyMakeNewsText: View {
    let title: String
    var message: String?
    
    var body: some View {
        VStack(spacing: 2) {
            WitlyNumberText(text: title)
                .font(WitlyTokens.Fonts.preview.weight(.medium))
                .foregroundStyle(WitlyTokens.ink)
            if let message {
                Text(message)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.Make.quiet)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: WitlyTokens.tapSize)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("witly-make-news")
        .modifier(WitlyMakeComesIntoView(value: [title, message]))
    }
}

/// What it costs and what is left then. A tap shows how that comes about.
struct WitlyMakePrice: View {
    let form: WitlyMakeForm
    let onTap: () -> Void
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// Large text gets a line for each part.
    static func text(of form: WitlyMakeForm) -> String? {
        guard let price = form.price else { return nil }
        let cost = UntranslatedL10n.screenWitlyCreateCredits(price.credits.formatted())
        let left = form.creditsLeft.map { UntranslatedL10n.screenWitlyCreationsLeft(($0 - price.credits).formatted()) }
        return switch form.balance {
        case .unknown: cost
        case .plenty: [cost, left].compactMap(\.self).joined(separator: " · ")
        case .largeShare: [cost, UntranslatedL10n.screenWitlyCreateSheetLargeShare, left].compactMap(\.self).joined(separator: " · ")
        case .short(let missing): [cost, UntranslatedL10n.screenWitlyCreateSheetShort(missing.formatted())].joined(separator: " · ")
        }
    }
    
    var body: some View {
        if let text = Self.text(of: form) {
            WitlySteadyButton(action: onTap) {
                WitlyNumberText(text: text.witlyParts(at: dynamicTypeSize))
                    .font(WitlyTokens.Fonts.note.monospacedDigit().weight(form.balance.isDear ? .semibold : .regular))
                    .foregroundStyle(form.balance.isDear ? WitlyTokens.danger : WitlyTokens.Make.quiet)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(text)
            .accessibilityHint(UntranslatedL10n.screenWitlyCreateSheetPriceHint)
            .accessibilityIdentifier("witly-make-price")
            // The page behind it can't be left while an order is open.
            .disabled(form.isLocked)
            .witlyFormNote(news: text)
        }
    }
}

/// Who gets what is filled in. With a photo there is a question to it, and all of the line opens the answer.
private struct WitlyMakePrivacy: View {
    /// How far a finger reaches below the line, so that it is large enough to tap. Nothing else is there.
    private static let reach: CGFloat = 21
    
    let hasPhoto: Bool
    let onPhotoUse: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        if hasPhoto {
            WitlySteadyButton(action: onPhotoUse) {
                Text(photoText)
                    .font(WitlyTokens.Fonts.smallest)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, Self.reach)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.bottom, -Self.reach)
            .accessibilityIdentifier("witly-make-photo-use")
        } else {
            Text(UntranslatedL10n.screenWitlyCreateSheetWordsShared)
                .font(WitlyTokens.Fonts.smallest)
                .foregroundStyle(WitlyTokens.Make.quiet)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
    }
    
    private var photoText: AttributedString {
        var sentence = AttributedString(UntranslatedL10n.screenWitlyCreateSheetPhotoShared + " ")
        sentence.foregroundColor = WitlyTokens.Make.quiet
        var question = AttributedString(UntranslatedL10n.screenWitlyCreateSheetWho)
        question.foregroundColor = accent.text
        return sentence + question
    }
}

/// The page behind the price: what there is, what goes, and what stays.
struct WitlyMakeBill: View {
    let form: WitlyMakeForm
    let kind: WitlyMakeKind
    let onHeight: (CGFloat) -> Void
    let onBack: () -> Void
    
    var body: some View {
        WitlyMakeFrame(onHeight: onHeight) {
            WitlyMakeHead(closeTitle: L10n.actionBack, onClose: onBack) {
                WitlyMakeTitle(text: UntranslatedL10n.screenWitlyCreditsTitle)
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if let creditsLeft = form.creditsLeft {
                    WitlyMakeBillRow(title: UntranslatedL10n.screenWitlyCreateSheetBillHave, credits: creditsLeft.formatted())
                }
                if let price = form.price {
                    WitlyMakeBillRow(title: item(price), credits: "−\(price.credits.formatted())")
                    result(price)
                }
                if let warning {
                    Text(warning)
                        .foregroundStyle(WitlyTokens.danger)
                        .padding(.top, 18)
                }
                Text(UntranslatedL10n.screenWitlyCreateSheetBillNote)
                    .foregroundStyle(WitlyTokens.Make.quiet)
                    .padding(.top, 18)
                    .padding(.bottom, 14)
            }
            .font(WitlyTokens.Fonts.preview)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
        } foot: {
            WitlyMainButton(title: L10n.actionDone, action: onBack)
        }
    }
    
    // MARK: - Private
    
    private func item(_ price: WitlyCreationPrice) -> String {
        guard let seconds = price.seconds, seconds > 0 else { return UntranslatedL10n.screenWitlyCreateSheetBillOne(kind.name.lowercased()) }
        return UntranslatedL10n.screenWitlyCreateSheetBillSeconds(seconds.formatted(), (price.credits / seconds).formatted())
    }
    
    @ViewBuilder
    private func result(_ price: WitlyCreationPrice) -> some View {
        if case .short(let missing) = form.balance {
            WitlyMakeBillRow(title: UntranslatedL10n.screenWitlyCreateSheetBillShort, credits: missing.formatted(), isResult: true)
        } else if let creditsLeft = form.creditsLeft, form.balance != .unknown {
            WitlyMakeBillRow(title: UntranslatedL10n.screenWitlyCreateSheetBillLeft, credits: (creditsLeft - price.credits).formatted(), isResult: true)
        }
    }
    
    private var warning: String? {
        switch form.balance {
        case .short: UntranslatedL10n.screenWitlyCreateSheetBillTooFew
        case .largeShare: UntranslatedL10n.screenWitlyCreateSheetBillLargeShare
        case .plenty, .unknown: nil
        }
    }
}

/// A line of the page behind the price. With very large text the credits stand below what they are for, as both don't fit beside each other.
struct WitlyMakeBillRow: View {
    let title: String
    let credits: String
    var isResult = false
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            WitlyNumberText(text: title)
                .frame(maxWidth: .infinity, alignment: .leading)
            WitlyNumberText(text: credits)
                .monospacedDigit()
                .fontWeight(.semibold)
                .layoutPriority(1)
        }
        .font(isResult ? WitlyTokens.Fonts.mainButton : WitlyTokens.Fonts.body)
        .foregroundStyle(WitlyTokens.ink)
        .padding(.vertical, isLarge ? 8 : 12)
        .accessibilityElement(children: .combine)
    }
}
