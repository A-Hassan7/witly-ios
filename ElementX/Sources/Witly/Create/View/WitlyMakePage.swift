//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// "Make": what is being made, from the first moment until it is sent. With several there is a tab for each. It opens from the pill, from
/// "View" in the Make sheet, and for anything that isn't ready yet. What was made before opens as `WitlyCreationPage`.
///
/// Nothing moves when a creation gets ready, or when another tab is chosen: the picture has one size, and the words have room for the
/// longest there are. At the accessibility text sizes that would be a large empty space, so there it has only the room it needs.
struct WitlyMakePage: View {
    /// What it opens at.
    struct Start: Identifiable {
        let id: WitlyCreation.ID
        /// The Make sheet was closed while this was being ordered, and it couldn't be stopped.
        var cancelNotice: WitlyMakeForm.Notice?
    }
    
    private enum Sheet: Identifiable {
        case make(WitlyCreationDraft)
        /// "Try again", filled in.
        case again(WitlyMakeForm, from: WitlyCreation.ID)
        /// Everything that was made for this chat.
        case creations
        
        var id: String {
            switch self {
            case .make(let draft): draft.id.uuidString
            case .again(_, let id): "again-\(id)"
            case .creations: "creations"
            }
        }
    }
    
    static let title = UntranslatedL10n.screenWitlyCreationsMakePageTitle
    
    let assistant: WitlyAssistant
    /// The chat it was opened in.
    let place: WitlyAssistant.Destination
    /// Leads back to where the user came from.
    let onClose: () -> Void
    /// Where it has a way back, for the cross that closes everything.
    let onCloseAll: (() -> Void)?
    /// Where "Your creations" is behind it. Nil opens it on top.
    let onCreations: (() -> Void)?
    
    /// One tab each. They stay as long as the page does.
    @State private var ids: [WitlyCreation.ID]
    @State private var selectedID: WitlyCreation.ID
    @State private var handler: WitlyCreationHandler
    @State private var sheet: Sheet?
    /// The question about it is open.
    @State private var creationToStop: WitlyCreation?
    /// Stays while the page goes away, as the store doesn't have it any more.
    @State private var stopped: WitlyCreation?
    @State private var isClosing = false
    /// The sheet of "Try again".
    @State private var preparing = WitlyMakePreparing()
    @State private var size = CGSize(width: 390, height: 700)
    /// How many failures the page has scrolled to.
    @State private var shownFailures = 0
    /// Of Send and whatever else comes up where "Stop making" was.
    @State private var rest = WitlyTapRest()
    /// A sheet lies over the page, also while it goes away.
    @State private var isCovered = false
    @AccessibilityFocusState private var isStopFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var store: WitlyCreationStore {
        assistant.creations
    }
    
    init(start: Start, assistant: WitlyAssistant, place: WitlyAssistant.Destination, onClose: @escaping () -> Void,
         onCloseAll: (() -> Void)? = nil, onCreations: (() -> Void)? = nil) {
        self.assistant = assistant
        self.place = place
        self.onClose = onClose
        self.onCloseAll = onCloseAll
        self.onCreations = onCreations
        _ids = State(initialValue: assistant.making.tabs(openedAt: start.id))
        _selectedID = State(initialValue: start.id)
        _handler = State(initialValue: .init(assistant: assistant, cancelNotice: start.cancelNotice, about: start.id))
    }
    
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                content(scroll: scroll)
                    .witlyPauses(handler.isBusy, isShown: handler.takesLong)
                    .witlyChoosesChat(for: handler, assistant: assistant)
                    .padding(.horizontal, WitlyTokens.Space.screenEdge)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .witlySteadyButtons()
            }
        }
        .scrollDisabled(creationToStop != nil)
        .accessibilityHidden(creationToStop != nil)
        .onGeometryChange(for: CGSize.self) { .init(width: $0.size.width, height: $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom) } action: { size = $0 }
        .witlyStopQuestion(about: $creationToStop, named: { store.name(of: $0.kind).lowercased() }, onStop: stop)
        .background(WitlyTokens.paper)
        .navigationTitle(Self.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onCloseAll {
                ToolbarItem(placement: .topBarTrailing) {
                    ToolbarButton(role: .close, action: onCloseAll)
                }
            }
        }
        .sheet(item: $sheet, onDismiss: { isCovered = sheet != nil }, content: { page(of: $0) })
        .onChange(of: sheet == nil) { _, isGone in
            if !isGone {
                isCovered = true
            }
            closeIfDeleted()
            tellIfGone()
        }
        .witlyRestsFromTaps(rest, onceMade: selectedID, isInProgress: creation(selectedID)?.isInProgress, isCovered: isCovered)
        .onChange(of: store.creation(id: selectedID)?.isInProgress) { _, isInProgress in
            // There is nothing left to stop.
            if isInProgress != true {
                creationToStop = nil
            }
            closeIfDeleted()
            tellIfGone()
        }
        .onChange(of: creationToStop == nil) { _, isAnswered in
            // VoiceOver goes back to the button. Once it is stopped there is none.
            isStopFocused = isAnswered
        }
        .onChange(of: selectedID) { old, new in
            creationToStop = nil
            assistant.making.pageClosed(old)
            assistant.making.pageOpened(new)
        }
        .onAppear {
            handler.isShown = true
            assistant.making.pageOpened(selectedID)
        }
        .onDisappear {
            handler.isShown = false
            assistant.making.pageClosed(selectedID)
        }
        .task {
            guard store.creation(id: selectedID) == nil else { return }
            await store.refresh()
            tellIfGone()
        }
    }
    
    // MARK: - Private
    
    private func creation(_ id: WitlyCreation.ID) -> WitlyCreation? {
        store.creation(id: id) ?? (stopped?.id == id && (handler.isBusy || store.deletedIDs.contains(id)) ? stopped : nil)
    }
    
    @ViewBuilder
    private func content(scroll: ScrollViewProxy) -> some View {
        let creations = ids.compactMap(creation)
        if let creation = creation(selectedID) {
            VStack(spacing: 0) {
                if creations.count > 1 {
                    WitlyMakeTabs(creations: creations, assistant: assistant, selectedID: $selectedID)
                        .padding(.bottom, 16)
                }
                Group {
                    if let problem = creation.problem, !problem.canTryAgain {
                        turnedDown(creation, problem: problem)
                            .environment(\.witlyTapRest, rest)
                    } else {
                        canvas(creation)
                            .padding(.bottom, 20)
                        // With very large text it would only come after a long scroll.
                        if sendsFirst(creation) {
                            VStack(spacing: 0) {
                                send(creation)
                                noteUnderSend(about: creation, scroll: scroll)
                            }
                            .padding(.bottom, 16)
                            .environment(\.witlyTapRest, rest)
                        }
                        WitlyMakePageWords(creations: creations, selected: creation, assistant: assistant)
                            .padding(.bottom, 16)
                        makeAnother(like: creation)
                            // At the other sizes it stays where it is.
                            .environment(\.witlyTapRest, dynamicTypeSize.isAccessibilitySize ? rest : nil)
                        actions(creation)
                            .environment(\.witlyTapRest, rest)
                            .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? nil : 170, alignment: .top)
                    }
                }
                // Not the tabs: the other ones have nothing to wait for, and a tap on one was lost when the page went grey under the finger.
                .disabled(preparing.takesLong(for: creation.id))
            }
        } else if store.hasLoaded {
            // Nothing can be done with it any more, and the page waits to be closed.
            VStack(spacing: 0) {
                // The others can still be reached.
                if !creations.isEmpty {
                    WitlyMakeTabs(creations: creations, assistant: assistant, selectedID: $selectedID)
                }
                WitlyCreationFailedView(problem: .expired)
                    .padding(.top, 48)
            }
        } else {
            ProgressView()
                .accessibilityLabel(L10n.commonLoading)
                .padding(.top, 48)
        }
    }
    
    /// The same again would be turned down too, so it says why, and what may work instead.
    private func turnedDown(_ creation: WitlyCreation, problem: WitlyCreationProblem) -> some View {
        VStack(spacing: 8) {
            WitlyCreationFailedView(problem: problem, hasPhotos: creation.photoIDs?.isEmpty == false,
                                    onEdit: store.canStartNew ? { prompt in
                                        handler.edit(creation, prompt: prompt, in: destination(of: creation).scope) { sheet = .make($0) }
                                    } : nil)
            makeAnother(like: creation)
        }
        .padding(.top, 32)
    }
    
    private func canvas(_ creation: WitlyCreation) -> some View {
        let width = min((size.width - 2 * WitlyTokens.Space.screenEdge) * 0.93, size.height * 0.48)
        return WitlyMakeCanvas(creation: creation, store: store)
            .frame(width: max(width, 0), height: max(width, 0) * 3 / 4)
            // Another one is another picture, not this one changed.
            .id(creation.id)
    }
    
    /// For the same chat, with nothing filled in.
    @ViewBuilder
    private func makeAnother(like creation: WitlyCreation) -> some View {
        if store.canStartNew {
            WitlyTextButton(title: UntranslatedL10n.screenWitlyCreationsMakeAnother, icon: "plus") {
                // A second one would take the place of the first, which closes for it.
                guard sheet == nil, !handler.isBusy else { return }
                sheet = .make(.init(scope: destination(of: creation).scope, kind: .meme))
            }
            .disabled(store.isBusy)
            .accessibilityIdentifier("witly-make-another")
        }
    }
    
    // MARK: - What can be done with it
    
    private func destination(of creation: WitlyCreation) -> WitlyAssistant.Destination {
        assistant.destination(of: creation, shownIn: place)
    }
    
    private func actions(_ creation: WitlyCreation) -> some View {
        VStack(spacing: 0) {
            if creation.isInProgress {
                // If stopping failed it says so, and can be tried again.
                note(about: creation)
                WitlyTextButton(title: UntranslatedL10n.screenWitlyCreationsStop, isQuiet: true) { creationToStop = creation }
                    .accessibilityIdentifier("witly-creation-stop")
                    .accessibilityFocused($isStopFocused)
                    .witlyAsksToStop()
            } else if creation.problem != nil {
                if store.canStartNew {
                    WitlyMainButton(title: L10n.actionTryAgain, isBusy: preparing.takesLong(for: creation.id)) { tryAgain(creation) }
                        .accessibilityIdentifier("witly-make-page-try-again")
                }
            } else {
                if !sendsFirst(creation) {
                    note(about: creation)
                    send(creation)
                }
                sendElsewhere(creation)
                WitlyCreationRatingView(creation: creation, store: store, isQuiet: true)
                    .padding(.top, 6)
            }
        }
    }
    
    private func note(about creation: WitlyCreation) -> some View {
        WitlyCreationNote(creation: creation, handler: handler) {
            if let onCreations {
                onCreations()
            } else {
                sheet = .creations
            }
        }
        .padding(.bottom, handler.note(about: creation) == nil ? 0 : 8)
    }
    
    /// Once it is ready, at the accessibility text sizes, Send stands right under the picture, as on "Your creation".
    private func sendsFirst(_ creation: WitlyCreation) -> Bool {
        dynamicTypeSize.isAccessibilitySize && !creation.isInProgress && creation.problem == nil
    }
    
    /// What is said about it stands below Send there, and the page scrolls just far enough to show what went wrong, once each time.
    @ViewBuilder
    private func noteUnderSend(about creation: WitlyCreation, scroll: ScrollViewProxy) -> some View {
        let id = "note"
        if handler.note(about: creation) != nil {
            note(about: creation)
                .padding(.top, 12)
                .id(id)
                .task(id: handler.failures) {
                    guard shownFailures != handler.failures else { return }
                    shownFailures = handler.failures
                    withAnimation(.easeOut(duration: 0.2)) { scroll.scrollTo(id) }
                }
        }
    }
    
    @ViewBuilder
    private func send(_ creation: WitlyCreation) -> some View {
        let goal = handler.goal(of: creation, insteadOf: destination(of: creation))
        WitlyMainButton(title: goal.sendTitle, icon: "arrow.up", isBusy: handler.looksBusy(with: creation),
                        isHeld: handler.isSending(creation) && !handler.takesLong) { handler.send(creation, to: goal) }
            .accessibilityIdentifier("witly-creation-send")
    }
    
    @ViewBuilder
    private func sendElsewhere(_ creation: WitlyCreation) -> some View {
        let goal = handler.goal(of: creation, insteadOf: destination(of: creation))
        if goal.offersAnotherChat {
            WitlyTextButton(title: UntranslatedL10n.screenWitlyCreateSendToAnotherChat) { handler.choosingID = creation.id }
        }
    }
    
    private func stop(_ creation: WitlyCreation) {
        stopped = creation
        handler.cancel(creation) {
            isClosing = true
            onClose()
        }
    }
    
    /// Closes the page if its creation was deleted in "Your creations" over it. It doesn't go to another tab: that one would open by itself, and
    /// leave the pill without being seen. What is typed in a sheet over the page isn't lost, so the page waits for that. Stopping it here closes
    /// the page by itself. If it was deleted on another device, or its time is over, the page stays and says so: it also closes after sending, so
    /// it must not look like that.
    private func closeIfDeleted() {
        guard store.creation(id: selectedID) == nil, store.deletedIDs.contains(selectedID), handler.isShown, !isClosing, sheet == nil,
              !(handler.isBusy && stopped?.id == selectedID) else { return }
        isClosing = true
        onClose()
    }
    
    /// For VoiceOver, when it was deleted on another device while the page is open. Not over what is typed in a sheet, so that waits.
    private func tellIfGone() {
        guard store.hasLoaded, store.creation(id: selectedID) == nil, !store.deletedIDs.contains(selectedID), sheet == nil,
              !(handler.isBusy && stopped?.id == selectedID) else { return }
        handler.tellGone(selectedID)
    }
    
    private func tryAgain(_ creation: WitlyCreation) {
        guard sheet == nil else { return }
        Task {
            // Its photos may have to be loaded first.
            let form = await preparing.run(for: creation.id) { await assistant.making.formToTryAgain(creation, credits: assistant.credits) }
            // Another tab can have been opened meanwhile. Its own sheet, or none, belongs over that.
            guard handler.isShown, sheet == nil, selectedID == creation.id, let form else { return }
            sheet = .again(form, from: creation.id)
        }
    }
    
    @ViewBuilder
    private func page(of sheet: Sheet) -> some View {
        switch sheet {
        case .make(let draft):
            WitlyCreateScreen(assistant: assistant, recipientName: place.name, onMade: { show($0) }, draft: draft)
        case .again(let form, let id):
            WitlyMakeSheet(assistant: assistant, form: form) { creation in
                // The new one takes the place of the one that wasn't made.
                store.memory.putAway(id)
                show(creation, insteadOf: id)
            }
        case .creations:
            WitlyCreationsScreen(assistant: assistant, roomID: place.roomID) { self.sheet = nil }
        }
    }
    
    private func show(_ creation: WitlyCreation, insteadOf id: WitlyCreation.ID? = nil) {
        if let index = ids.firstIndex(where: { $0 == id }) {
            ids[index] = creation.id
        } else if !ids.contains(creation.id) {
            ids.append(creation.id)
        }
        selectedID = creation.id
    }
}

/// Loads what the sheet of "Try again" needs, once at a time for each creation. Only the tab of that one looks busy, as another can be opened
/// meanwhile and has nothing to wait for. Mostly it is there at once, and then nothing may look busy: the button would turn grey
/// while it still fades back from the press, and its colour flashed as the two mixed.
@Observable
final class WitlyMakePreparing {
    private var late: Set<WitlyCreation.ID> = []
    @ObservationIgnored private var loading: Set<WitlyCreation.ID> = []
    @ObservationIgnored private let patience: Duration
    
    init(patience: Duration = WitlyPause.patience) {
        self.patience = patience
    }
    
    /// From now on its button looks busy. By then it has long faded back.
    func takesLong(for id: WitlyCreation.ID) -> Bool {
        late.contains(id)
    }
    
    /// Nil if it is loading already, as after a second tap.
    func run<Value>(for id: WitlyCreation.ID, _ load: () async -> Value?) async -> Value? {
        guard loading.insert(id).inserted else { return nil }
        let waiting = Task {
            // precheck:ignore own-tap-rest: no rest against taps, only when the button turns grey
            try? await Task.sleep(for: patience)
            guard !Task.isCancelled else { return }
            late.insert(id)
        }
        let value = await load()
        waiting.cancel()
        loading.remove(id)
        late.remove(id)
        return value
    }
}

/// The page Make by itself, in a sheet.
struct WitlyMakePageSheet: View {
    let start: WitlyMakePage.Start
    let assistant: WitlyAssistant
    /// The chat it was opened in.
    var place = WitlyAssistant.Destination()
    let onClose: () -> Void
    
    var body: some View {
        ElementNavigationStack {
            WitlyMakePage(start: start, assistant: assistant, place: place, onClose: onClose)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        ToolbarButton(role: .close, action: onClose)
                    }
                }
        }
        .presentationDragIndicator(.visible)
    }
}

/// One creation, from wherever: the page Make if it was still being made when it opened, and for as long as that is on the screen.
/// Otherwise "Your creation".
struct WitlyOpenedCreation: View {
    let id: WitlyCreation.ID
    let assistant: WitlyAssistant
    /// The chat it was opened in.
    let place: WitlyAssistant.Destination
    let onClose: () -> Void
    /// See `WitlyMakePage`.
    var onCloseAll: (() -> Void)?
    /// Opens the list of all.
    let onCreations: () -> Void
    let onOpenTool: (WitlyCreationDraft) -> Void
    
    /// Nil until it is known.
    @State private var isMakePage: Bool?
    
    init(id: WitlyCreation.ID, assistant: WitlyAssistant, place: WitlyAssistant.Destination, onClose: @escaping () -> Void,
         onCloseAll: (() -> Void)? = nil, onCreations: @escaping () -> Void, onOpenTool: @escaping (WitlyCreationDraft) -> Void) {
        self.id = id
        self.assistant = assistant
        self.place = place
        self.onClose = onClose
        self.onCloseAll = onCloseAll
        self.onCreations = onCreations
        self.onOpenTool = onOpenTool
        _isMakePage = State(initialValue: assistant.creations.creation(id: id)?.isInProgress)
    }
    
    var body: some View {
        Group {
            if isMakePage == true {
                WitlyMakePage(start: .init(id: id), assistant: assistant, place: place, onClose: onClose, onCloseAll: onCloseAll, onCreations: onCreations)
            } else {
                WitlyCreationPage(id: id, assistant: assistant, place: place, onClose: onClose, onCreations: onCreations, onOpenTool: onOpenTool)
            }
        }
        .onChange(of: assistant.creations.creation(id: id)?.isInProgress) { _, isInProgress in
            if isMakePage == nil {
                isMakePage = isInProgress
            }
        }
    }
}
