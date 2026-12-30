//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// What the Make sheet says and sends.
@MainActor
struct WitlyMakeFormTests {
    // MARK: - What is offered
    
    @Test
    func theKindsAreThoseOfTheServerInItsOrder() async {
        let form = await form()
        #expect(form.offeredKinds.map(\.name) == ["Meme", "Picture", "Video"])
        #expect(form.kind?.id == .image)
    }
    
    @Test
    func aPhotoCanNotBecomeAMeme() async {
        let fromPhoto = await form(.init(scope: .inbox, kind: .meme, needsPhoto: true))
        #expect(fromPhoto.offeredKinds.map(\.id) == [.image, .video])
        #expect(fromPhoto.kind?.id == .image)
        
        let withPhoto = await form(.init(scope: .inbox, prompt: "Moon", photos: [.preview(.red)]))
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
        
        let asked = await self.form(.init(scope: .inbox, aspectRatio: "4:3"))
        #expect(asked.shape == .wide)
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
    
    // MARK: - What is missing
    
    @Test
    func aMemeNeedsTheSceneAndTheWords() async {
        let form = await form(.init(scope: .inbox, kind: .meme))
        #expect(form.quietLine == "Add a scene and the words for the meme.")
        form.content.lettering = "JUST ONE SONG…"
        #expect(form.quietLine == "Describe the scene for the meme.")
        form.content.prompt = "  \n"
        #expect(form.quietLine == "Describe the scene for the meme.")
        form.content.prompt = "Jonah on stage"
        #expect(form.quietLine == nil)
        #expect(form.canMake)
        form.content.lettering = ""
        #expect(form.quietLine == "Add the words for the meme.")
        #expect(!form.canMake)
    }
    
    @Test
    func aPictureAndAVideoNeedADescription() async {
        let form = await form()
        #expect(form.quietLine == "Describe the picture.")
        form.content.kind = .video
        #expect(form.quietLine == "Describe the video.")
        // First the description, then the people.
        form.content.photos = [.preview(.red)]
        #expect(form.quietLine == "Describe the video.")
        form.content.prompt = "Wave"
        #expect(form.quietLine == "Confirm that everyone in the photo agrees.")
        #expect(!form.canMake)
    }
    
    @Test
    func theLimitsAreThoseOfTheServer() async throws {
        let form = await form(.init(scope: .inbox, kind: .meme, prompt: "Jonah", lettering: String(repeating: "A", count: 49)))
        let box = try #require(form.kind?.boxes.last)
        #expect(form.counter(for: box) == nil)
        form.content.lettering += "A"
        #expect(form.counter(for: box) == "50 / 70")
        // One on the screen, five to the server.
        form.content.lettering = String(repeating: "A", count: 66) + "👨‍👩‍👧"
        #expect(form.counter(for: box) == "71 / 70")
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
        #expect(await service.orders == [.init(kind: .meme, prompt: "Jonah on stage", lettering: "JUST ONE SONG…", photoIDs: [], aspectRatio: "1:1",
                                               roomID: "!sam:example.com", requestID: "r1", agreedCredits: 1000)])
        
        // Words that were typed for a meme don't go with a picture.
        form.content.kind = .image
        #expect(await form.make() != nil)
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
        #expect(form.quietLine == "The price changed to \(17500.formatted()) credits. Nothing was used.")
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
        #expect(form.quietLine == nil)
        #expect(!form.canMake)
    }
    
    @Test(arguments: [("still_busy", 429, WitlyCreationProblem.busy), ("still_uploading", 429, .stillUploading), ("daily_limit", 429, .dailyLimit), (nil, 500, .failed)]
        as [(String?, Int, WitlyCreationProblem)])
    func aRefusalKeepsEverything(code: String?, status: Int, problem: WitlyCreationProblem) async {
        let service = FakeMakeService()
        await service.refuse(with: AGChatAPIError(status: status, detail: "", code: code))
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        #expect(await form.make() == nil)
        #expect(form.problem == problem)
        #expect(form.canMake)
        form.content.prompt = "Mars"
        #expect(form.problem == nil)
    }
    
    @Test
    func cancellingWhileItStartsStopsIt() async throws {
        let service = FakeMakeService()
        await service.hold()
        let form = await form(.init(scope: .inbox, prompt: "Moon"), service: service)
        let making = Task { await form.make() }
        try await waitUntil { form.isStarting }
        #expect(!form.canMake)
        form.cancel()
        await service.release()
        #expect(await making.value == nil)
        #expect(await service.orders.count == 1)
        #expect(await service.deleted == ["1"])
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
        let form = WitlyMakeForm(draft: .init(scope: .inbox, prompt: "Moon"), store: store, credits: credits)
        
        left = 400
        #expect(await form.make() == nil)
        #expect(form.balance == .short(by: 600))
        #expect(form.problem == nil)
    }
    
    // MARK: - Private
    
    private func form(_ draft: WitlyCreationDraft = .init(scope: .inbox), credits left: Int? = 2_000_000, list: String? = nil,
                      service: FakeMakeService = .init()) async -> WitlyMakeForm {
        if let list {
            await service.list(list)
        }
        let store = WitlyCreationStore(service: service)
        let credits = WitlyCredits { .init(tokensRemaining: left, tokensAllocated: left.map { max($0, 1) }) }
        await store.refresh()
        await credits.refresh()
        return WitlyMakeForm(draft: draft, store: store, credits: credits)
    }
    
    private static func newPrice(_ credits: Int, seconds: Int?) -> AGChatAPIError {
        .init(status: 409, detail: "", code: "price_first", price: .init(credits: credits, seconds: seconds))
    }
    
    private static func picture() -> String {
        """
        {"kind": "image", "name": "Picture", "icon": "photo", "credits": 1000, "credits_per_second": null, "boxes": [{"field": "prompt", "max_chars": 2000}],
         "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 4, "seconds": null}
        """
    }
    
    private static func list(_ kinds: String...) -> String {
        #"{"creations": [], "kinds": ["image"], "kind_details": [\#(kinds.joined(separator: ","))]}"#
    }
}

/// Offers what the made-up server does, and keeps the orders.
private actor FakeMakeService: WitlyCreationServiceProtocol {
    private(set) var orders: [WitlyCreationOrder] = []
    private(set) var deleted: [String] = []
    private var isHeld = false
    private var refusal: AGChatAPIError?
    private var answer = """
    {"creations": [], "kinds": ["image", "video", "meme"], "kind_details": [
      {"kind": "meme", "name": "Meme", "icon": "face.smiling", "credits": 1000, "credits_per_second": null,
       "boxes": [{"field": "prompt", "max_chars": 200}, {"field": "lettering", "max_chars": 70}],
       "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 0, "seconds": null},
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
    
    func creations() async throws -> WitlyCreationList {
        try JSONDecoder().decode(WitlyCreationList.self, from: Data(answer.utf8))
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "")
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        .init(photoID: "photo", expiresAt: .now.addingTimeInterval(3600))
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        orders.append(order)
        while isHeld {
            try await Task.sleep(for: .milliseconds(5))
        }
        if let refusal {
            throw refusal
        }
        return .init(id: "\(orders.count)", kind: order.kind, status: .queued, prompt: order.prompt, createdAt: .now)
    }
    
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "")
    }
    
    func delete(id: String) async throws {
        deleted.append(id)
    }
    
    func file(id: String) async throws -> Data {
        Data()
    }
}
