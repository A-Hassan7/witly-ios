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
    
    @Test("Send only looks busy once it takes long. Until then it stays pressed, and it can't be sent again at any time")
    func sendLooksBusyOnlyWhenItTakesLong() async throws {
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam)], picture: picture))
        await assistant.creations.refresh()
        let sent = sentRooms(of: assistant)
        let creation = try #require(assistant.creations.creations.first)
        let handler = WitlyCreationHandler(assistant: assistant, patience: .seconds(1))
        handler.send(creation, to: sam)
        #expect(handler.isBusy(with: creation))
        #expect(handler.isSending(creation))
        #expect(!handler.looksBusy(with: creation))
        // Nobody has tapped there, so nothing could flicker.
        let elsewhere = WitlyCreationHandler(assistant: assistant)
        #expect(elsewhere.looksBusy(with: creation))
        #expect(!elsewhere.isSending(creation))
        handler.send(creation, to: sam)
        
        try await waitUntil { handler.looksBusy(with: creation) }
        #expect(handler.isSending(creation))
        handler.send(creation, to: sam)
        try await waitUntil { !sent.files.isEmpty }
        try WitlySendAtOnce.finish(#require(sent.files.first))
        try await waitUntil { !handler.isBusy(with: creation) }
        #expect(!handler.looksBusy(with: creation))
        #expect(!handler.isSending(creation))
        #expect(sent.rooms == [sam])
    }
    
    @Test("What is over soon never looks busy, and nor does the page afterwards")
    func whatIsOverSoonNeverLooksBusy() async throws {
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam)], picture: picture))
        await assistant.creations.refresh()
        let creation = try #require(assistant.creations.creations.first)
        let handler = WitlyCreationHandler(assistant: assistant, patience: .milliseconds(500))
        handler.change(creation, in: .inbox) { _ in }
        #expect(handler.isBusy)
        try await waitUntil { !handler.isBusy }
        try await Task.sleep(for: .milliseconds(700))
        #expect(!handler.takesLong)
    }
    
    @Test("While iOS asks for the photos only Save looks pressed. The half second starts with the answer")
    func theHalfSecondStartsOnceThePhotosAreAllowed() async throws {
        let library = PhotoLibraryManagerMock()
        library.addResourceAtClosure = { _, _ in
            try? await Task.sleep(for: .seconds(1))
            return .success(())
        }
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam)], picture: picture), photoLibrary: library)
        await assistant.creations.refresh()
        let creation = try #require(assistant.creations.creations.first)
        let question = PhotosQuestion()
        let handler = WitlyCreationHandler(assistant: assistant, patience: .milliseconds(300), photosQuestion: question.question)
        handler.save(creation)
        #expect(handler.isAskingToSave(creation), "From the tap on")
        try await waitUntil { question.answer != nil }
        #expect(!handler.takesLong)
        try await Task.sleep(for: .milliseconds(700))
        #expect(!handler.takesLong, "However long that takes")
        #expect(handler.isAskingToSave(creation))
        #expect(handler.isBusy(with: creation))
        handler.save(creation)
        handler.send(creation, to: sam)
        #expect(!handler.isSending(creation))
        
        question.reply(true)
        #expect(!handler.takesLong)
        try await waitUntil { handler.takesLong }
        try await waitUntil { !handler.isBusy }
        #expect(handler.savedID == creation.id)
        #expect(!handler.takesLong)
        #expect(!handler.isAskingToSave(creation))
        #expect(question.count == 1)
        #expect(library.addResourceAtCallsCount == 1)
    }
    
    @Test("After a no to the photos everything is there again, with the words about it")
    func aNoToThePhotosBringsEverythingBack() async throws {
        let library = PhotoLibraryManagerMock(.init())
        let assistant = makeAssistant(MakingServer([creation("1", roomID: sam)], picture: picture), photoLibrary: library)
        await assistant.creations.refresh()
        let creation = try #require(assistant.creations.creations.first)
        let question = PhotosQuestion()
        let handler = WitlyCreationHandler(assistant: assistant, patience: .milliseconds(300), photosQuestion: question.question)
        handler.save(creation)
        try await waitUntil { question.answer != nil }
        question.reply(false)
        try await waitUntil { !handler.isBusy }
        #expect(!handler.looksBusy(with: creation))
        #expect(!handler.isAskingToSave(creation))
        #expect(handler.savedID == nil)
        #expect(handler.failedAction(with: creation) == .save)
        #expect(handler.note(about: creation) == .error(UntranslatedL10n.screenWitlyCreateSaveNotAllowed))
        #expect(library.addResourceAtCallsCount == 0)
        try await Task.sleep(for: .milliseconds(500))
        #expect(!handler.takesLong)
        
        // As when it was allowed in Settings.
        handler.save(creation)
        #expect(!handler.isAskingToSave(creation), "iOS asks only once.")
        try await waitUntil { !handler.isBusy }
        #expect(handler.savedID == creation.id)
        #expect(question.count == 1)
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
    func aFailedCancelCanBeTriedAgain() async throws {
        let server = MakingServer()
        let assistant = makeAssistant(server)
        let creation = try await make(in: assistant)
        await server.goOffline()
        let handler = WitlyCreationHandler(assistant: assistant)
        handler.isShown = true
        var stopCount = 0
        for _ in 0..<2 {
            handler.cancel(creation) { stopCount += 1 }
            #expect(handler.note(about: creation) == nil, "Not while it is tried again.")
            try await waitUntil { !handler.isBusy }
            #expect(handler.note(about: creation) == .cancel(.notCancelled))
        }
        #expect(stopCount == 0)
        
        await server.goOffline(false)
        handler.cancel(creation) { stopCount += 1 }
        try await waitUntil { !handler.isBusy }
        #expect(stopCount == 1)
        #expect(handler.note(about: creation) == nil)
        #expect(assistant.creations.creation(id: creation.id) == nil)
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
        #expect(handler.note(about: first) == .error(UntranslatedL10n.screenWitlyInboxActionFailed))
        #expect(handler.note(about: second) == nil)
    }
    
    @Test("The words stand near the button that failed, so it is known which one that was", arguments: [true, false])
    func whatFailedIsKnown(isOffline: Bool) async throws {
        let server = MakingServer([creation("1", roomID: sam), creation("2", roomID: sam)])
        let assistant = makeAssistant(server)
        await assistant.creations.refresh()
        if isOffline {
            await server.goOffline()
        } else {
            await server.breakDown()
        }
        let words = isOffline ? "No signal. Try again." : UntranslatedL10n.screenWitlyInboxActionFailed
        let first = try #require(assistant.creations.creation(id: "1"))
        let second = try #require(assistant.creations.creation(id: "2"))
        let handler = WitlyCreationHandler(assistant: assistant)
        #expect(handler.failedAction(with: first) == nil)
        
        let tries: [(action: WitlyCreationHandler.Action, run: () -> Void)] = [
            (.send, { handler.send(first, to: sam) }), (.send, { handler.send(first, to: sam) }),
            (.save, { handler.save(first) }), (.delete, { handler.delete(first) })
        ]
        for (count, (action, run)) in tries.enumerated() {
            run()
            #expect(handler.failedAction(with: first) == nil, "Not while it is tried again.")
            try await waitUntil { !handler.isBusy }
            #expect(handler.failedAction(with: first) == action)
            #expect(handler.failedAction(with: second) == nil)
            #expect(handler.note(about: first) == .error(words))
            #expect(handler.failures == count + 1)
        }
    }
    
    @Test("Send and Save find out that it was deleted on another device", arguments: [WitlyCreationHandler.Action.send, .save])
    func whatIsGoneLeaves(action: WitlyCreationHandler.Action) async throws {
        let server = MakingServer([creation("1", roomID: sam), creation("2", roomID: sam)])
        let assistant = makeAssistant(server)
        await assistant.creations.refresh()
        await server.deleteElsewhere("1")
        let first = try #require(assistant.creations.creation(id: "1"))
        let sent = sentRooms(of: assistant)
        let question = PhotosQuestion()
        let handler = WitlyCreationHandler(assistant: assistant, photosQuestion: question.question)
        if action == .send {
            handler.send(first, to: sam)
        } else {
            handler.save(first)
        }
        try await waitUntil { !handler.isBusy }
        
        #expect(assistant.creations.creations.map(\.id) == ["2"], "Its page then says that it is gone.")
        #expect(assistant.creations.deletedIDs.isEmpty, "The page Make stays open to say so.")
        #expect(handler.note(about: first) == nil, "Nothing asks to try again.")
        #expect(handler.failures == 0)
        #expect(handler.toldGoneID == "1", "VoiceOver reads it.")
        #expect(!handler.isBusy(with: first))
        #expect(!handler.isAskingToSave(first))
        #expect(question.count == 0, "Nobody is asked for the photos in vain.")
        #expect(sent.rooms.isEmpty)
    }
    
    @Test("VoiceOver reads that it is gone only while its page is on the screen")
    func whatIsGoneIsToldOnThePage() {
        let handler = WitlyCreationHandler(assistant: makeAssistant(MakingServer()))
        handler.isShown = false
        handler.tellGone("1")
        #expect(handler.toldGoneID == nil)
        handler.isShown = true
        handler.tellGone("1")
        #expect(handler.toldGoneID == "1")
    }
    
    enum Trouble: CaseIterable {
        case none, offline, broken, gone
    }
    
    @Test("A video of a picture needs the picture, so without it nothing opens", arguments: Trouble.allCases)
    func makingAVideo(trouble: Trouble) async throws {
        let server = MakingServer([creation("1", roomID: sam)], picture: picture)
        let assistant = makeAssistant(server)
        await assistant.creations.refresh()
        switch trouble {
        case .none: break
        case .offline: await server.goOffline()
        case .broken: await server.breakDown()
        case .gone: await server.deleteElsewhere("1")
        }
        let first = try #require(assistant.creations.creation(id: "1"))
        let handler = WitlyCreationHandler(assistant: assistant)
        var draft: WitlyCreationDraft?
        handler.makeVideo(of: first, in: .inbox) { draft = $0 }
        try await waitUntil { !handler.isBusy }
        
        #expect((draft == nil) == (trouble != .none))
        #expect(draft.map { $0.kind == .video && $0.photos.count == 1 } ?? true)
        #expect((assistant.creations.creation(id: "1") == nil) == (trouble == .gone), "Its page then says that it is gone.")
        let words: WitlyCreationHandler.Note? = switch trouble {
        case .none, .gone: nil
        case .offline: .error("No signal. Try again.")
        case .broken: .error(UntranslatedL10n.screenWitlyInboxActionFailed)
        }
        #expect(handler.note(about: first) == words)
        #expect(handler.failedAction(with: first) == (words == nil ? nil : .makeVideo))
    }
    
    @Test
    func deletingWhatIsGoneIsNoError() async throws {
        let server = MakingServer([creation("1", roomID: sam)])
        let assistant = makeAssistant(server)
        await assistant.creations.refresh()
        await server.deleteElsewhere("1")
        let first = try #require(assistant.creations.creation(id: "1"))
        let handler = WitlyCreationHandler(assistant: assistant)
        var isDeleted = false
        handler.delete(first) { isDeleted = true }
        try await waitUntil { !handler.isBusy }
        
        #expect(isDeleted)
        #expect(assistant.creations.creations.isEmpty)
        #expect(assistant.creations.deletedIDs == ["1"])
        #expect(handler.note(about: first) == nil)
        #expect(handler.failures == 0)
    }
    
    @Test("Edit says that a photo is missing, unless it is left out because it can't be used")
    func editSaysThatAPhotoIsMissing() async throws {
        let cases: [(reason: String, missing: WitlyCreationDraft.MissingPhotos?)] = [("model_error", .one), ("photo_gone", nil)]
        for (reason, missing) in cases {
            let failed = WitlyCreation(id: "1", kind: .image, status: .failed, reason: reason, prompt: "Moon", photoIDs: ["photo"], roomID: sam, createdAt: .now)
            // Its photo can't be read.
            let assistant = makeAssistant(MakingServer([failed]))
            await assistant.creations.refresh()
            let handler = WitlyCreationHandler(assistant: assistant)
            var draft: WitlyCreationDraft?
            handler.edit(failed, in: .inbox) { draft = $0 }
            try await waitUntil { !handler.isBusy }
            #expect(draft?.prompt == "Moon")
            #expect(draft?.photos.isEmpty == true)
            #expect(draft?.missingPhotos == missing, "\(reason)")
        }
    }
    
    // MARK: - Behind Dub
    
    /// As large as on the page of a normal phone.
    @Test("Violet, yellow and coral run into each other without an edge", arguments: [ColorScheme.light, .dark])
    func softColours(scheme: ColorScheme) throws {
        let renderer = ImageRenderer(content: WitlyMakingBackdrop(photo: nil).frame(width: 330, height: 246).environment(\.colorScheme, scheme))
        renderer.scale = 1
        let picture = try Pixels(#require(renderer.cgImage))
        #expect(picture.width == 330 && picture.height == 246)
        #expect(picture.largestStep <= 8)
        
        let (yellow, coral, violet) = (picture[86, 74], picture[264, 162], picture[310, 20])
        #expect(yellow[0] > 230 && yellow[1] > 180 && yellow[2] < 120, "\(yellow)")
        #expect(coral[0] > 230 && (140...200).contains(coral[1]) && (110...170).contains(coral[2]), "\(coral)")
        #expect(violet[2] > 210 && violet[2] > violet[0] && violet[0] > violet[1], "\(violet)")
    }
    
    /// Four colours with hard edges, in another shape than the page's.
    @Test("The photo keeps its colours where they are, and has no edge left", arguments: [CGSize(width: 1200, height: 900), .init(width: 600, height: 1600), .init(width: 40, height: 30)])
    func softPhoto(size: CGSize) async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let photo = UIGraphicsImageRenderer(size: size, format: format).image { context in
            for (index, color) in [UIColor.red, .green, .blue, .white].enumerated() {
                color.setFill()
                context.fill(.init(x: CGFloat(index % 2) * size.width / 2, y: CGFloat(index / 2) * size.height / 2, width: size.width / 2, height: size.height / 2))
            }
        }
        let whole = try #require(photo.cgImage)
        let blurred = await WitlyMakingBackdrop.blurred(whole)
        let picture = try Pixels(#require(blurred))
        #expect(picture.width == 128 && picture.height == 96)
        // It is shown more than twice as large.
        #expect(picture.largestStep <= 28)
        #expect(picture[8, 8][0] > 240 && picture[8, 8][1] < 15 && picture[8, 8][2] < 15, "Red at the top left.")
        #expect(picture[119, 8][1] > 240 && picture[119, 8][0] < 15, "Green at the top right.")
        #expect(picture[8, 87][2] > 240 && picture[8, 87][0] < 15, "Blue at the bottom left.")
        #expect(picture[119, 87].allSatisfy { $0 > 240 }, "White at the bottom right.")
    }
    
    /// On white, everything of a blue photo is as red as it is green. All of the colours are redder.
    @Test
    func theColoursDoNotShineThroughAtTheCornersOfThePhoto() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.preferredRange = .standard
        let photo = UIGraphicsImageRenderer(size: .init(width: 40, height: 30), format: format).image { context in
            UIColor.blue.setFill()
            context.fill(.init(x: 0, y: 0, width: 40, height: 30))
        }
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = .init(x: 20, y: 200, width: 140, height: 110)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: WitlyMakingBackdrop(photo: photo)
            .clipShape(.rect(cornerRadius: 13))
            .padding(10)
            .background(.white)
            .ignoresSafeArea())
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        
        func draw() throws -> Pixels {
            let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            return try Pixels(#require(picture.cgImage))
        }
        // Until the photo is there.
        try await waitUntil { (try? draw()).map { $0[$0.width / 2, $0.height / 2][0] < 10 } ?? false }
        let picture = try draw()
        #expect(picture[2, 2].allSatisfy { $0 > 245 }, "White around it.")
        #expect(picture.largestRedness <= 4)
    }
    
    /// Red, green and blue of a picture.
    private struct Pixels {
        let width: Int
        let height: Int
        private var bytes: [UInt8]
        
        init(_ picture: CGImage) throws {
            (width, height) = (picture.width, picture.height)
            bytes = [UInt8](repeating: 0, count: width * height * 4)
            let area = CGRect(x: 0, y: 0, width: width, height: height)
            let (width, height) = (width, height)
            try bytes.withUnsafeMutableBytes { bytes in
                let context = try #require(CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(picture, in: area)
            }
        }
        
        subscript(x: Int, y: Int) -> [Int] {
            let start = (y * width + x) * 4
            return bytes[start..<start + 3].map(Int.init)
        }
        
        /// By how much a pixel is redder than it is green at most.
        var largestRedness: Int {
            stride(from: 0, to: bytes.count, by: 4).map { Int(bytes[$0]) - Int(bytes[$0 + 1]) }.max() ?? 0
        }
        
        /// By how much two pixels beside or below each other differ at most, in any of the three.
        var largestStep: Int {
            var largest = 0
            for y in 0..<height {
                for x in 0..<width {
                    let start = (y * width + x) * 4
                    for channel in start..<start + 3 {
                        if x > 0 {
                            largest = max(largest, abs(Int(bytes[channel]) - Int(bytes[channel - 4])))
                        }
                        if y > 0 {
                            largest = max(largest, abs(Int(bytes[channel]) - Int(bytes[channel - width * 4])))
                        }
                    }
                }
            }
            return largest
        }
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
    
    /// What iOS asks the first time. The test gives the answer.
    private final class PhotosQuestion {
        private(set) var count = 0
        private(set) var answer: CheckedContinuation<Bool, Never>?
        
        var question: WitlyAddPhotosQuestion {
            .init { self.count == 0 || self.answer != nil } ask: {
                self.count += 1
                return await withCheckedContinuation { self.answer = $0 }
            }
        }
        
        func reply(_ isAllowed: Bool) {
            answer?.resume(returning: isAllowed)
            answer = nil
        }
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
    
    private func makeAssistant(_ server: MakingServer, photoLibrary: PhotoLibraryManagerProtocol = PhotoLibraryManagerMock(.init())) -> WitlyAssistant {
        WitlyAssistant(askService: WitlyPreviewAskService(events: []),
                       creationService: server,
                       historyService: WitlyPreviewAskHistoryService(),
                       loadCredits: { throw CancellationError() },
                       sources: NamedChats(names: [sam: "Sam", gym: "Gym"]),
                       photoLibrary: photoLibrary,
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
