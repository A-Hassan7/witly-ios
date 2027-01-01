//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import MatrixRustSDK
import SwiftUI
import Testing

/// A message counts as read only once it has been in view, as the other person sees the receipt in their app.
/// What leaving the chat does is in `RoomFlowCoordinatorTests.leavingMarksWhatWasSeen` and `RoomScreenViewModelTests`.
@MainActor
struct WitlyReadOnceSeenTests {
    // MARK: - Receipts while the chat is open
    
    @Test("A chat that opens at a message sends no receipt for the newest one, and one for what is in view there")
    func openingAtAMessage() async throws {
        let chat = WitlyNewBelowChat(opensAt: WitlyNewBelowChat.source, unreadCount: 30)
        let receipts = Receipts(of: chat)
        try await chat.showList()
        try await Task.sleep(for: .milliseconds(300))
        #expect(!receipts.numbers.isEmpty)
        // About half a page fits below the message.
        #expect(receipts.numbers.allSatisfy { (WitlyNewBelowChat.source..<35).contains($0) })
        
        chat.scrollToEnd()
        try await Task.sleep(for: .milliseconds(300))
        #expect(receipts.numbers.last == 39)
    }
    
    @Test("A chat that opens in the usual way sends one for its newest message, as does a request from Instagram")
    func openingInTheUsualWay() async throws {
        let chat = WitlyNewBelowChat(unreadCount: 3)
        let receipts = Receipts(of: chat)
        try await chat.showList()
        try await Task.sleep(for: .milliseconds(300))
        #expect(receipts.numbers.last == 39)
        #expect(!chat.viewModel.context.viewState.witlyHasNewBelow, "Leaving it marks all of it as read")
    }
    
    @Test("No receipt goes out for a message that comes in behind another tab or the PIN page, until the user comes back", arguments: [false, true])
    func anotherTab(isPINPage: Bool) async throws {
        let chat = WitlyNewBelowChat()
        let receipts = Receipts(of: chat)
        try await chat.showList()
        try await Task.sleep(for: .milliseconds(300))
        if isPINPage {
            chat.lock()
        } else {
            chat.goToAnotherTab()
        }
        let isNew = deferFulfillment(chat.viewModel.context.$viewState) { $0.witlyHasNewBelow }
        chat.receive(WitlyNewBelowChat.items(0..<41))
        try await isNew.fulfill()
        try await Task.sleep(for: .milliseconds(300))
        #expect(!receipts.numbers.contains(40))
        #expect(chat.viewModel.context.viewState.witlyHasNewBelow, "Signing out now leaves it unread")
        
        let seen = deferFulfillment(chat.viewModel.context.$viewState) { !$0.witlyHasNewBelow }
        if isPINPage {
            chat.unlock()
        } else {
            chat.comeBack()
        }
        try await seen.fulfill()
        try await Task.sleep(for: .milliseconds(300))
        #expect(receipts.numbers.last == 40)
    }
    
    @Test("No receipt goes out in the background, and the chat isn't read")
    func background() async throws {
        let chat = WitlyNewBelowChat(appState: .background)
        let receipts = Receipts(of: chat)
        try await chat.showList()
        let isNew = deferFulfillment(chat.viewModel.context.$viewState) { $0.witlyHasNewBelow }
        chat.receive(WitlyNewBelowChat.items(0..<41))
        try await isNew.fulfill()
        try await Task.sleep(for: .milliseconds(300))
        #expect(receipts.numbers.isEmpty)
        #expect(chat.viewModel.context.viewState.witlyHasNewBelow)
    }
    
    // MARK: - Never unread for ever
    
    @Test("A chat is read once its newest entry has been in view, also if that isn't a message")
    func newestIsNoMessage() async throws {
        let renamed = TimelineItemProxy.event(.init(item: .init(configuration: .init(eventID: "$40", sender: WitlyMadeUp.priyaOnWhatsApp.id,
                                                                                     content: .state(stateKey: "", content: .roomName(name: "Karaoke")))),
                                                    uniqueID: .init("$40")))
        try await isRead(WitlyNewBelowChat(opensAt: WitlyNewBelowChat.source, unreadCount: 3, items: WitlyNewBelowChat.items(0..<40) + [renamed]))
    }
    
    @Test("And if its newest message is a picture that gets taller than the page once it has loaded")
    func latePicture() async throws {
        let chat = WitlyNewBelowChat(opensAt: WitlyNewBelowChat.source, unreadCount: 3)
        try await chat.dotIsThere()
        try await chat.showList()
        chat.scrollToEnd()
        let seen = deferFulfillment(chat.viewModel.context.$viewState) { !$0.witlyHasNewBelow }
        try await seen.fulfill()
        
        let tall = Array(repeating: "Song", count: 100).joined(separator: "\n")
        chat.receive(WitlyNewBelowChat.items(0..<39) + [WitlyMadeUp.text(tall, id: "$39", from: WitlyMadeUp.priyaOnWhatsApp)])
        try await Task.sleep(for: .milliseconds(300))
        chat.table.layoutIfNeeded()
        #expect(chat.table.contentOffset.y <= 0)
        #expect(!chat.viewModel.context.viewState.witlyHasNewBelow)
    }
    
    @Test("A picture that is tall from the start is seen at its end")
    func tallPicture() async throws {
        let tall = Array(repeating: "Song", count: 100).joined(separator: "\n")
        try await isRead(WitlyNewBelowChat(opensAt: WitlyNewBelowChat.source, unreadCount: 3,
                                           items: WitlyNewBelowChat.items(0..<39) + [WitlyMadeUp.text(tall, id: "$39", from: WitlyMadeUp.priyaOnWhatsApp)]))
    }
    
    @Test("An empty chat is read, also if it was to open at a message", arguments: [nil, WitlyNewBelowChat.source])
    func emptyChat(number: Int?) async throws {
        let chat = WitlyNewBelowChat(opensAt: number, unreadCount: 3, items: [])
        try await Task.sleep(for: .milliseconds(300))
        #expect(!chat.viewModel.context.viewState.witlyHasNewBelow)
    }
    
    // MARK: - Helpers
    
    private func isRead(_ chat: WitlyNewBelowChat) async throws {
        try await chat.dotIsThere()
        try await chat.showList()
        let seen = deferFulfillment(chat.viewModel.context.$viewState) { !$0.witlyHasNewBelow }
        chat.scrollToEnd()
        try await seen.fulfill()
    }
    
    /// The messages that a receipt was sent for, in their order.
    @MainActor
    private final class Receipts {
        private(set) var numbers = [Int]()
        
        init(of chat: WitlyNewBelowChat) {
            chat.timelineController.sendReadReceiptForClosure = { @MainActor [weak self] itemID in
                guard let eventID = itemID.eventID, let number = Int(eventID.dropFirst()) else { return }
                self?.numbers.append(number)
            }
        }
    }
}
