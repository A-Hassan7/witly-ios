//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension View {
    /// The check before a Forget from a screen of this page, and "Forgotten." after it.
    func witlyKnowsForget(_ forgetting: Binding<WitlyKnowsForgetModel?>, model: WitlyKnowsCardModel, lock: WitlyKnowsLock) -> some View {
        overlay(alignment: .bottom) { WitlyKnowsMessageBar(model: model) }
            .animation(.default, value: model.message)
            .sheet(item: forgetting) { WitlyKnowsForgetScreen(model: $0, lock: lock) }
    }
}

/// What a Forget takes with it, to confirm. It scrolls, and its buttons stay in view.
struct WitlyKnowsForgetScreen: View {
    let model: WitlyKnowsForgetModel
    let lock: WitlyKnowsLock
    
    /// How much of a list shows before "Show all".
    private static let shortListCount = 3
    
    /// The headings of the lists that show everything.
    @State private var openLists: Set<String> = []
    @Environment(\.dismiss) private var dismiss
    
    private var isWholeChat: Bool {
        model.line == nil
    }
    
    /// "Keep" would promise that it is still there.
    private var dismissTitle: String {
        if case .failed(.unconfirmed, _) = model.phase {
            L10n.actionClose
        } else {
            UntranslatedL10n.screenWitlyKnowsForgetKeep
        }
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if case .failed(let reason, let confirmed) = model.phase {
                    failure(reason, wasForgetting: confirmed != nil)
                } else {
                    content
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) { buttons }
        .background(Color.compound.bgCanvasDefault)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.isForgetting)
        .witlyKnowsPrivacy(lock)
        .task(id: lock.isOpen) {
            guard lock.isOpen else { return }
            await model.check()
        }
        .onChange(of: model.outcome) { dismiss() }
    }
    
    // MARK: - What goes
    
    @ViewBuilder
    private var content: some View {
        title(isWholeChat ? wholeChatTitle : UntranslatedL10n.screenWitlyKnowsForgetTitle)
        if let line = model.line {
            Text(line.text)
                .font(.compound.bodyLG)
                .foregroundStyle(.compound.textPrimary)
                .modifier(Box())
        }
        switch model.phase {
        case .ready(let check), .forgetting(let check):
            list(isWholeChat ? UntranslatedL10n.screenWitlyKnowsForgetThisGoes : UntranslatedL10n.screenWitlyKnowsForgetGoWithIt,
                 rows: check.goes(isWholeChat: isWholeChat), isShortened: !isWholeChat)
            list(UntranslatedL10n.screenWitlyKnowsForgetRewritten, rows: check.rewritten.map(\.text), isShortened: true)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(promises, id: \.self) { promise in
                    Text(promise)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textSecondary)
                }
            }
        case .checking, .failed:
            HStack(spacing: 10) {
                ProgressView()
                Text(UntranslatedL10n.screenWitlyKnowsForgetChecking)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textSecondary)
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
            .foregroundStyle(.compound.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }
    
    @ViewBuilder
    private func list(_ heading: String, rows: [String], isShortened: Bool) -> some View {
        if !rows.isEmpty {
            let isShort = isShortened && rows.count > Self.shortListCount && !openLists.contains(heading)
            VStack(alignment: .leading, spacing: 8) {
                Text(heading)
                    .font(.compound.bodyMDSemibold)
                    .foregroundStyle(.compound.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(rows.prefix(isShort ? Self.shortListCount : rows.count).enumerated()), id: \.offset) { _, row in
                        Text(row)
                            .font(.compound.bodyLG)
                            .foregroundStyle(.compound.textPrimary)
                    }
                    if isShort {
                        Button { openLists.insert(heading) } label: {
                            Text(UntranslatedL10n.screenWitlyKnowsForgetShowAll(rows.count))
                                .font(.compound.bodyMDSemibold)
                                .foregroundStyle(WitlyBrand.colorScheme.accentText)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .modifier(Box())
            }
        }
    }
    
    private struct Box: ViewModifier {
        func body(content: Content) -> some View {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.compound.bgSubtleSecondary, in: RoundedRectangle(cornerRadius: 14))
        }
    }
    
    // MARK: - Failures and buttons
    
    @ViewBuilder
    private func failure(_ reason: WitlyKnowsForgetModel.Failure, wasForgetting: Bool) -> some View {
        let (heading, message) = switch reason {
        case .offline:
            (UntranslatedL10n.screenWitlyKnowsForgetOffline, UntranslatedL10n.screenWitlyKnowsOfflineMessage)
        case .unconfirmed:
            (UntranslatedL10n.screenWitlyKnowsForgetUnconfirmed, UntranslatedL10n.screenWitlyKnowsForgetMaybe)
        case .nothingDone where wasForgetting:
            (UntranslatedL10n.screenWitlyKnowsForgetFailed, UntranslatedL10n.screenWitlyKnowsForgetNothingChanged)
        case .nothingDone:
            (UntranslatedL10n.screenWitlyKnowsForgetCheckFailed, UntranslatedL10n.screenWitlyKnowsForgetNothingForgotten)
        }
        title(heading)
        Text(message)
            .font(.compound.bodyLG)
            .foregroundStyle(.compound.textSecondary)
    }
    
    private var buttons: some View {
        VStack(spacing: 8) {
            if case .failed = model.phase {
                WitlyPrimaryButton(title: L10n.actionTryAgain) {
                    Task { await model.tryAgain() }
                }
            } else {
                Button(role: .destructive) {
                    Task { await model.forget() }
                } label: {
                    HStack(spacing: 8) {
                        if model.isForgetting {
                            ProgressView()
                        }
                        Text(isWholeChat ? UntranslatedL10n.screenWitlyKnowsForgetEverything : UntranslatedL10n.screenWitlyKnowsForgetAction)
                    }
                }
                .buttonStyle(.compound(.primary))
                .disabled(model.phase == .checking || model.isForgetting)
            }
            Button(dismissTitle) { dismiss() }
                .buttonStyle(.compound(.tertiary))
                .disabled(model.isForgetting)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(Color.compound.bgCanvasDefault)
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
