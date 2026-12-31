//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

@MainActor
struct WitlyUndeliveredTests {
    private let me = WitlyMadeUp.me
    private let bot = WitlyMadeUp.whatsAppBot
    
    @Test("A message that didn't go out says so in the place of its time, and the notice has no row")
    func message() throws {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("booked", id: "$mine", from: me), failed(["what": "message", "reason": "too_large"], about: "$mine")])
        let row = try #require(rows.first as? TextRoomTimelineItem)
        #expect(rows.count == 1)
        #expect(row.localizedSendInfo == "Not sent")
        #expect(row.properties.witlyUndelivered?.explanation == "It’s too big for WhatsApp.")
        #expect(row.isEditable)
        #expect(!row.witlyCanBeEdited, "The other app doesn't have it")
    }
    
    @Test("What may have gone out says that it might not have")
    func uncertain() {
        #expect(mark(["what": "message", "certain": false])?.title == "Might not have sent")
        #expect(mark(["what": "edit", "certain": false])?.title == "Edit might not have sent")
    }
    
    @Test("A missing or unknown word for what failed is a message", arguments: [nil, "message", "something_new"])
    func unknownWhat(what: String?) {
        var field = [String: Any]()
        field["what"] = what
        #expect(mark(field)?.what == .message)
    }
    
    @Test("A tap gives the reason", arguments: [
        ("too_large", "It’s too big for WhatsApp."),
        ("unsupported", "WhatsApp can’t take this kind of message."),
        ("not_allowed", "WhatsApp didn’t allow it."),
        ("not_logged_in", "Connect WhatsApp again, then try again."),
        ("no_keys", "Something went wrong."),
        ("timeout", "Something went wrong."),
        ("failed", "Something went wrong."),
        ("something_new", "Something went wrong.")
    ])
    func reason(reason: String, text: String) {
        #expect(mark(["reason": reason])?.explanation == text)
    }
    
    @Test("A failed edit stands on the message that was edited, with what the other app shows")
    func edit() throws {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("the new text", id: "$mine", from: me),
                                         failed(["what": "edit", "reason": "not_allowed", "target": "$mine"], about: "$edit")])
        let row = try #require(rows.first as? TextRoomTimelineItem)
        #expect(row.body == "the new text")
        #expect(row.localizedSendInfo == "Edit not sent")
        #expect(row.properties.witlyUndelivered?.explanation == "WhatsApp didn’t allow it.\nWhatsApp still shows the old text.")
        #expect(row.witlyCanBeEdited)
        #expect(mark(["what": "edit", "certain": false])?.explanation == "Something went wrong.\nWhatsApp may still show the old text.")
    }
    
    @Test("A failed deletion stands on the deleted message, which keeps its time")
    func deletion() throws {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.deletedMessage(id: "$mine", from: me),
                                         failed(["what": "deletion", "target": "$mine"], about: "$deletion")])
        let row = try #require(rows.first as? RedactedRoomTimelineItem)
        #expect(row.properties.witlyUndelivered?.title == "Not deleted in WhatsApp")
        #expect(row.properties.witlyUndelivered?.explanation == "Others may still see it.")
        #expect(row.localizedSendInfo == row.timestamp.formattedTime())
    }
    
    @Test("A message that was deleted since isn't not sent any more")
    func deletedSince() throws {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.deletedMessage(id: "$mine", from: me), failed(["what": "message"], about: "$mine")])
        #expect(try #require(rows.first as? RedactedRoomTimelineItem).properties.witlyUndelivered == nil)
    }
    
    @Test("The later of two notices counts, and one that was taken back leaves nothing")
    func laterNotice() {
        let mine = WitlyMadeUp.text("booked", id: "$mine", from: me)
        let first = failed(["reason": "timeout", "certain": false], about: "$mine")
        let second = failed(["reason": "too_large"], about: "$mine", id: "$second")
        #expect(WitlyUndeliveredNotices(in: [mine, first, second], ownUserID: me.id).marks["$mine"]?.reason == "too_large")
        
        let rows = WitlyMadeUp.rows(of: [mine, WitlyMadeUp.deletedMessage(id: "$notice", from: bot)])
        #expect(rows.count == 1, "The bridge took back its notice, which isn't a removed message")
        #expect((rows.first as? TextRoomTimelineItem)?.properties.witlyUndelivered == nil)
    }
    
    @Test("Nobody but the user's own bridge can say it")
    func stranger() {
        for sender in [WitlyMadeUp.priyaOnWhatsApp, .init(name: "Bot", id: "@whatsappbot:elsewhere.com")] {
            let notice = WitlyMadeUp.notice("not_delivered", id: "$notice", from: sender, field: ["what": "message"], about: "$mine")
            #expect(WitlyUndeliveredNotices(in: [notice], ownUserID: me.id).marks.isEmpty)
        }
    }
    
    @Test("A message of somebody else's is never marked")
    func theirMessage() throws {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("hi", id: "$theirs", from: WitlyMadeUp.priyaOnWhatsApp), failed(["what": "message"], about: "$theirs")])
        #expect(try #require(rows.first as? TextRoomTimelineItem).properties.witlyUndelivered == nil)
    }
    
    @Test("A tap on the mark shows the reason, with nothing but OK")
    func tap() throws {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("booked", id: "$mine", from: me), failed(["reason": "not_allowed"], about: "$mine")])
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: me.id))))
        let viewModel = TimelineViewModel(roomProxy: JoinedRoomProxyMock(.init()),
                                          timelineController: TimelineControllerMock(.init(timelineItems: rows)),
                                          userSession: userSession,
                                          mediaPlayerProvider: MediaPlayerProviderMock(),
                                          userIndicatorController: UserIndicatorControllerMock(),
                                          appMediator: AppMediatorMock(.init()),
                                          analyticsService: AnalyticsServiceMock(.init()),
                                          emojiProvider: EmojiProvider(userSettings: .mock()),
                                          linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                          timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        let itemID = try #require(rows.first).id
        viewModel.process(viewAction: .itemSendInfoTapped(itemID: itemID))
        #expect(viewModel.state.bindings.alertInfo?.title == "Not sent")
        #expect(viewModel.state.bindings.alertInfo?.message == "WhatsApp didn’t allow it.")
        #expect(viewModel.state.bindings.alertInfo?.verticalButtons == nil)
    }
    
    // MARK: - Reactions
    
    @Test("A reaction that didn't go out is taken back once, however often the chat updates")
    func reaction() async {
        let id = "$\(UUID().uuidString)"
        let notices = WitlyUndeliveredNotices(in: [failed(["what": "reaction", "target": "$theirs"], about: id)], ownUserID: me.id)
        #expect(notices.reactions == [id])
        #expect(notices.marks.isEmpty)
        
        var removed = [String]()
        let reactions = WitlyUndeliveredReactions { _ in true } remove: { removed.append($0)
            return true
        }
        #expect(await reactions.takeBack(notices.reactions))
        #expect(await !reactions.takeBack(notices.reactions))
        #expect(removed == [id])
    }
    
    @Test("A reaction that was removed before isn't mentioned again")
    func removedReaction() async {
        let reactions = WitlyUndeliveredReactions { _ in false } remove: { _ in
            Issue.record("There is nothing to remove")
            return true
        }
        #expect(await !reactions.takeBack(["$\(UUID().uuidString)"]))
    }
    
    @Test("A removed reaction that is still in the other app shows nothing yet")
    func reactionRemoval() {
        let notices = WitlyUndeliveredNotices(in: [failed(["what": "reaction_removal", "target": "$reaction"], about: "$removal")], ownUserID: me.id)
        #expect(notices.marks.isEmpty)
        #expect(notices.reactions.isEmpty)
    }
    
    // MARK: - Helpers
    
    private func failed(_ field: [String: Any], about failedID: String, id: String = "$notice") -> TimelineItemProxy {
        WitlyMadeUp.notice("not_delivered", id: id, from: bot, field: field, about: failedID)
    }
    
    private func mark(_ field: [String: Any]) -> WitlyUndelivered? {
        let field = field.merging(["target": "$mine"]) { old, _ in old }
        return WitlyUndeliveredNotices(in: [failed(field, about: "$mine")], ownUserID: me.id).marks["$mine"]
    }
}
