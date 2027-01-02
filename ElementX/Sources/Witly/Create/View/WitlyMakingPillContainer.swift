//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The place of the pill under the title of Chats, a chat, You and Ask Witly, with the space around it. Nothing while there is
/// nothing to say. It owns the sheets that open from there.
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
    
    /// An iPhone SE, or one on its side.
    private static var isShort: Bool {
        UIScreen.main.bounds.height <= 620
    }
    
    static var height: CGFloat {
        WitlyMakingPill.height + 2 * paddingVertical
    }
    
    static let paddingHorizontal: CGFloat = 12
    
    private static var paddingVertical: CGFloat {
        isShort ? 3 : 6
    }
    
    let assistant: WitlyAssistant
    /// The chat it stands in. What was made for this one opens right here, where it can be sent.
    var chat: WitlyAssistant.Destination?
    /// On that of the chat itself, and not of a page about it.
    var isOnWallpaper = false
    /// Whether it may take the room it needs. Nil if it always can. The list of Chats gives and takes it when nothing moves under a finger.
    var hasRoom: Bool?
    /// One of its sheets came or went.
    var onPresented: (Bool) -> Void = { _ in }
    
    @State private var sheet: Sheet?
    @State private var isOnScreen = false
    @State private var isPreparing = false
    @State private var travelPlace = WitlyPillPlace()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private var store: WitlyCreationStore {
        assistant.creations
    }
    
    private var place: WitlyAssistant.Destination {
        chat ?? .init()
    }
    
    var body: some View {
        let content = hasRoom == false ? nil : travelPlace.shown(of: assistant.making.content)
        // Always there, so that a sheet stays when the pill goes.
        VStack(spacing: 0) {
            if let content {
                WitlyMakingPill(content: content, status: assistant.making, store: store, isFull: travelPlace.isFull,
                                canPutAway: travelPlace.canPutAway, onOpen: open, onOpenAll: { sheet = .everything }, onTryAgain: tryAgain)
                    .padding(.vertical, Self.paddingVertical)
                    .padding(.horizontal, Self.paddingHorizontal)
                    // It has its room already, so that nothing moves once it is here.
                    .opacity(travelPlace.isHidden ? 0 : 1)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(y: -6).combined(with: .opacity),
                                                                      removal: .offset(y: -18).combined(with: .opacity)))
            }
        }
        .frame(maxWidth: .infinity, minHeight: hasRoom == true ? Self.height : nil)
        .animation(roomAnimation, value: content == nil)
        .background { WitlyPillMark { travelPlace.view = $0 }.allowsHitTesting(false) }
        .onChange(of: hasRoom != false, initial: true) { _, canShow in travelPlace.canShow = canShow }
        .onChange(of: chat?.roomID, initial: true) { _, roomID in travelPlace.roomID = roomID }
        .sheet(item: $sheet) { page(of: $0) }
        .onChange(of: sheet == nil) { _, isGone in onPresented(!isGone) }
        .onReceive(assistant.actions) { _ in sheet = nil }
        .onAppear {
            isOnScreen = true
            travelPlace.paddingTop = Self.paddingVertical
            travelPlace.onOpen = open
            assistant.making.travel.add(travelPlace)
        }
        .onDisappear { isOnScreen = false }
        .task { await store.loadIfNeeded() }
        .modifier(WitlyPillWallpaper(isInChat: isOnWallpaper, hasShadow: travelPlace.isFull))
    }
    
    // MARK: - Private
    
    private var roomAnimation: Animation {
        if travelPlace.isHidden {
            .easeInOut(duration: WitlyTokens.Pill.roomComes * WitlyPillTravel.slowness)
        } else if travelPlace.isFull {
            .easeOut(duration: WitlyTokens.Pill.Reduced.appears * WitlyPillTravel.slowness)
        } else {
            .easeOut(duration: reduceMotion ? 0.12 : 0.18)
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
        guard !isPreparing else { return }
        isPreparing = true
        Task {
            // Its photos may have to be loaded first.
            let form = await assistant.making.formToTryAgain(creation, credits: assistant.credits)
            isPreparing = false
            // Not over another page.
            guard isOnScreen, sheet == nil else { return }
            if let form {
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

/// The wallpaper of a chat behind the pill, cut off where the room for the pill ends.
private struct WitlyPillWallpaper: ViewModifier {
    let isInChat: Bool
    /// The pill has just come, and its shadow is larger than that room.
    let hasShadow: Bool
    
    func body(content: Content) -> some View {
        if isInChat {
            content
                .background(alignment: .bottom) {
                    // Its drawings go on in the list below.
                    WitlyChatWallpaper().frame(height: WitlyWallpaper.tileSize.height)
                }
                .clipShape(WitlyPillClip(below: hasShadow ? 30 : 0))
        } else {
            content
        }
    }
}

private nonisolated struct WitlyPillClip: Shape {
    /// How much shows below the room.
    var below: CGFloat
    
    var animatableData: CGFloat {
        get { below }
        set { below = newValue }
    }
    
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + below))
    }
}

extension View {
    /// What stands at the top of a chat, over its messages: the way back to an answer of Ask Witly, and above that the pill, which has
    /// a place of its own.
    func witlyTopOfChat(_ viewModel: WitlyRoomSuggestionsViewModel) -> some View {
        overlay(alignment: .top) { WitlyBackToAnswerContainer(viewModel: viewModel) }
            .safeAreaInset(edge: .top, spacing: 0) {
                if WitlyRedesign.showsCreations {
                    WitlyMakingPillContainer(assistant: viewModel.assistant, chat: .init(roomID: viewModel.roomID, name: viewModel.room.name),
                                             isOnWallpaper: true) {
                        viewModel.isCreationPresented = $0
                    }
                    .witlyRowAboveCard(.making, viewModel.ideaCard)
                }
            }
    }
}
