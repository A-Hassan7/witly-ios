//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension WitlyRedesign {
    /// The Make sheet in place of today's Create sheet, which Ask Witly, "Your creations" and a finished creation open. Not
    /// before the server recognises a repeated order (`order_id`).
    static let showsMakeSheet = isOn("WITLY_MAKE")
}

/// "Make something": a low sheet to make a meme, a picture or a video, with what was under it still in view. The same one
/// wherever it is opened. Its second page has the photos, the shape and the length.
struct WitlyMakeSheet: View {
    let assistant: WitlyAssistant
    /// Opened in a chat, where the result can be sent. Not from Ask Witly, also when that is about a chat.
    let isInChat: Bool
    /// The message it is made from. It is only shown, and never sent anywhere.
    let quote: String?
    /// The idea it was filled in from has gone, and the sheet closes by itself. Whoever opened it says why.
    let onIdeaGone: () -> Void
    let onMade: (WitlyCreation) -> Void
    
    @State private var form: WitlyMakeForm
    @State private var showsOptions: Bool
    @State private var showsCreations = false
    @State private var showsPopular = false
    @State private var height: CGFloat = 420
    @Environment(\.dismiss) private var dismiss
    
    /// - Parameter draft: what is filled in already.
    init(assistant: WitlyAssistant, draft: WitlyCreationDraft, isInChat: Bool, quote: String? = nil,
         onIdeaGone: @escaping () -> Void = { }, onMade: @escaping (WitlyCreation) -> Void) {
        self.init(assistant: assistant, form: .init(draft: draft, store: assistant.creations, credits: assistant.credits), isInChat: isInChat,
                  quote: quote, onIdeaGone: onIdeaGone, onMade: onMade)
    }
    
    init(assistant: WitlyAssistant, form: WitlyMakeForm, isInChat: Bool, quote: String? = nil, showsOptions: Bool = false,
         onIdeaGone: @escaping () -> Void = { }, onMade: @escaping (WitlyCreation) -> Void) {
        self.assistant = assistant
        self.isInChat = isInChat
        self.quote = quote
        self.onIdeaGone = onIdeaGone
        self.onMade = onMade
        _showsOptions = State(initialValue: showsOptions)
        _form = State(initialValue: form)
    }
    
    var body: some View {
        Group {
            if showsOptions, form.kind != nil, !isOutOfCredits {
                WitlyMakeOptionsView(form: form, assistant: assistant, quote: quote, onBack: { showsOptions = false }, onMake: make, onFindOut: findOut)
            } else {
                WitlyFormScrollView {
                    compact
                        .padding(.horizontal, WitlyTokens.Space.screenEdge)
                        .padding(.top, 26 - WitlyGrabberStrip.height)
                        .padding(.bottom, 6)
                        .witlySteadyButtons()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + WitlyGrabberStrip.height }
                }
                .scrollBounceBehavior(.basedOnSize)
                .witlyScrollsBelowGrabber()
            }
        }
        .background(WitlyTokens.paper)
        .presentationDetents([showsOptions ? .large : .height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.paper)
        // Swiping it away wouldn't say whether it is still made. Cancel does.
        .interactiveDismissDisabled(form.isUnsettled)
        .sheet(isPresented: $showsCreations) {
            WitlyCreationsScreen(assistant: assistant, roomID: form.scope.roomID) { showsCreations = false }
        }
        .sheet(isPresented: $showsPopular) {
            WitlyPopularSheet(assistant: assistant, roomID: form.scope.roomID)
        }
        // Prices and limits can have changed since the last time.
        .task { await assistant.refresh() }
        .onChange(of: form.isIdeaGone) { _, isGone in
            if isGone {
                onIdeaGone()
                dismiss()
            }
        }
        .onChange(of: form.changedPriceLine) { _, line in
            if let line {
                AccessibilityNotification.Announcement(line).post()
            }
        }
        .onChange(of: form.notice) { _, notice in
            if let notice {
                let texts = WitlyMakeNotice.texts(of: notice, kind: form.kind?.id ?? .image)
                AccessibilityNotification.Announcement([texts.title, texts.message].compactMap(\.self).joined(separator: ". ")).post()
            }
        }
    }
    
    // MARK: - Private
    
    private var compact: some View {
        VStack(spacing: 0) {
            if isOutOfCredits {
                outOfCredits
            } else if let kind = form.kind {
                WitlyMakeCompactView(form: form, kind: kind, isInChat: isInChat, quote: quote, onOptions: { showsOptions = true },
                                     onPopular: assistant.popular.isAvailable ? { showsPopular = true } : nil, onMake: make,
                                     onFindOut: findOut, onCredits: showCredits, onCreations: { showsCreations = true })
            } else if assistant.creations.makeKinds == nil, assistant.creations.loadState == .loading {
                ProgressView()
                    .accessibilityLabel(L10n.commonLoading)
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                // Also with an older server, which says no prices.
                WitlyMakeNotice(notice: assistant.creations.isOffline ? .noSignal : .problem(.unavailable),
                                action: assistant.creations.loadState == .failed ? .init(title: L10n.actionTryAgain, perform: reload) : nil)
            }
            WitlyMakeTextButton(title: L10n.actionCancel) {
                Task {
                    if await form.cancel() {
                        dismiss()
                    }
                }
            }
            .disabled(form.isCancelling)
            .padding(.top, 4)
        }
    }
    
    /// While an order is open its card says more.
    private var isOutOfCredits: Bool {
        assistant.credits.isUsedUp && !form.isLocked
    }
    
    private var outOfCredits: some View {
        VStack(spacing: 0) {
            WitlyMascotView(.doze, size: 98, isAnimated: true)
            Text(UntranslatedL10n.screenWitlyCreateSheetNoCreditsTitle)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
            Text([assistant.credits.resetDateText.map { UntranslatedL10n.screenWitlyCreateSheetNoCreditsMore($0) },
                  UntranslatedL10n.screenWitlyCreateSheetNoCreditsMessage].compactMap(\.self).joined(separator: " "))
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .padding(.top, 6)
            WitlyMainButton(title: UntranslatedL10n.screenWitlyCreditsAction, isCompact: true, action: showCredits)
                .padding(.top, 18)
            // Sending one costs no credits.
            if assistant.popular.isAvailable {
                WitlyMakePopularLink { showsPopular = true }
                    .padding(.top, 8)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
    
    private func make() {
        close { await form.make() }
    }
    
    private func findOut() {
        close { await form.findLostOrder() }
    }
    
    /// Once there is something.
    private func close(with creation: @escaping () async -> WitlyCreation?) {
        Task {
            guard let creation = await creation() else { return }
            onMade(creation)
            dismiss()
        }
    }
    
    private func reload() {
        Task { await assistant.refresh() }
    }
    
    private func showCredits() {
        assistant.actions.send(.showCredits)
    }
}

/// The first page: what to make, in words, and what it costs.
private struct WitlyMakeCompactView: View {
    @Bindable var form: WitlyMakeForm
    let kind: WitlyMakeKind
    let isInChat: Bool
    let quote: String?
    let onOptions: () -> Void
    /// Opens the popular memes and GIFs. Nil while the server has them switched off.
    let onPopular: (() -> Void)?
    let onMake: () -> Void
    let onFindOut: () -> Void
    let onCredits: () -> Void
    let onCreations: () -> Void
    
    @FocusState private var focus: WitlyMakeKind.Box.Field?
    @Environment(\.witlyFormNote) private var priceNote
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            if let quote {
                WitlyMakeQuote(text: quote)
                    .padding(.top, 4)
                    .padding(.bottom, 2)
            }
            Group {
                ForEach(kind.boxes) { box in
                    switch box.id {
                    case .prompt: promptBox(box)
                    case .lettering: letteringBox(box)
                    }
                }
                WitlyMakeQuietLine(form: form)
                    .padding(.top, 6)
                kinds
                    .padding(.top, 12)
                if !form.usedPhotos.isEmpty {
                    WitlyMakePhotoTick(form: form)
                        .padding(.top, 5)
                }
            }
            .disabled(form.isLocked)
            WitlyMakeFormNotice(form: form, kind: kind, onFindOut: onFindOut, onCredits: onCredits, onCreations: onCreations)
                .padding(.top, form.notice == nil ? 0 : 12)
            priceAndMake
                .padding(.top, 14)
            shared
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 9)
            if kind.id == .meme, let onPopular {
                WitlyMakePopularLink(onOpen: onPopular)
                    // Sending one closes this sheet, and with it what is known about an open order.
                    .disabled(form.isLocked)
                    .padding(.top, 8)
            }
        }
        .disabled(form.isStarting)
    }
    
    // MARK: - Private
    
    private var title: some View {
        // Below each other when large text doesn't fit on one line.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                titleText.fixedSize()
                Spacer(minLength: 0)
                optionsButton.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                titleText
                optionsButton
            }
        }
        .frame(minHeight: WitlyTokens.tapSize)
    }
    
    private var titleText: some View {
        Text(UntranslatedL10n.screenWitlyCreateMakeSomething)
            .font(WitlyTokens.Fonts.dialogTitle)
            .foregroundStyle(WitlyTokens.ink)
            .accessibilityAddTraits(.isHeader)
    }
    
    /// Not for a meme, which takes no photos.
    @ViewBuilder
    private var optionsButton: some View {
        if kind.takesPhotos {
            WitlySteadyButton {
                focus = nil
                onOptions()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3")
                    Text((form.seconds.map { UntranslatedL10n.screenWitlyCreateSheetOptionsSeconds($0) } ?? UntranslatedL10n.screenWitlyCreateSheetOptions)
                        .witlyParts(at: dynamicTypeSize))
                        .multilineTextAlignment(.leading)
                }
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(accent.text)
                .frame(minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
    
    private func promptBox(_ box: WitlyMakeKind.Box) -> some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(alignment: .top, spacing: 10) {
                // It repeats the chosen kind, so large text gets its room.
                if !dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 6) {
                        WitlyMakeSymbol(image: kind.image).font(.system(size: 24))
                        Text(kind.name)
                            .font(WitlyTokens.Fonts.note)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.horizontal, 4)
                    .frame(width: 68)
                    .frame(minHeight: 76)
                    .background(WitlyTokens.paper, in: .rect(cornerRadius: WitlyTokens.Radius.smallPicture))
                    .accessibilityHidden(true)
                }
                TextField(text: $form.content.prompt, prompt: Text(UntranslatedL10n.screenWitlyCreateSheetPlaceholder).foregroundStyle(WitlyTokens.muted), axis: .vertical) { }
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.ink)
                    .witlyMakeLines(3, upTo: 6)
                    .focused($focus, equals: .prompt)
                    .accessibilityLabel(kind.id == .meme ? UntranslatedL10n.screenWitlyCreateSheetScene : UntranslatedL10n.screenWitlyCreateDescription)
                    .padding(3)
                    .frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading)
                    .contentShape(.rect)
                    .onTapGesture { focus = .prompt }
            }
            .padding(10)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: 19))
            WitlyMakeCounter(text: form.counter(for: box))
        }
        .padding(.top, 10)
        .witlyKeepsAboveKeyboard(text: form.content.prompt, isFocused: focus == .prompt)
    }
    
    private func letteringBox(_ box: WitlyMakeKind.Box) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            ZStack(alignment: .topLeading) {
                if form.content.lettering.isEmpty {
                    // The field's own placeholder stays on one line, where large text has no room.
                    Text(UntranslatedL10n.screenWitlyCreateSheetLettering)
                        .foregroundStyle(WitlyTokens.muted)
                        .accessibilityHidden(true)
                }
                TextField("", text: $form.content.lettering, axis: .vertical)
                    .foregroundStyle(WitlyTokens.ink)
                    .witlyMakeLines(1)
                    .focused($focus, equals: .lettering)
                    .submitLabel(.done)
                    // The model chooses where lines break, so the return key ends typing.
                    .onChange(of: form.content.lettering) { old, new in
                        guard new.contains(where: \.isNewline) else { return }
                        if new.count == old.count + 1 {
                            form.content.lettering = old
                            focus = nil
                        } else {
                            form.content.lettering = new.split(whereSeparator: \.isNewline).joined(separator: " ")
                        }
                    }
                    .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetLettering)
            }
            .font(WitlyTokens.Fonts.preview)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
            .contentShape(.rect)
            .onTapGesture { focus = .lettering }
            WitlyMakeCounter(text: form.counter(for: box))
        }
        .padding(.top, 14)
        .witlyKeepsAboveKeyboard(text: form.content.lettering, isFocused: focus == .lettering)
    }
    
    private var kinds: some View {
        // As many as the server sends: they scroll when they don't fit. Large text gets a line for each.
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 5) {
                    ForEach(form.offeredKinds) { kindButton($0) }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        ForEach(form.offeredKinds) { kindButton($0) }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(form.offeredKinds) { kindButton($0).fixedSize() }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyCreateKind)
    }
    
    private func kindButton(_ offered: WitlyMakeKind) -> some View {
        let isSelected = offered.id == kind.id
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 5))
        return WitlySteadyButton { form.content.kind = offered.id } label: {
            layout {
                WitlyMakeSymbol(image: offered.image).font(dynamicTypeSize.isAccessibilitySize ? WitlyTokens.Fonts.note : .system(size: 18))
                Text(offered.name)
                    .font(WitlyTokens.Fonts.note.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isSelected ? accent.tint : WitlyTokens.soft, in: .rect(cornerRadius: 16))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16).strokeBorder(accent.text, lineWidth: 1.5)
                }
            }
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        // The style fades the label after a tap. The words on a meme come or go with the same tap, and the label would slide to its new place
        // with that fade, by itself.
        .geometryGroup()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    private var priceAndMake: some View {
        WitlyMakePriceRow {
            WitlyMakePrice(form: form, kind: kind)
        } make: {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyCreateSheetMake, isBusy: form.isStarting) {
                // Before the keyboard goes. Beside the price a part of this button can be in sight while the end of the price isn't.
                let canOrder = form.canOrder(whilePriceIsCut: priceNote?.isCut == true)
                focus = nil
                if canOrder {
                    onMake()
                }
            }
            .disabled(!form.canMake)
        }
    }
    
    /// Two sentences, below each other when they don't fit on one line.
    private var shared: some View {
        let sentences = [form.usedPhotos.isEmpty ? UntranslatedL10n.screenWitlyCreateSheetWordsShared : UntranslatedL10n.screenWitlyCreateSheetPhotoShared,
                         isInChat ? UntranslatedL10n.screenWitlyCreateSheetYouSend : UntranslatedL10n.screenWitlyCreateSheetOnlyYou]
        return ViewThatFits(in: .horizontal) {
            Text(sentences.joined(separator: " ")).lineLimit(1)
            Text(sentences.joined(separator: "\n"))
        }
    }
}

private struct WitlyMakePopularLink: View {
    let onOpen: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        WitlySteadyButton(action: onOpen) {
            HStack(spacing: 10) {
                WitlyMakeSymbol(image: Image(systemName: "face.smiling"))
                Text(UntranslatedL10n.screenWitlyCreateSheetPopular)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.right").imageScale(.small)
            }
            .font(WitlyTokens.Fonts.preview)
            .foregroundStyle(accent.text)
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Previews

#if DEBUG
/// Its states are in `WitlyMadeUpMakeScreen`. Not a `TestablePreview`, as made-up data isn't in a release build.
struct WitlyMakeSheet_Previews: PreviewProvider {
    static let assistant = WitlyAssistant(askService: WitlyPreviewAskService(),
                                          creationService: WitlyPreviewCreationService(creations: [], makeKinds: WitlyMadeUp.kinds),
                                          historyService: WitlyPreviewAskHistoryService(),
                                          loadCredits: { .init(tokensRemaining: 50000, tokensAllocated: 2_000_000) },
                                          sources: WitlyPreviewSourceLoader())
    
    static var previews: some View {
        ForEach(WitlyCreationKind.allCases, id: \.self) { kind in
            Color.gray
                .sheet(isPresented: .constant(true)) {
                    WitlyMakeSheet(assistant: assistant, draft: .init(scope: .inbox, kind: kind, prompt: "A singer in a red cape"), isInChat: true) { _ in }
                }
                .previewDisplayName(kind.rawValue)
        }
    }
}
#endif
