//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// Of the chat whose messages can be answered with a GIF or meme. Nil everywhere else, such as in threads.
    @Entry var witlyHeldMessageChat: WitlyRoomSuggestionsViewModel?
}

extension View {
    /// Shows a held message over the chat. Where that has no room, `WitlyHeldMessageRoute.sheet(in:)` has it.
    /// - Parameter actions: what Element offers for a message.
    func witlyHeldMessage(in context: TimelineViewModel.Context, actions: @escaping (EventBasedTimelineItemProtocol) -> TimelineItemMenuActions?) -> some View {
        modifier(WitlyHeldMessagePresenter(context: context, actions: actions))
    }
    
    /// Says where the bubble is, for when it is held.
    @ViewBuilder
    func witlyHeldMessagePlace(_ item: EventBasedTimelineItemProtocol, in context: TimelineViewModel.Context) -> some View {
        if WitlyRedesign.showsHeldMessage, let places = context.viewState.witlyMessageChat?.places {
            background {
                WitlyMenuPlace(id: item.id.uniqueID, places: places)
                    .accessibilityHidden(true)
            }
        } else {
            self
        }
    }
}

/// Which of the two menus a held message gets. That is decided once, when it is held: the text size and what is known of the people in the chat
/// can change while a menu is open.
enum WitlyHeldMessageRoute {
    /// The message for the menu over the chat, as `TimelineItemActionMenuInfo.witlyHeld`. Nil where the one at the bottom opens.
    static func held(_ item: EventBasedTimelineItemProtocol, in state: TimelineViewState) -> WitlyHeldMessage? {
        guard let chat = state.witlyMessageChat, let held = chat.held(item.id) else { return nil }
        let isLargestText = chat.places.window(of: item.id.uniqueID)?.traitCollection.preferredContentSizeCategory.isAccessibilityCategory == true
        return opensOverChat(held, for: item, isLargestText: isLargestText, in: state) ? held : nil
    }
    
    /// Not with the largest text, nor on an iPhone on its side.
    static func opensOverChat(_ held: WitlyHeldMessage, for item: EventBasedTimelineItemProtocol, isLargestText: Bool, in state: TimelineViewState) -> Bool {
        // Only the menu at the bottom says what is wrong with its encryption. No message from another app has that.
        let authenticity = item.witlyVisibleEncryptionAuthenticity(ownUserID: state.ownUserID,
                                                                   isBridgedRoom: WitlyBridgeIdentity.isBridgedRoom(memberIDs: state.members.keys))
        return authenticity == nil && held.place(cardHeight: .greatestFiniteMagnitude, hasReactions: true, isOutgoing: item.isOutgoing,
                                                 isRightToLeft: false, isLargestText: isLargestText) != nil
    }
    
    /// The menu at the bottom.
    static func sheet(in context: TimelineViewModel.Context) -> Binding<TimelineItemActionMenuInfo?> {
        .init {
            context.actionMenuInfo.flatMap { $0.witlyHeld == nil ? $0 : nil }
        } set: { info in
            if let shown = context.actionMenuInfo, shown.witlyHeld == nil {
                context.actionMenuInfo = info
            }
        }
    }
}

private struct WitlyHeldMessagePresenter: ViewModifier {
    @ObservedObject var context: TimelineViewModel.Context
    let actions: (EventBasedTimelineItemProtocol) -> TimelineItemMenuActions?
    
    @Environment(\.witlyHeldMessageChat) private var chat
    @State private var shown: TimelineItemActionMenuInfo?
    @State private var finger = WitlyFinger()
    @State private var slide = WitlyMenuSlide()
    @State private var chosen: (choice: WitlyHeldMessageChoice, item: EventBasedTimelineItemProtocol)?
    
    func body(content: Content) -> some View {
        content
            .background {
                if WitlyRedesign.showsHeldMessage {
                    WitlyFingerMoveWatch(finger: finger)
                }
            }
            .onChange(of: context.actionMenuInfo?.id) {
                if let info = context.actionMenuInfo, info.witlyHeld != nil {
                    show(info)
                }
            }
            .fullScreenCover(item: $shown, onDismiss: actOnChosen) { info in
                if let held = info.witlyHeld, let actions = actions(info.item) {
                    WitlyHeldMessageLayer(item: info.item, actions: actions, held: held, hasPopular: chat?.canOpenPopular(replyingTo: info.item) == true,
                                          slide: slide) { choice in
                        // Only the first: the menu can still be tapped while it goes.
                        guard chosen == nil, shown != nil else { return }
                        if case .reaction = choice {
                            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                        }
                        chosen = (choice, info.item)
                        show(nil)
                    } onClose: {
                        show(nil)
                    }
                    .environmentObject(context)
                } else {
                    // Nothing can be done with the message any more.
                    Color.clear.onAppear { show(nil) }
                }
            }
    }
    
    /// It comes and goes in place, not from below.
    private func show(_ info: TimelineItemActionMenuInfo?) {
        let info = info.flatMap { actions($0.item) == nil ? nil : $0 }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { shown = info }
        if info == nil {
            context.actionMenuInfo = nil
        } else {
            // A choice that iOS never said was due would keep this menu from taking any.
            chosen = nil
            // The finger that holds the message goes on to the card.
            if finger.holds() {
                finger.follow(slide)
            }
        }
    }
    
    /// Once the layer is gone, as what opens next may be a page.
    private func actOnChosen() {
        guard let chosen else { return }
        self.chosen = nil
        let id = chosen.item.id
        switch chosen.choice {
        case .action(let action): context.send(viewAction: WitlyMessageMenu.viewAction(for: action, on: chosen.item))
        case .reaction(let key): context.send(viewAction: .toggleReaction(key: key, itemID: id))
        case .moreReactions: context.send(viewAction: .displayExpressionPicker(itemID: id))
        case .sendInfo: context.send(viewAction: .itemSendInfoTapped(itemID: id))
        case .tryAgain: context.viewState.witlyMessageChat?.retry(id)?()
        case .popular: chat?.openPopular(replyingTo: chosen.item)
        }
    }
}
