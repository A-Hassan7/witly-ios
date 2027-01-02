//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Where the menu of a held message puts Element's actions. Every one that Element offers is there once, as it is, except
/// editing and deleting when the app doesn't allow it any more.
struct WitlyMessageMenuPlan: Equatable {
    enum Button: Hashable {
        case action(TimelineItemMenuAction)
        /// Sends again what wasn't sent, which isn't one of them.
        case tryAgain
        /// "GIFs & memes", which isn't one of Element's actions.
        case popular
    }
    
    /// The buttons beside each other.
    let quick: [TimelineItemMenuAction]
    /// Below them. What deletes is the last.
    let rows: [TimelineItemMenuAction]
    /// Whether an edit is missing because the app doesn't allow it any more.
    let isEditOver: Bool
    
    /// - Parameters:
    ///   - actions: what Element offers.
    ///   - hasFailedToSend: whether the message wasn't sent. It has rows alone.
    ///   - canEdit: whether the app still allows an edit.
    ///   - canDelete: whether the app still deletes it for everyone.
    init(actions: TimelineItemMenuActions, hasFailedToSend: Bool, canEdit: Bool, canDelete: Bool) {
        let all = actions.actions + actions.secondaryActions
        let offered = all
            .filter { canEdit || !$0.witlyIsEdit }
            .filter { canDelete || !$0.witlyIsDelete }
            .sorted { $0.witlyPlace < $1.witlyPlace }
        isEditOver = !canEdit && all.contains(where: \.witlyIsEdit)
        quick = hasFailedToSend ? [] : offered.filter(\.witlyIsQuick)
        // Without the buttons "Copy" comes first.
        rows = hasFailedToSend ? offered.filter { $0 == .copy } + offered.filter { $0 != .copy } : offered.filter { !$0.witlyIsQuick }
    }
    
    /// The buttons and the rows together, for a card that has only rows: Save stands between Reply and Forward, where words have Copy.
    var inOrder: [TimelineItemMenuAction] {
        quick.isEmpty ? rows : (quick + rows).sorted { $0.witlyPlace < $1.witlyPlace }
    }
    
    /// With the largest text everything is a button, below each other: first what Witly does with the message, as on the card over the chat.
    func largestTextButtons(hasPopular: Bool, canTryAgain: Bool = false) -> [Button] {
        let isWitlys: (TimelineItemMenuAction) -> Bool = { $0 == .suggestReply || $0 == .makeSomething }
        return inOrder.filter(isWitlys).map(Button.action) + (hasPopular ? [.popular] : []) + (canTryAgain ? [.tryAgain] : [])
            + inOrder.filter { !isWitlys($0) }.map(Button.action)
    }
    
    /// The rows above and below "GIFs & memes". It follows Suggest and Make, as on the card over the chat.
    var rowsAroundPopular: (above: [TimelineItemMenuAction], below: [TimelineItemMenuAction]) {
        let last = TimelineItemMenuAction.makeSomething.witlyPlace
        return (rows.filter { $0.witlyPlace <= last }, rows.filter { $0.witlyPlace > last })
    }
}

extension TimelineItemMenuAction {
    /// Changes what was sent, which the apps allow for a while only.
    var witlyIsEdit: Bool {
        switch self {
        case .edit, .addCaption, .editCaption, .removeCaption, .editPoll: true
        default: false
        }
    }
    
    fileprivate var witlyIsDelete: Bool {
        if case .redact = self {
            true
        } else {
            false
        }
    }
    
    fileprivate var witlyIsQuick: Bool {
        switch self {
        case .reply, .edit, .suggestReply, .copy, .forward: true
        default: false
        }
    }
    
    /// The order in the menu.
    fileprivate var witlyPlace: Int {
        switch self {
        case .reply: 0
        case .suggestReply: 1
        case .edit: 2
        // A photo has Save where words have Copy.
        case .copy, .downloadMedia: 3
        case .forward: 4
        case .viewInRoomTimeline: 5
        case .replyInThread: 6
        case .editPoll: 7
        case .endPoll: 8
        case .addCaption: 9
        case .editCaption: 10
        case .copyCaption: 11
        case .makeSomething: 12
        case .translate: 13
        case .pin: 14
        case .unpin: 15
        case .copyPermalink: 16
        case .react: 17
        case .toggleReaction: 18
        case .report: 19
        case .viewSource: 20
        // The red ones are last.
        case .removeCaption: 21
        case .redact: 22
        }
    }
}

/// How an action looks in the menu of a held message.
struct WitlyMessageMenuEntry {
    let title: String
    var note: String?
    let icon: KeyPath<CompoundIcons, Image>
    var isDanger = false
    
    init(_ action: TimelineItemMenuAction, item: EventBasedTimelineItemProtocol) {
        switch action {
        case .reply(let isThread): (title, icon) = (isThread ? L10n.actionReplyInThread : L10n.actionReply, \.reply)
        // Shown with the mascot.
        case .suggestReply: (title, icon) = (UntranslatedL10n.screenWitlyMessageSuggest, \.reply)
        case .edit: (title, icon) = (L10n.actionEdit, \.edit)
        case .copy: (title, icon) = (L10n.actionCopy, \.copy)
        case .forward: (title, icon) = (L10n.actionForward, \.forward)
        case .viewInRoomTimeline: (title, icon) = (L10n.actionViewInTimeline, \.visibilityOn)
        case .replyInThread: (title, icon) = (L10n.actionReplyInThread, \.threads)
        case .editPoll: (title, icon) = (L10n.actionEditPoll, \.edit)
        case .endPoll: (title, icon) = (L10n.actionEndPoll, \.pollsEnd)
        case .addCaption: (title, icon) = (L10n.actionAddCaption, \.edit)
        case .editCaption: (title, icon) = (L10n.actionEditCaption, \.edit)
        case .copyCaption: (title, icon) = (L10n.actionCopyCaption, \.copy)
        case .removeCaption:
            (title, icon) = (L10n.actionRemoveCaption, \.close)
            isDanger = true
        case .makeSomething: (title, icon) = (UntranslatedL10n.screenWitlyCreateMakeSomething, \.image)
        case .translate: (title, icon) = (L10n.actionTranslate, \.translate)
        case .downloadMedia: (title, icon) = (L10n.actionSave, \.downloadIos)
        case .pin:
            (title, icon) = (L10n.actionPin, \.pin)
            note = UntranslatedL10n.screenWitlyMessagePinNote
        case .unpin:
            (title, icon) = (L10n.actionUnpin, \.unpin)
            note = UntranslatedL10n.screenWitlyMessagePinNote
        case .copyPermalink:
            (title, icon) = (UntranslatedL10n.screenWitlyMessageLink, \.link)
            note = UntranslatedL10n.screenWitlyMessageLinkNote
        case .react, .toggleReaction: (title, icon) = (L10n.actionReact, \.reactionAdd)
        case .report:
            (title, icon) = (UntranslatedL10n.screenWitlyMessageReport, \.chatProblem)
            note = UntranslatedL10n.screenWitlyChatInfoReportNote
        case .redact(let isMedia):
            title = if isMedia {
                L10n.actionDeleteFile
            } else if !item.isRemoteMessage {
                // It never left the phone.
                L10n.actionRemove
            } else {
                item.isOutgoing ? UntranslatedL10n.screenWitlyMessageDelete : L10n.actionRemoveMessage
            }
            icon = \.delete
            isDanger = true
        case .viewSource: (title, icon) = (L10n.actionViewSource, \.code)
        }
    }
}
