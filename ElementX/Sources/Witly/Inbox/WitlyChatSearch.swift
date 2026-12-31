//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// Finds chats by their name, among all of them. The provider is Element's own for searching, so the inbox keeps its filter.
@Observable
final class WitlyChatSearch {
    /// Without what the page Requests has, until something is typed. The same as in the inbox.
    var chats: [HomeScreenRoom] {
        name.isEmpty ? found.witlyInboxRows(requestIDs: requestIDs, isSearching: false) : invitations.filter(hasName) + found
    }
    
    var query = "" {
        didSet {
            if query != oldValue {
                search()
            }
        }
    }
    
    /// What the field has. The system may empty it behind a chat that was opened from here, which doesn't count.
    var typed: String {
        get { query }
        set {
            if !(newValue.isEmpty && isBehindChat && !isFieldTouched) {
                query = newValue
            }
        }
    }
    
    /// From when it opens, also while it loads, and a moment longer than the chat, as the system may only close or empty the field once it
    /// is gone.
    var isBehindChat: Bool {
        isChatOpen() || chatClosedAt.map { ContinuousClock.now - $0 < .seconds(1) } == true
    }
    
    /// Until the page is left. A chat that was opened from here only covers it.
    private(set) var isShown = false
    
    /// Whether a chat has covered the page since it was opened.
    @ObservationIgnored private(set) var wasCovered = false
    
    /// Whether the search is in front and nobody noticed. SwiftUI doesn't call `onAppear` when the search is opened again before the page
    /// was taken away, which took 0.6 seconds on a busy simulator. Without this it would stay empty then.
    var isOpenUnnoticed: Bool {
        !isShown && isSelected() && !isChatOpen()
    }
    
    /// Whether another tab is in front and the search hasn't ended yet.
    var isLeft: Bool {
        isShown && !isSelected() && !isChatOpen()
    }
    
    /// Whether the chats are those for the words in the field, or still those from before.
    @ObservationIgnored let answer: WitlyChatSearchAnswer
    
    /// Whether the last touch on the screen was on the field. Then what the field does is the user's, and not the system's.
    @ObservationIgnored var isFieldTouched = false {
        didSet { fieldTouchedAt = isFieldTouched ? .now : nil }
    }
    
    /// What the page does once the system has closed the field.
    enum ClosedField {
        case leavesSearch
        case staysOnPage
        /// The x in the field was tapped: the words go, and the cursor stays.
        case startsOver
    }
    
    /// Of the page, whose field opens for half a second after the page.
    @ObservationIgnored let motion = WitlyPageMotion()
    
    @ObservationIgnored private var fieldTouchedAt: ContinuousClock.Instant?
    @ObservationIgnored private var chatClosedAt: ContinuousClock.Instant?
    @ObservationIgnored private var hasGivenUpCursor = false
    
    private var found: [HomeScreenRoom] = []
    private var invitations: [HomeScreenRoom] = []
    private var requestIDs: Set<String> = []
    
    @ObservationIgnored private let roomSummaryProvider: RoomSummaryProviderProtocol
    @ObservationIgnored private let allChats: AnyPublisher<[RoomSummary], Never>
    @ObservationIgnored private let hidesInviteAvatars: () -> Bool
    @ObservationIgnored private let requests: () -> WitlyRequests?
    @ObservationIgnored private let isChatOpen: () -> Bool
    @ObservationIgnored private let isSelected: () -> Bool
    @ObservationIgnored private var cancellable: AnyCancellable?
    @ObservationIgnored private var requestsCancellable: AnyCancellable?
    @ObservationIgnored private var invitationsCancellable: AnyCancellable?
    
    /// - Parameters:
    ///   - roomSummaryProvider: only for this search, as it sets the filter. It has no invitations.
    ///   - invitations: a list of all chats that has the invitations too.
    ///   - hidesInviteAvatars: what the user chose under Privacy.
    ///   - requests: the inbox's, asked for whenever the page is opened.
    ///   - isChatOpen: whether a chat covers the page.
    ///   - isSelected: whether its tab is the one that is shown.
    init(roomSummaryProvider: RoomSummaryProviderProtocol,
         invitations: some Publisher<[RoomSummary], Never> = Empty(),
         hidesInviteAvatars: @escaping () -> Bool = { false },
         requests: @escaping () -> WitlyRequests? = { nil },
         isChatOpen: @escaping () -> Bool = { false },
         isSelected: @escaping () -> Bool = { false }) {
        self.roomSummaryProvider = roomSummaryProvider
        allChats = invitations.eraseToAnyPublisher()
        self.hidesInviteAvatars = hidesInviteAvatars
        self.requests = requests
        self.isChatOpen = isChatOpen
        self.isSelected = isSelected
        answer = .init(listUpdates: roomSummaryProvider.witlyListUpdates)
        cancellable = roomSummaryProvider.roomListPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.show($0) }
    }
    
    /// All chats show until something is typed.
    func appeared() {
        isShown = true
        wasCovered = false
        requestsCancellable = requests()?.$requestIDs.sink { [weak self] in self?.requestIDs = $0 }
        invitationsCancellable = allChats
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.showInvitations(in: $0) }
        search()
        show(roomSummaryProvider.roomListPublisher.value)
    }
    
    /// Behind a chat everything stays as it is. The same goes while its tab is still the one that is shown: SwiftUI can also call
    /// `onDisappear` right after `onAppear` for a page that stays in front, and nothing would fill it again.
    func disappeared() {
        // A touch from before the chat, such as while it was loading, says nothing about the cursor after it.
        isFieldTouched = false
        if isChatOpen() {
            wasCovered = true
        } else if !isSelected() {
            forget()
        }
    }
    
    /// Ends the search from now on as soon as another tab is in front. `onDisappear` alone isn't enough: when something
    /// covers the whole app first, such as the lock, it comes only then, while the search is still the selected tab.
    func endWhenLeft() {
        withObservationTracking {
            _ = isLeft
        } onChange: { [weak self] in // Weak here too, as the search itself keeps this until then.
            // Called right before the change.
            Task { @MainActor [weak self] in
                guard let self else { return }
                if isLeft {
                    forget()
                }
                endWhenLeft()
            }
        }
    }
    
    /// Opens a chat once the field stands. iOS 27.0 loses one that comes before that: the app has it open, but the page stays in front, and
    /// then no other tap opens one either. Doesn't open it if the page was left meanwhile.
    func open(_ action: @escaping () -> Void) {
        motion.whenOver { [weak self] in
            guard let self, isShown, !isLeft else { return }
            action()
        }
    }
    
    /// The chat that was opened from here is gone. It can also end by itself while another tab is in front, and the search with it.
    func chatClosed() {
        chatClosedAt = .now
        hasGivenUpCursor = false
        if isLeft {
            forget()
        }
    }
    
    /// Asked when the field gets the cursor. After a chat the system puts it back by itself, but never after a touch on the field, and
    /// only once: without a touch, such as with VoiceOver, the next time it was the user.
    func shouldGiveUpCursor() -> Bool {
        guard isBehindChat, !isFieldTouched else { return false }
        guard !isChatOpen() else { return true }
        guard !hasGivenUpCursor else { return false }
        hasGivenUpCursor = true
        // Giving it up can close the field a moment later, which must not end the search either.
        chatClosedAt = .now
        return true
    }
    
    /// On an iPhone the x in the field only empties it, and the one beside it closes it, to leave the search. On an iPad there is only
    /// the one in the field, which closes it too, and the tabs stay in view to leave the search with.
    /// - Parameter hasTabsInView: whether the tabs are there while the field has the cursor.
    func fieldClosed(hasTabsInView: Bool, now: ContinuousClock.Instant = .now) -> ClosedField {
        // Right after a chat the field can still be closing by itself, whatever was tapped.
        if isShown, !isBehindChat, let fieldTouchedAt, now - fieldTouchedAt < .seconds(1) {
            query = ""
            return .startsOver
        }
        return hasTabsInView ? .staysOnPage : .leavesSearch
    }
    
    /// The keyboard's button was pressed. It can close the field too, but says nothing about the words.
    func submitted() {
        isFieldTouched = false
    }
    
    func forget() {
        isShown = false
        wasCovered = false
        chatClosedAt = nil
        query = ""
        search()
        requestsCancellable = nil
        invitationsCancellable = nil
        found = []
        invitations = []
    }
    
    /// Asks for the next page of chats.
    func reachedEnd() {
        let count = roomSummaryProvider.roomListPublisher.value.count
        roomSummaryProvider.updateVisibleRange(count..<count)
    }
    
    // MARK: - Private
    
    private var name: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// The provider's own comparison is in the SDK, so this one is close to it: without case and accents.
    private func hasName(_ room: HomeScreenRoom) -> Bool {
        room.name.localizedStandardContains(name)
    }
    
    private func search() {
        answer.ask(for: query)
        roomSummaryProvider.setFilter(!isShown ? .excludeAll : name.isEmpty ? .all(filters: []) : .search(query: name))
    }
    
    private func show(_ summaries: [RoomSummary]) {
        guard isShown else { return }
        found = summaries.witlyCustomerRooms
            .filter { $0.joinRequestType == nil && !$0.isSpace }
            .map { HomeScreenRoom(summary: $0) }
    }
    
    private func showInvitations(in summaries: [RoomSummary]) {
        let hidesAvatars = hidesInviteAvatars()
        invitations = summaries.witlyCustomerRooms
            .filter { $0.joinRequestType?.isInvite == true }
            .map { WitlyInvitation(room: .init(summary: $0)).row(hidesAvatar: hidesAvatars) }
    }
}

final class WitlyChatSearchCoordinator: CoordinatorProtocol {
    let search: WitlyChatSearch
    let onOpen: (_ roomID: String) -> Void
    let onCancel: () -> Void
    let onAskWitly: (_ question: String) -> Void
    private let mediaProvider: MediaProviderProtocol?
    
    init(roomSummaryProvider: RoomSummaryProviderProtocol, invitations: some Publisher<[RoomSummary], Never>,
         hidesInviteAvatars: @escaping () -> Bool, requests: @escaping () -> WitlyRequests?, isChatOpen: @escaping () -> Bool,
         isSelected: @escaping () -> Bool, mediaProvider: MediaProviderProtocol?, onOpen: @escaping (_ roomID: String) -> Void,
         onAskWitly: @escaping (_ question: String) -> Void, onCancel: @escaping () -> Void) {
        search = WitlyChatSearch(roomSummaryProvider: roomSummaryProvider, invitations: invitations,
                                 hidesInviteAvatars: hidesInviteAvatars, requests: requests, isChatOpen: isChatOpen, isSelected: isSelected)
        search.endWhenLeft()
        self.mediaProvider = mediaProvider
        self.onOpen = onOpen
        self.onAskWitly = onAskWitly
        self.onCancel = onCancel
    }
    
    /// What the page calls for a tap on a chat.
    func open(_ roomID: String, onOpened: @escaping () -> Void) {
        search.open { [onOpen] in
            onOpen(roomID)
            onOpened()
        }
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyChatSearchScreen(search: search, mediaProvider: mediaProvider, onOpen: open, onAskWitly: onAskWitly, onCancel: onCancel))
    }
}

/// Find a chat: the page behind the search button of the bottom bar.
struct WitlyChatSearchScreen: View {
    @Bindable var search: WitlyChatSearch
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (_ roomID: String, _ onOpened: @escaping () -> Void) -> Void
    /// Opens Ask Witly with the words that no chat has in its name.
    let onAskWitly: (_ question: String) -> Void
    let onCancel: () -> Void
    
    @FocusState private var isFocused: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // Not a navigation title, which goes while the field is focused.
                Text(UntranslatedL10n.screenWitlyInboxFindTitle)
                    .font(WitlyTokens.Fonts.pageTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                    .witlyClearsWindowButtons(margin: WitlyTokens.Space.screenEdge)
                    .padding(.horizontal, WitlyTokens.Space.screenEdge)
                    .padding(.vertical, 8)
                
                WitlyChatSearchResults(chats: search.chats, query: search.query, answer: search.answer, mediaProvider: mediaProvider,
                                       onOpen: open, onReachedEnd: search.reachedEnd, onAskWitly: onAskWitly) { search.query = "" }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.immediately)
        .witlyFindsWindowButtons()
        .background(WitlyTokens.paper)
        .background { WitlySearchFieldObserver(onClose: fieldClosed) }
        .background { WitlySearchFieldTouches { search.isFieldTouched = $0 } }
        .background { WitlyPageMotionView(motion: search.motion) }
        .searchable(text: $search.typed, placement: .toolbarPrincipal, prompt: UntranslatedL10n.screenWitlyInboxFindPrompt)
        .searchFocused($isFocused)
        .autocorrectionDisabled()
        // The keyboard's button only puts the keyboard away.
        .onSubmit(of: .search) {
            search.submitted()
            isFocused = false
        }
        // Also called when the tab is selected and left, and when a chat covers the page.
        .onAppear {
            // Back from a chat, the words and the chats are still there, without the keyboard.
            if search.isShown, search.wasCovered {
                if !search.isFieldTouched {
                    isFocused = false
                }
            } else {
                start()
            }
        }
        .onChange(of: search.isOpenUnnoticed) { _, isOpenUnnoticed in
            if isOpenUnnoticed {
                start()
            }
        }
        .onDisappear(perform: search.disappeared)
        // The system puts the cursor back after a chat. The field stands at the top then, without its x, and the keyboard covers the bar.
        .onChange(of: isFocused) { _, isFocused in
            if isFocused, search.shouldGiveUpCursor() {
                self.isFocused = false
            }
        }
    }
    
    private func start() {
        if !search.isShown {
            search.appeared()
        }
        isFocused = true
    }
    
    private func fieldClosed() {
        // In a narrow window an iPad has the bar of an iPhone.
        switch search.fieldClosed(hasTabsInView: !UIDevice.current.isPhone && horizontalSizeClass == .regular) {
        case .leavesSearch:
            onCancel()
        case .staysOnPage:
            break
        case .startsOver:
            // A moment later, as the system is still taking the cursor away.
            isFocused = false
            Task { isFocused = true }
        }
    }
    
    private func open(_ roomID: String) {
        search.isFieldTouched = false
        onOpen(roomID) {
            // Only then, as the search would end without a chat to open.
            isFocused = false
        }
    }
}

/// Notices that the search field was closed, which only a view inside the searchable one is told.
private struct WitlySearchFieldObserver: View {
    @Environment(\.isSearching) private var isSearching
    let onClose: () -> Void
    
    var body: some View {
        Color.clear
            .onChange(of: isSearching) { _, isSearching in
                if !isSearching {
                    onClose()
                }
            }
    }
}
