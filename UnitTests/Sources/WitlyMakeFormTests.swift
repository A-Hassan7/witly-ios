//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// What the Make sheet says and sends.
@MainActor
struct WitlyMakeFormTests {
    // MARK: - The keyboard, for which the sheet waits before it closes
    
    @Test
    func nothingCanBeChangedOnceItIsBeingMade() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(!form.isLocked)
        #expect(await form.make() != nil)
        #expect(form.isLocked)
        #expect(form.isDone)
        #expect(!form.isUnsettled, "It can be swiped away")
        #expect(await form.make() == nil)
        #expect(await service.orders.count == 1)
    }
    
    @Test
    func theSheetWaitsUntilTheKeyboardHasGone() async throws {
        let keyboard = WitlyKeyboardWatch()
        // There is none.
        await keyboard.gone(within: .seconds(600))
        keyboard.comes(isLocal: false)
        await keyboard.gone(within: .seconds(600))
        
        keyboard.comes()
        var isClosed = false
        let closing = Task {
            await keyboard.gone(within: .seconds(600))
            isClosed = true
        }
        try await Task.sleep(for: .milliseconds(50))
        #expect(!isClosed)
        keyboard.hasGone()
        await closing.value
        #expect(isClosed)
        await keyboard.gone(within: .seconds(600))
    }
    
    @Test
    func theSheetDoesNotWaitForGoodForTheKeyboard() async {
        let keyboard = WitlyKeyboardWatch()
        keyboard.comes()
        await keyboard.gone(within: .milliseconds(20))
        // It isn't asked about again.
        await keyboard.gone(within: .seconds(600))
    }
    
    // MARK: - The row of shapes
    
    /// The widths of the words are about those on an iPhone SE and an iPhone 17 at the usual text size.
    @Test(arguments: [335, 362] as [CGFloat])
    func aLongChoiceGetsTheRoomForItsWords(width: CGFloat) {
        let needed: [CGFloat] = [121, 67, 43, 53]
        let widths = WitlyMakeChoicesLayout.widths(needed: needed, in: width, spacing: 7)
        #expect(zip(widths, needed).allSatisfy { $0 >= $1 })
        #expect(widths[0] == 121)
        #expect(widths[2] == widths[3])
        #expect(abs(widths.reduce(0, +) + 21 - width) < 0.01)
    }
    
    @Test
    func choicesWithRoomForAllAreEquallyWide() {
        #expect(WitlyMakeChoicesLayout.widths(needed: [67, 43, 53], in: 314, spacing: 7) == [100, 100, 100])
        #expect(WitlyMakeChoicesLayout.widths(needed: [], in: 300, spacing: 7).isEmpty)
        // Whatever the order: the last one is the widest here, and the row stays as wide as it is.
        #expect(WitlyMakeChoicesLayout.widths(needed: [40, 60, 90], in: 204, spacing: 7) == [40, 60, 90])
    }
    
    // MARK: - What is offered
    
    @Test
    func theKindsAreThoseOfTheServerInItsOrder() async {
        let form = await form()
        #expect(form.offeredKinds.map(\.name) == ["Meme", "Picture", "Video"])
        #expect(form.kind?.id == .image)
    }
    
    @Test
    func withAnOlderServerAPhotoCanNotBecomeAMeme() async {
        let older = Self.list(Self.olderMeme, Self.picture(), Self.video)
        let fromPhoto = await form(.init(scope: .inbox, kind: .meme, needsPhoto: true), list: older)
        #expect(fromPhoto.offeredKinds.map(\.id) == [.image, .video])
        #expect(fromPhoto.kind?.id == .image)
        
        let withPhoto = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red)]), list: older)
        #expect(withPhoto.offeredKinds.map(\.id) == [.image, .video])
        withPhoto.content.photos = []
        #expect(withPhoto.offeredKinds.map(\.id) == [.meme, .image, .video])
    }
    
    /// Nor is it with an older server, which doesn't say what anything costs.
    @Test(arguments: [#"{"creations": [], "kinds": [], "kind_details": []}"#, #"{"creations": [], "kinds": ["image", "video"]}"#])
    func nothingCanBeMadeWithoutKinds(answer: String) async {
        let form = await form(.init(scope: .inbox, prompt: "Moon"), list: answer)
        #expect(form.offeredKinds.isEmpty)
        #expect(form.kind == nil)
        #expect(form.price == nil)
        #expect(!form.canMake)
        #expect(await form.make() == nil)
    }
    
    @Test
    func aKindThatTheServerDoesNotOfferFallsBackToTheFirst() async {
        let list = Self.list(#"{"kind": "comic", "name": "Comic", "icon": "photo", "credits": 1, "boxes": [], "max_photos": 0}"#, Self.picture())
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Moon", seconds: 5), list: list)
        #expect(form.offeredKinds.map(\.id) == [.image])
        #expect(form.kind?.id == .image)
        #expect(form.seconds == nil)
        #expect(form.canMake)
    }
    
    @Test
    func theShapesAreSquareTallAndWide() async {
        let form = await form()
        #expect(form.shapes == [.square, .tall, .wide])
        #expect(form.shape == .square)
        form.content.kind = .video
        #expect(form.shape == .tall)
        
        // A picture is like its photo until a shape is chosen, and a video always is.
        form.content.photos = [.preview(.red)]
        #expect(form.shapes.isEmpty)
        form.content.kind = .image
        #expect(form.shapes == [.square, .tall, .wide])
        #expect(form.shape == nil)
        form.content.aspectRatio = WitlyMakeShape.wide.rawValue
        #expect(form.shape == .wide)
    }
    
    /// Another shape than the three can come from Ask Witly, or from something made before.
    @Test(arguments: [("4:3", WitlyMakeShape.wide), ("4:5", .tall), ("1:1", .square), ("9:16", .tall)])
    func theShapeOnTheScreenIsTheOneThatIsOrdered(asked: String, shape: WitlyMakeShape) async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon", aspectRatio: asked), service: service)
        #expect(form.shape == shape)
        #expect(await form.make() != nil)
        #expect(await service.orders.map(\.aspectRatio) == [shape.rawValue])
    }
    
    // MARK: - The price
    
    @Test
    func theCreditsLeftDecideWhatThePriceMeans() async {
        for (left, balance) in [(nil, .unknown), (4001, .plenty), (4000, .largeShare(left: 3000)), (1000, .largeShare(left: 0)),
                                (999, .short(by: 1))] as [(Int?, WitlyMakeForm.Balance)] {
            let form = await form(.init(scope: .inbox, prompt: "Moon"), credits: left)
            #expect(form.price == .init(credits: 1000))
            #expect(form.balance == balance)
            #expect(form.canMake == (balance != .short(by: 1)))
        }
    }
    
    @Test
    func nothingCanBeMadeWithoutCredits() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), credits: 0, service: service)
        #expect(!form.canMake)
        #expect(await form.make() == nil)
        #expect(await service.orders.isEmpty)
    }
    
    @Test
    func aVideoIsPaidForByItsLength() async {
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave"))
        #expect(form.seconds == 5)
        #expect(form.price == .init(credits: 15000, seconds: 5))
        form.content.seconds = 7
        #expect(form.price == .init(credits: 21000, seconds: 7))
        form.content.seconds = 99
        #expect(form.price == .init(credits: 30000, seconds: 10))
    }
    
    @Test
    func thePriceSaysWhatIsLeft() async {
        let cost = "\(1000.formatted()) credits"
        for (left, text) in [(nil, cost), (42800, "\(cost) · \(41800.formatted()) left"), (4000, "\(cost) · Large share · \(3000.formatted()) left"),
                             (620, "\(cost) · Short by 380")] as [(Int?, String)] {
            let form = await form(.init(scope: .inbox, prompt: "Moon"), credits: left)
            #expect(WitlyMakePrice.text(of: form) == text)
        }
    }
    
    // MARK: - What is missing
    
    @Test
    func aMemeNeedsTheSceneAndTheWords() async {
        let form = await form(.init(scope: .inbox, kind: .meme))
        #expect(form.explainGap() == .prompt)
        #expect(form.quietLine == "Add a scene and the words for the meme.")
        form.content.lettering = "JUST ONE SONG…"
        #expect(form.quietLine == "Describe the scene for the meme.")
        form.content.prompt = "  \n"
        #expect(form.quietLine == "Describe the scene for the meme.")
        form.content.prompt = "Jonah on stage"
        #expect(form.quietLine == nil)
        #expect(form.canMake)
        form.content.lettering = ""
        #expect(form.quietLine == nil, "It was all there, so it starts again")
        #expect(!form.canMake)
        #expect(form.explainGap() == .lettering)
        #expect(form.quietLine == "Add the words for the meme.")
    }
    
    @Test
    func nothingIsMissingBeforeMakeIsTapped() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, kind: .meme), service: service)
        #expect(form.quietLine == nil)
        #expect(!form.canMake)
        #expect(form.canTry, "A tap on Make says what is missing")
        #expect(form.gap == .prompt)
        #expect(await form.make() == nil)
        #expect(form.explainGap() == .prompt)
        #expect(form.quietLine != nil)
        #expect(await service.orders.isEmpty)
        
        form.content.prompt = "Jonah on stage"
        form.content.lettering = "JUST ONE SONG"
        #expect(form.explainGap() == nil)
    }
    
    /// Then Make is off, so there is nothing to explain.
    @Test
    func nothingIsExplainedWhileItCanNotBeMade() async {
        let form = await form(.init(scope: .inbox, kind: .meme), credits: 999)
        #expect(!form.canTry)
        #expect(form.explainGap() == nil)
        #expect(form.quietLine == nil)
    }
    
    @Test
    func aPictureAndAVideoNeedADescription() async {
        let form = await form()
        #expect(form.explainGap() == .prompt)
        #expect(form.quietLine == "Describe the picture.")
        form.content.kind = .video
        #expect(form.quietLine == "Describe the video.")
        // First the description, then the people.
        form.content.photos = [.preview(.red)]
        #expect(form.quietLine == "Describe the video.")
        form.content.prompt = "Wave"
        #expect(form.quietLine == "Confirm that everyone in the photo agrees.")
        #expect(form.gap == .consent)
        #expect(!form.canMake)
    }
    
    @Test
    func theLimitsAreThoseOfTheServer() async throws {
        let form = await form(.init(scope: .inbox, kind: .meme, prompt: "Jonah", lettering: String(repeating: "A", count: 49)))
        let box = try #require(form.kind?.boxes.last)
        #expect(form.counter(for: box) == nil)
        form.content.lettering += "A"
        #expect(form.counter(for: box) == "20 left")
        // One on the screen, five to the server.
        form.content.lettering = String(repeating: "A", count: 66) + "👨‍👩‍👧"
        #expect(form.counter(for: box) == "\((-1).formatted()) left")
        #expect(form.quietLine == "Shorten the words on the meme.")
        #expect(!form.canMake)
        form.content.prompt = String(repeating: "A", count: 201)
        #expect(form.quietLine == "Shorten the description to continue.")
        form.content.kind = .image
        #expect(form.quietLine == nil)
        #expect(form.canMake)
    }
    
    @Test
    func somethingFromAPhotoWaitsForIt() async {
        let form = await form(.init(scope: .inbox, prompt: "In space", needsPhoto: true))
        #expect(!form.canMake)
        form.content.photos = [.preview(.red)]
        form.content.isAgreed = true
        #expect(form.canMake)
    }
    
    @Test
    func withoutItsPhotoItIsLikeAnyOther() async throws {
        let form = await form(.init(scope: .inbox, prompt: "In space", photos: [.preview(.red)], needsPhoto: true),
                              list: Self.list(Self.olderMeme, Self.picture(), Self.video))
        #expect(form.offeredKinds.map(\.id) == [.image, .video])
        try form.removePhoto(#require(form.usedPhotos.first))
        #expect(form.offeredKinds.map(\.id) == [.meme, .image, .video])
        #expect(form.canMake)
    }
    
    // MARK: - What it can be like
    
    /// 15 seconds are in the design, and too long for this server.
    @Test
    func theLengthsAreThoseThatTheServerMakes() async {
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave"))
        #expect(form.lengths == [5, 10])
        // Such as one that was made before.
        form.content.seconds = 8
        #expect(form.lengths == [5, 8, 10])
        form.content.kind = .image
        #expect(form.lengths.isEmpty)
    }
    
    @Test
    func theButtonSaysWhatItWillBeLike() async {
        let form = await form()
        #expect(WitlyMakeOptionsView.summary(of: form) == "Square")
        form.content.kind = .video
        #expect(WitlyMakeOptionsView.summary(of: form) == "5 sec · Tall")
        form.content.photos = [.preview(.red)]
        #expect(WitlyMakeOptionsView.summary(of: form) == "5 sec · Photo shape")
        form.content.kind = .image
        #expect(WitlyMakeOptionsView.summary(of: form) == "Same as photo")
        form.content.aspectRatio = WitlyMakeShape.wide.rawValue
        #expect(WitlyMakeOptionsView.summary(of: form) == "Wide")
        
        // With another photo it is like that one, until a shape is chosen again.
        form.content.photos = []
        #expect(WitlyMakeOptionsView.summary(of: form) == "Square")
    }
    
    @Test
    func aSinglePhotoGivesItsPlaceToTheNext() async {
        let data = WitlyCreationPhoto.preview(.blue).data
        let first = WitlyCreationPhoto.preview(.red)
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave", photos: [first]))
        form.content.isAgreed = true
        await form.addPhoto(data)
        #expect(form.content.photos.count == 1)
        #expect(form.content.photos.first != first)
        #expect(!form.content.isAgreed)
        
        // A picture takes more of them.
        form.content.kind = .image
        await form.addPhoto(data)
        #expect(form.content.photos.count == 2)
    }
    
    // MARK: - The people in the photos
    
    @Test
    func anotherPhotoTakesTheTickAway() async {
        let first = WitlyCreationPhoto.preview(.red)
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [first]))
        form.content.isAgreed = true
        form.content.prompt = "Mars"
        #expect(form.content.isAgreed)
        
        form.content.photos.append(.preview(.blue))
        #expect(!form.content.isAgreed)
        #expect(form.explainGap() == .consent)
        #expect(form.quietLine == "Confirm that everyone in the photos agrees.")
        
        form.content.isAgreed = true
        form.content.photos.removeLast()
        #expect(!form.content.isAgreed)
    }
    
    @Test
    func aVideoOfTheFirstPhotoIsAskedForAgain() async {
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red), .preview(.blue)]))
        form.content.isAgreed = true
        form.content.kind = .video
        #expect(form.usedPhotos.count == 1)
        #expect(!form.content.isAgreed)
        #expect(form.remainingPhotos == 0)
        
        // With one photo both kinds use the same, so nothing changed.
        form.content.photos.removeLast()
        form.content.isAgreed = true
        form.content.kind = .image
        #expect(form.content.isAgreed)
    }
    
    // MARK: - Making
    
    @Test
    func theOrderHasWhatWasOnTheScreen() async throws {
        let service = FakeMakeService()
        let draft = WitlyCreationDraft(scope: .room(id: "!sam:example.com"), kind: .meme, prompt: " Jonah on stage ", lettering: "JUST ONE SONG…\n", requestID: "r1")
        let form = await form(draft, service: service)
        #expect(await form.make() != nil)
        let orderID = try #require(await service.orders.first?.orderID)
        #expect(await service.orders == [.init(kind: .meme, prompt: "Jonah on stage", lettering: "JUST ONE SONG…", photoIDs: [], aspectRatio: "1:1",
                                               roomID: "!sam:example.com", requestID: "r1", agreedCredits: 1000, orderID: orderID)])
        
        // It closes now, so nothing more can be ordered.
        #expect(!form.canMake)
        #expect(await form.make() == nil)
        
        // Words that were typed for a meme don't go with a picture.
        let other = await self.form(draft, service: service)
        other.content.kind = .image
        #expect(await other.make() != nil)
        #expect(await service.orders.count == 2)
        let picture = try #require(await service.orders.last)
        #expect(picture.lettering == nil)
        #expect(picture.agreedCredits == 1000)
    }
    
    @Test
    func aNewPriceIsShownAndSentTheNextTime() async {
        let service = FakeMakeService()
        await service.refuse(with: Self.newPrice(17500, seconds: 5))
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave", photos: [.preview(.red)]), service: service)
        form.content.isAgreed = true
        let content = form.content
        
        #expect(await form.make() == nil)
        #expect(form.changeLine == "The price changed to \(17500.formatted()) credits. Nothing was used.")
        #expect(form.price == .init(credits: 17500, seconds: 5))
        #expect(form.problem == nil)
        #expect(form.canMake)
        #expect(form.content.prompt == content.prompt && form.content.photos == content.photos && form.content.isAgreed)
        
        // Refused again, with a newer one.
        await service.refuse(with: Self.newPrice(18000, seconds: 5))
        #expect(await form.make() == nil)
        #expect(form.changedPriceLine == "The price changed to \(18000.formatted()) credits. Nothing was used.")
        
        await service.refuse(with: nil)
        #expect(await form.make() != nil)
        #expect(form.changedPriceLine == nil)
        #expect(await service.orders.map(\.agreedCredits) == [15000, 17500, 18000])
    }
    
    @Test
    func theLengthBecomesTheOneOfTheNewPrice() async {
        let service = FakeMakeService()
        await service.refuse(with: Self.newPrice(14000, seconds: 4))
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave"), service: service)
        #expect(await form.make() == nil)
        #expect(form.seconds == 4)
        #expect(form.changedPriceLine != nil)
        // The other lengths follow from it.
        form.content.seconds = 6
        #expect(form.price == .init(credits: 21000, seconds: 6))
        // A picture costs what it did.
        form.content.kind = .image
        #expect(form.price == .init(credits: 1000))
    }
    
    @Test
    func anyChangeTakesTheLineAway() async {
        let changes: [(inout WitlyMakeForm.Content) -> Void] = [{ $0.prompt += "!" }, { $0.kind = .image }, { $0.seconds = 8 }, { $0.photos = [.preview(.red)] },
                                                                { $0.aspectRatio = "1:1" }, { $0.isAgreed = true }]
        for change in changes {
            let service = FakeMakeService()
            await service.refuse(with: Self.newPrice(17500, seconds: 5))
            let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave"), service: service)
            #expect(await form.make() == nil)
            #expect(form.changedPriceLine != nil)
            change(&form.content)
            #expect(form.changedPriceLine == nil)
        }
    }
    
    @Test
    func aNewPriceThatIsTooHighOnlySaysWhatIsShort() async {
        let service = FakeMakeService()
        await service.refuse(with: Self.newPrice(17500, seconds: 5))
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave"), credits: 16000, service: service)
        #expect(await form.make() == nil)
        #expect(form.balance == .short(by: 1500))
        #expect(form.changeLine == nil)
        #expect(!form.canMake)
    }
    
    @Test(arguments: [("still_busy", 429, WitlyCreationProblem.busy), ("still_uploading", 429, .stillUploading), (nil, 422, .failed)]
        as [(String?, Int, WitlyCreationProblem)])
    func aRefusalKeepsEverything(code: String?, status: Int, problem: WitlyCreationProblem) async {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: status, detail: "", code: code))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(problem))
        #expect(form.canMake)
        form.content.prompt = "Mars"
        #expect(form.problem == nil)
    }
    
    /// Two are made at the same time, also when they were started somewhere else.
    @Test
    func withTwoBeingMadeMakeWaits() async {
        let service = FakeMakeService()
        await service.addFromAnotherDevice(prompt: "Sun")
        let store = WitlyCreationStore(service: service)
        let credits = WitlyCredits { .init(tokensRemaining: 50000, tokensAllocated: 2_000_000) }
        await store.refresh()
        await credits.refresh()
        let form = WitlyMakeForm(draft: .init(scope: .inbox, prompt: "Moon"), store: store, credits: credits, retryDelay: .zero)
        #expect(form.canMake)
        
        await service.addFromAnotherDevice(prompt: "Sun")
        await store.refresh()
        #expect(form.isBusy)
        #expect(form.notice == .problem(.busy))
        #expect(WitlyMakeNews.says(.problem(.busy)))
        #expect(!form.canTry)
        #expect(await form.make() == nil)
        // Other words don't help.
        form.content.prompt = "Mars"
        #expect(form.notice == .problem(.busy))
        #expect(await service.orders.isEmpty)
        
        // It comes back by itself.
        await service.finishAll(credits: 1000)
        await store.refresh()
        #expect(form.notice == nil)
        #expect(form.canMake)
    }
    
    /// Nothing was ordered yet, so this isn't an order without an answer.
    @Test
    func withoutAConnectionThePhotosAreNotSentAndEverythingStays() async {
        let service = FakeMakeService()
        await service.refuseUploads(with: AGChatAPIError(status: -1, detail: ""))
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red)]), service: service)
        form.content.isAgreed = true
        #expect(await form.make() == nil)
        #expect(form.notice == .noSignal)
        #expect(!form.isUnsettled)
        #expect(form.canMake, "Try again does the same")
        #expect(form.content.prompt == "Moon" && form.content.photos.count == 1 && form.content.isAgreed)
        #expect(await service.orders.isEmpty)
        
        await service.refuseUploads(with: nil)
        #expect(await form.make() != nil)
        #expect(await service.orders.count == 1)
    }
    
    /// The server doesn't say which kinds the limit is for, only that this one was refused.
    @Test(arguments: [("daily_limit", WitlyCreationProblem.dailyLimit), ("total_limit", .totalLimit)] as [(String, WitlyCreationProblem)])
    func makeIsOffForTheKindWhoseLimitIsReached(code: String, problem: WitlyCreationProblem) async {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: 429, detail: "", code: code))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(problem))
        #expect(!form.canMake)
        // Other words don't help.
        form.content.prompt = "Mars"
        #expect(form.notice == .problem(problem))
        #expect(!form.canMake)
        #expect(await form.make() == nil)
        #expect(await service.orders.count == 1)
        
        form.content.kind = .video
        #expect(form.notice == nil)
        #expect(form.canMake)
        form.content.kind = .image
        #expect(form.notice == .problem(problem))
        #expect(!form.canMake)
        
        form.content.kind = .video
        await service.refuse(with: nil)
        #expect(await form.make() != nil)
    }
    
    /// The server counts the last 24 hours, so there can be room again while the sheet is open.
    @Test(arguments: [false, true])
    func afterAWhileItCanBeTriedAgainWithEverythingStillThere(isAboutPhotos: Bool) async throws {
        let service = FakeMakeService()
        if isAboutPhotos {
            await service.refuseUploads(with: AGChatAPIError(status: 429, detail: "", code: "too_many_photos"))
        } else {
            await service.refuse(with: AGChatAPIError(status: 429, detail: "", code: "daily_limit"))
        }
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red)]), service: service, limitPause: .milliseconds(50))
        form.content.isAgreed = true
        #expect(await form.make() == nil)
        try await waitUntil { form.notice == nil }
        #expect(form.canMake)
        #expect(form.content.prompt == "Moon")
        #expect(form.content.photos.count == 1)
        #expect(form.content.isAgreed)
        
        await service.refuse(with: nil)
        await service.refuseUploads(with: nil)
        #expect(await form.make() != nil)
    }
    
    /// That limit is about photos and not about a kind.
    @Test
    func withTooManyPhotosTodayItCanStillBeMadeWithoutThem() async {
        let service = FakeMakeService()
        await service.refuseUploads(with: AGChatAPIError(status: 429, detail: "", code: "too_many_photos"))
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red)]), service: service)
        form.content.isAgreed = true
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(.dailyLimit))
        #expect(!form.canMake)
        form.content.prompt = "Mars"
        #expect(!form.canMake)
        
        form.content.photos = []
        #expect(form.notice == nil)
        #expect(form.canMake)
        #expect(await form.make() != nil)
    }
    
    @Test
    func cancellingWhileItStartsStopsIt() async throws {
        let service = FakeMakeService()
        await service.hold()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        let making = Task { await form.make() }
        try await waitUntil { form.isStarting }
        #expect(!form.canMake)
        #expect(await form.make() == nil)
        try await waitFor { await service.orders.count == 1 }
        let cancelling = Task { await form.cancel() }
        try await waitUntil { form.isCancelling }
        await service.release()
        #expect(await making.value == nil)
        #expect(await cancelling.value)
        #expect(await service.orders.count == 1)
        #expect(await service.deleted == ["1"])
        #expect(form.notice == nil)
    }
    
    @Test
    func nothingIsUploadedOrOrderedAfterCancel() async throws {
        let service = FakeMakeService()
        await service.hold()
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red), .preview(.blue)]), service: service)
        form.content.isAgreed = true
        let making = Task { await form.make() }
        try await waitFor { await service.uploads == 1 }
        // The sheet closes at once.
        #expect(await form.cancel())
        await service.release()
        #expect(await making.value == nil)
        #expect(await service.uploads == 1)
        #expect(await service.orders.isEmpty)
        #expect(await service.deleted.isEmpty)
    }
    
    /// Without its request it would be ordered once more.
    @Test
    func anUnknownRequestIsNotOrderedAgainAfterCancel() async throws {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: 404, detail: "", code: "unknown_request"))
        await service.hold()
        let form = await form(.init(scope: .inbox, prompt: "Moon", requestID: "r1"), service: service)
        let making = Task { await form.make() }
        try await waitFor { await service.orders.count == 1 }
        let cancelling = Task { await form.cancel() }
        try await waitUntil { form.isCancelling }
        await service.release()
        #expect(await making.value == nil)
        #expect(await cancelling.value)
        #expect(await service.orders.count == 1)
    }
    
    @Test(arguments: [(2, true), (3, false)])
    func stoppingIsTriedAgainAndSaysWhenItFails(failures: Int, stops: Bool) async throws {
        let service = FakeMakeService()
        await service.hold()
        await service.failDeleting(times: failures)
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        let making = Task { await form.make() }
        try await waitFor { await service.orders.count == 1 }
        let cancelling = Task { await form.cancel() }
        try await waitUntil { form.isCancelling }
        await service.release()
        #expect(await making.value == nil)
        #expect(await cancelling.value == stops)
        #expect(form.notice == (stops ? nil : .notCancelled))
        // Its page says the rest.
        #expect(form.notStoppedID == (stops ? nil : "1"))
        #expect(WitlyMakeFormNotice.notice(of: form) == nil)
        #expect(await service.deleted == (stops ? ["1"] : []))
        if !stops {
            // The user knows now, so Cancel closes the sheet. Make can't order another.
            #expect(!form.canMake)
            #expect(await form.cancel())
        }
    }
    
    // MARK: - An answer that is lost
    
    /// An older server doesn't say which order something came from.
    @Test(arguments: [true, false])
    func anOrderWithoutAnAnswerIsFound(hasOrderIDs: Bool) async {
        let service = FakeMakeService()
        await service.listOrderIDs(hasOrderIDs)
        await service.loseAnswer()
        let form = await form(.init(scope: .inbox, kind: .meme, prompt: "Jonah", lettering: "JUST  ONE\nSONG"), service: service)
        #expect(await form.make()?.id == "1")
        #expect(await service.orders.count == 1)
        #expect(form.notice == nil)
        #expect(!form.canMake)
    }
    
    /// Such as one with the same words that was there before.
    @Test
    func onlyANewOneIsTakenForTheLostOrder() async {
        let service = FakeMakeService()
        await service.listOrderIDs(false)
        let first = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await first.make()?.id == "1")
        
        await service.refuse(with: AGChatAPIError(status: -1, detail: ""))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await form.make() == nil)
        #expect(form.notice == .noAnswer)
        #expect(!form.canMake)
    }
    
    /// The same words were ordered on another device meanwhile.
    @Test
    func theOneOfAnotherOrderIsNotTaken() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        await service.addFromAnotherDevice(prompt: "Moon")
        await service.loseOrders(1)
        #expect(await form.make()?.id == "2")
        #expect(await service.orders.count == 2)
    }
    
    @Test
    func nothingCanBeOrderedUntilTheLostOrderIsKnown() async {
        let service = FakeMakeService()
        await service.loseAnswer()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        await service.disconnect()
        #expect(await form.make() == nil)
        #expect(form.notice == .noAnswer)
        #expect(form.isUnsettled)
        #expect(!form.canMake)
        form.content.prompt = "Mars"
        #expect(form.notice == .noAnswer)
        #expect(!form.canMake)
        
        #expect(await form.findLostOrder() == nil)
        #expect(form.notice == .noAnswer)
        await service.connect()
        #expect(await form.findLostOrder()?.id == "1")
        #expect(await service.orders.count == 1)
    }
    
    /// The server knows it by its ID, so it isn't made or charged twice.
    @Test
    func anOrderThatIsNotThereIsSentOnceMoreAsItWas() async throws {
        let service = FakeMakeService()
        await service.loseOrders(1)
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave", photos: [.preview(.red)]), service: service)
        form.content.isAgreed = true
        #expect(await form.make()?.id == "1")
        let orders = await service.orders
        try #require(orders.count == 2)
        #expect(orders[0].orderID != nil)
        #expect(orders[0] == orders[1])
        #expect(await service.uploads == 1)
        #expect(form.notice == nil)
    }
    
    /// The list doesn't have it, but it may still arrive.
    @Test
    func anOrderStaysOpenUntilItIsAnswered() async throws {
        let service = FakeMakeService()
        await service.loseOrders(2)
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await form.make() == nil)
        #expect(await service.orders.count == 2)
        #expect(form.notice == .noAnswer)
        #expect(form.isLocked)
        #expect(!form.canMake)
        #expect(await form.make() == nil)
        #expect(await form.findLostOrder()?.id == "1")
        let orders = await service.orders
        try #require(orders.count == 3)
        #expect(orders.allSatisfy { $0 == orders[0] })
    }
    
    /// The user did that on another device.
    @Test
    func anOrderWhoseCreationWasDeletedIsOver() async throws {
        let service = FakeMakeService()
        await service.loseOrders(1)
        await service.refuse(with: AGChatAPIError(status: 410, detail: "", code: "creation_deleted"))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await form.make() == nil)
        #expect(await service.orders.count == 2)
        #expect(form.notice == nil)
        #expect(form.canMake)
        await service.refuse(with: nil)
        #expect(await form.make() != nil)
        let orders = await service.orders
        try #require(orders.count == 3)
        #expect(orders[2].orderID != orders[0].orderID)
    }
    
    @Test
    func tryAgainSendsTheSameOrder() async throws {
        let service = FakeMakeService()
        await service.loseOrders(1)
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        await service.disconnect()
        #expect(await form.make() == nil)
        #expect(form.notice == .noAnswer)
        #expect(await service.orders.count == 1)
        // A photo that was still loading can change it all the same.
        form.content.photos = [.preview(.red)]
        await service.connect()
        #expect(await form.findLostOrder()?.id == "1")
        let orders = await service.orders
        try #require(orders.count == 2)
        #expect(orders[0] == orders[1])
    }
    
    /// The user paid for it.
    @Test(arguments: [1000, nil] as [Int?])
    func cancelKeepsWhatIsAlreadyMade(credits: Int?) async {
        let service = FakeMakeService()
        await service.loseAnswer()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        await service.disconnect()
        #expect(await form.make() == nil)
        await service.finishAll(credits: credits)
        await service.connect()
        #expect(await !form.cancel())
        #expect(form.notice == .alreadyMade(isCharged: credits != nil))
        #expect(form.notStoppedID == "1")
        #expect(await service.deleted.isEmpty)
        #expect(form.isLocked)
        #expect(!form.isUnsettled)
        #expect(!form.canMake)
        // The user knows now, so Cancel closes the sheet.
        #expect(await form.cancel())
        #expect(await service.deleted.isEmpty)
    }
    
    /// After the look at the list and before it could be stopped.
    @Test
    func cancelKeepsWhatIsMadeJustThen() async throws {
        let service = FakeMakeService()
        await service.hold()
        await service.finishBeforeCancel()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        let making = Task { await form.make() }
        try await waitFor { await service.orders.count == 1 }
        let cancelling = Task { await form.cancel() }
        try await waitUntil { form.isCancelling }
        await service.release()
        #expect(await making.value == nil)
        #expect(await !cancelling.value)
        #expect(form.notice == .alreadyMade(isCharged: true))
        #expect(await service.deleted.isEmpty)
    }
    
    @Test
    func cancelDoesNotWaitForAConnectionThatHangs() async throws {
        let service = FakeMakeService()
        await service.hold()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service, cancelLimit: .milliseconds(50))
        let making = Task { await form.make() }
        try await waitFor { await service.orders.count == 1 }
        #expect(await !form.cancel())
        #expect(form.notice == .notCancelled)
        #expect(form.isLocked)
        // The card can be tapped, and the sheet closed.
        #expect(!form.isStarting)
        #expect(!form.isUnsettled)
        // It is stopped all the same once there is an answer.
        await service.release()
        #expect(await making.value == nil)
        #expect(await service.deleted == ["1"])
    }
    
    @Test
    func onlyWhatCameOfCancelHasACard() {
        for problem in [.refused(.other), .photoUnreadable, .dailyLimit, .outOfCredits, .unavailable, .notNow, .failed, .busy] as [WitlyCreationProblem] {
            #expect(WitlyMakeNews.says(.problem(problem)))
        }
        #expect(WitlyMakeNews.says(.noSignal))
        #expect(WitlyMakeNews.says(.noAnswer))
        #expect(!WitlyMakeNews.says(.notCancelled))
        #expect(!WitlyMakeNews.says(.alreadyMade(isCharged: true)))
    }
    
    /// Otherwise the text that opens it has no link.
    @Test(arguments: [.notCancelled, .alreadyMade(isCharged: true), .alreadyMade(isCharged: false)] as [WitlyMakeForm.Notice])
    func theCardsAfterCancelNameYourCreations(notice: WitlyMakeForm.Notice) {
        #expect(WitlyMakeNotice.texts(of: notice).message?.contains(UntranslatedL10n.screenWitlyCreationsTitle) == true)
    }
    
    /// Some of these texts are today's, with straight ones.
    @Test(arguments: [.refused(.underAge), .refused(.sexual), .refused(.harmful), .refused(.deceptive), .refused(.other), .failed, .modelError, .tookTooLong,
                      .photoGone, .photoUnreadable, .photoTooSmall, .photoTooNarrow, .photoTooLarge, .busy, .stillUploading, .dailyLimit, .totalLimit,
                      .outOfCredits, .unavailable, .expired] as [WitlyCreationProblem], WitlyCreationKind.allCases)
    func theCardsHaveCurlyApostrophes(problem: WitlyCreationProblem, kind: WitlyCreationKind) {
        let texts = WitlyMakeNotice.texts(of: .problem(problem), kind: kind)
        #expect(!texts.title.contains("'"))
        #expect(texts.message?.contains("'") == false)
    }
    
    @Test
    func theCardForTheDailyLimitKeepsItsWords() {
        let texts = WitlyMakeNotice.texts(of: .problem(.dailyLimit))
        #expect(texts.title == "That’s all for today")
        #expect(texts.message == WitlyCreationProblem.dailyLimit.message.replacing("'", with: "’"))
    }
    
    @Test
    func onlyALostOrderSaysThatItMayHaveGoneThrough() {
        #expect(WitlyMakeNotice.texts(of: .noSignal).message == nil)
        #expect(WitlyMakeNotice.texts(of: .noAnswer).message != nil)
    }
    
    @Test(arguments: [(#", "order_id": "6f0c2f0e-6c0b-4b57-9a53-0d1f5a3f7c11""#, true), (#", "order_id": null"#, true), ("", false)])
    func theListSaysWhetherItHasOrderIDs(field: String, hasOrderIDs: Bool) throws {
        let json = #"{"creations": [{"id": "1", "kind": "image", "status": "queued", "created_at": "2026-12-30T09:00:00Z"\#(field)}]}"#
        let list = try AGChatAPIClient.jsonDecoder.decode(WitlyCreationList.self, from: Data(json.utf8))
        #expect(list.hasOrderIDs == hasOrderIDs)
        #expect(list.creations.count == 1)
        let order = WitlyCreationOrder(kind: .image, prompt: "", photoIDs: [], orderID: UUID(uuidString: "6F0C2F0E-6C0B-4B57-9A53-0D1F5A3F7C11"))
        #expect(try order.hasID(of: #require(list.creations.first)) == field.contains("6f0c"))
    }
    
    /// Nothing was stored then, so the next tap is a new order.
    @Test
    func anAnsweredOrderIsNotSentAgain() async throws {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: 429, detail: "", code: "still_busy"))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await form.make() == nil)
        #expect(await service.orders.count == 1)
        await service.refuse(with: nil)
        #expect(await form.make() != nil)
        let orders = await service.orders
        try #require(orders.count == 2)
        #expect(orders[0].orderID != orders[1].orderID)
    }
    
    /// A server can lose the answer and refuse the repeated order, such as for a new price.
    @Test
    func aRefusalOfTheRepeatedOrderIsSaid() async {
        let service = FakeMakeService()
        await service.loseOrders(1)
        await service.refuse(with: Self.newPrice(17500, seconds: 5))
        let form = await form(.init(scope: .inbox, kind: .video, prompt: "Wave"), service: service)
        #expect(await form.make() == nil)
        #expect(await service.orders.count == 2)
        #expect(form.price == .init(credits: 17500, seconds: 5))
        #expect(form.changedPriceLine != nil)
        #expect(form.canMake)
    }
    
    @Test
    func aLostOrderIsNotSentAgainAfterCancel() async {
        let service = FakeMakeService()
        await service.loseOrders(1)
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        await service.disconnect()
        #expect(await form.make() == nil)
        await service.connect()
        #expect(await form.cancel())
        #expect(await service.orders.count == 1)
    }
    
    @Test
    func theOrderIDIsSentAsText() throws {
        let id = try #require(UUID(uuidString: "6F0C2F0E-6C0B-4B57-9A53-0D1F5A3F7C11"))
        let order = WitlyCreationOrder(kind: .image, prompt: "Moon", photoIDs: [], orderID: id)
        #expect(order.jsonObject["order_id"] as? String == "6f0c2f0e-6c0b-4b57-9a53-0d1f5a3f7c11")
        #expect(WitlyCreationOrder(kind: .image, prompt: "Moon", photoIDs: []).jsonObject["order_id"] == nil)
    }
    
    @Test
    func cancellingALostOrderStopsItOrSaysThatItCouldNot() async {
        for isConnected in [true, false] {
            let service = FakeMakeService()
            await service.loseAnswer()
            let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
            await service.disconnect()
            #expect(await form.make() == nil)
            if isConnected {
                await service.connect()
            }
            #expect(await form.cancel() == isConnected)
            #expect(form.notice == (isConnected ? nil : .notCancelled))
            // Nobody knows whether there is one, so there is no page for it, and the sheet says so itself.
            #expect(form.notStoppedID == nil)
            #expect(WitlyMakeFormNotice.notice(of: form) == form.notice)
            #expect(await service.deleted == (isConnected ? ["1"] : []))
        }
    }
    
    /// The store forgets the kinds then.
    @Test
    func theFormStaysWhenMakingIsSwitchedOffMeanwhile() async {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: 503, detail: ""))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await form.make() == nil)
        #expect(form.problem == .unavailable)
        #expect(form.kind?.id == .image)
    }
    
    @Test
    func tooFewCreditsAreSaidByThePrice() async {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: 402, detail: "", code: "credit_exceeded"))
        var left = 5000
        let credits = WitlyCredits { .init(tokensRemaining: left, tokensAllocated: 2_000_000) }
        let store = WitlyCreationStore(service: service)
        await store.refresh()
        await credits.refresh()
        let form = WitlyMakeForm(draft: .init(scope: .inbox, prompt: "Moon"), store: store, credits: credits, retryDelay: .zero)
        
        left = 400
        #expect(await form.make() == nil)
        #expect(form.balance == .short(by: 600))
        #expect(form.problem == nil)
    }
    
    /// The server counts what is being made too.
    @Test
    func whatIsBeingMadeTakesItsCreditsAlready() async {
        let service = FakeMakeService()
        let video = WitlyCreationDraft(scope: .inbox, kind: .video, prompt: "Wave")
        let first = await form(video, credits: 31000, service: service)
        #expect(first.balance == .largeShare(left: 16000))
        #expect(await first.make() != nil)
        
        let second = await form(video, credits: 31000, service: service)
        #expect(second.creditsLeft == 16000)
        #expect(second.balance == .largeShare(left: 1000))
        #expect(await second.make() != nil)
        let third = await form(video, credits: 31000, service: service)
        #expect(third.balance == .short(by: 14000))
        #expect(!third.canMake)
    }
    
    @Test
    func aRefusalForCreditsIsNotContradicted() async {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: 402, detail: "", code: "credit_exceeded"))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), credits: 5000, service: service)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(.outOfCredits))
        #expect(form.balance == .unknown)
        // Nothing costs less than a picture.
        #expect(WitlyMakeNotice.texts(of: .problem(.outOfCredits), kind: .image).message == "This costs more credits than you have left.")
    }
    
    /// The card promises that it can't be made, so Make is off for as long as it shows.
    @Test
    func makeIsOffWhileTheCardSaysThatThereAreNotEnoughCredits() async {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: 402, detail: "", code: "credit_exceeded"))
        var left: Int? = 50000
        let credits = WitlyCredits { .init(tokensRemaining: left, tokensAllocated: 2_000_000) }
        let store = WitlyCreationStore(service: service)
        await store.refresh()
        await credits.refresh()
        let form = WitlyMakeForm(draft: .init(scope: .inbox, kind: .video, prompt: "Wave"), store: store, credits: credits, retryDelay: .zero)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(.outOfCredits))
        #expect(!form.canMake)
        // Other words cost the same.
        form.content.prompt = "Dance"
        #expect(form.notice == .problem(.outOfCredits))
        #expect(!form.canMake)
        #expect(await form.make() == nil)
        #expect(await service.orders.count == 1)
        
        form.content.seconds = 3
        #expect(form.notice == nil)
        #expect(form.canMake)
        form.content.seconds = 5
        #expect(!form.canMake)
        form.content.kind = .image
        #expect(form.notice == nil)
        #expect(form.canMake)
        
        form.content.kind = .video
        #expect(!form.canMake)
        left = 90000
        await credits.refresh()
        #expect(form.notice == nil)
        #expect(form.canMake)
    }
    
    @Test
    func withoutABalanceAnyChangeEndsARefusalForCredits() async {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: 402, detail: "", code: "credit_exceeded"))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), credits: nil, service: service)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(.outOfCredits))
        #expect(!form.canMake)
        form.content.prompt = "Mars"
        #expect(form.notice == nil)
        #expect(form.canMake)
    }
    
    @Test(arguments: [(DynamicTypeSize.large, "5 sec · Options"), (.accessibility1, "5 sec\nOptions")])
    func noLineOfLargeTextEndsInADot(size: DynamicTypeSize, text: String) {
        #expect("5 sec · Options".witlyParts(at: size) == text)
    }
    
    @Test
    func aPhotoThatCanNotBeReadIsNotAdded() async {
        let form = await form(.init(scope: .inbox, prompt: "Moon"))
        await form.addPhoto(Data("no photo".utf8))
        #expect(form.content.photos.isEmpty)
        #expect(form.notice == .problem(.photoUnreadable))
        #expect(form.canMake)
    }
    
    @Test
    func theSheetIsOffWithoutItsSwitch() {
        #expect(!WitlyRedesign.showsMakeSheet)
    }
    
    // MARK: - Private
    
    private func waitFor(_ condition: () async -> Bool) async throws {
        for _ in 0..<500 {
            if await condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Waited too long")
    }
    
    private func form(_ draft: WitlyCreationDraft = .init(scope: .inbox), credits left: Int? = 2_000_000, list: String? = nil,
                      service: FakeMakeService = .init(), cancelLimit: Duration = .seconds(5),
                      limitPause: Duration = WitlyMakeForm.limitPause, readingLimit: Duration = WitlyMakeForm.readingLimit) async -> WitlyMakeForm {
        if let list {
            await service.list(list)
        }
        let store = WitlyCreationStore(service: service)
        let credits = WitlyCredits { .init(tokensRemaining: left, tokensAllocated: left.map { max($0, 1) }) }
        await store.refresh()
        await credits.refresh()
        return WitlyMakeForm(draft: draft, store: store, credits: credits, retryDelay: .milliseconds(1), cancelLimit: cancelLimit,
                             priceReadingTime: .zero, limitPause: limitPause, readingLimit: readingLimit)
    }
    
    private static func newPrice(_ credits: Int, seconds: Int?) -> AGChatAPIError {
        .init(status: 409, detail: "", code: "price_first", price: .init(credits: credits, seconds: seconds))
    }
    
    fileprivate static func picture() -> String {
        """
        {"kind": "image", "name": "Picture", "icon": "photo", "credits": 1000, "credits_per_second": null, "boxes": [{"field": "prompt", "max_chars": 2000}],
         "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 4, "seconds": null}
        """
    }
    
    /// Of a server that makes no meme from a photo.
    fileprivate static let olderMeme = """
    {"kind": "meme", "name": "Meme", "icon": "face.smiling", "credits": 1000, "credits_per_second": null,
     "boxes": [{"field": "prompt", "max_chars": 200}, {"field": "lettering", "max_chars": 70}],
     "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 0, "seconds": null}
    """
    
    private static let video = """
    {"kind": "video", "name": "Video", "icon": "video", "credits": null, "credits_per_second": 3000, "boxes": [{"field": "prompt", "max_chars": 2000}],
     "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "9:16", "shape_from_photo": true, "max_photos": 1,
     "seconds": {"min": 3, "max": 10, "default": 5}}
    """
    
    fileprivate static func list(_ kinds: String...) -> String {
        #"{"creations": [], "kinds": ["image"], "kind_details": [\#(kinds.joined(separator: ","))]}"#
    }
}

/// Photos that are chosen in the sheet.
extension WitlyMakeFormTests {
    // MARK: - The newest photos
    
    @Test
    func theNewestPhotosAreOnlyThereOnceTheyWereAllowed() async {
        let library = WitlyMadeUpPhotoLibrary(access: .notAsked, answer: .full)
        let photos = WitlyMakePhotos(library: library)
        await photos.load()
        #expect(photos.newest.isEmpty)
        
        library.access = .limited
        await photos.load()
        #expect(photos.newest.map(\.id) == ["0", "1", "2", "3"])
        #expect(library.askedCount == 0, "Nothing here asks")
    }
    
    @Test
    func aPhotoIsNotOfferedTwice() async throws {
        let photos = WitlyMakePhotos(library: WitlyMadeUpPhotoLibrary(access: .full))
        await photos.load()
        let form = await form(.init(scope: .inbox, prompt: "Moon"))
        photos.tap(photos.newest[1], for: form)
        #expect(photos.isReading(photos.newest[1]))
        #expect(!form.canMake)
        try await waitUntil { form.usedPhotos.count == 1 && photos.readingCount == 0 }
        #expect(photos.offered(besides: form.usedPhotos).map(\.id) == ["0", "2", "3"])
        #expect(!form.content.isAgreed)
        
        form.removePhoto(form.usedPhotos[0])
        #expect(photos.offered(besides: form.usedPhotos).map(\.id) == ["0", "1", "2", "3"])
    }
    
    @Test
    func aSecondTapStopsAPhotoThatTakesLong() async throws {
        let photos = WitlyMakePhotos(library: WitlyMadeUpPhotoLibrary(access: .full, reading: .endless))
        await photos.load()
        let form = await form(.init(scope: .inbox, prompt: "Moon"))
        photos.tap(photos.newest[0], for: form)
        #expect(!form.canMake)
        photos.tap(photos.newest[0], for: form)
        try await waitUntil { !form.isReadingPhoto }
        #expect(photos.readingCount == 0)
        #expect(form.usedPhotos.isEmpty)
        #expect(form.notice == nil, "The user stopped it")
        #expect(form.canMake)
    }
    
    // MARK: - While a photo is read
    
    /// It would be made and charged without it.
    @Test
    func makeWaitsForAChosenPhoto() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(form.canMake)
        let (arrivals, arrival) = AsyncStream.makeStream(of: Data.self)
        let reading = form.readPhotos([{
            for await data in arrivals {
                return data
            }
            return nil
        }])
        // From the moment it is chosen.
        #expect(form.isReadingPhoto)
        #expect(!form.canTry)
        #expect(form.explainGap() == nil)
        #expect(await form.make() == nil)
        #expect(form.offeredKinds.map(\.id) == [.meme, .image, .video])
        form.content.prompt = "Mars"
        #expect(await form.make() == nil)
        #expect(await service.orders.isEmpty)
        
        arrival.yield(WitlyCreationPhoto.preview(.red).data)
        #expect(await reading.value.count == 1)
        #expect(!form.isReadingPhoto)
        #expect(form.usedPhotos.count == 1)
        #expect(form.gap == .consent)
        #expect(await form.make() == nil)
        form.content.isAgreed = true
        #expect(await form.make() != nil)
        #expect(await service.orders.map(\.photoIDs) == [["photo1"]])
    }
    
    @Test
    func aPhotoThatFailsIsSaidBeforeAnythingIsMade() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        let reading = form.readPhotos([{ nil }])
        #expect(await form.make() == nil)
        #expect(await reading.value.isEmpty)
        #expect(form.notice == .problem(.photoUnreadable))
        #expect(form.canMake, "The user can see that it isn't there")
        #expect(await service.orders.isEmpty)
    }
    
    /// "Try again" would order and charge without the second photo, and nothing would have said so.
    @Test
    func aPhotoThatFailsAfterNoSignalIsSaid() async {
        let service = FakeMakeService()
        await service.refuseUploads(with: AGChatAPIError(status: -1, detail: ""))
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red)]), service: service)
        form.content.isAgreed = true
        #expect(await form.make() == nil)
        #expect(form.notice == .noSignal)
        
        let reading = form.readPhotos([{ nil }])
        #expect(form.notice == nil)
        #expect(!form.canMake)
        #expect(await reading.value.isEmpty)
        #expect(form.notice == .problem(.photoUnreadable))
        #expect(form.usedPhotos.count == 1)
        #expect(await service.orders.isEmpty)
    }
    
    @Test
    func oneThatFailsIsSaidThoughTheOthersAreThere() async {
        let form = await form(.init(scope: .inbox, prompt: "Moon"))
        let photo = WitlyCreationPhoto.preview(.red).data
        let reading = form.readPhotos([{ photo }, { nil }, { photo }])
        #expect(form.readingCount == 3)
        #expect(form.remainingPhotos == 1)
        #expect(await reading.value.count == 2)
        #expect(form.usedPhotos.count == 2)
        #expect(form.notice == .problem(.photoUnreadable))
    }
    
    @Test
    func aPhotoThatNeverComesFailsAfterAWhile() async {
        let form = await form(.init(scope: .inbox, prompt: "Moon"), readingLimit: .milliseconds(50))
        let reading = form.readPhotos([{
            try? await Task.sleep(for: .seconds(3600))
            return nil
        }])
        #expect(!form.canMake)
        #expect(await reading.value.isEmpty)
        #expect(form.notice == .problem(.photoUnreadable))
        #expect(form.canMake)
    }
    
    /// Those that a video doesn't use are kept for the picture, as always.
    @Test
    func anotherKindMeanwhileLosesNoPhoto() async {
        let form = await form(.init(scope: .inbox, prompt: "Moon"))
        let photo = WitlyCreationPhoto.preview(.red).data
        let reading = form.readPhotos([{ photo }, { photo }])
        form.content.kind = .video
        _ = await reading.value
        #expect(form.content.photos.count == 2)
        #expect(form.usedPhotos.count == 1)
        #expect(!form.content.isAgreed)
    }
}

// MARK: - Photos that couldn't be loaded

/// The line of the Make sheet about what a creation was made from, when that is changed or tried again.
@MainActor
struct WitlyMakeMissingPhotosTests {
    @Test
    func theLineAboutAMissingPhotoGoesOnceOneIsAdded() async {
        let form = await form(.init(scope: .inbox, prompt: "Moon", missingPhotos: .one))
        #expect(form.missingPhotosLine == "Your photo didn’t load. Add it again to use it.")
        #expect(form.canMake, "It can be made without.")
        #expect(form.quietLine == nil)
        form.content.prompt = "Two moons"
        #expect(form.missingPhotosLine != nil)
        
        form.content.photos.append(.preview(.red))
        #expect(form.missingPhotosLine == nil)
        form.content.photos = []
        #expect(form.missingPhotosLine == nil, "It doesn't come back.")
    }
    
    @Test
    func theLineAboutMissingPhotosIsOnlyThereForAKindWithPhotos() async {
        let photo = WitlyCreationPhoto.preview(.red)
        let service = FakeMakeService()
        await service.list(WitlyMakeFormTests.list(WitlyMakeFormTests.olderMeme, WitlyMakeFormTests.picture()))
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [photo], missingPhotos: .several), service: service)
        #expect(form.missingPhotosLine == "Some photos didn’t load. Add them again to use them.")
        form.removePhoto(photo)
        #expect(form.missingPhotosLine != nil, "Nothing was added.")
        form.content.kind = .meme
        #expect(form.kind?.id == .meme)
        #expect(form.missingPhotosLine == nil)
        
        #expect(await self.form(.init(scope: .inbox, prompt: "Moon")).missingPhotosLine == nil)
    }
    
    @Test("The line about a picture from words alone names the words only if there are some, and goes once a photo is added",
          arguments: [(false, "Moon", "Your picture didn’t load. This starts from your words."), (true, "Moon", "Your meme didn’t load. This starts from your words."),
                      (false, " \n", "Your picture didn’t load."), (true, "", "Your meme didn’t load.")])
    func theLineAboutAPictureFromWords(isMeme: Bool, prompt: String, line: String) async {
        for kind in [.image, .video] as [WitlyCreationKind] {
            let form = await form(.init(scope: .inbox, kind: kind, prompt: prompt, missingPhotos: .finished(isMeme: isMeme)))
            #expect(form.missingPhotosLine == line)
            form.content.prompt = "Two moons"
            #expect(form.missingPhotosLine == line, "It doesn't change while somebody types.")
            #expect(form.canMake, "It can be made without.")
            
            form.content.photos.append(.preview(.red))
            #expect(form.missingPhotosLine == nil)
            form.content.photos = []
            #expect(form.missingPhotosLine == nil, "It doesn't come back.")
        }
    }
    
    @Test("What is ordered then is the words alone")
    func onlyTheWordsAreOrdered() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon", missingPhotos: .finished(isMeme: false)), service: service)
        #expect(await form.make() != nil)
        #expect(await service.orders.map(\.prompt) == ["Moon"])
        #expect(await service.orders.map(\.photoIDs) == [[]])
    }
    
    @Test("The line about the finished picture goes once that is taken out, or another one is added", arguments: [false, true])
    func theLineAboutTheFinishedPicture(isTakenOut: Bool) async {
        let finished = WitlyCreationPhoto.preview(.red)
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [finished], missingPhotos: .replaced(wereSeveral: false)))
        #expect(form.missingPhotosLine == "Your own photo didn’t load. This starts from the finished picture.")
        form.content.isAgreed = true
        #expect(form.canMake)
        #expect(form.missingPhotosLine != nil)
        
        if isTakenOut {
            form.removePhoto(finished)
        } else {
            form.content.photos.append(.preview(.blue))
        }
        #expect(form.missingPhotosLine == nil)
        
        let several = await self.form(.init(scope: .inbox, prompt: "Moon", photos: [finished], missingPhotos: .replaced(wereSeveral: true)))
        #expect(several.missingPhotosLine == "Your own photos didn’t load. This starts from the finished picture.")
    }
    
    private func form(_ draft: WitlyCreationDraft, service: FakeMakeService = .init()) async -> WitlyMakeForm {
        let store = WitlyCreationStore(service: service)
        let credits = WitlyCredits { .init(tokensRemaining: 2_000_000, tokensAllocated: 2_000_000) }
        await store.refresh()
        await credits.refresh()
        return WitlyMakeForm(draft: draft, store: store, credits: credits, priceReadingTime: .zero)
    }
}

// MARK: - The words of a message

extension WitlyMakeFormTests {
    @Test("The words of a message fill only the description, can be changed there, and go to Witly only with Make")
    func wordsOfAMessage() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .room(id: "!a:b"), kind: .image), service: service)
        #expect(!form.isUsing(words: "One song"))
        form.use(words: "One song")
        #expect(form.content == .init(kind: .image, prompt: "One song", lettering: "", photos: []))
        #expect(form.isUsing(words: "One song"))
        #expect(await service.orders.isEmpty)
        
        form.content.prompt += " and a cape"
        #expect(!form.isUsing(words: "One song"), "They can be put there again")
        #expect(await form.make() != nil)
        #expect(await service.orders.map(\.prompt) == ["One song and a cape"])
        form.use(words: "Too late")
        #expect(form.content.prompt == "One song and a cape")
    }
    
    @Test("They go on a new line after what was typed, and nothing typed is lost")
    func wordsOfAMessageAfterTypedOnes() async {
        let form = await form(.init(scope: .inbox, kind: .image))
        form.content.prompt = "A tiny stage "
        form.use(words: "One song")
        #expect(form.content.prompt == "A tiny stage\nOne song")
        #expect(form.isUsing(words: "One song"), "A second tap adds nothing")
        
        form.content.prompt += "!"
        form.use(words: "One song")
        #expect(form.content.prompt == "A tiny stage\nOne song!\nOne song")
    }
    
    @Test("They take the place of an idea that is unchanged, and go after one that was changed", arguments: [false, true])
    func wordsOfAMessageAfterAnIdea(isChanged: Bool) async throws {
        let form = await form(.init(scope: .inbox, kind: .image))
        let idea = try #require(WitlyMakeIdea.shown(of: []).first)
        form.choose(idea)
        #expect(form.content.prompt == idea.prompt)
        if isChanged {
            form.content.prompt += " In a cape."
        }
        form.use(words: "One song")
        #expect(form.content.prompt == (isChanged ? "\(idea.prompt) In a cape.\nOne song" : "One song"))
    }
    
    @Test("Words that are too long are all there, and the sheet says so")
    func tooManyWordsOfAMessage() async {
        let form = await form(.init(scope: .inbox, kind: .image))
        let words = String(repeating: "a", count: 10000)
        form.use(words: words)
        #expect(form.content.prompt == words)
        #expect(!form.canMake)
        #expect(form.quietLine == UntranslatedL10n.screenWitlyCreateSheetDescriptionTooLong)
    }
}

// MARK: - A meme from a photo

extension WitlyMakeFormTests {
    @Test("Without a scene the photo stays as it is: only the words are asked for, and then the people")
    func memeOfThePhotoItself() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, kind: .meme, photos: [.preview(.red)], aspectRatio: "16:9", needsPhoto: true), service: service)
        #expect(form.kind?.id == .meme)
        #expect(form.canKeepPhoto)
        #expect(form.explainGap() == .lettering)
        #expect(form.quietLine == "Add the words for the meme.")
        form.content.lettering = "ONE SONG"
        #expect(form.gap == .consent)
        #expect(await form.make() == nil)
        form.content.isAgreed = true
        #expect(form.shapes.isEmpty)
        #expect(form.shape == nil)
        #expect(await form.make() != nil)
        let orders = await service.orders
        #expect(orders.map(\.kind) == [.meme])
        #expect(orders.map(\.prompt) == [""])
        #expect(orders.map(\.lettering) == ["ONE SONG"])
        #expect(orders.map(\.photoIDs) == [["photo1"]])
        #expect(orders.map(\.aspectRatio) == [nil], "The photo isn't cut")
    }
    
    @Test("With a scene it can have another shape than the photo")
    func memeWithThePhotoInAScene() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, kind: .meme, prompt: "On stage", lettering: "ONE SONG", photos: [.preview(.red)]), service: service)
        form.content.isAgreed = true
        #expect(form.shapes == [.square, .tall, .wide])
        #expect(form.shape == nil)
        form.content.aspectRatio = WitlyMakeShape.wide.rawValue
        #expect(await form.make() != nil)
        #expect(await service.orders.map(\.aspectRatio) == ["16:9"])
        #expect(await service.orders.map(\.prompt) == ["On stage"])
    }
    
    @Test("Without its photo a meme needs a scene again")
    func memeWithoutItsPhoto() async throws {
        let form = await form(.init(scope: .inbox, kind: .meme, lettering: "ONE SONG", photos: [.preview(.red)], needsPhoto: true))
        try form.removePhoto(#require(form.usedPhotos.first))
        #expect(!form.canKeepPhoto)
        #expect(form.explainGap() == .prompt)
        #expect(form.quietLine == "Describe the scene for the meme.")
    }
    
    @Test("A meme uses the first of several photos, and a picture has all of them again")
    func memeTakesOnePhoto() async {
        let photos: [WitlyCreationPhoto] = [.preview(.red), .preview(.blue), .preview(.green)]
        let form = await form(.init(scope: .inbox, photos: photos))
        #expect(form.usedPhotos == photos)
        form.content.kind = .meme
        #expect(form.usedPhotos == [photos[0]])
        form.content.kind = .video
        #expect(form.usedPhotos == [photos[0]])
        form.content.kind = .image
        #expect(form.usedPhotos == photos)
    }
    
    @Test("A picture still needs its description with a photo")
    func pictureFromAPhoto() async {
        let form = await form(.init(scope: .inbox, photos: [.preview(.red)]))
        #expect(!form.canKeepPhoto)
        #expect(form.explainGap() == .prompt)
    }
}

// MARK: - The moment of the tap on Make

extension WitlyMakeFormTests {
    @Test("Locked when the tap returns, so that the page drawn after it has Make grey from the start")
    func lockedAtOnce() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        let making = form.startMaking()
        #expect(form.isLocked)
        #expect(form.startMaking() == nil)
        #expect(await making?.value != nil)
        #expect(await service.orders.count == 1)
    }
    
    @Test("iOS puts a waiting correction into the field only after the tap, and that is what is ordered")
    func correctedAfterTheTap() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, kind: .meme, prompt: "Moon", lettering: "ONE SNOG"), service: service)
        let making = form.startMaking()
        form.content.lettering = "ONE SONG"
        #expect(await making?.value != nil)
        #expect(await service.orders.map(\.lettering) == ["ONE SONG"])
    }
    
    @Test("A correction that makes the words too long orders nothing, and the form can be changed again")
    func correctedTooLong() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, kind: .meme, prompt: "Moon", lettering: "ONE SONG"), service: service)
        let making = form.startMaking()
        form.content.lettering = String(repeating: "A", count: 71)
        #expect(await making?.value == nil)
        #expect(await service.orders.isEmpty)
        #expect(!form.isLocked)
        #expect(form.quietLine != nil)
    }
    
    @Test("Closed right after the tap, nothing is uploaded or ordered")
    func cancelledAtOnce() async {
        let service = FakeMakeService()
        let form = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red)]), service: service)
        form.content.isAgreed = true
        let making = form.startMaking()
        #expect(making != nil)
        #expect(await form.cancel())
        #expect(await making?.value == nil)
        #expect(await service.uploads == 0)
        #expect(await service.orders.isEmpty)
    }
    
    @Test("The bar with shortcuts of a hardware keyboard is no keyboard on the screen")
    func keyboardOnScreen() {
        let keyboard = WitlyKeyboardWatch()
        #expect(!keyboard.isOnScreen)
        keyboard.comes(height: 69)
        #expect(!keyboard.isOnScreen)
        keyboard.comes(height: 336)
        #expect(keyboard.isOnScreen)
        keyboard.comes(isLocal: false, height: 69)
        #expect(keyboard.isOnScreen)
        keyboard.hasGone()
        #expect(!keyboard.isOnScreen)
    }
}

/// Offers what the made-up server does, and keeps the orders.
private actor FakeMakeService: WitlyCreationServiceProtocol {
    private(set) var orders: [WitlyCreationOrder] = []
    private(set) var deleted: [String] = []
    private(set) var uploads = 0
    private var created: [WitlyCreation] = []
    private var isAnswerLost = false
    private var lostOrders = 0
    private var hasOrderIDs = true
    private var finishesBeforeCancel = false
    private var isConnected = true
    private var failingDeletes = 0
    private var isHeld = false
    private var refusal: AGChatAPIError?
    private var uploadRefusal: AGChatAPIError?
    private var answer = """
    {"creations": [], "kinds": ["image", "video", "meme"], "kind_details": [
      {"kind": "meme", "name": "Meme", "icon": "face.smiling", "credits": 1000, "credits_per_second": null,
       "boxes": [{"field": "prompt", "max_chars": 200}, {"field": "lettering", "max_chars": 70}],
       "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 1, "seconds": null},
      {"kind": "image", "name": "Picture", "icon": "photo", "credits": 1000, "credits_per_second": null, "boxes": [{"field": "prompt", "max_chars": 2000}],
       "aspect_ratios": ["1:1", "3:4", "4:3", "4:5", "5:4", "9:16", "16:9"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 4,
       "seconds": null},
      {"kind": "video", "name": "Video", "icon": "video", "credits": null, "credits_per_second": 3000, "boxes": [{"field": "prompt", "max_chars": 2000}],
       "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "9:16", "shape_from_photo": true, "max_photos": 1,
       "seconds": {"min": 3, "max": 10, "default": 5}}
    ]}
    """
    
    func list(_ json: String) {
        answer = json
    }
    
    func hold() {
        isHeld = true
    }
    
    func release() {
        isHeld = false
    }
    
    func refuse(with error: AGChatAPIError?) {
        refusal = error
    }
    
    func refuseUploads(with error: AGChatAPIError?) {
        uploadRefusal = error
    }
    
    /// It is made, but nobody hears of it.
    func loseAnswer() {
        isAnswerLost = true
    }
    
    /// The next ones don't reach the server.
    func loseOrders(_ count: Int) {
        lostOrders = count
    }
    
    /// From now on the list can't be read either.
    func disconnect() {
        isConnected = false
    }
    
    func connect() {
        isConnected = true
    }
    
    func listOrderIDs(_ hasOrderIDs: Bool) {
        self.hasOrderIDs = hasOrderIDs
    }
    
    func addFromAnotherDevice(prompt: String) {
        created.append(.init(id: "\(created.count + 1)", kind: .image, status: .queued, prompt: prompt, photoIDs: [], orderID: UUID().uuidString, createdAt: .now))
    }
    
    func finishAll(credits: Int?) {
        for index in created.indices {
            created[index].status = .done
            created[index].credits = credits
        }
    }
    
    /// Whatever is cancelled was done just before.
    func finishBeforeCancel() {
        finishesBeforeCancel = true
    }
    
    func failDeleting(times: Int) {
        failingDeletes = times
    }
    
    func creations() async throws -> WitlyCreationList {
        guard isConnected else { throw URLError(.notConnectedToInternet) }
        let list = try JSONDecoder().decode(WitlyCreationList.self, from: Data(answer.utf8))
        return .init(creations: created, kinds: list.kinds, makeKinds: list.makeKinds, hasOrderIDs: hasOrderIDs && !created.isEmpty)
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "")
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        uploads += 1
        if let uploadRefusal {
            throw uploadRefusal
        }
        while isHeld {
            try await Task.sleep(for: .milliseconds(5))
        }
        return .init(photoID: "photo\(uploads)", expiresAt: .now.addingTimeInterval(3600))
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        orders.append(order)
        while isHeld {
            try await Task.sleep(for: .milliseconds(5))
        }
        if lostOrders > 0 {
            lostOrders -= 1
            throw AGChatAPIError(status: -1, detail: "")
        }
        if let creation = created.first(where: { order.hasID(of: $0) }) {
            return creation
        }
        if let refusal {
            throw refusal
        }
        let lettering = order.lettering?.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let creation = WitlyCreation(id: "\(created.count + 1)", kind: order.kind, status: .queued, prompt: order.prompt, lettering: lettering,
                                     photoIDs: order.photoIDs, seconds: order.seconds, orderID: hasOrderIDs ? order.orderID?.uuidString.lowercased() : nil,
                                     createdAt: .now)
        created.append(creation)
        if isAnswerLost {
            throw AGChatAPIError(status: -1, detail: "")
        }
        return creation
    }
    
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "")
    }
    
    func cancel(id: String) async throws -> WitlyCreation {
        try checkConnection()
        if finishesBeforeCancel {
            finishAll(credits: 1000)
        }
        guard let index = created.firstIndex(where: { $0.id == id }) else { throw AGChatAPIError(status: 404, detail: "") }
        if created[index].isInProgress {
            created[index].status = .failed
            created[index].reason = "cancelled"
        }
        return created[index]
    }
    
    func delete(id: String) async throws {
        try checkConnection()
        created.removeAll { $0.id == id }
        deleted.append(id)
    }
    
    func file(id: String) async throws -> Data {
        Data()
    }
    
    private func checkConnection() throws {
        guard isConnected, failingDeletes == 0 else {
            failingDeletes = max(failingDeletes - 1, 0)
            throw URLError(.networkConnectionLost)
        }
    }
}
