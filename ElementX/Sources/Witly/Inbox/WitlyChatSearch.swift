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
        drafts.shown(name.isEmpty ? found.witlyInboxRows(requestIDs: requestIDs, isSearching: false) : invitations.filter(hasName) + found)
    }
    
    var query = "" {
        didSet {
            if query != oldValue {
                search()
            }
        }
    }
    
    /// Until the page is left. A chat or Ask Witly that was opened from here only covers it.
    private(set) var isShown = false
    
    /// The tab that the search was opened from, once Ask Witly was opened from it. `WitlyTabs` goes back there.
    @ObservationIgnored var origin: UserSessionFlowCoordinator.HomeTab?
    
    /// Whether a chat or Ask Witly has covered the page since it was opened.
    @ObservationIgnored private(set) var wasCovered = false
    
    /// Whether the search is in front and nobody noticed. SwiftUI doesn't call `onAppear` when the search is opened again before the page
    /// was taken away, which took 0.6 seconds on a busy simulator. Without this it would stay empty then.
    var isOpenUnnoticed: Bool {
        !isShown && isSelected() && !isChatOpen()
    }
    
    /// Whether another tab is in front and the search hasn't ended yet.
    var isLeft: Bool {
        isShown && !isSelected() && !isChatOpen() && !isAskOpen()
    }
    
    /// Whether the chats are those for the words in the field, or still those from before.
    @ObservationIgnored let answer: WitlyChatSearchAnswer
    
    @ObservationIgnored let drafts: WitlyDrafts
    
    /// Of the page, which a chat has to wait for.
    @ObservationIgnored let motion = WitlyPageMotion()
    
    private var found: [HomeScreenRoom] = []
    private var invitations: [HomeScreenRoom] = []
    private var requestIDs: Set<String> = []
    
    @ObservationIgnored private let roomSummaryProvider: RoomSummaryProviderProtocol
    @ObservationIgnored private let allChats: AnyPublisher<[RoomSummary], Never>
    @ObservationIgnored private let hidesInviteAvatars: () -> Bool
    @ObservationIgnored private let requests: () -> WitlyRequests?
    @ObservationIgnored private let isChatOpen: () -> Bool
    @ObservationIgnored private let isAskOpen: () -> Bool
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
    ///   - isAskOpen: whether Ask Witly is in front, opened from here with the words, so that Back leads here.
    ///   - isSelected: whether its tab is the one that is shown.
    init(roomSummaryProvider: RoomSummaryProviderProtocol,
         invitations: some Publisher<[RoomSummary], Never> = Empty(),
         hidesInviteAvatars: @escaping () -> Bool = { false },
         requests: @escaping () -> WitlyRequests? = { nil },
         isChatOpen: @escaping () -> Bool = { false },
         isAskOpen: @escaping () -> Bool = { false },
         isSelected: @escaping () -> Bool = { false }) {
        self.roomSummaryProvider = roomSummaryProvider
        allChats = invitations.eraseToAnyPublisher()
        self.hidesInviteAvatars = hidesInviteAvatars
        self.requests = requests
        self.isChatOpen = isChatOpen
        self.isAskOpen = isAskOpen
        self.isSelected = isSelected
        answer = .init(listUpdates: roomSummaryProvider.witlyListUpdates)
        drafts = .init(of: roomSummaryProvider)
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
    
    /// Behind a chat and Ask Witly everything stays as it is. The same goes while its tab is still the one that is shown: SwiftUI can also call
    /// `onDisappear` right after `onAppear` for a page that stays in front, and nothing would fill it again.
    func disappeared() {
        if isChatOpen() || isAskOpen() {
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
    
    /// Opens a chat once the page stands. iOS 27.0 lost one that came while something still moved on it: the app had it open, but the page
    /// stayed in front, and then no other tap opened one either. Doesn't open it if the page was left meanwhile.
    func open(_ action: @escaping () -> Void) {
        motion.whenOver { [weak self] in
            guard let self, isShown, !isLeft else { return }
            action()
        }
    }
    
    /// The chat that was opened from here is gone. It can also end by itself while another tab is in front, and the search with it.
    func chatClosed() {
        if isLeft {
            forget()
        }
    }
    
    func forget() {
        isShown = false
        wasCovered = false
        origin = nil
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
    private let invitationAnswers: () -> WitlyInvitationAnswers?
    private let mediaProvider: MediaProviderProtocol?
    
    init(roomSummaryProvider: RoomSummaryProviderProtocol, invitations: some Publisher<[RoomSummary], Never>,
         hidesInviteAvatars: @escaping () -> Bool, requests: @escaping () -> WitlyRequests?, isChatOpen: @escaping () -> Bool,
         isAskOpen: @escaping () -> Bool, isSelected: @escaping () -> Bool, invitationAnswers: @escaping () -> WitlyInvitationAnswers?,
         mediaProvider: MediaProviderProtocol?, onOpen: @escaping (_ roomID: String) -> Void,
         onAskWitly: @escaping (_ question: String) -> Void, onCancel: @escaping () -> Void) {
        search = WitlyChatSearch(roomSummaryProvider: roomSummaryProvider, invitations: invitations,
                                 hidesInviteAvatars: hidesInviteAvatars, requests: requests,
                                 isChatOpen: isChatOpen, isAskOpen: isAskOpen, isSelected: isSelected)
        search.endWhenLeft()
        self.invitationAnswers = invitationAnswers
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
        AnyView(WitlyChatSearchScreen(search: search, mediaProvider: mediaProvider, onOpen: open, onAskWitly: onAskWitly, onCancel: onCancel,
                                      invitationAnswers: invitationAnswers))
    }
}

/// Find a chat: the page behind the search button of the bottom bar.
struct WitlyChatSearchScreen: View {
    @Bindable var search: WitlyChatSearch
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (_ roomID: String, _ onOpened: @escaping () -> Void) -> Void
    /// Opens Ask Witly with the words in the field.
    let onAskWitly: (_ question: String) -> Void
    let onCancel: () -> Void
    /// Nil while `WITLY_BLOCK` is off. Then an invitation opens like a chat, with Element's page.
    var invitationAnswers: () -> WitlyInvitationAnswers? = { nil }
    
    @FocusState private var isFocused: Bool
    @State private var resultsHeight: CGFloat = 0
    /// About an invitation that was found.
    @State private var question: WitlyRequestsScreen.Question?
    
    var body: some View {
        VStack(spacing: 0) {
            header
            WitlyTokens.edge
                .frame(height: 1)
            WitlyChatSearchField(text: $search.query, prompt: UntranslatedL10n.screenWitlyInboxFindPrompt, isFocused: $isFocused)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.top, 12)
                .padding(.bottom, 6)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    WitlyChatSearchResults(chats: search.chats, query: search.query, answer: search.answer, mediaProvider: mediaProvider,
                                           onOpen: open, onShown: search.drafts.look, onReachedEnd: search.reachedEnd, height: resultsHeight) { search.query = "" }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.immediately)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { resultsHeight = $0 }
            WitlyAskInsteadBar(query: search.query) { question in
                isFocused = false
                onAskWitly(question)
            }
        }
        .background(WitlyTokens.paper, ignoresSafeAreaEdges: .all)
        .background { WitlyPageMotionView(motion: search.motion) }
        .toolbar(.hidden, for: .navigationBar)
        .witlyFindsWindowButtons()
        // For the way back from a chat.
        .navigationTitle(UntranslatedL10n.screenWitlyInboxFindTitle)
        // Also called when the tab is selected and left, and when a chat or Ask Witly covers the page.
        .onAppear {
            // Back from there, the words and the chats are still here, without the keyboard.
            if search.isShown, search.wasCovered {
                isFocused = false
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
        .modifier(WitlyFoundInvitationSheet(question: $question, answers: invitationAnswers(), words: search.query) { id in
            search.chats.contains { $0.id == id }
        })
        .onChange(of: search.isShown) { _, isShown in
            if !isShown {
                question = nil
            }
        }
    }
    
    private var header: some View {
        ZStack {
            Text(UntranslatedL10n.screenWitlyInboxFindTitle)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(WitlyTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, WitlyTokens.tapSize)
            HStack(spacing: 0) {
                WitlyBackButton {
                    isFocused = false
                    onCancel()
                }
                // VoiceOver reads it before the title.
                .accessibilitySortPriority(1)
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .contain)
        .witlyClearsWindowButtons(margin: 6)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
    }
    
    private func start() {
        if !search.isShown {
            search.appeared()
        }
        // A moment later, as the field has to be on the screen.
        Task { isFocused = true }
    }
    
    private func open(_ roomID: String) {
        if invitationAnswers() != nil, let invitation = search.chats.first(where: { $0.id == roomID && $0.inviter != nil }) {
            search.open {
                isFocused = false
                question = .join(invitation)
            }
            return
        }
        onOpen(roomID) {
            // Only then, as the search would end without a chat to open.
            isFocused = false
        }
    }
}
