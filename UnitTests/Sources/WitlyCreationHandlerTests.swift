//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// What the buttons of a creation do: where Send goes, and what is said about Cancel.
@MainActor
struct WitlyCreationHandlerTests {
    private let sam = "!sam:example.com"
    private let gym = "!gym:example.com"
    
    // MARK: - Send
    
    @Test
    func sendNamesTheChatItGoesTo() async {
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam), creation("2", roomID: nil), creation("3", roomID: "!left:example.com")]))
        await assistant.creations.refresh()
        func destination(_ id: String, in place: WitlyAssistant.Destination = .init()) -> WitlyAssistant.Destination? {
            assistant.creations.creation(id: id).map { assistant.destination(of: $0, shownIn: place) }
        }
        
        #expect(destination("1")?.sendTitle == "Send to Sam")
        #expect(destination("1")?.namedRoomID == sam)
        #expect(destination("1")?.offersAnotherChat == true)
        // Also from another chat.
        #expect(destination("1", in: .init(roomID: gym, name: "Gym"))?.namedRoomID == sam)
        for id in ["2", "3"] {
            #expect(destination(id)?.sendTitle == "Send to a chat")
            #expect(destination(id)?.namedRoomID == nil)
            #expect(destination(id)?.offersAnotherChat == false)
        }
        // A chat without a name isn't sent to, as the button couldn't say which it is.
        #expect(destination("2", in: .init(roomID: gym))?.sendTitle == "Send to a chat")
        #expect(destination("2", in: .init(roomID: gym))?.namedRoomID == nil)
        // The app then has its ID in place of a name.
        #expect(destination("2", in: .init(roomID: gym, name: gym))?.sendTitle == "Send to a chat")
        #expect(destination("2", in: .init(roomID: gym, name: gym))?.namedRoomID == nil)
    }
    
    @Test("It goes to its chat at once. More taps, also on another screen, never send it twice")
    func sendGoesToThatChatOnce() async throws {
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam)], picture: picture))
        await assistant.creations.refresh()
        let sent = sentRooms(of: assistant)
        let creation = try #require(assistant.creations.creations.first)
        // The card in an answer of Ask Witly, and the sheet in the chat.
        let card = WitlyCreationHandler(assistant: assistant)
        let sheet = WitlyCreationHandler(assistant: assistant)
        for _ in 0..<2 {
            sheet.send(creation, to: assistant.destination(of: creation, shownIn: .init()))
            card.send(creation, to: sam)
        }
        try await waitUntil { !sent.files.isEmpty }
        #expect(card.isBusy(with: creation))
        card.send(creation, to: sam)
        try await Task.sleep(for: .milliseconds(200))
        #expect(sent.rooms == [sam])
        
        try WitlySendAtOnce.finish(#require(sent.files.first))
        try await waitUntil { !card.isBusy(with: creation) && !sheet.isBusy(with: creation) }
        #expect(sent.rooms == [sam])
    }
    
    @Test("Without a chat Send only asks for one, and the button then names it")
    func choosingAChatSendsNothing() async throws {
        let assistant = makeAssistant(MakingServer([creation("1", roomID: nil), creation("2", roomID: sam)], picture: picture))
        await assistant.creations.refresh()
        let sent = sentRooms(of: assistant)
        let handler = WitlyCreationHandler(assistant: assistant)
        let first = try #require(assistant.creations.creation(id: "1"))
        let second = try #require(assistant.creations.creation(id: "2"))
        handler.send(first, to: handler.goal(of: first, insteadOf: .init()))
        #expect(handler.choosingID == "1")
        #expect(!handler.isBusy(with: first))
        
        handler.choose(.init(roomID: gym, name: "Gym"), for: "1")
        let goal = handler.goal(of: first, insteadOf: .init())
        #expect(goal.sendTitle == "Send to Gym")
        #expect(goal.offersAnotherChat)
        #expect(handler.goal(of: second, insteadOf: .init(roomID: sam, name: "Sam")).sendTitle == "Send to Sam", "It was only for the first one")
        #expect(sent.rooms.isEmpty)
        
        handler.send(first, to: goal)
        try await waitUntil { !sent.files.isEmpty }
        #expect(sent.rooms == [gym])
        try WitlySendAtOnce.finish(#require(sent.files.first))
        try await waitUntil { !handler.isBusy(with: first) }
    }
    
    @Test
    func nothingOpensOnceItWasClosed() async throws {
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam)], picture: picture))
        await assistant.creations.refresh()
        let sent = sentRooms(of: assistant)
        let handler = WitlyCreationHandler(assistant: assistant)
        let creation = try #require(assistant.creations.creations.first)
        handler.send(creation, to: sam)
        handler.isShown = false
        try await waitUntil { !handler.isBusy }
        #expect(sent.rooms.isEmpty)
        
        var drafts = 0
        handler.change(creation, in: .inbox) { _ in drafts += 1 }
        try await waitUntil { !handler.isBusy }
        #expect(drafts == 0)
    }
    
    // MARK: - Cancel
    
    @Test
    func aLateCancelSaysThatCreditsWereUsed() async throws {
        let server = MakingServer()
        let assistant = makeAssistant(server)
        let creation = try await make(in: assistant)
        await server.finish()
        let handler = WitlyCreationHandler(assistant: assistant)
        var isStopped = false
        handler.cancel(creation) { isStopped = true }
        try await waitUntil { !handler.isBusy }
        
        let ready = try #require(assistant.creations.creation(id: creation.id))
        #expect(ready.status == .done)
        #expect(!isStopped)
        #expect(handler.note(about: ready) == .cancel(.alreadyMade(isCharged: true)))
    }
    
    @Test("Once the page was closed the answer to Stop closes nothing, as that would be another page", arguments: [true, false])
    func stoppingClosesOnlyItsOwnPage(isShown: Bool) async throws {
        let assistant = makeAssistant(MakingServer())
        let creation = try await make(in: assistant)
        let handler = WitlyCreationHandler(assistant: assistant)
        var isClosed = false
        handler.cancel(creation) { isClosed = true }
        handler.isShown = isShown
        try await waitUntil { !handler.isBusy }
        #expect(assistant.creations.creation(id: creation.id) == nil, "It is stopped either way.")
        #expect(isClosed == isShown)
    }
    
    @Test("The same for Delete", arguments: [true, false])
    func deletingClosesOnlyItsOwnPage(isShown: Bool) async throws {
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam)]))
        await assistant.creations.refresh()
        let creation = try #require(assistant.creations.creations.first)
        let handler = WitlyCreationHandler(assistant: assistant)
        var isClosed = false
        handler.delete(creation) { isClosed = true }
        handler.isShown = isShown
        try await waitUntil { !handler.isBusy }
        #expect(assistant.creations.creation(id: creation.id) == nil, "It is deleted either way.")
        #expect(isClosed == isShown)
    }
    
    @Test("Every page knows at once, and is told only once")
    func aLateCancelTellsThatItIsReady() async throws {
        let server = MakingServer()
        let assistant = makeAssistant(server)
        let creation = try await make(in: assistant)
        var ready: [WitlyCreation.ID] = []
        let cancellable = assistant.creations.readyPublisher.sink { ready.append($0.id) }
        await server.finish()
        let made = try await assistant.creations.stop(creation)
        #expect(made?.status == .done)
        #expect(assistant.creations.creation(id: creation.id)?.status == .done)
        // Longer than until the next look at it.
        try await Task.sleep(for: .milliseconds(100))
        #expect(ready == [creation.id])
        withExtendedLifetime(cancellable) { }
    }
    
    @Test("What the Make sheet found out when it was closed stands on the page Make")
    func whatCameOfClosingTheMakeSheet() async throws {
        let server = MakingServer()
        let assistant = makeAssistant(server)
        let creation = try await make(in: assistant)
        let handler = WitlyCreationHandler(assistant: assistant, cancelNotice: .notCancelled, about: creation.id)
        #expect(handler.note(about: creation) == .cancel(.notCancelled))
        #expect(handler.note(about: self.creation("other", roomID: sam)) == nil)
        await server.finish()
        try await waitUntil { assistant.creations.creation(id: creation.id)?.status == .done }
        let ready = try #require(assistant.creations.creation(id: creation.id))
        #expect(handler.note(about: ready) == nil)
        let late = WitlyCreationHandler(assistant: assistant, cancelNotice: .alreadyMade(isCharged: true), about: creation.id)
        #expect(late.note(about: ready) == .cancel(.alreadyMade(isCharged: true)))
    }
    
    @Test
    func aFailedCancelSaysSoUntilItIsReady() async throws {
        let server = MakingServer()
        let assistant = makeAssistant(server)
        let creation = try await make(in: assistant)
        await server.goOffline()
        let handler = WitlyCreationHandler(assistant: assistant)
        handler.cancel(creation)
        try await waitUntil { !handler.isBusy }
        #expect(handler.note(about: creation) == .cancel(.notCancelled))
        #expect(assistant.creations.creation(id: creation.id) != nil)
        
        await server.finish()
        try await waitUntil { assistant.creations.creation(id: creation.id)?.status == .done }
        let ready = try #require(assistant.creations.creation(id: creation.id))
        #expect(handler.note(about: ready) == nil)
    }
    
    @Test
    func anErrorIsOnlyAboutItsOwnCreation() async throws {
        // Without a picture there is nothing to send.
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam), creation("2", roomID: sam)]))
        await assistant.creations.refresh()
        let first = try #require(assistant.creations.creation(id: "1"))
        let second = try #require(assistant.creations.creation(id: "2"))
        let handler = WitlyCreationHandler(assistant: assistant)
        handler.send(first, to: sam)
        try await waitUntil { !handler.isBusy }
        #expect(handler.note(about: first) == .error(L10n.commonSomethingWentWrong))
        #expect(handler.note(about: second) == nil)
    }
    
    // MARK: - In its chat
    
    @Test
    func yourCreationsBelongsToWhereAskWitlyIsOpen() {
        let assistant = makeAssistant(MakingServer())
        #expect(assistant.conversation(for: .room(id: sam)).creationsRoomID == sam)
        let inbox = assistant.conversation(for: .inbox)
        #expect(inbox.creationsRoomID == nil)
        // A past question about a chat: everything shows, and new things are for that chat.
        inbox.open(id: "1", roomID: sam, saved: .init(entries: []))
        #expect(inbox.creationsRoomID == nil)
        #expect(inbox.creationScope == .room(id: sam))
    }
    
    @Test
    func nothingNewStartsWithoutTheMakeSheet() async {
        let assistant = makeAssistant(MakingServer())
        await assistant.creations.refresh()
        #expect(!WitlyRedesign.showsMakeSheet)
        #expect(!assistant.creations.canStartNew)
        for kind in [WitlyCreationKind.meme, .image, .video] {
            #expect(!assistant.creations.canMake(kind))
        }
    }
    
    @Test
    func oneThatWasNotMadeHasTheWordsOfTheRedesign() {
        for problem in [WitlyCreationProblem.failed, .modelError, .tookTooLong] {
            #expect(problem.newTexts.title == "Nothing was made")
        }
        #expect(WitlyCreationProblem.refused(.other).newTexts.title == "Witly can’t make this one")
    }
    
    @Test
    func nothingAsksToTryAgainWithoutAButton() {
        for problem in [WitlyCreationProblem.failed, .modelError, .tookTooLong] {
            #expect(problem.newMessage(canEdit: true) == problem.newTexts.message)
            #expect(problem.newMessage(canEdit: false) == nil)
        }
        // Why it was refused stays.
        #expect(WitlyCreationProblem.refused(.harmful).newMessage(canEdit: false) != nil)
        #expect(WitlyCreationProblem.expired.newMessage(canEdit: false) != nil)
    }
    
    @Test
    func theCompanysWordsStandInCurlyQuoteMarks() {
        #expect(#"Kling said: "No "red" capes.""#.withCurlyQuoteMarks == #"Kling said: “No "red" capes.”"#)
        #expect("No quote".withCurlyQuoteMarks == "No quote")
    }
    
    // MARK: - Helpers
    
    private final class Sent {
        var rooms: [String] = []
        var files: [URL] = []
        var cancellable: AnyCancellable?
    }
    
    private func sentRooms(of assistant: WitlyAssistant) -> Sent {
        let sent = Sent()
        sent.cancellable = assistant.actions.sink { [weak sent] action in
            if case .sendAtOnce(let file, let roomID) = action {
                sent?.rooms.append(roomID)
                // As its chat does. The test says when it is there.
                _ = WitlySendAtOnce.take([file]).map { sent?.files.append($0) }
            }
        }
        return sent
    }
    
    private func makeAssistant(_ server: MakingServer) -> WitlyAssistant {
        WitlyAssistant(askService: WitlyPreviewAskService(events: []),
                       creationService: server,
                       historyService: WitlyPreviewAskHistoryService(),
                       loadCredits: { throw CancellationError() },
                       sources: NamedChats(names: [sam: "Sam", gym: "Gym"]),
                       creationPollingInterval: { _ in .milliseconds(5) })
    }
    
    private func make(in assistant: WitlyAssistant) async throws -> WitlyCreation {
        try await assistant.creations.make(kind: .image, prompt: "Moon", origin: .init(photos: [], scope: .room(id: sam)))
    }
    
    private func creation(_ id: String, roomID: String?) -> WitlyCreation {
        .init(id: id, kind: .image, status: .done, roomID: roomID, createdAt: .now, finishedAt: .now,
              result: .init(fileID: UUID().uuidString, mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(6 * 86400)))
    }
    
    private var picture: Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: .init(width: 400, height: 400), format: format).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.systemTeal.setFill()
            context.fill(.init(x: 0, y: 0, width: 400, height: 400))
        }
    }
}

private struct NamedChats: WitlyAskSourceLoaderProtocol {
    let names: [String: String]
    
    func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview? {
        nil
    }
    
    func roomName(for roomID: String) -> String? {
        names[roomID]
    }
}
