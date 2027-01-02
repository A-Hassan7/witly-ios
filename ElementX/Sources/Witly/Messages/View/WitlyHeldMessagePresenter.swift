//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// Shows a held message over the chat. Where that has no room, `WitlyHeldMessageRoute.sheet(in:at:)` has it.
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

/// Which of the two menus a held message gets.
enum WitlyHeldMessageRoute {
    /// The menu at the bottom: for the largest text, an iPhone on its side, and a message that isn't on the screen.
    static func sheet(in context: TimelineViewModel.Context, at textSize: DynamicTypeSize) -> Binding<TimelineItemActionMenuInfo?> {
        .init {
            context.actionMenuInfo.flatMap { opensOverChat($0, in: context, at: textSize) ? nil : $0 }
        } set: { info in
            if let shown = context.actionMenuInfo, !opensOverChat(shown, in: context, at: textSize) {
                context.actionMenuInfo = info
            }
        }
    }
    
    static func opensOverChat(_ info: TimelineItemActionMenuInfo, in context: TimelineViewModel.Context, at textSize: DynamicTypeSize) -> Bool {
        guard let held = info.witlyHeld else { return false }
        // Only the menu at the bottom says what is wrong with its encryption. No message from another app has that.
        let authenticity = info.item.witlyVisibleEncryptionAuthenticity(ownUserID: context.viewState.ownUserID,
                                                                        isBridgedRoom: WitlyBridgeIdentity.isBridgedRoom(memberIDs: context.viewState.members.keys))
        return authenticity == nil && held.place(cardHeight: .greatestFiniteMagnitude, hasReactions: true, isOutgoing: info.item.isOutgoing,
                                                 isRightToLeft: false, isLargestText: textSize.isAccessibilitySize) != nil
    }
}

private struct WitlyHeldMessagePresenter: ViewModifier {
    @ObservedObject var context: TimelineViewModel.Context
    let actions: (EventBasedTimelineItemProtocol) -> TimelineItemMenuActions?
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
                if let info = context.actionMenuInfo, WitlyHeldMessageRoute.opensOverChat(info, in: context, at: dynamicTypeSize) {
                    show(info)
                }
            }
            .fullScreenCover(item: $shown, onDismiss: actOnChosen) { info in
                if let held = info.witlyHeld, let actions = actions(info.item) {
                    WitlyHeldMessageLayer(item: info.item, actions: actions, held: held, slide: slide) { choice in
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
        } else if finger.holds() {
            // The finger that holds the message goes on to the card.
            finger.follow(slide)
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
        // The one place to open the card with GIFs and memes for this message. `WitlyRedesign.repliesWithPopular` shows its tile.
        case .popular: break
        }
    }
}
