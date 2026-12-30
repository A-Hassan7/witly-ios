//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Where the menu of a held message puts Element's actions. Every one that Element offers is there once, as it is, except
/// editing when the app doesn't allow it any more, and "View source" of a message that wasn't sent.
struct WitlyMessageMenuPlan: Equatable {
    /// The buttons beside each other.
    let quick: [TimelineItemMenuAction]
    /// Below them.
    let rows: [TimelineItemMenuAction]
    
    /// - Parameters:
    ///   - actions: what Element offers.
    ///   - hasFailedToSend: whether the message wasn't sent. It has rows alone.
    ///   - canEdit: whether the app still allows an edit.
    init(actions: TimelineItemMenuActions, hasFailedToSend: Bool, canEdit: Bool) {
        let offered = (actions.actions + actions.secondaryActions)
            .filter { (canEdit || !$0.witlyIsEdit) && !(hasFailedToSend && $0 == .viewSource) }
            .sorted { $0.witlyPlace < $1.witlyPlace }
        quick = hasFailedToSend ? [] : offered.filter(\.witlyIsQuick)
        // Without the buttons "Copy" comes first.
        rows = hasFailedToSend ? offered.filter { $0 == .copy } + offered.filter { $0 != .copy } : offered.filter { !$0.witlyIsQuick }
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
        case .copy: 3
        case .forward: 4
        case .viewInRoomTimeline: 5
        case .replyInThread: 6
        case .editPoll: 7
        case .endPoll: 8
        case .addCaption: 9
        case .editCaption: 10
        case .copyCaption: 11
        case .removeCaption: 12
        case .makeSomething: 13
        case .translate: 14
        case .downloadMedia: 15
        case .pin: 16
        case .unpin: 17
        case .copyPermalink: 18
        case .react: 19
        case .toggleReaction: 20
        case .report: 21
        case .redact: 22
        case .viewSource: 23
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
        case .downloadMedia: (title, icon) = (L10n.actionDownload, \.downloadIos)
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
