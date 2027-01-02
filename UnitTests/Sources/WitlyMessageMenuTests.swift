//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import MatrixRustSDK
import MatrixRustSDKMocks
import SwiftUI
import Testing
import WysiwygComposer

/// The menu of a held message. Every person, chat and message is invented.
struct WitlyMessageMenuTests {
    private static let ownUserID = "@sam:example.com"
    private static let sentAt = Date(timeIntervalSince1970: 1_790_000_000)
    
    // MARK: - How long it can be edited
    
    @Test("WhatsApp gives 15 minutes, Instagram also five edits, and Slack leaves it to the workspace")
    func limits() {
        #expect(WitlyEditLimit(platform: .whatsapp)?.minutes == 15)
        #expect(WitlyEditLimit(platform: .whatsapp)?.edits == nil)
        #expect(WitlyEditLimit(platform: .instagram)?.minutes == 15)
        #expect(WitlyEditLimit(platform: .instagram)?.edits == 5)
        #expect(WitlyEditLimit(platform: .slack) == nil)
        #expect(WitlyEditLimit(platform: .unknown) == nil)
    }
    
    @Test("A begun minute counts as a whole one, and after the last there is nothing left",
          arguments: [(-90, 15), (0, 15), (1, 15), (60, 14), (200, 12), (841, 1), (899, 1), (900, nil), (90000, nil)] as [(TimeInterval, Int?)])
    func minutesLeft(secondsAgo: TimeInterval, minutes: Int?) throws {
        let limit = try #require(WitlyEditLimit(platform: .whatsapp))
        let left = limit.left(sentAt: Self.sentAt, now: Self.sentAt.addingTimeInterval(secondsAgo), editCount: 0)
        #expect(left?.minutes == minutes)
        #expect(left?.edits == nil)
    }
    
    @Test("Instagram takes five edits, and a number that isn't known is left out")
    func editsLeft() throws {
        let limit = try #require(WitlyEditLimit(platform: .instagram))
        let left = { limit.left(sentAt: Self.sentAt, now: Self.sentAt.addingTimeInterval(200), editCount: $0) }
        #expect(left(0) == .init(minutes: 12, edits: 5))
        #expect(left(1) == .init(minutes: 12, edits: 4))
        #expect(left(4) == .init(minutes: 12, edits: 1))
        #expect(left(5) == nil)
        #expect(left(6) == nil)
        #expect(left(nil) == .init(minutes: 12, edits: nil))
    }
    
    @Test("The line says the minutes, and the edits where they count")
    func editLine() {
        #expect(WitlyMessageMenu.text(of: .init(minutes: 12, edits: nil)) == "Edit · 12 min left")
        #expect(WitlyMessageMenu.text(of: .init(minutes: 12, edits: 4)) == "Edit · 12 min left · 4 edits left")
        #expect(WitlyMessageMenu.text(of: .init(minutes: 1, edits: 1)) == "Edit · 1 min left · 1 edit left")
    }
    
    @Test("The line is only there with the button Edit, not for a photo's caption or once it is too late")
    func editLineWithoutButton() throws {
        let left = WitlyEditLimit.Left(minutes: 12, edits: nil)
        #expect(try WitlyMessageMenu.editLine(left, for: plan(for: text(isOutgoing: true))) == "Edit · 12 min left")
        #expect(try WitlyMessageMenu.editLine(left, for: plan(for: photo(isOutgoing: true))) == nil)
        #expect(try WitlyMessageMenu.editLine(left, for: plan(for: photo(caption: "The stage", isOutgoing: true))) == nil)
        #expect(try WitlyMessageMenu.editLine(left, for: plan(for: text(isOutgoing: true), canEdit: false)) == nil)
    }
    
    @Test("A row that edits says the time in its second line, and no other row does")
    func editNote() {
        let left = WitlyEditLimit.Left(minutes: 12, edits: nil)
        #expect(WitlyMessageMenu.editNote(left, for: .addCaption) == "12 min left")
        #expect(WitlyMessageMenu.editNote(left, for: .edit) == "12 min left", "Under the word Edit with the largest text")
        #expect(WitlyMessageMenu.editNote(left, for: .editCaption) == "12 min left")
        #expect(WitlyMessageMenu.editNote(.init(minutes: 12, edits: 5), for: .addCaption) == "12 min left · 5 edits left")
        #expect(WitlyMessageMenu.editNote(left, for: .removeCaption) == nil)
        #expect(WitlyMessageMenu.editNote(left, for: .makeSomething) == nil)
    }
    
    @Test("The rule of the app is only there once editing is over, and in Slack always")
    func rules() {
        let own = text(isOutgoing: true)
        #expect(WitlyMessageMenu.rule(for: own, on: .whatsapp, isEditOver: false) == nil)
        #expect(WitlyMessageMenu.rule(for: own, on: .instagram, isEditOver: false) == nil)
        #expect(WitlyMessageMenu.rule(for: own, on: .whatsapp, isEditOver: true) == "Edits are available for 15 minutes.")
        #expect(WitlyMessageMenu.rule(for: own, on: .instagram, isEditOver: true) == "Edits are available for 15 minutes. Five edits at most.")
        #expect(WitlyMessageMenu.rule(for: own, on: .slack, isEditOver: false) == "Editing and deleting depend on your Slack workspace.")
        #expect(WitlyMessageMenu.rule(for: text(), on: .slack, isEditOver: false) != nil)
        // It isn't in the app yet.
        #expect(WitlyMessageMenu.rule(for: failedText, on: .slack, isEditOver: false) == nil)
    }
    
    @Test("Editing is over only for what could be edited before")
    func editOver() throws {
        #expect(try plan(for: text(isOutgoing: true), canEdit: false).isEditOver)
        #expect(try plan(for: photo(isOutgoing: true), canEdit: false).isEditOver)
        #expect(try !plan(for: text(isOutgoing: true)).isEditOver)
        #expect(try !plan(for: text(), canEdit: false).isEditOver)
    }
    
    // MARK: - Counting edits
    
    @Test("Only the sender's edits count, and only edits are asked for")
    func countEdits() async throws {
        let summary = RoomSummary.mock(id: "!a:b", name: "Kofi")
        let room = try #require(summary.room as? RoomSDKMock)
        room.loadOrFetchEventWithRelationsEventIdRelationFilterReturnValue = .init(event: event(from: Self.ownUserID),
                                                                                   relatedEvents: [event(from: Self.ownUserID), event(from: "@priya:example.com"), event(from: Self.ownUserID)])
        #expect(await makeChat(summary).editCount("$1") == 2)
        #expect(room.loadOrFetchEventWithRelationsEventIdRelationFilterReceivedArguments?.eventId == "$1")
        #expect(room.loadOrFetchEventWithRelationsEventIdRelationFilterReceivedArguments?.relationFilter == [.replacement])
    }
    
    @Test("Without an answer, or without any edits of an edited message, the number isn't known")
    func countUnknownEdits() async throws {
        let summary = RoomSummary.mock(id: "!a:b", name: "Kofi")
        let room = try #require(summary.room as? RoomSDKMock)
        room.loadOrFetchEventWithRelationsEventIdRelationFilterReturnValue = .init(event: event(from: Self.ownUserID), relatedEvents: [])
        #expect(await makeChat(summary).editCount("$1") == nil)
        
        room.loadOrFetchEventWithRelationsEventIdRelationFilterThrowableError = URLError(.notConnectedToInternet)
        #expect(await makeChat(summary).editCount("$1") == nil)
        
        let unknownChat = makeChat(nil)
        #expect(await unknownChat.editCount("$1") == nil)
        #expect(unknownChat.platform() == .unknown)
    }
    
    @Test("Edits are counted only while the number is shown: the user's own edited message, in an app that counts, in time")
    func needsEditCount() throws {
        var own = text(isOutgoing: true)
        own.properties.isEdited = true
        let actions = try #require(makeActions(for: own))
        let needsCount = { (item: TextRoomTimelineItem, platform: WitlyPlatformIdentity, secondsAgo: TimeInterval) in
            WitlyMessageMenu.needsEditCount(for: item, actions: actions, on: platform, at: Self.sentAt.addingTimeInterval(secondsAgo))
        }
        #expect(needsCount(own, .instagram, 200))
        #expect(!needsCount(own, .instagram, 15 * 60))
        #expect(!needsCount(own, .instagram, 365 * 24 * 3600))
        #expect(!needsCount(own, .whatsapp, 200))
        #expect(!needsCount(own, .slack, 200))
        #expect(!needsCount(text(isOutgoing: true), .instagram, 200))
        
        var theirs = text()
        theirs.properties.isEdited = true
        #expect(!needsCount(theirs, .instagram, 200))
        let theirActions = try #require(makeActions(for: theirs))
        #expect(!WitlyMessageMenu.needsEditCount(for: own, actions: theirActions, on: .instagram, at: Self.sentAt), "Edit isn't offered")
    }
    
    // MARK: - Where the actions are
    
    @Test("Every action that Element offers is there once, unchanged", arguments: [TimelineKind.live, .detached, .pinned])
    func allActions(timelineKind: TimelineKind) {
        let items: [EventBasedTimelineItemProtocol] = [text(), text(isOutgoing: true), photo(), photo(caption: "The stage", isOutgoing: true), failedText,
                                                       PollRoomTimelineItem.mock(poll: .emptyDisclosed, isEditable: true)]
        for item in items {
            for canRedactOthers in [false, true] {
                guard let actions = makeActions(for: item, timelineKind: timelineKind, canRedactOthers: canRedactOthers) else { continue }
                let offered = actions.actions + actions.secondaryActions
                let plan = WitlyMessageMenuPlan(actions: actions, hasFailedToSend: item.hasFailedToSend, canEdit: true, canDelete: true)
                #expect((plan.quick + plan.rows).count == offered.count)
                #expect(Set(plan.quick + plan.rows) == Set(offered))
            }
        }
    }
    
    @Test("\"GIFs & memes\" stands right below Make, or where that would be, and no row is lost")
    func popularPlace() throws {
        for hasMake in [true, false] {
            let offered: [TimelineItemMenuAction] = [.reply(isThread: false), .suggestReply, .addCaption, .pin, .translate] + (hasMake ? [.makeSomething] : [])
            let actions = try #require(TimelineItemMenuActions(isReactable: true, actions: offered, secondaryActions: [.report, .redact(isMedia: true)],
                                                               emojiProvider: EmojiProvider(userSettings: .mock())))
            let rows = WitlyMessageMenuPlan(actions: actions, hasFailedToSend: false, canEdit: true, canDelete: true).rowsAroundPopular
            #expect(rows.above == (hasMake ? [.addCaption, .makeSomething] : [.addCaption]))
            #expect(rows.below == [.translate, .pin, .report, .redact(isMedia: true)])
        }
    }
    
    @Test("With the largest text what Witly does comes first, then Reply and the other buttons, and nothing is there twice")
    func largestTextButtons() throws {
        let actions = try #require(TimelineItemMenuActions(isReactable: true, actions: [.reply(isThread: false), .suggestReply, .edit, .copy, .pin, .makeSomething],
                                                           secondaryActions: [.redact(isMedia: false)], emojiProvider: EmojiProvider(userSettings: .mock())))
        let plan = WitlyMessageMenuPlan(actions: actions, hasFailedToSend: false, canEdit: true, canDelete: true)
        let usual: [WitlyMessageMenuPlan.Button] = [.action(.reply(isThread: false)), .action(.edit), .action(.copy), .action(.pin), .action(.redact(isMedia: false))]
        #expect(plan.largestTextButtons(hasPopular: true) == [.action(.suggestReply), .action(.makeSomething), .popular] + usual)
        #expect(plan.largestTextButtons(hasPopular: false) == [.action(.suggestReply), .action(.makeSomething)] + usual)
        
        let failed = try #require(TimelineItemMenuActions(isReactable: false, actions: [.edit, .copy], secondaryActions: [.redact(isMedia: false)],
                                                          emojiProvider: EmojiProvider(userSettings: .mock())))
        let failedPlan = WitlyMessageMenuPlan(actions: failed, hasFailedToSend: true, canEdit: true, canDelete: true)
        #expect(failedPlan.largestTextButtons(hasPopular: false, canTryAgain: true) == [.tryAgain, .action(.copy), .action(.edit), .action(.redact(isMedia: false))])
    }
    
    @Test("Reply, Suggest, Edit, Copy and Forward are buttons, in that order")
    func quickButtons() throws {
        let theirs = try plan(for: text())
        #expect(theirs.quick == [.reply(isThread: false), .suggestReply, .copy, .forward(itemID: text().id)])
        #expect(theirs.rows.contains(.report))
        #expect(!theirs.rows.contains { $0.isRedact })
        
        let own = try plan(for: text(isOutgoing: true))
        #expect(own.quick == [.reply(isThread: false), .suggestReply, .edit, .copy, .forward(itemID: text().id)])
        #expect(WitlyMessageMenuEntry(own.quick[1], item: text(isOutgoing: true)).title == "Suggest")
        #expect(try plan(for: text(isOutgoing: true), canEdit: false).quick == theirs.quick)
        #expect(own.rows.contains(.redact(isMedia: false)))
        #expect(!own.rows.contains(.report))
    }
    
    @Test("The buttons stand in one line, and in two where a word wouldn't fit")
    func linesOfButtons() {
        let layout = WitlyQuickButtonsLayout(spacing: 7)
        // The usual text on an iPhone SE, and with Larger Text in its display settings.
        #expect(layout.columns(for: 5, widest: 60, in: 343) == 5)
        #expect(layout.columns(for: 5, widest: 60, in: 288) == 3)
        // Larger text.
        #expect(layout.columns(for: 5, widest: 80, in: 361) == 3)
        #expect(layout.columns(for: 4, widest: 80, in: 343) == 4)
        #expect(layout.columns(for: 4, widest: 80, in: 288) == 2)
        #expect(layout.columns(for: 5, widest: 200, in: 288) == 1)
    }
    
    @Test("After the last minute nothing that edits is offered, and all else stays")
    func tooLateToEdit() throws {
        let item = photo(caption: "The stage", isOutgoing: true)
        let before = try plan(for: item)
        let after = try plan(for: item, canEdit: false)
        #expect(before.rows.contains(.editCaption))
        #expect(before.rows.contains(.removeCaption))
        #expect(after.rows == before.rows.filter { !$0.witlyIsEdit })
        #expect(after.quick == before.quick)
        #expect(try !plan(for: text(isOutgoing: true), canEdit: false).quick.contains(.edit))
    }
    
    @Test("WhatsApp deletes for everyone until 48 hours after a message was sent, whoever sent it, and the other apps always",
          arguments: [(-90, true), (0, true), (172_799, true), (172_800, false), (31_536_000, false)] as [(TimeInterval, Bool)])
    func deleteLimit(secondsAgo: TimeInterval, isAllowed: Bool) {
        let date = Self.sentAt.addingTimeInterval(secondsAgo)
        for item in [text(), text(isOutgoing: true), photo(), photo(isOutgoing: true)] as [EventBasedTimelineItemProtocol] {
            #expect(WitlyDeleteLimit.allowsDeleting(item, on: .whatsapp, at: date) == isAllowed)
            for platform in [WitlyPlatformIdentity.instagram, .slack, .unknown] {
                #expect(WitlyDeleteLimit.allowsDeleting(item, on: platform, at: date))
            }
        }
        #expect(WitlyDeleteLimit.allowsDeleting(failedText, on: .whatsapp, at: date), "It never left the phone")
    }
    
    @Test("After that only the row that deletes is gone, also for a group's admin", arguments: [false, true])
    func tooLateToDelete(isOutgoing: Bool) throws {
        let item = text(isOutgoing: isOutgoing)
        let before = try plan(for: item, canRedactOthers: true)
        let after = try plan(for: item, canDelete: false, canRedactOthers: true)
        #expect(before.rows.contains { $0.isRedact })
        #expect(after.rows == before.rows.filter { !$0.isRedact })
        #expect(after.quick == before.quick)
        #expect(after.isEditOver == before.isEditOver)
    }
    
    @Test("A message that failed to send can be copied, edited and removed")
    func failedToSend() throws {
        let plan = try plan(for: failedText)
        #expect(plan.quick.isEmpty)
        #expect(plan.rows == [.copy, .edit, .redact(isMedia: false)])
        #expect(plan.rows.map { WitlyMessageMenuEntry($0, item: failedText).title } == ["Copy", "Edit", "Remove"])
    }
    
    @Test("Try again is only for what failed, and not when somebody has to be verified first")
    func canTryAgain() {
        var item = failedText
        #expect(WitlyMessageMenu.canTryAgain(item))
        item.properties.deliveryStatus = .sendingFailed(.verifiedUser(.hasUnsignedDevice(devices: ["@priya:example.com": ["DEVICE"]])))
        #expect(!WitlyMessageMenu.canTryAgain(item))
        item.properties.deliveryStatus = .sendingFailed(.verifiedUser(.changedIdentity(users: ["@priya:example.com"])))
        #expect(!WitlyMessageMenu.canTryAgain(item))
        item.properties.deliveryStatus = .sending
        #expect(!WitlyMessageMenu.canTryAgain(item))
        #expect(!WitlyMessageMenu.canTryAgain(text(isOutgoing: true)))
    }
    
    @Test("What deletes is the last row, also for a developer")
    func redRows() throws {
        #expect(try plan(for: text(isOutgoing: true), isViewSourceEnabled: true).rows.suffix(2) == [.viewSource, .redact(isMedia: false)])
        #expect(try plan(for: failedText, isViewSourceEnabled: true).rows == [.copy, .edit, .viewSource, .redact(isMedia: false)])
        #expect(try plan(for: text(), isViewSourceEnabled: true).rows.last == .viewSource)
        
        let photo = photo(caption: "The stage", isOutgoing: true)
        let isRed = try plan(for: photo, isViewSourceEnabled: true).rows.map { WitlyMessageMenuEntry($0, item: photo).isDanger }
        #expect(isRed.suffix(3) == [false, true, true])
        #expect(isRed.count(where: \.self) == 2)
    }
    
    @Test("Try again sends what couldn't be sent, and isn't there without anything to send",
          arguments: [SendTarget.event, .edit, .reaction(key: "👍")])
    func tryAgain(target: SendTarget) async throws {
        let timelineController = TimelineControllerMock(.init(timelineItems: [failedText]))
        let chat = WitlyMessageChat(roomID: "!a:b", clientProxy: ClientProxyMock(.init()), timelineController: timelineController)
        #expect(chat.retry(failedText.id) == nil)
        
        timelineController.pendingSendTargetForReturnValue = target
        let retry = try #require(chat.retry(failedText.id))
        #expect(!timelineController.retrySendTargetCalled)
        await waitForConfirmation { confirmation in
            timelineController.retrySendTargetClosure = { _, _ in confirmation() }
            retry()
        }
        #expect(timelineController.retrySendTargetReceivedArguments?.itemID == failedText.id)
        #expect(timelineController.retrySendTargetReceivedArguments?.target == target)
    }
    
    @Test("What is deleted for everyone says so, and what a group's admin removes doesn't")
    func deleteWords() {
        #expect(WitlyMessageMenuEntry(.redact(isMedia: false), item: text(isOutgoing: true)).title == "Delete for everyone")
        #expect(WitlyMessageMenuEntry(.redact(isMedia: false), item: text()).title == L10n.actionRemoveMessage)
    }
    
    /// An iPad's sheet can be lower than the menu. The gap between two buttons is smaller than the difference of these heights, so
    /// without the fade at least one of them would end within a button.
    @Test("With the largest text the menu fades where it goes on, wherever the sheet ends", arguments: [500, 520] as [CGFloat])
    func fadesWhereCut(sheetHeight: CGFloat) async throws {
        let item = text()
        let menu = try WitlyMessageMenu(item: item, actions: #require(makeActions(for: item)))
            .environmentObject(TimelineViewModel.mock(timelineKind: .live).context)
            .environment(\.dynamicTypeSize, .accessibility5)
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 400, height: sheetHeight)
        window.rootViewController = UIHostingController(rootView: menu)
        window.isHidden = false
        defer { window.isHidden = true }
        
        // The menu is there, and nothing of it reaches the end of the sheet.
        try await waitUntil { contrast(in: window, rows: 100..<sheetHeight) > 40 }
        try await waitUntil { contrast(in: window, rows: (sheetHeight - 1)..<sheetHeight) < 5 }
    }
    
    /// `WitlyMessageMenuUITests` tries what a finger does.
    @Test("What needs no finger, such as VoiceOver, presses also at the moment when a finger has scrolled",
          arguments: ["Add reaction", "Reply", "Delete for everyone"])
    func pressWithoutFinger(label: String) async throws {
        let item = text(isOutgoing: true)
        let timelineController = TimelineControllerMock(.init(timelineItems: [item]))
        let viewModel = TimelineViewModel.mock(timelineController: timelineController)
        var hasReplied = false
        let cancellable = viewModel.actions.sink { action in
            if case .composer(action: .setMode(mode: .reply)) = action {
                hasReplied = true
            }
        }
        defer { cancellable.cancel() }
        let menu = try WitlyMessageMenu(item: item, actions: #require(makeActions(for: item))).environmentObject(viewModel.context)
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.rootViewController = UIHostingController(rootView: menu)
        window.isHidden = false
        defer { window.isHidden = true }
        
        // SwiftUI tells of its buttons only if something asks for them.
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        // The button can be found before the finger is watched, so it waits for both.
        try await waitUntil { window.watchedFinger != nil }
        try await waitUntil { window.accessibleButton(label) != nil }
        let finger = try #require(window.watchedFinger)
        let button = try #require(window.accessibleButton(label))
        
        finger.touched(at: 400)
        finger.moved(to: 340)
        finger.lifted()
        try #require(finger.isScrolling())
        #expect(button.accessibilityActivate())
        try await waitUntil {
            switch label {
            case "Reply": hasReplied
            case "Delete for everyone": viewModel.context.redactConfirmationInfo != nil || viewModel.context.alertInfo != nil
            default: timelineController.toggleReactionToCalled
            }
        }
        // Once, and not also as a tap.
        try await Task.sleep(for: .milliseconds(300))
        #expect(timelineController.toggleReactionToCallsCount == (label == "Add reaction" ? 1 : 0))
    }
    
    @Test("There is more below only if something of the content is, whatever the room at the edges")
    func hasMoreBelow() {
        let hasMore = { (offset: CGFloat, shown: CGFloat, top: CGFloat, bottom: CGFloat) in
            ScrollGeometry(contentOffset: .init(x: 0, y: offset), contentSize: .init(width: 390, height: 559),
                           contentInsets: .init(top: top, leading: 0, bottom: bottom, trailing: 0), containerSize: .init(width: 390, height: shown)).witlyHasMoreBelow
        }
        // Measured in the sheet of an iPhone: as it comes up, and once it is there, above the home indicator.
        #expect(hasMore(0, 544, 0, 0))
        #expect(!hasMore(0, 559, 0, 34))
        // A list that scrolls: its start, on the way and its end.
        #expect(hasMore(0, 400, 0, 34))
        #expect(hasMore(100, 400, 0, 34))
        #expect(!hasMore(159, 400, 0, 34))
        // Below a bar.
        #expect(hasMore(-50, 500, 50, 34))
        #expect(!hasMore(-50, 559, 50, 34))
        // Pulled down at its start: one that fits, and one that scrolls.
        #expect(!hasMore(-20, 559, 0, 0))
        #expect(hasMore(-20, 400, 0, 0))
    }
    
    @Test("Above the home indicator nothing fades where all is in sight or the end is reached",
          arguments: [(300, false), (600, false), (600, true)] as [(CGFloat, Bool)])
    func fadesAboveHomeIndicator(contentHeight: CGFloat, isAtEnd: Bool) async throws {
        let list = ScrollView {
            Color.black.frame(height: contentHeight)
        }
        .defaultScrollAnchor(isAtEnd ? .bottom : .top)
        .witlyFadesWhereCut(height: 44)
        let controller = UIHostingController(rootView: list)
        controller.additionalSafeAreaInsets.bottom = 34
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.overrideUserInterfaceStyle = .light
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        
        // 300 points of the list are shown.
        let insets = controller.view.safeAreaInsets
        try #require(insets.bottom >= 34)
        window.frame.size.height = insets.top + 300 + insets.bottom
        try await waitUntil { contrast(in: window, rows: 0..<window.bounds.height) > 200 }
        // A fade that comes, or doesn't go, is there by then.
        try await Task.sleep(for: .milliseconds(700))
        
        let fades = contentHeight > 300 && !isAtEnd
        // A fade goes down to the edge of the screen.
        let end = insets.top + 300 + (fades ? insets.bottom : 0)
        let difference = contrast(in: window, rows: (end - 30)..<(end - 1))
        #expect(fades ? difference > 100 : difference < 5)
    }
    
    @Test("Nothing gets under the grabber, and the list fades below it only while it is scrolled, also with the fade at its end", arguments: [false, true])
    func fadesBelowGrabber(isScrolled: Bool) async throws {
        let list = ScrollView {
            Color.black.frame(height: 600)
        }
        .defaultScrollAnchor(isScrolled ? .bottom : .top)
        .witlyFadesWhereCut(height: 44)
        .witlyScrollsBelowGrabber(on: .white)
        .background(.white)
        let controller = UIHostingController(rootView: list)
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.overrideUserInterfaceStyle = .light
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        
        try await waitUntil { contrast(in: window, rows: 0..<window.bounds.height) > 200 }
        // A fade that comes, or doesn't go, is there by then.
        try await Task.sleep(for: .milliseconds(700))
        
        let top = controller.view.safeAreaInsets.top
        let start = top + WitlyGrabberStrip.height
        #expect(contrast(in: window, rows: top..<(start - 1)) < 5)
        let difference = contrast(in: window, rows: (start + 1)..<(start + 30))
        #expect(isScrolled ? difference > 100 : difference < 5)
    }
    
    // MARK: - What an action does
    
    @Test("The menu sends what Element's own menu sends",
          arguments: [TimelineItemMenuAction.reply(isThread: false), .suggestReply, .edit, .copy, .makeSomething, .translate, .pin, .unpin, .copyPermalink,
                      .report, .redact(isMedia: false), .viewSource, .viewInRoomTimeline, .replyInThread])
    func sentAction(action: TimelineItemMenuAction) {
        let item = text()
        guard case let .handleTimelineItemMenuAction(itemID, sent) = WitlyMessageMenu.viewAction(for: action, on: item) else {
            Issue.record("Another action was sent")
            return
        }
        #expect(itemID == item.id)
        #expect(sent == action)
    }
    
    @Test("What writes no message leaves a reply or an edit in progress as it is, with its text", arguments: [false, true])
    func otherActionsWhileWriting(isEdit: Bool) {
        let item = text(isOutgoing: true)
        let actions: [TimelineItemMenuAction] = [.copy, .copyCaption, .copyPermalink, .translate, .forward(itemID: item.id), .react, .toggleReaction(key: "👍"),
                                                 .pin, .unpin, .viewSource, .report, .redact(isMedia: false), .removeCaption, .endPoll(pollStartID: "$poll"),
                                                 .replyInThread, .viewInRoomTimeline, .downloadMedia, .makeSomething]
        for action in actions {
            let composer = ComposerToolbarViewModel.mock()
            let mode: ComposerMode = isEdit ? .edit(originalEventOrTransactionID: .eventID("$other"), type: .default) : reply(to: "$other")
            composer.process(timelineAction: .setMode(mode: mode))
            composer.context.plainComposerText = .init(string: "home by 8")
            
            _ = handledActions(of: action, on: item, composer: composer)
            
            #expect(composer.state.composerMode == mode, "\(action)")
            #expect(composer.context.plainComposerText.string == "home by 8", "\(action)")
        }
    }
    
    @Test("Reply and Edit still take the field over", arguments: [false, true])
    func writingActionsWhileReplying(isEdit: Bool) {
        let item = text(isOutgoing: true)
        let composer = ComposerToolbarViewModel.mock()
        composer.process(timelineAction: .setMode(mode: reply(to: "$other")))
        composer.context.plainComposerText = .init(string: "home by 8")
        
        _ = handledActions(of: isEdit ? .edit : .reply(isThread: false), on: item, composer: composer)
        
        #expect(composer.state.composerMode.isEdit == isEdit)
        #expect(composer.state.composerMode.replyEventID == (isEdit ? nil : "$text"))
        #expect(composer.context.plainComposerText.string == (isEdit ? "ok but who's telling him" : "home by 8"))
    }
    
    @Test("Reply and Suggest end an edit, and its text doesn't become the text of the reply", arguments: [false, true])
    func replyWhileEditing(isSuggest: Bool) {
        let composer = ComposerToolbarViewModel.mock()
        composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("$other"), type: .default)))
        composer.process(timelineAction: .setText(plainText: "home by 8", htmlText: nil))
        
        _ = handledActions(of: isSuggest ? .suggestReply : .reply(isThread: false), on: text(), composer: composer)
        
        #expect(composer.state.composerMode.replyEventID == "$text")
        #expect(composer.context.plainComposerText.string.isEmpty)
    }
    
    @Test("What was in the field before the edit comes back below the new quote", arguments: [false, true])
    func replyWhileEditingAfterWriting(isSuggest: Bool) {
        let draftService = ComposerDraftServiceMock(.init())
        let composer = makeComposer(keepingDraftsIn: draftService)
        composer.process(timelineAction: .setMode(mode: reply(to: "$other")))
        composer.process(timelineAction: .setText(plainText: "My words", htmlText: nil))
        composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("$sent"), type: .default)))
        composer.process(timelineAction: .setText(plainText: "home by 8", htmlText: nil))
        
        _ = handledActions(of: isSuggest ? .suggestReply : .reply(isThread: false), on: text(), composer: composer)
        #expect(composer.state.composerMode.replyEventID == "$text")
        #expect(composer.context.plainComposerText.string == "My words")
        #expect(draftService.clearVolatileDraftCallsCount == 1)
        
        // Only Suggest gives the earlier reply its quote back, never the edit.
        composer.process(timelineAction: .witlyIdeasPutAway)
        #expect(composer.state.composerMode.replyEventID == (isSuggest ? "$other" : "$text"))
        #expect(composer.context.plainComposerText.string == "My words")
    }
    
    enum EndOfEdit: CaseIterable { case reply, suggest, cancel, sent }
    
    @Test("The text of an edit doesn't come back when the formatting bar was opened or closed during it", arguments: EndOfEdit.allCases, [false, true])
    func formattingBarSwitchedWhileEditing(end: EndOfEdit, isDraftFormatted: Bool) async {
        let editor = WysiwygComposerViewModel()
        let composer = makeComposer(keepingDraftsIn: ComposerDraftServiceMock(.init()), editor: editor)
        composer.context.composerFormattingEnabled = isDraftFormatted
        composer.process(timelineAction: .setMode(mode: reply(to: "$other")))
        composer.process(timelineAction: .setText(plainText: "My words", htmlText: "My words"))
        composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("$sent"), type: .default)))
        composer.process(timelineAction: .setText(plainText: "home by 8", htmlText: "home by 8"))
        
        // The view reports every switch of the bar, also one that a draft makes.
        composer.context.composerFormattingEnabled = !isDraftFormatted
        composer.process(viewAction: .didToggleFormattingOptions)
        await nextMainTurn()
        #expect((isDraftFormatted ? composer.context.plainComposerText.string : editor.content.markdown) == "home by 8")
        
        switch end {
        case .reply:
            _ = handledActions(of: .reply(isThread: false), on: text(), composer: composer)
        case .suggest:
            _ = handledActions(of: .suggestReply, on: text(), composer: composer)
        case .cancel:
            composer.process(viewAction: .cancelEdit)
        case .sent:
            composer.process(timelineAction: .clear)
        }
        #expect(composer.context.composerFormattingEnabled == isDraftFormatted)
        composer.process(viewAction: .didToggleFormattingOptions)
        await nextMainTurn()
        #expect((isDraftFormatted ? editor.content.markdown : composer.context.plainComposerText.string) == "My words")
        
        // The user's own next switch takes the text along again.
        composer.context.composerFormattingEnabled = !isDraftFormatted
        composer.process(viewAction: .didToggleFormattingOptions)
        await nextMainTurn()
        #expect((isDraftFormatted ? composer.context.plainComposerText.string : editor.content.markdown) == "My words")
    }
    
    @Test("Ideas that were put away take the quote back only while the text is the same", arguments: [false, true])
    func bringIdeasBack(isTyping: Bool) {
        let composer = ComposerToolbarViewModel.mock()
        composer.process(timelineAction: .setMode(mode: reply(to: "$other")))
        composer.context.plainComposerText = .init(string: "My words")
        composer.process(timelineAction: .witlyReplyForIdeas(mode: reply(to: "$first")))
        composer.process(timelineAction: .witlyIdeasPutAway)
        if isTyping {
            composer.context.plainComposerText = .init(string: "My words, and more")
        }
        
        composer.process(timelineAction: .witlyIdeasBroughtBack)
        #expect(composer.state.composerMode == reply(to: isTyping ? "$other" : "$first"))
        #expect(composer.context.plainComposerText.string == (isTyping ? "My words, and more" : "My words"))
    }
    
    @Test("Ideas about another message that are put away give the reply its own quote back")
    func suggestWhileReplying() {
        let composer = ComposerToolbarViewModel.mock()
        let card = WitlyIdeaCard(composer: composer.context)
        card.onPutAway = { composer.process(timelineAction: .witlyIdeasPutAway) }
        composer.process(timelineAction: .setMode(mode: reply(to: "$other")))
        composer.context.plainComposerText = .init(string: "home by 8")
        
        let handled = handledActions(of: .suggestReply, on: text(), composer: composer)
        #expect(handled.contains {
            if case .suggestReply(eventID: "$text") = $0 {
                true
            } else {
                false
            }
        })
        #expect(composer.state.composerMode.replyEventID == "$text")
        
        card.open()
        card.putAway()
        #expect(composer.state.composerMode == reply(to: "$other"))
        #expect(composer.context.plainComposerText.string == "home by 8")
    }
    
    @Test("Ideas about one message after another, once put away, give back the reply that was being written, without the keyboard")
    func putIdeasAway() {
        let composer = ComposerToolbarViewModel.mock()
        composer.process(timelineAction: .setMode(mode: reply(to: "$other")))
        composer.process(timelineAction: .setText(plainText: "My words", htmlText: nil))
        
        composer.process(timelineAction: .witlyReplyForIdeas(mode: reply(to: "$first")))
        composer.process(timelineAction: .witlyReplyForIdeas(mode: reply(to: "$second")))
        #expect(composer.state.composerMode == reply(to: "$second"))
        composer.process(timelineAction: .removeFocus)
        
        composer.process(timelineAction: .witlyIdeasPutAway)
        #expect(composer.state.composerMode == reply(to: "$other"))
        #expect(composer.context.plainComposerText.string == "My words")
        #expect(!composer.state.bindings.composerFocused)
    }
    
    @Test("The new quote stays once the text was changed below it, or the user chose it with Reply", arguments: [false, true])
    func putIdeasAwayAfterGoingOn(isTyping: Bool) {
        let composer = ComposerToolbarViewModel.mock()
        composer.process(timelineAction: .setMode(mode: reply(to: "$other")))
        composer.context.plainComposerText = .init(string: "My words")
        composer.process(timelineAction: .witlyReplyForIdeas(mode: reply(to: "$first")))
        
        if isTyping {
            composer.context.plainComposerText = .init(string: "Other words")
        } else {
            composer.process(timelineAction: .setMode(mode: reply(to: "$first")))
        }
        composer.process(timelineAction: .witlyIdeasPutAway)
        #expect(composer.state.composerMode == reply(to: "$first"))
    }
    
    @Test("Deleting asks first, also for what never left the phone")
    func delete() {
        let own = text(isOutgoing: true)
        let ownTimeline = TimelineControllerMock(.init(timelineItems: [own]))
        #expect(handledActions(of: .redact(isMedia: false), on: own, timelineController: ownTimeline).contains {
            if case .showRedactConfirmation(let id) = $0 {
                id == own.id
            } else {
                false
            }
        })
        #expect(!ownTimeline.redactReasonCalled)
        
        let failedTimeline = TimelineControllerMock(.init(timelineItems: [failedText]))
        #expect(handledActions(of: .redact(isMedia: false), on: failedText, timelineController: failedTimeline).contains {
            if case .witlyConfirmRemovingUnsent(let id) = $0 {
                id == failedText.id
            } else {
                false
            }
        })
        #expect(!failedTimeline.redactReasonCalled)
    }
    
    @Test("The question says what Slack does, has a Cancel, and asks for no reason",
          arguments: [(.whatsapp, "This cannot be undone."), (.instagram, "This cannot be undone."), (.unknown, "This cannot be undone."),
                      (.slack, "Workspace rules apply.")] as [(WitlyPlatformIdentity, String)])
    func deleteQuestion(platform: WitlyPlatformIdentity, message: String) {
        var isDeleted = false
        let alert = AlertInfo.witlyDelete(id: "delete", on: platform) { isDeleted = true }
        #expect(alert.title == "Delete for everyone?")
        #expect(alert.message == message)
        #expect(alert.textFields == nil)
        #expect(alert.primaryButton.title == "Cancel")
        #expect(alert.primaryButton.role == .cancel)
        #expect(alert.primaryButton.action == nil)
        #expect(alert.secondaryButton?.title == "Delete")
        #expect(alert.secondaryButton?.role == .destructive)
        alert.secondaryButton?.action?()
        #expect(isDeleted)
    }
    
    @Test("Return on a keyboard takes the way out of every question with a red button, and nothing else")
    func returnKeyInAQuestion() throws {
        let delete = AlertInfo.witlyDelete(id: "delete", on: .whatsapp) { }
        #expect(delete.witlyShortcut(for: delete.primaryButton) == .defaultAction)
        #expect(try delete.witlyShortcut(for: #require(delete.secondaryButton)) == nil)
        
        let settings = AlertInfoButton(title: "Settings", action: nil)
        let logOut = AlertInfo.witlyLogOut(id: "logOut", unsent: nil, instead: settings) { }
        #expect(logOut.witlyShortcut(for: logOut.primaryButton) == nil)
        #expect(logOut.witlyShortcut(for: settings) == nil)
        #expect(try logOut.witlyShortcut(for: #require(logOut.secondaryButton)) == .defaultAction)
        
        // What helps instead stands out, and then Return takes that.
        let newCode = AlertInfo.witlyLogOut(id: "newCode", newCode: .unseen(.replacesOld), unsent: nil, showCode: { }, logOut: { })
        #expect(try newCode.witlyShortcut(for: #require(newCode.verticalButtons?.first)) == .defaultAction)
        #expect(newCode.witlyShortcut(for: newCode.primaryButton) == nil)
        #expect(try newCode.witlyShortcut(for: #require(newCode.secondaryButton)) == nil)
        
        // The red one among the buttons above.
        let above = AlertInfo(id: "above", title: "", primaryButton: .init(title: "Cancel", role: .cancel, action: nil),
                              verticalButtons: [.init(title: "Delete", role: .destructive, action: nil)])
        #expect(above.witlyShortcut(for: above.primaryButton) == .defaultAction)
        
        // Without a red one iOS decides, as before.
        let plain = AlertInfo(id: "plain", title: "", primaryButton: .init(title: "Cancel", role: .cancel, action: nil), secondaryButton: settings)
        #expect(plain.witlyShortcut(for: plain.primaryButton) == nil)
    }
    
    @Test("Report opens Element's page")
    func report() {
        let item = text()
        #expect(handledActions(of: .report, on: item).contains {
            if case let .displayReportContent(id, senderID) = $0 {
                id == item.id && senderID == item.sender.id
            } else {
                false
            }
        })
    }
    
    @Test("Forward opens the chats to choose from")
    func forward() {
        let item = text()
        #expect(handledActions(of: .forward(itemID: item.id), on: item).contains {
            if case .displayMessageForwarding(let id) = $0 {
                id == item.id
            } else {
                false
            }
        })
    }
    
    @Test("Make something is passed on with its message", arguments: [false, true])
    func makeSomething(isPhoto: Bool) {
        let item: EventBasedTimelineItemProtocol = isPhoto ? photo() : text()
        #expect(handledActions(of: .makeSomething, on: item).contains {
            if case .makeSomething(let made) = $0 {
                made.id == item.id
            } else {
                false
            }
        })
    }
    
    // MARK: - Forwarding
    
    @Test("A message is sent once, however long it takes and however often Send is tapped")
    func forwardSlowly() async throws {
        let roomProxy = JoinedRoomProxyMock(.init(id: "2"))
        let clientProxy = ClientProxyMock(.init())
        let (opened, opening) = AsyncStream.makeStream(of: Void.self)
        clientProxy.roomForIdentifierClosure = { _ in
            for await _ in opened { }
            return .joined(roomProxy)
        }
        let viewModel = makeForwarding(clientProxy: clientProxy)
        let context = viewModel.context
        context.send(viewAction: .selectRoom(roomID: "2"))
        #expect(!context.viewState.witlyIsSending)
        
        let sent = deferFulfillment(viewModel.actions) { $0.isSent }
        context.send(viewAction: .send)
        #expect(context.viewState.witlyIsSending)
        context.send(viewAction: .send)
        opening.finish()
        try await sent.fulfill()
        
        // The page is still there while it closes.
        #expect(context.viewState.witlyIsSending)
        let sentAgain = deferFailure(viewModel.actions, timeout: .milliseconds(300)) { $0.isSent }
        context.send(viewAction: .send)
        try await sentAgain.fulfill()
        
        let timeline = try #require(roomProxy.timeline as? TimelineProxyMock)
        #expect(clientProxy.roomForIdentifierCallsCount == 1)
        #expect(timeline.sendMessageEventContentCallsCount == 1)
    }
    
    @Test("If no chat could be reached, Send is there again")
    func forwardFailure() async throws {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomForIdentifierClosure = { _ in nil }
        let viewModel = makeForwarding(clientProxy: clientProxy)
        let context = viewModel.context
        context.send(viewAction: .selectRoom(roomID: "2"))
        context.send(viewAction: .send)
        #expect(context.viewState.witlyIsSending)
        
        let ended = deferFulfillment(context.$viewState) { !$0.witlyIsSending }
        try await ended.fulfill()
        #expect(context.viewState.selectedRoomIDs == ["2"])
        
        context.send(viewAction: .send)
        #expect(context.viewState.witlyIsSending)
    }
    
    @Test("With the redesign off Send isn't locked, as today")
    func forwardToday() {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomForIdentifierClosure = { _ in nil }
        let context = makeForwarding(clientProxy: clientProxy, sendsOnce: false).context
        context.send(viewAction: .selectRoom(roomID: "2"))
        context.send(viewAction: .send)
        #expect(!context.viewState.witlyIsSending)
    }
    
    // MARK: - Making something from it
    
    @Test("Something can be made from a photo, and from words where the Make sheet takes them")
    func makeableMessages() {
        #expect(photo().witlyCanMakeSomething(fromWords: false))
        #expect(!text().witlyCanMakeSomething(fromWords: false))
        #expect(text().witlyCanMakeSomething(fromWords: true))
        #expect(!text(body: " \n").witlyCanMakeSomething(fromWords: true))
        #expect(!failedText.witlyCanMakeSomething(fromWords: true))
        #expect(!PollRoomTimelineItem.mock(poll: .emptyDisclosed).witlyCanMakeSomething(fromWords: true))
    }
    
    @Test("The words stand above an empty description, and aren't part of what is sent")
    func makeFromWords() async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = makeSuggestions(assistant: assistant)
        #expect(viewModel.photoToMakeFrom == nil)
        viewModel.makeSomething(from: text(), isQuoted: true)
        
        let message = try #require(viewModel.photoToMakeFrom)
        #expect(message.quote == "ok but who's telling him")
        #expect(!message.isPhoto)
        #expect(await message.load() == nil)
        
        let form = WitlyMakeFromMessageSheet.form(for: message, roomID: "!a:b", assistant: assistant)
        #expect(form.content == .init(kind: .meme, prompt: "", lettering: "", photos: []))
        #expect(form.scope == .room(id: "!a:b"))
        #expect(!form.needsPhoto)
        #expect(!form.canMake)
    }
    
    @Test("\"Use these words\" has all that a text message says, and no other message has it")
    func wordsToUse() throws {
        let viewModel = makeSuggestions(assistant: .inert())
        let long = String(repeating: "one song, ", count: 200) + "then we go"
        viewModel.makeSomething(from: text(body: " \(long)\n"), isQuoted: true)
        #expect(viewModel.photoToMakeFrom?.words == long)
        
        viewModel.makeSomething(from: photo(caption: "The stage"), isQuoted: true)
        #expect(try #require(viewModel.photoToMakeFrom).words == nil)
        viewModel.makeSomething(from: PollRoomTimelineItem.mock(poll: .emptyDisclosed), isQuoted: true)
        #expect(try #require(viewModel.photoToMakeFrom).words == nil)
    }
    
    @Test("A photo is named above the description, and the form waits for it")
    func makeFromPhoto() throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = makeSuggestions(assistant: assistant)
        viewModel.makeSomething(from: photo(caption: "The stage"), isQuoted: true)
        
        let message = try #require(viewModel.photoToMakeFrom)
        #expect(message.quote == "Photo · The stage")
        #expect(message.isPhoto)
        let form = WitlyMakeFromMessageSheet.form(for: message, roomID: "!a:b", assistant: assistant)
        #expect(form.needsPhoto)
        #expect(form.content == .init(kind: .image, prompt: "", lettering: "", photos: []))
    }
    
    @Test("With the redesign off a photo opens today's page, and words open nothing")
    func makeToday() {
        let viewModel = makeSuggestions(assistant: .inert())
        viewModel.makeSomething(from: text(), isQuoted: false)
        #expect(viewModel.photoToMakeFrom == nil)
        viewModel.makeSomething(from: photo(caption: "The stage"), isQuoted: false)
        #expect(viewModel.photoToMakeFrom != nil)
        #expect(viewModel.photoToMakeFrom?.quote == nil)
    }
    
    // MARK: - Words and names
    
    @Test("A photo without words is called a photo, not by the name of its file")
    func quotes() {
        #expect(text(body: " hello\n").witlyQuote == "hello")
        #expect(photo().witlyQuote == "Photo")
        #expect(photo(caption: "The stage").witlyQuote == "The stage")
    }
    
    @Test("VoiceOver says who wrote the message and when, never an ID")
    func spokenQuote() {
        let time = Self.sentAt.formattedTime()
        #expect(WitlyMessageMenu.spokenQuote(of: text(senderName: "Priya")) == "Priya, ok but who's telling him, \(time)")
        #expect(WitlyMessageMenu.spokenQuote(of: text()) == "\(UntranslatedL10n.screenWitlySettingsBlockedUnknown), ok but who's telling him, \(time)")
        #expect(WitlyMessageMenu.spokenQuote(of: text(isOutgoing: true)) == "\(L10n.commonYou), ok but who's telling him, \(time)")
    }
    
    @Test("VoiceOver doesn't name the bridge's bot")
    func spokenQuoteOfBot() {
        var sender = TimelineItemSender(id: WitlyMadeUp.whatsAppBot.id, displayName: WitlyMadeUp.whatsAppBot.name)
        sender.witlyIsBot = true
        let item = TextRoomTimelineItem(id: .event(uniqueID: .init("text"), eventOrTransactionID: .eventID("$text")), timestamp: Self.sentAt, isOutgoing: false,
                                        isEditable: false, canBeRepliedTo: true, sender: sender, content: .init(body: "Hello"))
        #expect(WitlyMessageMenu.spokenQuote(of: item) == "Hello, \(Self.sentAt.formattedTime())")
    }
    
    @Test("The user's own reaction is found whichever form of the emoji the app sent")
    func ownReaction() {
        let mine = AggregatedReaction(accountOwnerID: Self.ownUserID, key: "👍", senders: [.init(id: Self.ownUserID, timestamp: Self.sentAt)])
        let theirs = AggregatedReaction(accountOwnerID: Self.ownUserID, key: "😂", senders: [.init(id: "@priya:example.com", timestamp: Self.sentAt)])
        #expect(WitlyMessageMenu.ownReaction("👍️", in: [theirs, mine]) == "👍")
        #expect(WitlyMessageMenu.ownReaction("😂", in: [theirs, mine]) == nil)
    }
    
    @Test("Somebody without a name is shown by number, and otherwise as unknown, never with an ID")
    func namesOfReaders() {
        let members = ["@priya:example.com": RoomMemberState(displayName: "Priya", avatarURL: nil, status: .init())]
        #expect(WitlySeenBySheet.name(of: "@priya:example.com", in: members) == "Priya")
        #expect(WitlySeenBySheet.name(of: "@whatsapp_447700900142:example.com", in: members) == "+44 7700 900142")
        #expect(WitlySeenBySheet.name(of: "@whatsapp_lid-8812:example.com", in: members) == UntranslatedL10n.screenWitlySettingsBlockedUnknown)
    }
    
    @Test("At the accessibility text sizes a picture is as large as in Chats",
          arguments: [(.large, 34), (.xxxLarge, 34), (.accessibility1, 54), (.accessibility5, 54)] as [(DynamicTypeSize, CGFloat)])
    func pictureSize(dynamicTypeSize: DynamicTypeSize, size: CGFloat) {
        let picture = WitlyMessagePicture(dynamicTypeSize: dynamicTypeSize)
        #expect(picture.size == size)
        #expect(picture.nameInset == WitlyTokens.Space.insideRowHorizontal + size + picture.spacing)
    }
    
    // MARK: - Helpers
    
    private var failedText: TextRoomTimelineItem {
        var item = text(id: .event(uniqueID: .init("failed"), eventOrTransactionID: .transactionID("failed")), isOutgoing: true)
        item.properties.deliveryStatus = .sendingFailed(.unknown(reason: nil))
        return item
    }
    
    private func text(id: TimelineItemIdentifier = .event(uniqueID: .init("text"), eventOrTransactionID: .eventID("$text")),
                      body: String = "ok but who's telling him", isOutgoing: Bool = false, senderName: String? = nil) -> TextRoomTimelineItem {
        .init(id: id, timestamp: Self.sentAt, isOutgoing: isOutgoing, isEditable: isOutgoing, canBeRepliedTo: true,
              sender: .init(id: isOutgoing ? Self.ownUserID : "@priya:example.com", displayName: senderName), content: .init(body: body))
    }
    
    private func photo(caption: String? = nil, isOutgoing: Bool = false) -> ImageRoomTimelineItem {
        guard let source = try? MediaSourceProxy(url: .mockMXCImage, mimeType: "image/jpeg") else { fatalError("Not the address of a picture") }
        return .init(id: .event(uniqueID: .init("photo"), eventOrTransactionID: .eventID("$photo")), timestamp: Self.sentAt, isOutgoing: isOutgoing,
                     isEditable: isOutgoing, canBeRepliedTo: true, sender: .init(id: isOutgoing ? Self.ownUserID : "@priya:example.com"),
                     content: .init(filename: "IMG_0042.jpg", caption: caption, source: source, imageInfo: .mockImage(withThumbnail: false)))
    }
    
    private func plan(for item: EventBasedTimelineItemProtocol, canEdit: Bool = true, canDelete: Bool = true, canRedactOthers: Bool = false,
                      isViewSourceEnabled: Bool = false) throws -> WitlyMessageMenuPlan {
        try .init(actions: #require(makeActions(for: item, canRedactOthers: canRedactOthers, isViewSourceEnabled: isViewSourceEnabled)),
                  hasFailedToSend: item.hasFailedToSend, canEdit: canEdit, canDelete: canDelete)
    }
    
    private func makeActions(for item: EventBasedTimelineItemProtocol, timelineKind: TimelineKind = .live, canRedactOthers: Bool = false,
                             isViewSourceEnabled: Bool = false) -> TimelineItemMenuActions? {
        TimelineItemMenuActionProvider(timelineItem: item, canCurrentUserSendMessage: true, canCurrentUserRedactSelf: true,
                                       canCurrentUserRedactOthers: canRedactOthers, canCurrentUserPin: true, pinnedEventIDs: [],
                                       isViewSourceEnabled: isViewSourceEnabled, areThreadsEnabled: false, timelineKind: timelineKind,
                                       emojiProvider: EmojiProvider(userSettings: .mock()), witlyFollowsUpOwn: true)
            .makeActions()
    }
    
    private func makeComposer(keepingDraftsIn draftService: ComposerDraftServiceMock, editor: WysiwygComposerViewModel = .init()) -> ComposerToolbarViewModel {
        var draft: ComposerDraftProxy?
        draftService.saveVolatileDraftClosure = { draft = $0 }
        draftService.loadVolatileDraftClosure = { draft }
        draftService.getReplyEventIDClosure = { .success(.init(details: .notLoaded(eventID: $0), isThreaded: false)) }
        return .init(roomProxy: JoinedRoomProxyMock(.init()),
                     wysiwygViewModel: editor,
                     completionSuggestionService: CompletionSuggestionServiceMock(configuration: .init()),
                     mediaProvider: MediaProviderMock(.init()),
                     mentionDisplayHelper: ComposerMentionDisplayHelper.mock,
                     userSettings: .mock(),
                     analyticsService: AnalyticsServiceMock(.init()),
                     composerDraftService: draftService)
    }
    
    /// After what the field has put off until then.
    private func nextMainTurn() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
    
    private func reply(to eventID: String) -> ComposerMode {
        .reply(eventID: eventID, replyDetails: .loaded(sender: .init(id: "@priya:example.com"), eventID: eventID, eventContent: .message(.text(.init(body: "when are you back?")))),
               isThread: false)
    }
    
    /// What Element's handler asks for, besides changes to the message field, which go to `composer`.
    private func handledActions(of action: TimelineItemMenuAction, on item: EventBasedTimelineItemProtocol,
                                timelineController: TimelineControllerMock? = nil,
                                composer: ComposerToolbarViewModel? = nil) -> [TimelineInteractionHandlerAction] {
        let userSession = UserSessionMock(.init())
        let voiceMessageRecorder = VoiceMessageRecorderMock()
        voiceMessageRecorder.isRecording = false
        let handler = TimelineInteractionHandler(roomProxy: JoinedRoomProxyMock(.init()),
                                                 timelineController: timelineController ?? TimelineControllerMock(.init(timelineItems: [item])),
                                                 userSession: userSession,
                                                 mediaPlayerProvider: MediaPlayerProviderMock(),
                                                 voiceMessageRecorder: voiceMessageRecorder,
                                                 userIndicatorController: UserIndicatorControllerMock(),
                                                 appMediator: AppMediatorMock(.init()),
                                                 analyticsService: AnalyticsServiceMock(.init()),
                                                 emojiProvider: EmojiProvider(userSettings: .mock()),
                                                 linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                                 timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        var handled: [TimelineInteractionHandlerAction] = []
        let cancellable = handler.actions.sink { action in
            if case .composer(let action) = action {
                composer?.process(timelineAction: action)
                return
            }
            handled.append(action)
        }
        defer { cancellable.cancel() }
        handler.handleTimelineItemMenuAction(action, itemID: item.id)
        return handled
    }
    
    /// Between the darkest and the lightest place in these rows of the window, of 255.
    private func contrast(in window: UIWindow, rows: Range<CGFloat>) -> Int {
        let size = CGSize(width: window.bounds.width, height: rows.upperBound - rows.lowerBound)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds.offsetBy(dx: 0, dy: -rows.lowerBound), afterScreenUpdates: true)
        }
        guard let picture = image.cgImage else { return 0 }
        var pixels = [UInt8](repeating: 0, count: picture.width * picture.height)
        pixels.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?
                .draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        }
        return Int(pixels.max() ?? 0) - Int(pixels.min() ?? 0)
    }
    
    private func makeForwarding(clientProxy: ClientProxyMock, sendsOnce: Bool = true) -> MessageForwardingScreenViewModel {
        clientProxy.recentlyVisitedRoomIDsReturnValue = .success([])
        return .init(forwardingPayload: .init(ids: [text().id], roomID: "1", contents: [RoomMessageEventContentWithoutRelationSDKMock()]),
                     userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                     roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms))),
                     userIndicatorController: UserIndicatorControllerMock(),
                     witlySendsOnce: sendsOnce)
    }
    
    private func makeSuggestions(assistant: WitlyAssistant) -> WitlyRoomSuggestionsViewModel {
        .init(roomID: "!a:b", timelineController: TimelineControllerMock(.init(timelineItems: [])),
              apiClient: AGChatAPIClient(session: WitlySession()), styleControlsStore: assistant.styleControls, assistant: assistant)
    }
    
    private func makeChat(_ summary: RoomSummary?) -> WitlyMessageChat {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { _ in summary }
        return .init(roomID: "!a:b", clientProxy: clientProxy, timelineController: TimelineControllerMock(.init(timelineItems: [])))
    }
    
    private func event(from userID: String) -> TimelineEventSDKMock {
        let event = TimelineEventSDKMock()
        event.senderIdReturnValue = userID
        return event
    }
}

private extension MessageForwardingScreenViewModelAction {
    var isSent: Bool {
        if case .sent = self {
            true
        } else {
            false
        }
    }
}

private extension TimelineItemMenuAction {
    var isRedact: Bool {
        if case .redact = self {
            true
        } else {
            false
        }
    }
}
