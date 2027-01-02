//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The pill under the title of Chats, a chat and Ask Witly. It floats: the page runs on underneath and keeps no room for it, so this
/// belongs in an overlay. Nothing while there is nothing to say, or once it was swiped into the title line (`WitlyMakingSmall`).
/// It owns the sheets that open from both.
struct WitlyMakingPillContainer: View {
    private enum Sheet: Identifiable {
        /// The page Make, at this one.
        case page(WitlyCreation.ID)
        /// Everything, for whatever chat, as the pill counts it.
        case everything
        /// "Try again", filled in.
        case again(WitlyMakeForm, from: WitlyCreation.ID)
        
        var id: String {
            switch self {
            case .page(let id): id
            case .everything: "everything"
            case .again(_, let id): "again-\(id)"
            }
        }
    }
    
    static let paddingHorizontal: CGFloat = 12
    static let paddingVertical: CGFloat = 6
    
    let assistant: WitlyAssistant
    /// The same as that of the small sign on this page.
    let pillPlace: WitlyPillPlace
    /// The chat it stands in. What was made for this one opens right here, where it can be sent.
    var chat: WitlyAssistant.Destination?
    /// Above the pill. It goes with what it stands below.
    var paddingTop = WitlyMakingPillContainer.paddingVertical
    /// At the right, as in Chats, and not in the middle.
    var isTrailing = false
    /// The page always has the small sign, and never the pill. Then this only has the sheets, and nothing travels here.
    var isSmallOnly = false
    var measuredSize: Binding<CGSize> = .constant(.zero)
    /// One of its sheets came or went.
    var onPresented: (Bool) -> Void = { _ in }
    
    @State private var sheet: Sheet?
    @State private var isOnScreen = false
    @State private var isPreparing = false
    /// Until the pill is there again, which then comes as the sign goes.
    @State private var wasSmall = false
    /// So far above its place the finger holds the pill.
    @State private var lift: CGFloat = 0
    /// One that wasn't made, whose sheet was opened from the title line.
    @State private var seenID: WitlyCreation.ID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private var store: WitlyCreationStore {
        assistant.creations
    }
    
    private var place: WitlyAssistant.Destination {
        chat ?? .init()
    }
    
    var body: some View {
        let isSmall = isSmallOnly || assistant.making.isSmall
        let content = isSmall ? nil : pillPlace.shown(of: assistant.making.content)
        let isFromSmall = wasSmall && !isSmall
        // Always there, so that a sheet stays when the pill goes.
        VStack(spacing: 0) {
            if let content {
                WitlyMakingPill(content: content, status: assistant.making, store: store, isFull: pillPlace.isFull,
                                canPutAway: pillPlace.canPutAway, onPull: { lift = $0 }, onPutAway: putAway,
                                onOpen: open, onOpenAll: { sheet = .everything }, onTryAgain: tryAgain)
                    // What it lies over may have no height to give.
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { measuredSize.wrappedValue = $0 }
                    // What travels from Make is a copy until it is here.
                    .opacity(pillPlace.isHidden ? 0 : 1)
                    .padding(.top, paddingTop)
                    .padding(.bottom, Self.paddingVertical)
                    .padding(.horizontal, Self.paddingHorizontal)
                    .transition(WitlyPillTransition(isFromSmall: isFromSmall, middle: (paddingTop - Self.paddingVertical) / 2 - lift, reduceMotion: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity, alignment: isTrailing ? .trailing : .center)
        .animation(appearance(isGone: content == nil, isFromSmall: isFromSmall), value: content == nil)
        .animation(reduceMotion ? nil : .elementDefault, value: paddingTop)
        .background { WitlyPillMark { pillPlace.view = $0 }.allowsHitTesting(false) }
        .onChange(of: isSmall, initial: true) { wasSmall = isSmall }
        .onChange(of: paddingTop, initial: true) { _, paddingTop in pillPlace.paddingTop = paddingTop }
        .onChange(of: chat?.roomID, initial: true) { _, roomID in pillPlace.roomID = roomID }
        .sheet(item: $sheet) { page(of: $0) }
        .onChange(of: sheet == nil) { _, isGone in
            onPresented(!isGone)
            if isGone, let seenID {
                store.memory.putAway(seenID)
                self.seenID = nil
            }
        }
        .onReceive(assistant.actions) { _ in sheet = nil }
        .onAppear {
            isOnScreen = true
            pillPlace.isTrailing = isTrailing
            pillPlace.onOpen = open
            pillPlace.onOpenSmall = openSmall
            if !isSmallOnly {
                assistant.making.travel.add(pillPlace)
            }
        }
        .onDisappear {
            isOnScreen = false
            // They hold this page.
            pillPlace.onOpen = { _ in }
            pillPlace.onOpenSmall = { }
        }
        .task { await store.loadIfNeeded() }
    }
    
    // MARK: - Private
    
    private func appearance(isGone: Bool, isFromSmall: Bool) -> Animation {
        if isGone {
            .easeOut(duration: WitlyTokens.Pill.goes)
        } else if isFromSmall {
            .easeOut(duration: WitlyTokens.Pill.comes)
        } else if pillPlace.isFull {
            .easeOut(duration: WitlyTokens.Pill.Reduced.appears * WitlyPillTravel.slowness)
        } else {
            .easeOut(duration: reduceMotion ? 0.12 : 0.18)
        }
    }
    
    /// The small sign takes over, on every page.
    private func putAway() {
        // The pill that goes keeps what it had.
        lift = 0
        pillPlace.isSmallComing = true
        assistant.making.putAway()
    }
    
    /// What the pill opens, and with several "Your creations".
    private func openSmall() {
        guard let small = isSmallOnly ? assistant.making.sign : assistant.making.small else { return }
        if case .failed(let creation) = small.sign {
            tryAgain(creation, isSmall: true)
        } else if let creation = small.opens {
            open(creation)
        } else {
            sheet = .everything
        }
    }
    
    private func open(_ creation: WitlyCreation) {
        guard let roomID = chat?.roomID, store.roomID(of: creation) == roomID else {
            // Sending from there opens that chat, for which this page may have to go.
            assistant.actions.send(.showMakePage(creation.id))
            return
        }
        sheet = .page(creation.id)
    }
    
    private func tryAgain(_ creation: WitlyCreation) {
        tryAgain(creation, isSmall: false)
    }
    
    /// - Parameter isSmall: it was tapped in the title line, where it can't be swiped away any more. So it counts as seen after its sheet.
    private func tryAgain(_ creation: WitlyCreation, isSmall: Bool) {
        guard !isPreparing else { return }
        isPreparing = true
        Task {
            // Its photos may have to be loaded first.
            let form = await assistant.making.formToTryAgain(creation, credits: assistant.credits)
            isPreparing = false
            // Not over another page.
            guard isOnScreen, sheet == nil else { return }
            if let form {
                seenID = isSmall ? creation.id : nil
                sheet = .again(form, from: creation.id)
            } else {
                open(creation)
            }
        }
    }
    
    @ViewBuilder
    private func page(of sheet: Sheet) -> some View {
        switch sheet {
        case .page(let id):
            WitlyMakePageSheet(start: .init(id: id), assistant: assistant, place: place) {
                // Not another one that was opened while this one was being stopped.
                if case .page(id) = self.sheet {
                    self.sheet = nil
                }
            }
        case .everything:
            WitlyYourCreationsScreen(assistant: assistant, roomID: nil, openedID: nil) { self.sheet = nil }
        case .again(let form, let id):
            WitlyMakeSheet(assistant: assistant, form: form) { _ in
                // The new one takes the place of the one that wasn't made.
                store.memory.putAway(id)
            }
        }
    }
}

/// How high the bars are that Element puts over the top of a chat. The pill may cover messages, but not these, as they have buttons.
nonisolated struct WitlyChatBars: Equatable {
    /// "Catching up on older messages…", which has no button. It stands above the pinned message and the shared location, and moves them down.
    var catchingUp: CGFloat = 0
    var pinned: CGFloat = 0
    var location: CGFloat = 0
    /// Requests to join, which lie over the others.
    var requests: CGFloat = 0
    
    /// Where the last one ends that the pill has to leave free. Each keeps its height here when it goes.
    func end(isCatchingUp: Bool, isPinned: Bool, isLocation: Bool, isRequests: Bool) -> CGFloat {
        let bars = (isPinned ? pinned : 0) + (isLocation ? location : 0)
        return max(bars > 0 && isCatchingUp ? catchingUp + bars : bars, isRequests ? requests : 0)
    }
}

/// The pill and the small sign never move across the page. One shrinks a little towards its own middle and fades, and the other comes the same
/// way. A pill that comes without a sign before it slides down a little. With Reduce Motion they only fade.
struct WitlyPillTransition: Transition {
    var isFromSmall = true
    /// Of what is seen, below the middle of the view with its padding.
    var middle: CGFloat = 0
    let reduceMotion: Bool
    
    func body(content: Content, phase: TransitionPhase) -> some View {
        let slides = phase == .willAppear && !isFromSmall
        let scale = phase.isIdentity || slides || reduceMotion ? 1 : WitlyTokens.Pill.small
        content
            .scaleEffect(scale)
            .offset(y: slides && !reduceMotion ? -6 : middle * (1 - scale))
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

extension View {
    func witlyMeasuresBar(_ height: Binding<CGFloat>) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height.wrappedValue = $0 }
    }
    
    /// What floats at the top of a chat, over its messages: the pill, and below it the way back to an answer of Ask Witly.
    /// - Parameter height: what stands there already and has buttons, such as the pinned message. The pill is below it.
    func witlyTopOfChat(_ viewModel: WitlyRoomSuggestionsViewModel, below height: CGFloat) -> some View {
        overlay(alignment: .top) {
            VStack(spacing: 0) {
                if WitlyRedesign.showsCreations {
                    WitlyMakingPillContainer(assistant: viewModel.assistant, pillPlace: viewModel.pillPlace,
                                             chat: .init(roomID: viewModel.roomID, name: viewModel.room.name),
                                             paddingTop: height + WitlyMakingPillContainer.paddingVertical) {
                        viewModel.isCreationPresented = $0
                    }
                    // So that a high card doesn't come up to it.
                    .witlyRowAboveCard(.making, viewModel.ideaCard)
                }
                WitlyBackToAnswerContainer(viewModel: viewModel)
            }
        }
    }
}
