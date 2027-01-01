//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension View {
    /// The check before a Forget from a screen of this page. It is a sheet with a cover of its own, so it goes after `witlyKnowsPrivacy`.
    func witlyKnowsForget(_ forgetting: Binding<WitlyKnowsForgetModel?>, lock: WitlyKnowsLock) -> some View {
        sheet(item: forgetting) { WitlyKnowsForgetScreen(model: $0, lock: lock) }
    }
    
    /// "Forgotten." and the like at the bottom of this page. It goes before `witlyKnowsPrivacy`, to be covered.
    func witlyKnowsMessages(of model: WitlyKnowsCardModel) -> some View {
        overlay(alignment: .bottom) { WitlyKnowsMessageBar(model: model) }
            .animation(.default, value: model.message)
    }
}

/// What a Forget takes with it, to confirm. It scrolls, and its buttons stay in view. At the accessibility sizes, and on an iPhone on its side
/// where not all of it fits, they scroll too, after the last sentence, as in `WitlyTurnOffSheet`. Also what turning Witly off takes, in today's
/// look: the new one has that sheet.
struct WitlyKnowsForgetScreen: View {
    let model: WitlyKnowsForgetModel
    /// Set on the pages of What Witly knows. A check from the chat or its info shows nothing from behind it.
    let lock: WitlyKnowsLock?
    
    /// How much of a list shows before "Show all".
    private static let shortListCount = 3
    
    /// The headings of the lists that show everything.
    @State private var openLists: Set<String> = []
    /// Where the text ends and the buttons start, on the display.
    @State private var textEnd = CGFloat.zero
    @State private var buttonsStart = CGFloat.zero
    /// With all of their room around them, wherever the buttons stand.
    @State private var textHeight = CGFloat.zero
    @State private var buttonsHeight = CGFloat.zero
    /// Nil until the sheet is in a window.
    @State private var room: WitlySheetRoom?
    /// About a line and a half.
    @ScaledMetric(relativeTo: .body) private var fadeHeight = 32.0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// The small bar of a sheet is in it.
    private static let barHeight: CGFloat = 20
    /// At least what iOS keeps free between the text and buttons that stay in place.
    private static let spaceAboveButtons: CGFloat = 8
    
    private var isWholeChat: Bool {
        model.line == nil
    }
    
    /// So that one passes all of the text before the red button. Above fixed ones there is room for little of it then.
    private var buttonsScroll: Bool {
        dynamicTypeSize.isAccessibilitySize || usedRoom.cutsOnItsSide(neededHeight)
    }
    
    private var usedRoom: WitlySheetRoom {
        room ?? .current
    }
    
    private var neededHeight: CGFloat {
        (look.isNew ? Self.barHeight : 0) + textHeight + Self.spaceAboveButtons + buttonsHeight
    }
    
    /// Nil for none. Where the buttons stay, `fade` is above them. Today's look has one only on its side.
    private var fadeHeightWhereCut: CGFloat? {
        guard buttonsScroll else { return nil }
        return usedRoom.isOnItsSide ? WitlyFadedEdges.maxHeight : look.isNew ? fadeHeight : nil
    }
    
    /// "Keep" would promise that nothing has happened.
    private var dismissTitle: String {
        if case .failed(.unconfirmed, _) = model.phase {
            L10n.actionClose
        } else {
            model.isTurningOff ? UntranslatedL10n.screenWitlyOffKeep : UntranslatedL10n.screenWitlyKnowsForgetKeep
        }
    }
    
    /// Only a switch off can delete nothing at all.
    private var deletesNothing: Bool {
        switch model.phase {
        case .ready(let check), .forgetting(let check): model.isTurningOff && check.goes(isWholeChat: true).isEmpty
        case .checking, .failed: false
        }
    }
    
    private var confirmTitle: String {
        if model.isTurningOff {
            deletesNothing ? UntranslatedL10n.screenWitlyOffConfirmNothing : UntranslatedL10n.screenWitlyOffConfirm
        } else {
            isWholeChat ? UntranslatedL10n.screenWitlyKnowsForgetEverything : UntranslatedL10n.screenWitlyKnowsForgetAction
        }
    }
    
    /// Turning off uses the same screen with identifiers of its own.
    private func identifier(_ name: String) -> String {
        "witly-\(model.isTurningOff ? "off" : "forget")-\(name)"
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 20) {
                    if case .failed(let reason, let confirmed) = model.phase {
                        failure(reason, wasForgetting: confirmed != nil)
                    } else {
                        content
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { textEnd = $0 }
                .padding(24)
                .padding(.top, look.isNew ? -Self.barHeight : 0)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
                if buttonsScroll {
                    buttons
                }
            }
            .witlySteadyButtons()
        }
        .modifier(FadeWhereCut(height: fadeHeightWhereCut))
        .safeAreaInset(edge: .top, spacing: 0) {
            if look.isNew {
                // Text that is scrolled away ends below the bar.
                WitlyTokens.paper
                    .frame(height: Self.barHeight)
                    .background(WitlyTokens.paper)
                    .accessibilityHidden(true)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: buttonsScroll ? 0 : nil) {
            if !buttonsScroll {
                buttons
                    .witlySteadyButtons()
                    .witlyTakesPulls()
                    // Out here, or it would end above the home indicator and the text would show below the buttons.
                    .background(look.isNew ? WitlyTokens.paper : .compound.bgCanvasDefault)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { buttonsStart = $0 }
                    .overlay(alignment: .top) { fade }
            }
        }
        .background(look.isNew ? WitlyTokens.paper : .compound.bgCanvasDefault)
        .modifier(Privacy(lock: lock, onClose: model.isForgetting ? nil : { dismiss() }))
        // A large sheet, and on its side a low one with a strip of the page behind above it. There it would be a page that nothing but "Keep"
        // closes, and that is below the text.
        .witlySheetHeight(nil)
        .witlyReadsSheetRoom($room)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.isForgetting)
        .task(id: lock?.isOpen) {
            guard lock?.isOpen != false else { return }
            await model.check()
        }
        .onChange(of: model.outcome) { dismiss() }
    }
    
    /// Over the end of the text while there is more of it behind the buttons.
    @ViewBuilder
    private var fade: some View {
        if look.isNew, textEnd > buttonsStart + 1 {
            let height = min(fadeHeight, WitlyFadedEdges.maxHeight)
            LinearGradient(colors: [WitlyTokens.paper.opacity(0), WitlyTokens.paper], startPoint: .top, endPoint: .bottom)
                .frame(height: height)
                .offset(y: -height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
    
    // MARK: - What goes
    
    @ViewBuilder
    private var content: some View {
        title(model.isTurningOff ? UntranslatedL10n.screenWitlyOffTitle
            : isWholeChat ? wholeChatTitle : UntranslatedL10n.screenWitlyKnowsForgetTitle)
        if let subtitle = model.subtitle {
            Text(look.subtitle(subtitle, at: dynamicTypeSize))
                .font(.compound.bodyMD)
                .foregroundStyle(look.muted)
        }
        if let line = model.line {
            Text(line.text)
                .font(.compound.bodyLG)
                .foregroundStyle(look.ink)
                .modifier(Box())
        }
        switch model.phase {
        case .ready(let check) where model.isTurningOff, .forgetting(let check) where model.isTurningOff:
            let stops = UntranslatedL10n.screenWitlyOffStops
            let learned = check.things == 1 ? UntranslatedL10n.screenWitlyOffLearnedOne : UntranslatedL10n.screenWitlyOffLearned(check.things)
            let ask = [check.answersWithOff, UntranslatedL10n.screenWitlyOffConversations].compactMap(\.self)
            let rest = [UntranslatedL10n.screenWitlyKnowsForgetOldAnswers, UntranslatedL10n.screenWitlyOffWordsStay,
                        UntranslatedL10n.screenWitlyOffAgain]
            sentences([stops])
            if check.things > 0 {
                sentences([learned])
            } else {
                list(UntranslatedL10n.screenWitlyKnowsForgetThisGoes, rows: check.goesWithOff, isShortened: false)
            }
            sentences(ask + rest)
        case .ready(let check), .forgetting(let check):
            list(isWholeChat ? UntranslatedL10n.screenWitlyKnowsForgetThisGoes : UntranslatedL10n.screenWitlyKnowsForgetGoWithIt,
                 rows: check.goes(isWholeChat: isWholeChat), isShortened: !isWholeChat)
            list(UntranslatedL10n.screenWitlyKnowsForgetRewritten, rows: check.rewritten.map(\.text), isShortened: true)
            sentences(promises)
        case .checking, .failed:
            HStack(spacing: 10) {
                ProgressView()
                Text(UntranslatedL10n.screenWitlyKnowsForgetChecking)
                    .font(.compound.bodyMD)
                    .foregroundStyle(look.muted)
            }
        }
    }
    
    private func sentences(_ sentences: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(sentences, id: \.self) { sentence in
                Text(sentence)
                    .font(.compound.bodyMD)
                    .foregroundStyle(look.muted)
            }
        }
    }
    
    private var wholeChatTitle: String {
        model.chatName.isEmpty ? UntranslatedL10n.screenWitlyKnowsForgetUnnamedTitle : UntranslatedL10n.screenWitlyKnowsForgetChatTitle(model.chatName)
    }
    
    private var promises: [String] {
        if isWholeChat {
            [UntranslatedL10n.screenWitlyKnowsForgetChatNotAgain, UntranslatedL10n.screenWitlyKnowsForgetOnlyThisChat,
             UntranslatedL10n.screenWitlyKnowsForgetRecent, UntranslatedL10n.screenWitlyKnowsForgetWordsStay,
             UntranslatedL10n.screenWitlyKnowsForgetOldAnswers]
        } else {
            [UntranslatedL10n.screenWitlyKnowsForgetNotAgain, UntranslatedL10n.screenWitlyKnowsForgetMessagesStay,
             UntranslatedL10n.screenWitlyKnowsForgetRecent, UntranslatedL10n.screenWitlyKnowsForgetOldAnswers]
        }
    }
    
    private func title(_ text: String) -> some View {
        Text(text)
            .font(.compound.headingMDBold)
            .foregroundStyle(look.ink)
            .accessibilityAddTraits(.isHeader)
    }
    
    @ViewBuilder
    private func list(_ heading: String, rows: [String], isShortened: Bool) -> some View {
        if !rows.isEmpty {
            let isShort = isShortened && rows.count > Self.shortListCount && !openLists.contains(heading)
            VStack(alignment: .leading, spacing: 8) {
                Text(heading)
                    .font(.compound.bodyMDSemibold)
                    .foregroundStyle(look.ink)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(rows.prefix(isShort ? Self.shortListCount : rows.count).enumerated()), id: \.offset) { _, row in
                        Text(row)
                            .font(.compound.bodyLG)
                            .foregroundStyle(look.ink)
                    }
                    if isShort {
                        WitlySteadyButton { openLists.insert(heading) } label: {
                            Text(UntranslatedL10n.screenWitlyKnowsForgetShowAll(rows.count))
                                .font(.compound.bodyMDSemibold)
                                .foregroundStyle(look.accentText)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(identifier("show_all"))
                    }
                }
                .modifier(Box())
            }
        }
    }
    
    private struct Box: ViewModifier {
        @Environment(\.witlyKnowsLook) private var look
        
        func body(content: Content) -> some View {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(look.isNew ? WitlyTokens.soft : .compound.bgSubtleSecondary,
                            in: RoundedRectangle(cornerRadius: look.isNew ? WitlyTokens.Radius.group : 14))
        }
    }
    
    /// The end of what shows, while there is more below and no buttons stand there.
    private struct FadeWhereCut: ViewModifier {
        let height: CGFloat?
        
        func body(content: Content) -> some View {
            if let height {
                content.witlyFadesWhereCut(height: height)
            } else {
                content
            }
        }
    }
    
    private struct Privacy: ViewModifier {
        let lock: WitlyKnowsLock?
        let onClose: (() -> Void)?
        
        func body(content: Content) -> some View {
            if let lock {
                content.witlyKnowsPrivacy(lock, onClose: onClose)
            } else {
                content
            }
        }
    }
    
    // MARK: - Failures and buttons
    
    @ViewBuilder
    private func failure(_ reason: WitlyKnowsForgetModel.Failure, wasForgetting: Bool) -> some View {
        let (heading, message) = switch reason {
        case .offline:
            (UntranslatedL10n.screenWitlyKnowsForgetOffline, UntranslatedL10n.screenWitlyKnowsOfflineMessage)
        case .unconfirmed:
            (UntranslatedL10n.screenWitlyKnowsForgetUnconfirmed,
             model.isTurningOff ? UntranslatedL10n.screenWitlyOffMaybeOff : UntranslatedL10n.screenWitlyKnowsForgetMaybe)
        case .nothingDone where model.isTurningOff:
            (UntranslatedL10n.screenWitlyOffFailed, UntranslatedL10n.screenWitlyOffStillOn)
        case .nothingDone where wasForgetting:
            (UntranslatedL10n.screenWitlyKnowsForgetFailed, UntranslatedL10n.screenWitlyKnowsForgetNothingChanged)
        case .nothingDone:
            (UntranslatedL10n.screenWitlyKnowsForgetCheckFailed, UntranslatedL10n.screenWitlyKnowsForgetNothingForgotten)
        }
        title(heading)
        Text(message)
            .font(.compound.bodyLG)
            .foregroundStyle(look.muted)
    }
    
    private var buttons: some View {
        VStack(spacing: 8) {
            if case .failed = model.phase {
                tryAgainButton
                    .accessibilityIdentifier(identifier("try_again"))
            } else {
                WitlySteadyButton(role: deletesNothing ? nil : .destructive) {
                    Task { await model.forget() }
                } label: {
                    WitlyMainButtonLabel(title: confirmTitle, isBusy: model.isForgetting)
                }
                .modifier(ConfirmStyle(deletes: !deletesNothing))
                .disabled(model.phase == .checking || model.isForgetting)
                .accessibilityIdentifier(identifier("confirm"))
            }
            WitlySteadyButton(dismissTitle) { dismiss() }
                .modifier(DismissStyle())
                .disabled(model.isForgetting)
                .accessibilityIdentifier(identifier("keep"))
        }
        .witlyIsFoot(!buttonsScroll)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { buttonsHeight = $0 }
    }
    
    @ViewBuilder
    private var tryAgainButton: some View {
        let tryAgain: () -> Void = { Task { await model.tryAgain() } }
        if look.isNew {
            WitlyMainButton(title: L10n.actionTryAgain, action: tryAgain)
        } else {
            WitlyPrimaryButton(title: L10n.actionTryAgain, action: tryAgain)
        }
    }
    
    // MARK: - Button styles
    
    /// Only how the button looks. What it does stands with the button.
    private struct ConfirmStyle: ViewModifier {
        let deletes: Bool
        
        @Environment(\.witlyKnowsLook) private var look
        
        func body(content: Content) -> some View {
            if look.isNew {
                content.buttonStyle(WitlyMainButtonStyle(isDestructive: deletes))
            } else {
                content.buttonStyle(.compound(.primary))
            }
        }
    }
    
    private struct DismissStyle: ViewModifier {
        @Environment(\.witlyKnowsLook) private var look
        
        func body(content: Content) -> some View {
            if look.isNew {
                content.buttonStyle(WordsStyle(color: look.accentText))
            } else {
                content.buttonStyle(.compound(.tertiary))
            }
        }
    }
    
    private struct WordsStyle: ButtonStyle {
        let color: Color
        
        @Environment(\.isEnabled) private var isEnabled
        
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(isEnabled ? color : WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(.capsule)
                .opacity(configuration.isPressed ? 0.68 : 1)
        }
    }
}

// MARK: - Previews

struct WitlyKnowsForgetScreen_Previews: PreviewProvider, TestablePreview {
    static let sam = "!sam:example.com"
    
    static var previews: some View {
        screen(line: line).previewDisplayName("One thing")
        screen(line: line, service: .init(forgetCheckResult: .init(code: "1"))).previewDisplayName("One thing, nothing else")
        screen().previewDisplayName("Whole chat")
        screen(line: line).dynamicTypeSize(.accessibility3).previewDisplayName("One thing, large text")
        screen().dynamicTypeSize(.accessibility3).previewDisplayName("Whole chat, large text")
        screen(line: line, service: .init(isStuck: true)).previewDisplayName("Checking")
        screen(line: line, service: .init(error: AGChatAPIError(status: 503, detail: ""))).previewDisplayName("Check failed")
        screen(line: line, service: .init(forgetError: AGChatAPIError(status: 503, detail: ""))) { await $0.forget() }
            .previewDisplayName("Forgetting failed")
        screen(line: line, service: .init(forgetError: URLError(.networkConnectionLost))) { await $0.forget() }
            .previewDisplayName("Forgetting unconfirmed")
        screen(line: line, service: .init(error: URLError(.notConnectedToInternet))).previewDisplayName("Offline")
        afterWholeChat.previewDisplayName("Page after a whole chat")
        offScreen().previewDisplayName("Off")
        offScreen().dynamicTypeSize(.accessibility3).previewDisplayName("Off, large text")
        offScreen(service: .init(offCheckResult: .init(code: "1", media: ["photo": 3], aboutYou: 1, askAnswers: 2)))
            .previewDisplayName("Off, nothing learned")
        offScreen(service: .init(offCheckResult: .init(code: "1"))).previewDisplayName("Off, nothing to delete")
        offScreen(service: .init(error: AGChatAPIError(status: 503, detail: ""))).previewDisplayName("Off failed")
        offScreen(service: .init(forgetError: URLError(.networkConnectionLost))) { await $0.forget() }.previewDisplayName("Off unconfirmed")
        offScreen(service: .init(error: URLError(.notConnectedToInternet))).previewDisplayName("Off, offline")
        
        Group {
            screen(line: line).previewDisplayName("New: one thing")
            screen().previewDisplayName("New: whole chat")
            screen(line: line, service: .init(error: AGChatAPIError(status: 503, detail: ""))).previewDisplayName("New: check failed")
            screen().dynamicTypeSize(.accessibility3).previewDisplayName("New: whole chat, large text")
            screen(line: line, service: .init(forgetError: URLError(.networkConnectionLost))) { await $0.forget() }
                .previewDisplayName("New: forgetting unconfirmed")
            screen(line: line, service: .init(error: URLError(.notConnectedToInternet))).previewDisplayName("New: offline")
        }
        .environment(\.witlyShowsNewKnows, true)
    }
    
    static func offScreen(service: WitlyPreviewContextService = .samples,
                          then: @escaping (WitlyKnowsForgetModel) async -> Void = { _ in }) -> some View {
        let model = WitlyKnows.preview(service: service).loader.turnOffModel(roomID: sam)
        return WitlyKnowsForgetScreen(model: model, lock: nil)
            .task {
                await model.check()
                await then(model)
            }
    }
    
    static let line = WitlyKnowsLine(id: "1", memoryID: "1", title: "The great paper heist",
                                     text: "Sam \"borrows\" printer paper from work, and you call it a crime ring")
    
    static func screen(line: WitlyKnowsLine? = nil, service: WitlyPreviewContextService = .samples,
                       then: @escaping (WitlyKnowsForgetModel) async -> Void = { _ in }) -> some View {
        let model = WitlyKnowsForgetModel(roomID: sam, chatName: "Sam", line: line, service: service)
        return WitlyKnowsForgetScreen(model: model, lock: WitlyKnows.preview().lock)
            .task {
                await model.check()
                await then(model)
            }
    }
    
    static var afterWholeChat: some View {
        var service = WitlyPreviewContextService.samples
        service.briefs = [:]
        let knows = WitlyKnows.preview(service: service)
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: knows.loader, messageDuration: .seconds(3600))
        return WitlyKnowsPreviews_Previews.card(model, knows)
            .task {
                await model.load()
                let forget = model.forgetModel()
                await forget?.check()
                await forget?.forget()
            }
    }
}
