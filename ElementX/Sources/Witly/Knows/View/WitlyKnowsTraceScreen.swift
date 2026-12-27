//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import Observation
import SwiftUI

@Observable
final class WitlyKnowsTraceModel {
    let subject: WitlyKnowsTraceSubject
    private(set) var state: WitlyKnowsState<WitlyKnowsTrace> = .loading
    /// The cards that show every line.
    private var expandedCards: Set<WitlyKnowsTrace.Card.ID> = []
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    
    var changeCount: Int {
        loader.changeCount
    }
    
    /// "Describe Sam", when there was nothing but the messages. Nil for a chat without a name to use.
    var describeTitle: String? {
        loader.chat(roomID: subject.roomID)?.describeTitle
    }
    
    init(subject: WitlyKnowsTraceSubject, loader: WitlyKnowsLoader) {
        self.subject = subject
        self.loader = loader
    }
    
    func load() async {
        state = await state.updated { try await loader.trace(of: subject) }
    }
    
    func retry() async {
        state = .loading
        await load()
    }
    
    // MARK: - Cards
    
    func title(of card: WitlyKnowsTrace.Card) -> String {
        card.chat?.name ?? L10n.commonYou
    }
    
    /// The lines that were used, or which chat the messages are from.
    func summary(of card: WitlyKnowsTrace.Card) -> String {
        guard !card.lines.isEmpty else { return UntranslatedL10n.screenWitlyKnowsTraceFromChat(title(of: card)) }
        let lines = expandedCards.contains(card.id) ? card.lines[...] : card.lines.prefix(WitlyKnowsCardModel.shortSectionCount)
        return lines.map { $0.isGuess ? "\($0.text) (\(UntranslatedL10n.screenWitlyKnowsGuess))" : $0.text }.joined(separator: " · ")
    }
    
    /// "Show all 23" or "Show fewer", when there are more lines than fit.
    func moreTitle(for card: WitlyKnowsTrace.Card) -> String? {
        guard card.lines.count > WitlyKnowsCardModel.shortSectionCount else { return nil }
        return expandedCards.contains(card.id) ? UntranslatedL10n.screenWitlyKnowsShowFewer : UntranslatedL10n.screenWitlyKnowsShowAll(card.lines.count)
    }
    
    func toggle(_ card: WitlyKnowsTrace.Card) {
        expandedCards.formSymmetricDifference([card.id])
    }
}

/// "Why these replies?": what Witly used, to look at only. A card is where it can be changed.
struct WitlyKnowsTraceScreen: View {
    let model: WitlyKnowsTraceModel
    let lock: WitlyKnowsLock
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    var onDescribe: () -> Void = { }
    var onClose: (() -> Void)?
    
    var body: some View {
        Form {
            if let trace = model.state.value {
                if trace.cards.isEmpty {
                    WitlyKnowsNotice(title: UntranslatedL10n.screenWitlyKnowsTraceOnlyChat, actionTitle: model.describeTitle, action: onDescribe)
                } else {
                    cardsSection(trace.cards)
                }
            } else {
                WitlyKnowsStatusSection(state: model.state, hasAvatars: true) {
                    Task { await model.retry() }
                }
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyKnowsWhyTheseReplies)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close, action: onClose)
                }
            }
        }
        .witlyKnowsPrivacy(lock)
        // Also runs when coming back from a card, once what was typed there is saved, and once the lock opens.
        .task(id: lock.isOpen ? model.changeCount : nil) {
            guard lock.isOpen else { return }
            await model.load()
        }
    }
    
    private func cardsSection(_ cards: [WitlyKnowsTrace.Card]) -> some View {
        Section {
            ForEach(cards) { card in
                WitlyKnowsSubjectRow(title: model.title(of: card), subtitle: model.summary(of: card), subtitleLineLimit: nil) {
                    onOpen(card.id)
                } avatar: {
                    if let chat = card.chat {
                        RoomAvatarImage(avatar: chat.avatar, avatarSize: .custom(40), mediaProvider: mediaProvider)
                            .accessibilityHidden(true)
                    } else {
                        WitlyKnowsYouAvatar()
                    }
                }
                if let title = model.moreTitle(for: card) {
                    WitlyKnowsMoreRow(title: title) {
                        withAnimation { model.toggle(card) }
                    }
                }
            }
        } header: {
            Text(UntranslatedL10n.screenWitlyKnowsTraceIntroduction)
                .compoundListSectionHeader()
        } footer: {
            WitlyKnowsFooter(text: UntranslatedL10n.screenWitlyKnowsTraceFooter)
        }
    }
}

// MARK: - Previews

struct WitlyKnowsTraceScreen_Previews: PreviewProvider, TestablePreview {
    static let sam = "!sam:example.com"
    
    static var previews: some View {
        trace(.replies(roomID: sam)).previewDisplayName("Replies")
        trace(.replies(roomID: sam)).dynamicTypeSize(.accessibility3).previewDisplayName("Replies, large text")
        trace(.answer(roomID: sam, otherRoomIDs: ["!priya:example.com"])).previewDisplayName("Ask Witly")
        trace(.replies(roomID: sam), .init()).previewDisplayName("Only the messages")
        trace(.replies(roomID: sam), .init(isStuck: true)).previewDisplayName("Loading")
        trace(.replies(roomID: sam), .init(error: URLError(.notConnectedToInternet))).previewDisplayName("Offline")
        trace(.replies(roomID: sam), .init(error: AGChatAPIError(status: 500, detail: ""))).previewDisplayName("Failed")
        
        newLines.previewDisplayName("New lines")
        newLines.dynamicTypeSize(.accessibility3).previewDisplayName("New lines, large text")
        
        Form {
            WitlyKnowsRow { true } action: { }
        }
        .compoundList()
        .previewDisplayName("Row with news")
    }
    
    static func trace(_ subject: WitlyKnowsTraceSubject, _ service: WitlyPreviewContextService = .samples) -> some View {
        let knows = WitlyKnows.preview(service: service)
        return ElementNavigationStack {
            WitlyKnowsTraceScreen(model: .init(subject: subject, loader: knows.loader), lock: knows.lock, mediaProvider: nil) { _ in }
        }
    }
    
    static var newLines: some View {
        let knows = WitlyKnows.preview()
        let seen = WitlyKnowsSeen(dates: [.chat(roomID: sam): Date(timeIntervalSince1970: 1_790_000_000 + 7 * 86400)])
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: knows.loader, seen: seen)
        return ElementNavigationStack {
            WitlyKnowsCardScreen(model: model, lock: knows.lock, mediaProvider: nil) { _ in }
        }
    }
}
