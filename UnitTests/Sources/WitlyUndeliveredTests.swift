//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

@MainActor
struct WitlyUndeliveredTests {
    private let me = WitlyMadeUp.me
    private let bot = WitlyMadeUp.whatsAppBot
    private let hi = #"{"type":"m.room.message","content":{"msgtype":"m.text","body":"hi"}}"#
    private let defaults = UserDefaults(suiteName: "WitlyUndeliveredTests.\(UUID().uuidString)")
    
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
        #expect(makeMark(["what": "message", "certain": false])?.title == "Might not have sent")
        #expect(makeMark(["what": "edit", "certain": false])?.title == "Edit might not have sent")
    }
    
    @Test("A missing or unknown word for what failed is a message", arguments: [nil, "message", "something_new"])
    func unknownWhat(what: String?) {
        var field = [String: Any]()
        field["what"] = what
        #expect(makeMark(field)?.what == .message)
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
        #expect(makeMark(["reason": reason])?.explanation == text)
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
        let refused = makeMark(["what": "edit", "reason": "unsupported", "retry": true])
        #expect(refused?.explanation == "WhatsApp didn’t allow this edit.\nWhatsApp still shows the old text.", "Such as one that came too late")
        #expect(refused?.canTryAgain == false)
        #expect(makeMark(["what": "edit", "certain": false])?.explanation == "Something went wrong.\nWhatsApp may still show the old text.")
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
    
    @Test("A message that never went out and was deleted leaves nothing, and one whose edit didn't is just removed")
    func deletedSince() throws {
        let deleted = WitlyMadeUp.deletedMessage(id: "$mine", from: me)
        #expect(WitlyMadeUp.rows(of: [deleted, failed(["what": "message"], about: "$mine")]).isEmpty)
        let rows = WitlyMadeUp.rows(of: [deleted, failed(["what": "edit", "target": "$mine"], about: "$edit")])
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
        let viewModel = makeViewModel(TimelineControllerMock(.init(timelineItems: rows)))
        let itemID = try #require(rows.first).id
        viewModel.process(viewAction: .itemSendInfoTapped(itemID: itemID))
        #expect(viewModel.state.bindings.alertInfo?.title == "Not sent")
        #expect(viewModel.state.bindings.alertInfo?.message == "WhatsApp didn’t allow it.")
        #expect(viewModel.state.bindings.alertInfo?.verticalButtons == nil)
    }
    
    // MARK: - A quoted album
    
    @Test("A tap on a quoted album goes to its first photo, and does nothing if that isn't here")
    func quotedAlbum() async throws {
        let priya = WitlyMadeUp.priyaOnWhatsApp
        let sentAt = Date(timeIntervalSince1970: 1_700_000_000)
        let album = TimelineEventSDKMock()
        album.senderIdReturnValue = priya.id
        album.timestampReturnValue = 1_700_000_000_000
        album.contentReturnValue = .messageLike(content: .roomMessage(messageType: .notice(content: .init(body: "Sent an album with 2 images:", formatted: nil)), inReplyToEventId: nil))
        let roomProxy = JoinedRoomProxyMock(.init(ownUserID: me.id))
        roomProxy.loadOrFetchEventDetailsForReturnValue = .success(album)
        
        let quote = TextRoomTimelineItem(id: .event(uniqueID: .init("quote"), eventOrTransactionID: .eventID("$quote")), timestamp: sentAt.addingTimeInterval(60),
                                         isOutgoing: true, isEditable: true, canBeRepliedTo: true, sender: .init(id: me.id), content: .init(body: "lovely"),
                                         properties: .init(replyDetails: .loaded(sender: .init(id: priya.id), eventID: "$album", eventContent: .message(.text(.init(body: "Album"))))))
        let source = try MediaSourceProxy(url: .mockMXCImage, mimeType: "image/jpeg")
        let photo = ImageRoomTimelineItem(id: .event(uniqueID: .init("photo"), eventOrTransactionID: .eventID("$photo")), timestamp: sentAt.addingTimeInterval(1),
                                          isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: priya.id),
                                          content: .init(filename: "photo.jpg", source: source, imageInfo: .mockImage(withThumbnail: false)))
        
        let viewModel = makeViewModel(TimelineControllerMock(.init(timelineItems: [photo, quote])), roomProxy: roomProxy)
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.timelineState.focussedEvent?.eventID == "$photo" }
        viewModel.process(viewAction: .focusOnEventID("$album"))
        try await deferred.fulfill()
        
        let withoutPhoto = TimelineControllerMock(.init(timelineItems: [quote]))
        let other = makeViewModel(withoutPhoto, roomProxy: roomProxy)
        other.process(viewAction: .focusOnEventID("$album"))
        try await Task.sleep(for: .milliseconds(200))
        #expect(other.state.timelineState.focussedEvent == nil)
        #expect(!withoutPhoto.focusOnEventTimelineSizeCalled)
    }
    
    // MARK: - A bridge without kinds
    
    @Test("A message that wasn't bridged says so itself where it is known, and the bridge's sentence has no row", arguments: [
        ("⚠️ Your message was not bridged: media too large", "Not sent", "It’s too big for WhatsApp."),
        ("⚠️ Your message was not bridged: not logged in", "Not sent", "Connect WhatsApp again, then try again."),
        ("⚠️ Your message was not bridged: unsupported message type", "Not sent", "WhatsApp can’t take this kind of message."),
        ("⚠️ Your message was not bridged: server returned error 479", "Not sent", "Something went wrong."),
        ("⚠️ Your message may not have been bridged: remote echo timed out", "Might not have sent", "Something went wrong.")
    ])
    func notBridged(text: String, title: String, explanation: String) throws {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("booked", id: "$mine", from: me), WitlyMadeUp.sentence(text, id: "$notice", from: bot, about: "$mine")])
        let row = try #require(rows.first as? TextRoomTimelineItem)
        #expect(rows.count == 1)
        #expect(row.localizedSendInfo == title)
        #expect(row.properties.witlyUndelivered?.explanation == explanation)
        #expect(row.properties.witlyUndelivered?.canTryAgain == false, "The bridge doesn't say whether it makes sense")
    }
    
    @Test("Where it isn't known which one, it is one line in Witly's words", arguments: [
        ("⚠️ Your message was not bridged: server returned error 479", "Your message didn’t reach WhatsApp"),
        ("⚠️ Your message may not have been bridged: remote echo timed out", "Your message might not have reached WhatsApp"),
        ("⚠️ Your message was not bridged: the message is too old to be edited", "Edit not sent"),
        ("⚠️ Your redaction was not bridged: server returned error 479", "Not deleted in WhatsApp"),
        ("⚠️ Your redaction was not bridged: failed to remove reaction", "Reaction not removed"),
        ("⚠️ Your reaction was not bridged: server returned error 479", "Reaction not sent")
    ])
    func notBridgedElsewhere(text: String, line: String) throws {
        for about in [nil, "$older"] as [String?] {
            let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("booked", id: "$mine", from: me), WitlyMadeUp.sentence(text, id: "$notice", from: bot, about: about)])
            #expect((rows.first as? TextRoomTimelineItem)?.properties.witlyUndelivered == nil)
            #expect(try #require(rows.last as? StateRoomTimelineItem).body == line)
        }
    }
    
    @Test("An edit and a deletion are told apart from a message by what the chat shows")
    func notBridgedChanges() {
        let words = "⚠️ Your message was not bridged: server returned error 479"
        let edited = WitlyMadeUp.rows(of: [WitlyMadeUp.text("the new text", id: "$mine", from: me, editedBy: "$edit"),
                                           WitlyMadeUp.sentence(words, id: "$notice", from: bot, about: "$edit")])
        #expect(edited.count == 1)
        #expect((edited.first as? TextRoomTimelineItem)?.localizedSendInfo == "Edit not sent")
        
        let deletion = WitlyMadeUp.sentence("⚠️ Your redaction was not bridged: server returned error 479", id: "$notice", from: bot, about: "$deletion")
        let deleted = WitlyMadeUp.rows(of: [WitlyMadeUp.deletedMessage(id: "$mine", from: me, deletedBy: "$deletion"), deletion])
        #expect(deleted.count == 1)
        #expect((deleted.first as? RedactedRoomTimelineItem)?.properties.witlyUndelivered?.title == "Not deleted in WhatsApp")
        
        let neverSent = WitlyMadeUp.rows(of: [WitlyMadeUp.deletedMessage(id: "$mine", from: me, deletedBy: "$deletion"),
                                              WitlyMadeUp.sentence(words, id: "$first", from: bot, about: "$mine"), deletion])
        #expect(neverSent.isEmpty, "It never went out, so nothing is left to say")
    }
    
    @Test("A reaction that wasn't bridged isn't taken back, as old chats are full of them")
    func notBridgedReaction() {
        let events = [WitlyMadeUp.text("booked", id: "$mine", from: me),
                      WitlyMadeUp.sentence("⚠️ Your reaction was not bridged: not logged in", id: "$notice", from: bot, about: "$reaction")]
        let notices = WitlyUndeliveredNotices(in: events, ownUserID: me.id)
        #expect(notices.reactions.isEmpty)
        #expect(notices.placed.isEmpty)
    }
    
    @Test("What else the bot answers to a message doesn't mark it", arguments: [
        "Set the disappearing message timer to 7 days", "An error occurred while processing an incoming message", "Logged in as Sam"
    ])
    func otherAnswerOfBot(text: String) {
        let events = [WitlyMadeUp.text("booked", id: "$mine", from: me), WitlyMadeUp.sentence(text, id: "$notice", from: bot, about: "$mine")]
        let notices = WitlyUndeliveredNotices(in: events, ownUserID: me.id)
        #expect(notices.marks.isEmpty)
        #expect(notices.placed.isEmpty)
    }
    
    @Test("Nobody but the bridge's bot can say that a message wasn't bridged")
    func notBridgedStranger() {
        let words = "⚠️ Your message was not bridged: not logged in"
        for sender in [WitlyMadeUp.priyaOnWhatsApp, me, .init(name: "Bot", id: "@whatsappbot:elsewhere.com")] {
            let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("booked", id: "$mine", from: me), WitlyMadeUp.sentence(words, id: "$notice", from: sender, about: "$mine")])
            #expect((rows.first as? TextRoomTimelineItem)?.properties.witlyUndelivered == nil)
            #expect((rows.last as? NoticeRoomTimelineItem)?.body == words)
        }
    }
    
    // MARK: - Try again
    
    @Test("Trying again is only offered where it makes sense", arguments: [
        (["retry": true, "reason": "timeout"], true),
        (["retry": true], true),
        (["reason": "timeout"], false),
        (["retry": true, "reason": "too_large"], false),
        (["retry": true, "reason": "unsupported"], false),
        (["retry": true, "reason": "not_allowed"], false),
        (["retry": true, "reason": "not_logged_in"], true),
        (["retry": true, "what": "edit"], true),
        (["retry": true, "what": "deletion"], false)
    ] as [([String: any Sendable], Bool)])
    func canTryAgain(field: [String: any Sendable], isOffered: Bool) {
        #expect(makeMark(field)?.canTryAgain == isOffered)
    }
    
    @Test("Nothing goes out if the mark went away while the question was open", arguments: [false, true])
    func noticeTakenBack(isTakenBack: Bool) throws {
        let message = WitlyMadeUp.text("booked", id: "$mine", from: me)
        let rows = WitlyMadeUp.rows(of: [message, failed(["retry": true, "reason": "timeout"], about: "$mine")])
        let timelineController = TimelineControllerMock(.init(timelineItems: rows))
        let viewModel = makeViewModel(timelineController)
        try viewModel.process(viewAction: .itemSendInfoTapped(itemID: #require(rows.first).id))
        let tryAgain = try #require(viewModel.state.bindings.alertInfo?.verticalButtons?.first)
        if isTakenBack {
            timelineController.timelineItems = WitlyMadeUp.rows(of: [message])
        }
        tryAgain.action?()
        #expect(timelineController.debugInfoForCalled == !isTakenBack, "What goes out is read from there")
    }
    
    @Test("Before sending twice the user is told to look, but not for an edit")
    func check() {
        #expect(makeMark(["retry": true, "certain": false])?.explanation == "Something went wrong.\nCheck WhatsApp first, or it may send twice.")
        #expect(makeMark(["certain": false])?.explanation == "Something went wrong.")
        #expect(makeMark(["retry": true])?.explanation == "Something went wrong.")
        #expect(makeMark(["retry": true, "certain": false, "what": "edit"])?.explanation == "Something went wrong.\nWhatsApp may still show the old text.")
    }
    
    @Test("The same goes out again, with what it answers, and names the one that failed")
    func resentMessage() throws {
        let original = #"{"type":"m.room.message","content":{"msgtype":"m.image","url":"mxc://a/b","m.relates_to":{"m.in_reply_to":{"event_id":"$q"}}}}"#
        let mark = try #require(makeMark([:]))
        let event = try #require(WitlyResend.event(for: mark, original: original, latestEdit: nil))
        let content = try object(event.content)
        #expect(event.type == "m.room.message")
        #expect(content["url"] as? String == "mxc://a/b")
        #expect(((content["m.relates_to"] as? [String: Any])?["m.in_reply_to"] as? [String: Any])?["event_id"] as? String == "$q")
        #expect(content["com.witly.retry_of"] as? String == "$mine")
    }
    
    @Test("A message that was edited goes out with its newest words, and not as an edit")
    func resentEditedMessage() throws {
        let original = #"{"type":"m.room.message","content":{"msgtype":"m.text","body":"old","m.relates_to":{"m.in_reply_to":{"event_id":"$q"}}}}"#
        let edit = #"{"type":"m.room.message","content":{"msgtype":"m.text","body":"* new","m.new_content":{"msgtype":"m.text","body":"new"},"m.relates_to":{"rel_type":"m.replace"}}}"#
        let mark = try #require(makeMark([:]))
        let event = try #require(WitlyResend.event(for: mark, original: original, latestEdit: edit))
        let content = try object(event.content)
        #expect(content["body"] as? String == "new")
        #expect((content["m.relates_to"] as? [String: Any])?["rel_type"] == nil)
        #expect((content["m.relates_to"] as? [String: Any])?["m.in_reply_to"] != nil)
    }
    
    @Test("A failed edit goes out as an edit again")
    func resentEdit() throws {
        let original = #"{"type":"m.room.message","content":{"msgtype":"m.text","body":"old"}}"#
        let edit = #"{"type":"m.room.message","content":{"msgtype":"m.text","m.new_content":{"body":"new"},"m.relates_to":{"rel_type":"m.replace","event_id":"$mine"}}}"#
        let mark = try #require(makeMark(["what": "edit"], about: "$edit"))
        let event = try #require(WitlyResend.event(for: mark, original: original, latestEdit: edit))
        let content = try object(event.content)
        #expect((content["m.relates_to"] as? [String: Any])?["rel_type"] as? String == "m.replace")
        #expect(content["com.witly.retry_of"] as? String == "$edit")
        #expect(WitlyResend.event(for: mark, original: original, latestEdit: nil) == nil)
    }
    
    @Test("A second try names the very first event, not the one in between")
    func secondTry() throws {
        let second = #"{"type":"m.room.message","content":{"msgtype":"m.text","body":"hi","com.witly.retry_of":"$first"}}"#
        let mark = try #require(makeMark([:]))
        let message = try #require(WitlyResend.event(for: mark, original: second, latestEdit: nil))
        #expect(try object(message.content)["com.witly.retry_of"] as? String == "$first")
        
        let original = #"{"type":"m.room.message","content":{"msgtype":"m.text","body":"old"}}"#
        let secondEdit = #"{"type":"m.room.message","content":{"msgtype":"m.text","com.witly.retry_of":"$firstEdit","m.new_content":{"body":"new"}}}"#
        let editMark = try #require(makeMark(["what": "edit"], about: "$secondEdit"))
        let edit = try #require(WitlyResend.event(for: editMark, original: original, latestEdit: secondEdit))
        #expect(try object(edit.content)["com.witly.retry_of"] as? String == "$firstEdit")
    }
    
    @Test("What can't be read isn't sent", arguments: [nil, "", #"{"type":"m.room.message","content":{}}"#, #"{"type":"m.room.encrypted","content":{"algorithm":"a"}}"#])
    func unreadable(original: String?) throws {
        let mark = try #require(makeMark([:]))
        #expect(WitlyResend.event(for: mark, original: original, latestEdit: nil) == nil)
    }
    
    @Test("The failed one is deleted only once the new one is there", arguments: [
        (WitlyResender.Answer.sent, ["send", "delete $mine"], true),
        (.refused, ["send"], false),
        (.unknown, ["send"], true)
    ])
    func deletesAfterSending(answer: WitlyResender.Answer, expected: [String], isDone: Bool) async throws {
        let mark = try #require(makeMark([:]))
        var steps = [String]()
        let resender = try makeResender { steps.append("send")
            return answer
        } delete: { steps.append("delete \($0)")
            return .sent
        }
        #expect(await resender.resend(mark, original: hi, latestEdit: nil) == isDone)
        #expect(steps == expected)
    }
    
    @Test("It never goes out twice, not from another page meanwhile and not after a new start", arguments: [WitlyResender.Answer.sent, .unknown])
    func sendsOnce(answer: WitlyResender.Answer) async throws {
        let mark = try #require(makeMark([:]))
        var sent = 0
        var isDoneMeanwhile: Bool?
        let otherPage = try makeResender { sent += 1
            return answer
        }
        let page = try makeResender { sent += 1
            isDoneMeanwhile = await otherPage.resend(mark, original: hi, latestEdit: nil)
            return answer
        }
        #expect(await page.resend(mark, original: hi, latestEdit: nil))
        #expect(isDoneMeanwhile == true)
        #expect(await otherPage.resend(mark, original: hi, latestEdit: nil))
        
        let afterStart = try makeResender { sent += 1
            return answer
        }
        #expect(await afterStart.resend(mark, original: hi, latestEdit: nil))
        #expect(afterStart.sentAgain.contains("$mine"))
        #expect(sent == 1)
        
        try WitlySentAgain.forget(userID: me.id, defaults: #require(defaults))
        #expect(!afterStart.sentAgain.contains("$mine"))
    }
    
    @Test("When the connection broke off, the mark says that nobody knows, and doesn't offer to try again")
    func unansweredWords() throws {
        let message = WitlyMadeUp.text("booked", id: "$mine", from: me)
        let notSent = failed(["reason": "timeout", "retry": true], about: "$mine")
        let sent = try #require(WitlyMadeUp.rows(of: [message, notSent], unanswered: ["$mine"]).first as? TextRoomTimelineItem)
        #expect(sent.localizedSendInfo == "Might not have sent")
        #expect(sent.properties.witlyUndelivered?.explanation == "The connection dropped, so we can’t tell if it was sent.\nCheck WhatsApp before you send it again.")
        #expect(sent.properties.witlyUndelivered?.canTryAgain == false)
        #expect(sent.isCopyable)
        
        let notEdited = failed(["what": "edit", "retry": true, "target": "$mine"], about: "$edit")
        let edited = try #require(WitlyMadeUp.rows(of: [message, notEdited], unanswered: ["$edit"]).first as? TextRoomTimelineItem)
        #expect(edited.localizedSendInfo == "Edit might not have sent")
        #expect(edited.properties.witlyUndelivered?.explanation == "The connection dropped, so we can’t tell if it was changed.\nWhatsApp may still show the old text.")
        #expect(edited.properties.witlyUndelivered?.canTryAgain == false)
    }
    
    @Test("That mark goes once the new message shows, or once the bridge takes its notice back")
    func unansweredArrived() {
        let message = WitlyMadeUp.text("booked", id: "$mine", from: me)
        let arrived = WitlyMadeUp.rows(of: [message, failed([:], about: "$mine"), WitlyMadeUp.text("booked", id: "$new", from: me, retryOf: "$mine")],
                                       unanswered: ["$mine"])
        #expect(arrived.map(\.id.eventID) == ["$new"])
        #expect((arrived.first as? TextRoomTimelineItem)?.properties.witlyUndelivered == nil)
        let takenBack = WitlyMadeUp.rows(of: [message], unanswered: ["$mine"])
        #expect((takenBack.first as? TextRoomTimelineItem)?.properties.witlyUndelivered == nil)
    }
    
    @Test("Only a lost answer is kept as one, and not while it is still sending", arguments: [
        (WitlyResender.Answer.sent, "$sent", false),
        (.refused, "$refused", false),
        (.unknown, "$unknown", true)
    ])
    func keepsLostAnswer(answer: WitlyResender.Answer, failedID: String, isKept: Bool) async throws {
        let mark = WitlyUndelivered(what: .message, failedEventID: failedID, reason: nil, isCertain: true, mayRetry: true, app: "WhatsApp")
        let sentAgain = try WitlySentAgain(userID: me.id, defaults: #require(defaults))
        var isKeptMeanwhile: Bool?
        let resender = try makeResender { isKeptMeanwhile = sentAgain.unanswered.contains(failedID)
            return answer
        }
        _ = await resender.resend(mark, original: hi, latestEdit: nil)
        #expect(isKeptMeanwhile == false)
        #expect(sentAgain.unanswered == (isKept ? [failedID] : []))
        
        try WitlySentAgain.forget(userID: me.id, defaults: #require(defaults))
        #expect(sentAgain.unanswered.isEmpty)
    }
    
    @Test("What the server refused can be tried once more")
    func triesOnceMore() async throws {
        let mark = try #require(makeMark([:]))
        var answers = [WitlyResender.Answer.sent, .refused]
        let resender = try makeResender { answers.removeLast() }
        #expect(await !resender.resend(mark, original: hi, latestEdit: nil))
        #expect(await resender.resend(mark, original: hi, latestEdit: nil))
        #expect(answers.isEmpty)
    }
    
    @Test("Only a reason of the server's own counts as a refusal")
    func refusal() {
        #expect(WitlyResender.isRefusal(ClientError.MatrixApi(kind: .forbidden, code: "M_FORBIDDEN", msg: "", details: nil)))
        #expect(!WitlyResender.isRefusal(ClientError.MatrixApi(kind: .unknown, code: "M_UNKNOWN", msg: "", details: nil)))
        #expect(!WitlyResender.isRefusal(ClientError.Generic(msg: "The connection was lost", details: nil)))
    }
    
    @Test("What was sent again hides the failed one, deleted or not", arguments: [false, true])
    func replacedMessage(isDeleted: Bool) {
        let old = isDeleted ? WitlyMadeUp.deletedMessage(id: "$mine", from: me) : WitlyMadeUp.text("booked", id: "$mine", from: me)
        let rows = WitlyMadeUp.rows(of: [old, failed(["retry": true], about: "$mine"), WitlyMadeUp.text("booked", id: "$again", from: me, retryOf: "$mine")])
        #expect(rows.map(\.id.uniqueID.value) == ["$again"])
        #expect((rows.first as? TextRoomTimelineItem)?.properties.witlyUndelivered == nil)
    }
    
    @Test("Of several tries only the newest shows, with its mark if it failed too")
    func severalTries() {
        let events = [WitlyMadeUp.text("booked", id: "$1", from: me), failed(["retry": true], about: "$1", id: "$n1"),
                      WitlyMadeUp.text("booked", id: "$2", from: me, retryOf: "$1"), failed(["retry": true], about: "$2", id: "$n2")]
        let second = WitlyMadeUp.rows(of: events)
        #expect(second.map(\.id.uniqueID.value) == ["$2"])
        #expect((second.first as? TextRoomTimelineItem)?.properties.witlyUndelivered?.failedEventID == "$2")
        
        let third = WitlyMadeUp.rows(of: events + [WitlyMadeUp.text("booked", id: "$3", from: me, retryOf: "$1")])
        #expect(third.map(\.id.uniqueID.value) == ["$3"])
        #expect((third.first as? TextRoomTimelineItem)?.properties.witlyUndelivered == nil)
    }
    
    @Test("A failed edit is marked until a newer one takes its place", arguments: [("$edit", true), ("$newer", false)])
    func newerEdit(newestID: String, isMarked: Bool) {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("new", id: "$mine", from: me, editedBy: newestID),
                                         failed(["what": "edit", "target": "$mine"], about: "$edit")])
        #expect(((rows.first as? TextRoomTimelineItem)?.properties.witlyUndelivered != nil) == isMarked)
    }
    
    @Test("Nobody else can hide a message of the user's")
    func replacedByOther() {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.text("booked", id: "$mine", from: me), failed(["retry": true], about: "$mine"),
                                         WitlyMadeUp.text("hi", id: "$theirs", from: WitlyMadeUp.priyaOnWhatsApp, retryOf: "$mine")])
        #expect(rows.map(\.id.uniqueID.value) == ["$mine", "$theirs"])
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
    
    @Test("A removed reaction that is still in the other app shows on its message again")
    func reactionRemoval() throws {
        let theirs = WitlyMadeUp.text("hi", id: "$theirs", from: WitlyMadeUp.priyaOnWhatsApp)
        let rows = WitlyMadeUp.rows(of: [theirs, notRemoved("😂")])
        let row = try #require(rows.first as? TextRoomTimelineItem)
        #expect(rows.count == 1)
        #expect(row.properties.reactions.map(\.key) == ["😂"])
        #expect(row.properties.reactions.first?.isHighlighted == true)
        #expect(row.properties.witlyKeptReactions["😂"]?.title == "Reaction not removed")
        #expect(row.properties.witlyUndelivered == nil)
        
        let withoutEmoji = try #require(WitlyMadeUp.rows(of: [theirs, notRemoved(nil)]).first as? TextRoomTimelineItem)
        #expect(withoutEmoji.properties.reactions.isEmpty)
        let deleted = WitlyMadeUp.rows(of: [WitlyMadeUp.deletedMessage(id: "$theirs", from: WitlyMadeUp.priyaOnWhatsApp), notRemoved("😂")])
        #expect((deleted.first as? RedactedRoomTimelineItem)?.properties.reactions.isEmpty == true)
    }
    
    @Test("It joins the same reaction of others, and gives way to a newer one of the user's where there is only one")
    func keptReactionBesideOthers() {
        let priya = WitlyMadeUp.priyaOnWhatsApp.id
        func reaction(_ key: String, from senders: String...) -> AggregatedReaction {
            .init(accountOwnerID: me.id, key: key, senders: senders.map { .init(id: $0, timestamp: .mock) })
        }
        func added(to reactions: [AggregatedReaction], isOnlyOne: Bool) -> [String: Int] {
            let kept = WitlyKeptReaction(noticeID: "$n", noticedAt: .mock, key: "😂", messageID: "$m",
                                         mark: .init(what: .reactionRemoval, failedEventID: "$f", reason: nil, isCertain: true, mayRetry: false, app: "Slack"),
                                         isOnlyOne: isOnlyOne)
            return Dictionary(uniqueKeysWithValues: kept.added(to: reactions, ownUserID: me.id).map { ($0.key, $0.count) })
        }
        #expect(added(to: [reaction("😂", from: priya)], isOnlyOne: true) == ["😂": 2])
        #expect(added(to: [reaction("😂", from: me.id)], isOnlyOne: false) == ["😂": 1], "It is there for real")
        #expect(added(to: [reaction("😂\u{FE0F}", from: me.id)], isOnlyOne: false) == ["😂\u{FE0F}": 1])
        #expect(added(to: [reaction("😂\u{FE0F}", from: priya)], isOnlyOne: true) == ["😂\u{FE0F}": 2])
        #expect(added(to: [reaction("👍", from: me.id)], isOnlyOne: true) == ["👍": 1])
        #expect(added(to: [reaction("👍", from: me.id)], isOnlyOne: false) == ["👍": 1, "😂": 1])
    }
    
    @Test("An emoji is the same with and without the invisible sign for its form", arguments: [
        ("❤", "❤\u{FE0F}", true), ("❤\u{FE0E}", "❤\u{FE0F}", true), ("👍", "👍", true), ("👍", "👍🏽", false), ("❤", "👍", false)
    ])
    func sameEmoji(one: String, other: String, isSame: Bool) {
        #expect(WitlyKeptReaction.isSame(one, other) == isSame)
    }
    
    @Test("The words for a reaction that wasn't removed")
    func reactionRemovalWords() {
        #expect(makeKept(["certain": true])?.title == "Reaction not removed")
        #expect(makeKept(["certain": false])?.title == "Reaction might not be removed")
        #expect(makeKept(["reason": "timeout"])?.explanation == "Something went wrong.")
        #expect(makeKept(["reason": "not_logged_in"])?.explanation == "Connect WhatsApp again, then try again.")
    }
    
    @Test("Removing it once more is only offered where it makes sense")
    func canRemoveAgain() {
        #expect(makeKept(["retry": true])?.canTryAgain == true)
        #expect(makeKept([:])?.canTryAgain == false)
        #expect(makeKept(["retry": true, "reason": "not_allowed"])?.canTryAgain == false)
        #expect(makeKept(["retry": true, "target": nil])?.canTryAgain == false, "Nobody knows what to remove")
    }
    
    @Test("Trying again removes the same reaction, once, and never sends one", arguments: [
        (WitlyResender.Answer.sent, "$removal1", 1, true),
        (.unknown, "$removal2", 1, true),
        (.refused, "$removal3", 2, false)
    ])
    func removesAgain(answer: WitlyResender.Answer, failedID: String, count: Int, isDone: Bool) async throws {
        var mark = WitlyUndelivered(what: .reactionRemoval, failedEventID: failedID, reason: nil, isCertain: true, mayRetry: true, app: "Slack")
        mark.reactionID = "$reaction"
        var removed = [String]()
        var hasSent = false
        let resender = try makeResender { hasSent = true
            return .sent
        } delete: { removed.append($0)
            return answer
        }
        #expect(await resender.resend(mark, original: hi, latestEdit: nil) == isDone)
        #expect(await resender.resend(mark, original: hi, latestEdit: nil) == isDone)
        #expect(removed == Array(repeating: "$reaction", count: count))
        #expect(!hasSent)
        #expect(resender.sentAgain.answered == (answer == .sent ? [failedID] : []))
        #expect(resender.sentAgain.unanswered == (answer == .unknown ? [failedID] : []))
    }
    
    @Test("The reaction goes once the server has the second removal, and comes back if that failed too")
    func removedAgain() {
        let theirs = WitlyMadeUp.text("hi", id: "$theirs", from: WitlyMadeUp.priyaOnWhatsApp)
        let first = notRemoved("😂", ["retry": true])
        let second = notRemoved("😂", ["retry": true], about: "$removal2", id: "$notice2")
        func kept(_ events: [TimelineItemProxy], unanswered: Set<String> = [], answered: Set<String> = []) -> WitlyUndelivered? {
            (WitlyMadeUp.rows(of: events, unanswered: unanswered, answered: answered).first as? TextRoomTimelineItem)?.properties.witlyKeptReactions["😂"]
        }
        #expect(kept([theirs, first], answered: ["$removal"]) == nil)
        #expect(kept([theirs, first, second], answered: ["$removal"])?.failedEventID == "$removal2")
        #expect(kept([theirs, first, second], answered: ["$removal2"]) == nil, "The first try may have been on another phone")
        let unanswered = kept([theirs, first], unanswered: ["$removal"])
        #expect(unanswered?.title == "Reaction might not be removed")
        #expect(unanswered?.canTryAgain == false)
    }
    
    @Test("One of a workspace's own emoji is a picture")
    func ownEmoji() throws {
        let theirs = WitlyMadeUp.text("hi", id: "$theirs", from: WitlyMadeUp.priyaOnWhatsApp)
        let row = try #require(WitlyMadeUp.rows(of: [theirs, notRemoved("mxc://example.com/party")]).first as? TextRoomTimelineItem)
        #expect(row.properties.reactions.first?.imageURL?.absoluteString == "mxc://example.com/party")
    }
    
    @Test("A tap asks before it is removed once more, and nothing goes out if it went meanwhile", arguments: [false, true])
    func tapOnKeptReaction(isGone: Bool) async throws {
        let theirs = WitlyMadeUp.text("hi", id: "$theirs", from: WitlyMadeUp.priyaOnWhatsApp)
        let rows = WitlyMadeUp.rows(of: [theirs, notRemoved("😂", ["retry": true])])
        let row = try #require(rows.first as? TextRoomTimelineItem)
        let mark = try #require(row.properties.witlyKeptReactions["😂"])
        let timelineController = TimelineControllerMock(.init(timelineItems: rows))
        let viewModel = makeViewModel(timelineController)
        let deferred = deferFulfillment(viewModel.context.$viewState) { $0.bindings.alertInfo != nil }
        timelineController.callbacks.send(.witlyReactionFailed(words: mark.title, question: .witlyUndelivered(mark, itemID: row.id)))
        try await deferred.fulfill()
        #expect(viewModel.state.bindings.alertInfo?.title == "Reaction not removed")
        #expect(viewModel.state.bindings.alertInfo?.witlyIsCard == true)
        let tryAgain = try #require(viewModel.state.bindings.alertInfo?.verticalButtons?.first)
        if isGone {
            timelineController.timelineItems = WitlyMadeUp.rows(of: [theirs])
        }
        tryAgain.action?()
        #expect(timelineController.debugInfoForCalled == !isGone)
    }
    
    // MARK: - Helpers
    
    /// Each is a page of its own, on the same phone.
    private func makeResender(send: @escaping () async -> WitlyResender.Answer, delete: @escaping (String) async -> WitlyResender.Answer = { _ in .sent }) throws -> WitlyResender {
        try .init(sentAgain: .init(userID: me.id, defaults: #require(defaults)), send: { _ in await send() }, delete: delete)
    }
    
    private func makeViewModel(_ timelineController: TimelineControllerMock, roomProxy: JoinedRoomProxyMock = .init(.init())) -> TimelineViewModel {
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: me.id))))
        return TimelineViewModel(roomProxy: roomProxy,
                                 timelineController: timelineController,
                                 userSession: userSession,
                                 mediaPlayerProvider: MediaPlayerProviderMock(),
                                 userIndicatorController: UserIndicatorControllerMock(),
                                 appMediator: AppMediatorMock(.init()),
                                 analyticsService: AnalyticsServiceMock(.init()),
                                 emojiProvider: EmojiProvider(userSettings: .mock()),
                                 linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                 timelineControllerFactory: TimelineControllerFactoryMock(.init()))
    }
    
    /// On the message `$theirs`.
    private func notRemoved(_ emoji: String?, _ more: [String: Any?] = [:], about failedID: String = "$removal", id: String = "$notice") -> TimelineItemProxy {
        let field: [String: Any?] = ["what": "reaction_removal", "target": "$reaction", "message": "$theirs", "reaction": emoji]
        return failed(field.merging(more) { $1 }.compactMapValues { $0 }, about: failedID, id: id)
    }
    
    private func makeKept(_ field: [String: Any?]) -> WitlyUndelivered? {
        WitlyUndeliveredNotices(in: [notRemoved("😂", field)], ownUserID: me.id).keptReactions.first?.mark
    }
    
    private func failed(_ field: [String: Any], about failedID: String, id: String = "$notice") -> TimelineItemProxy {
        WitlyMadeUp.notice("not_delivered", id: id, from: bot, field: field, about: failedID)
    }
    
    /// On the message `$mine`.
    private func makeMark(_ field: [String: Any], about failedID: String = "$mine") -> WitlyUndelivered? {
        let field = field.merging(["target": "$mine"]) { old, _ in old }
        return WitlyUndeliveredNotices(in: [failed(field, about: failedID)], ownUserID: me.id).marks["$mine"]
    }
    
    private func object(_ json: String) throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: Data(json.utf8))
        return try #require(object as? [String: Any])
    }
}
