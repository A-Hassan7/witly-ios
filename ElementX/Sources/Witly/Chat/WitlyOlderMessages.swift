//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Whether a chat shows that older messages are coming: a wheel above the oldest message, and a line below it while the chat is
/// still being brought in from its app. Only for somebody who is at the top of what has loaded.
@Observable final class WitlyOlderMessages {
    private(set) var isShown = false
    /// Nothing at all is in the chat yet, so the wheel stands in its middle.
    private(set) var isEmpty = false
    /// Whether the app that the chat is from still brings in chats.
    private(set) var isImporting = false
    
    @ObservationIgnored private let limit: Duration
    @ObservationIgnored private let patience: Duration
    @ObservationIgnored private let interval: Duration
    @ObservationIgnored private let clock: any Clock<Duration>
    @ObservationIgnored private let readImport: @MainActor () async -> WitlyHistoryImport?
    
    /// The start of the chat hasn't loaded.
    @ObservationIgnored private var hasMore = false
    @ObservationIgnored private var isAtTop = false
    @ObservationIgnored private var oldestEventID: String?
    /// The chat has been empty for so long that the wheel may show in its middle.
    @ObservationIgnored private var hasStayedEmpty = false
    /// Nothing came for too long, or loading failed.
    @ObservationIgnored private var hasGivenUp = false
    @ObservationIgnored private var waiting: Task<Void, Never>?
    
    /// - Parameters:
    ///   - limit: how long it shows while nothing comes.
    ///   - patience: how long a chat has to be empty before it shows, as the list of one that opens can be empty for a moment.
    ///   - interval: between two looks at the import.
    ///   - readImport: gets what the bridge of the chat's app says about bringing in chats.
    init(limit: Duration = .seconds(30), patience: Duration = .milliseconds(500), clock: any Clock<Duration> = ContinuousClock(), interval: Duration = .seconds(3),
         readImport: @escaping @MainActor () async -> WitlyHistoryImport?) {
        self.limit = limit
        self.patience = patience
        self.interval = interval
        self.clock = clock
        self.readImport = readImport
    }
    
    convenience init(roomProxy: JoinedRoomProxyProtocol, clientProxy: ClientProxyProtocol, timelineKind: TimelineKind) {
        self.init {
            guard let eventType = WitlyOlderMessages.importEventType(platform: .ofRoom(roomProxy), timelineKind: timelineKind),
                  case .success(let json) = await clientProxy.witlyAccountDataEvent(eventType: eventType) else { return nil }
            return WitlyHistoryImport(json: json)
        }
    }
    
    /// What the bridge writes its import into. Nil for a thread, as its older messages don't wait for one.
    static func importEventType(platform: WitlyPlatformIdentity, timelineKind: TimelineKind) -> String? {
        timelineKind.isThread ? nil : WitlyHistoryImport.eventType(of: platform)
    }
    
    /// Older messages came if the oldest one is another one now. What is new at the end doesn't count.
    func update(items: [RoomTimelineItemProtocol]) {
        let isEmpty = items.allSatisfy { $0 is PaginationIndicatorRoomTimelineItem }
        let isOther = self.isEmpty != isEmpty
        if isOther {
            self.isEmpty = isEmpty
        }
        let oldest = items.first { $0.id.eventID != nil }?.id.eventID
        let hasMoved = oldest != oldestEventID
        oldestEventID = oldest
        update(startsAnew: hasMoved || isOther)
    }
    
    func update(hasMore: Bool) {
        self.hasMore = hasMore
        update()
    }
    
    /// - Parameter isAtTop: whether the oldest entry that has loaded is in view.
    func update(isAtTop: Bool) {
        guard self.isAtTop != isAtTop else { return }
        self.isAtTop = isAtTop
        update()
    }
    
    /// The user pulls at the top of the chat.
    func pulled() {
        guard hasGivenUp else { return }
        update(startsAnew: true)
    }
    
    func loadingFailed() {
        giveUp()
    }
    
    /// Looks from time to time whether chats are still being brought in, until the task is cancelled. It asks the server nothing.
    func watchImport() async {
        while !Task.isCancelled {
            let isImporting = await readImport()?.isImporting == true
            guard !Task.isCancelled else { return }
            if self.isImporting != isImporting {
                self.isImporting = isImporting
            }
            try? await Task.sleep(for: interval)
        }
    }
    
    // MARK: - Private
    
    private func update(startsAnew: Bool = false) {
        let isWanted = hasMore && (isAtTop || isEmpty)
        if !isWanted || startsAnew {
            waiting?.cancel()
            waiting = nil
            hasGivenUp = false
        }
        if !isWanted || !isEmpty {
            hasStayedEmpty = false
        }
        if isWanted, !hasGivenUp, waiting == nil {
            let needsPatience = isEmpty && !hasStayedEmpty
            waiting = Task { [weak self, clock, limit, patience] in
                if needsPatience {
                    try? await clock.sleep(for: patience)
                    guard !Task.isCancelled else { return }
                    self?.stayedEmpty()
                }
                try? await clock.sleep(for: limit)
                guard !Task.isCancelled else { return }
                self?.giveUp()
            }
        }
        let isShown = isWanted && !hasGivenUp && (!isEmpty || hasStayedEmpty)
        if self.isShown != isShown {
            self.isShown = isShown
        }
    }
    
    private func stayedEmpty() {
        hasStayedEmpty = true
        update()
    }
    
    private func giveUp() {
        waiting?.cancel()
        waiting = nil
        hasGivenUp = true
        update()
    }
}

/// The wheel and its line, in the row above the oldest message or in the middle of an empty chat. Without them it takes no room.
struct WitlyOlderMessagesView: View {
    let olderMessages: WitlyOlderMessages
    var isInEmptyChat = false
    
    /// To the first bubble, whose row has some of it at its top.
    private static let paddingBottom = 16 - WitlyTokens.Space.betweenBubbles / 2
    
    private var isShown: Bool {
        olderMessages.isShown && olderMessages.isEmpty == isInEmptyChat
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if isShown {
                wheel
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: isShown) {
            guard isShown else { return }
            await olderMessages.watchImport()
        }
    }
    
    private var wheel: some View {
        VStack(spacing: 6) {
            // Only one of the two is there for VoiceOver. With one element around both there were two with the same words.
            ProgressView()
                .accessibilityLabel(UntranslatedL10n.screenWitlyChatOlderMessagesA11y)
                .accessibilityHidden(olderMessages.isImporting)
            if olderMessages.isImporting {
                Text(UntranslatedL10n.screenWitlyChatOlderMessages)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        .padding(.top, isInEmptyChat ? 0 : 12)
        .padding(.bottom, isInEmptyChat ? 0 : Self.paddingBottom)
    }
}
