//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The Make sheet when it was opened from an idea of Witly. What it says and does for anything else is in `WitlyMakeFormTests`.
struct WitlyMakeIdeaTests {
    private let service = IdeaServer()
    
    // MARK: - What is filled in
    
    @Test("The sheet is filled in with all of the idea, and nothing is ordered by opening it")
    func openIdea() async {
        let meme = await form(.meme)
        #expect(meme.kind?.id == .meme)
        #expect(meme.content.prompt == "A singer takes the stage ")
        #expect(meme.content.lettering == "JUST ONE SONG")
        #expect(meme.canMake)
        #expect(meme.scope == .room(id: "!a:b"))
        
        let video = await form(.video)
        #expect(video.kind?.id == .video)
        #expect(video.content.prompt == "The spotlight swings onto a red cape")
        #expect(video.content.lettering.isEmpty)
        #expect(video.price == .init(credits: 15000, seconds: 5))
        
        // From a server that says less.
        let short = await form(.init(id: "i3", format: .image, words: "A trophy"))
        #expect(short.content.prompt == "A trophy")
        #expect(short.canMake)
        
        #expect(await service.ideaOrders.isEmpty)
        #expect(await service.orders.isEmpty)
    }
    
    @Test("The first two pictures are the best two ideas, and where there is none the one for everybody")
    func shownIdeas() {
        #expect(WitlyMakeIdea.shown(of: []) == [.cat, .snail])
        #expect(WitlyMakeIdea.shown(of: [.meme]) == [.witly(.meme), .snail])
        #expect(WitlyMakeIdea.shown(of: [.video, .meme, .image]) == [.witly(.video), .witly(.meme)])
        // One that is gone leaves its place, so the other doesn't move under the finger.
        #expect(WitlyMakeIdea.shown(of: [.video, .meme, .image], without: ["i2"]) == [.cat, .witly(.meme)])
        
        let old = WitlyIdea(id: "old", format: .image, words: "A trophy", expiresAt: .now.addingTimeInterval(-1))
        let known = WitlyIdea(id: "known", format: .popularMeme, words: "This is fine")
        #expect(WitlyMakeIdea.shown(of: [old, known, .meme]) == [.witly(.meme), .snail])
    }
    
    @Test("Ideas that come late take the places of the two for everybody, each as it comes, and nothing that is there moves")
    func lateIdeas() {
        let ideas = WitlyMakeSheetIdeas([])
        #expect(WitlyMakeIdea.shown(of: ideas.ideas) == [.cat, .snail])
        ideas.take([.video])
        #expect(WitlyMakeIdea.shown(of: ideas.ideas) == [.witly(.video), .snail])
        ideas.take([.video, .meme])
        #expect(ideas.ideas == [.video, .meme])
        ideas.take([])
        ideas.take([.image])
        #expect(ideas.ideas == [.video, .meme])
    }
    
    @Test("Once the user has tapped or typed, ideas that come change nothing")
    func lateIdeasAfterTap() {
        let ideas = WitlyMakeSheetIdeas([.video])
        #expect(!ideas.isSettled)
        ideas.settle()
        ideas.take([.video, .meme])
        #expect(ideas.isSettled)
        #expect(ideas.ideas == [.video])
    }
    
    @Test("The first place without an idea waits while Witly looks, also after a tap elsewhere, and then has what it found")
    func waitingPlace() {
        let ideas = WitlyMakeSheetIdeas([], isLooking: true)
        #expect(ideas.waitingPlace == 0)
        ideas.settle()
        ideas.take([], isLooking: true)
        #expect(ideas.waitingPlace == 0)
        ideas.take([.video, .meme], isLooking: true)
        #expect(ideas.ideas == [.video], "The other place can be under the finger")
        #expect(ideas.waitingPlace == nil)
        ideas.take([.video, .meme], isLooking: true)
        #expect(ideas.ideas == [.video])
        
        #expect(WitlyMakeSheetIdeas([.video], isLooking: true).waitingPlace == 1)
        #expect(WitlyMakeSheetIdeas([.video, .image], isLooking: true).waitingPlace == nil)
    }
    
    @Test("When Witly has found nothing the usual one is back, and the place doesn't wait again")
    func nothingFound() {
        let ideas = WitlyMakeSheetIdeas([], isLooking: true)
        ideas.take([], isLooking: false)
        #expect(ideas.waitingPlace == nil)
        ideas.take([], isLooking: true)
        #expect(ideas.waitingPlace == nil)
        ideas.take([.meme])
        #expect(ideas.ideas == [.meme], "Late, but nobody has begun with anything")
        
        let settled = WitlyMakeSheetIdeas([], isLooking: true)
        settled.settle()
        settled.noteWasFilled()
        settled.take([], isLooking: false)
        settled.take([.meme, .video])
        #expect(settled.ideas == [.meme], "Paid for, so it gets a picture, however late")
        #expect(!settled.canFillIn)
        settled.take([.meme, .video])
        #expect(settled.ideas == [.meme], "Only the first one")
    }
    
    @Test("The first idea of a look gets a picture also when somebody taps after the look is over, but not once it has come")
    func firstIdeaAfterATap() {
        let tapped = WitlyMakeSheetIdeas([.video], isLooking: true)
        tapped.take([.video], isLooking: false)
        tapped.settle()
        tapped.take([.video, .meme])
        #expect(tapped.ideas == [.video, .meme])
        #expect(!tapped.canFillIn)
        
        let found = WitlyMakeSheetIdeas([], isLooking: true)
        found.take([.video], isLooking: true)
        found.settle()
        found.take([.video, .meme])
        #expect(found.ideas == [.video])
    }
    
    @Test("The empty note says so when Witly has found nothing. A later idea only gets its picture, and the line is gone for good")
    func saysNothingFound() {
        let ideas = WitlyMakeSheetIdeas([], isLooking: true)
        ideas.take([], isLooking: true)
        #expect(!ideas.saysNothingFound)
        #expect(ideas.canFillIn)
        ideas.take([], isLooking: false)
        #expect(ideas.saysNothingFound)
        #expect(!ideas.canFillIn)
        ideas.take([.meme])
        #expect(ideas.ideas == [.meme])
        #expect(!ideas.saysNothingFound)
        #expect(!ideas.canFillIn)
        
        let other = WitlyMakeSheetIdeas([.video], isLooking: true)
        other.take([.video], isLooking: false)
        #expect(other.saysNothingFound, "Nothing came for this kind")
        
        let found = WitlyMakeSheetIdeas([], isLooking: true)
        found.take([.meme], isLooking: false)
        #expect(!found.saysNothingFound)
        #expect(found.canFillIn)
        
        let withoutLook = WitlyMakeSheetIdeas([])
        withoutLook.take([])
        #expect(!withoutLook.saysNothingFound)
    }
    
    @Test("Somebody who has begun to write never sees it, and neither do they once they clear the note again")
    func saysNothingFoundOnlyInAnEmptyNote() {
        let written = WitlyMakeSheetIdeas([], isLooking: true)
        written.noteWasFilled()
        written.take([], isLooking: false)
        #expect(!written.saysNothingFound)
        
        let cleared = WitlyMakeSheetIdeas([], isLooking: true)
        cleared.take([], isLooking: false)
        cleared.noteWasFilled()
        #expect(!cleared.saysNothingFound)
        cleared.take([], isLooking: false)
        #expect(!cleared.saysNothingFound)
        #expect(!cleared.canFillIn)
    }
    
    @Test("After a tap into the empty note it says so too, and one later idea still gets a picture")
    func saysNothingFoundAfterATap() {
        let ideas = WitlyMakeSheetIdeas([], isLooking: true)
        ideas.settle()
        ideas.take([], isLooking: false)
        #expect(ideas.saysNothingFound)
        ideas.take([.video, .meme])
        #expect(ideas.ideas == [.video])
        #expect(!ideas.saysNothingFound)
    }
    
    @Test("A sheet for which Witly looks is as high before as after, whatever is found")
    func heightWhileLooking() {
        let ideas = WitlyMakeSheetIdeas([], isLooking: true)
        let looking = height(of: ideas)
        ideas.take([.init(id: "long", format: .meme, emoji: "🎤", words: "A red cape flies up in the spotlight of a tiny stage", scene: "A cape")])
        #expect(ideas.waitingPlace == nil)
        #expect(abs(height(of: ideas) - looking) < 1)
        
        let nothing = WitlyMakeSheetIdeas([], isLooking: true)
        nothing.take([], isLooking: false)
        #expect(abs(height(of: nothing) - looking) < 1)
        #expect(height(of: .init([])) < looking - 8, "Without a look there is room only for what is there")
    }
    
    private func height(of ideas: WitlyMakeSheetIdeas) -> CGFloat {
        let tiles = WitlyMakeTiles(ideas: WitlyMakeIdea.shown(of: ideas.ideas), waitingPlace: ideas.waitingPlace, hasTwoLines: ideas.hasLooked,
                                   isChosen: { _ in false }, onChoose: { _ in }, onPopular: { }, isLocked: false)
        return UIHostingController(rootView: tiles.dynamicTypeSize(.large)).sizeThatFits(in: .init(width: 362, height: 2000)).height
    }
    
    @Test("A tap on an idea fills everything in and spends nothing")
    func chooseIdea() async {
        let form = await emptyForm(.meme)
        form.choose(.cat)
        #expect(form.content.prompt == "A grumpy cat that refuses to leave the sofa.")
        #expect(form.content.lettering == "Absolutely not")
        #expect(form.isChosen(.cat))
        #expect(!form.isChosen(.snail))
        #expect(form.idea == nil)
        #expect(form.canMake)
        
        form.content.lettering = "No"
        #expect(!form.isChosen(.cat), "It is the user's own now")
        #expect(await service.orders.isEmpty)
        #expect(await service.ideaOrders.isEmpty)
    }
    
    @Test("The sheet can go for GIFs and memes while it has nothing of the user's own")
    func untouched() async {
        let form = await emptyForm(.meme)
        #expect(form.isUntouched)
        form.choose(.cat)
        #expect(form.isUntouched)
        form.choose(.witly(.meme))
        #expect(form.isUntouched)
        form.content.lettering = "My own words"
        #expect(!form.isUntouched)
        form.content.prompt = ""
        #expect(!form.isUntouched)
        form.content.lettering = " "
        #expect(form.isUntouched)
        
        for kind in [WitlyCreationKind.image, .video] {
            form.choose(.witly(.meme))
            form.content.kind = .meme
            form.content.lettering = "My own words"
            form.content.kind = kind
            #expect(!form.isUntouched, "The words on the meme are still there, only not to be seen")
            form.content.lettering = ""
            #expect(form.isUntouched)
        }
        form.content.seconds = 5
        #expect(!form.isUntouched)
        form.content.seconds = nil
        form.content.aspectRatio = "9:16"
        #expect(!form.isUntouched)
        form.content.aspectRatio = nil
        #expect(form.isUntouched)
    }
    
    @Test("A kind from the row in the chat is filled in as if its idea was tapped, before the server has said what it makes")
    func chooseIdeaBeforeKinds() async {
        let store = WitlyCreationStore(service: service)
        let credits = WitlyCredits { .init(tokensRemaining: 2_000_000, tokensAllocated: 2_000_000) }
        let form = WitlyMakeForm(draft: .init(scope: .room(id: "!a:b"), kind: .meme), store: store, credits: credits, priceReadingTime: .zero)
        #expect(form.kind == nil)
        form.fillIn(.meme)
        form.sheetCameUp()
        await store.refresh()
        await credits.refresh()
        #expect(form.kind?.id == .meme)
        #expect(form.isChosen(.witly(.meme)))
        #expect(form.canMake)
        #expect(await service.ideaOrders.isEmpty)
        #expect(await form.make()?.ideaID == "i1")
    }
    
    @Test("A picture and a video take the scene of a meme as if it was tapped, and are ordered as their own", arguments: [WitlyCreationKind.image, .video])
    func fillInIdeaOfAnotherKind(kind: WitlyCreationKind) async {
        let form = await emptyForm(kind)
        form.fillIn(.meme)
        form.sheetCameUp()
        #expect(form.kind?.id == kind)
        #expect(form.content.prompt == "A singer takes the stage ")
        #expect(form.isChosen(.witly(.meme)))
        #expect(form.canMake)
        #expect(await form.make() != nil)
        #expect(await service.ideaOrders.isEmpty, "By its ID the server would make the meme")
        let orders = await service.orders
        #expect(orders.map(\.kind) == [kind])
        #expect(orders.first?.lettering == nil)
    }
    
    @Test("A second tap on the kind that lands on Make orders nothing")
    func doubleTapOnKind() async {
        let form = await emptyForm(.meme, priceReadingTime: .seconds(60))
        form.fillIn(.meme)
        form.sheetCameUp()
        #expect(form.canMake, "The button doesn't change")
        #expect(await form.make() == nil)
        #expect(await service.ideaOrders.isEmpty)
        #expect(form.isChosen(.witly(.meme)))
        
        // Without an idea there is nothing to wait for.
        let empty = await emptyForm(.meme, priceReadingTime: .seconds(60))
        empty.sheetCameUp()
        empty.choose(.witly(.meme))
        #expect(await empty.make()?.ideaID == "i1")
    }
    
    @Test("An idea that comes late fills an empty sheet, and a tap on Make that lands just then orders nothing")
    func fillInLateIdea() async {
        let form = await emptyForm(.meme, priceReadingTime: .seconds(60))
        #expect(form.fillInLate(.meme))
        #expect(form.content.prompt == "A singer takes the stage ")
        #expect(form.content.lettering == "JUST ONE SONG")
        #expect(form.isChosen(.witly(.meme)))
        #expect(form.canMake, "The button doesn't change")
        #expect(await form.make() == nil)
        #expect(await service.ideaOrders.isEmpty)
        
        let read = await emptyForm(.meme)
        #expect(read.fillInLate(.meme))
        #expect(await read.make()?.ideaID == "i1")
    }
    
    @Test("It never takes the place of anything that is there", arguments: ["scene", "words", "idea"])
    func lateIdeaIsNoReplacement(filled: String) async {
        let form = await emptyForm(.meme)
        switch filled {
        case "scene": form.content.prompt = "Nobody claps"
        case "words": form.content.lettering = "TWO SONGS"
        default: form.choose(.cat)
        }
        let before = form.content
        #expect(!form.fillInLate(.meme))
        #expect(form.content == before)
    }
    
    @Test("No idea fills itself in where there is a photo, and a tap on one still does")
    func photoIsNoPlaceForALateIdea() async {
        let form = await emptyForm(.image)
        form.content.photos = [.preview(.red)]
        #expect(!form.fillInLate(.video))
        form.fillIn(.video)
        #expect(form.content.prompt.isEmpty)
        form.choose(.witly(.video))
        #expect(!form.content.prompt.isEmpty)
    }
    
    @Test("An idea that is filled in from the chat counts as tapped once, and only when the sheet is there")
    func filledInIdeaCountsAsTapped() async throws {
        let (events, continuation) = AsyncStream.makeStream(of: WitlyIdeaEvent.self)
        let store = WitlyCreationStore(service: service, counts: .init { _, event in continuation.yield(event) })
        // One that SwiftUI makes and never shows.
        await emptyForm(.meme, store: store).fillIn(.meme)
        let form = await emptyForm(.meme, store: store)
        form.fillIn(.meme)
        form.sheetCameUp()
        // Back from a sheet on top of it, and a tap on the same idea in the sheet.
        form.sheetCameUp()
        store.counts.tapped(.meme)
        // One that came by itself was tapped by nobody.
        _ = await emptyForm(.video, store: store).fillInLate(.video)
        try await Task.sleep(for: .milliseconds(100))
        continuation.finish()
        var counted: [WitlyIdeaEvent] = []
        for await event in events {
            counted.append(event)
        }
        #expect(counted == [.tapped])
    }
    
    @Test("A picture takes only the scene, and stays a picture")
    func chooseIdeaForPicture() async {
        let form = await emptyForm(.image)
        form.choose(.witly(.meme))
        #expect(form.kind?.id == .image)
        #expect(form.content.prompt == "A singer takes the stage ")
        #expect(form.isChosen(.witly(.meme)))
        #expect(await form.make() != nil)
        // It isn't what Witly had in mind any more.
        #expect(await service.ideaOrders.isEmpty)
        #expect(await service.orders.map(\.lettering) == [nil])
    }
    
    @Test("A meme can't be made of an idea without words for it, so it becomes what the idea is for")
    func chooseIdeaWithoutLettering() async {
        let form = await emptyForm(.meme)
        form.choose(.witly(.video))
        #expect(form.kind?.id == .video)
        #expect(form.isChosen(.witly(.video)))
        #expect(await form.make()?.ideaID == "i2")
    }
    
    // MARK: - What is ordered
    
    @Test("An unchanged idea is made by its ID, at once for the price on the screen", arguments: [(WitlyIdea.meme, 1000), (WitlyIdea.video, 15000)])
    func makeUnchangedIdea(idea: WitlyIdea, credits: Int) async {
        let form = await form(idea)
        let creation = await form.make()
        #expect(creation?.ideaID == idea.id)
        #expect(await service.ideaOrders == [.init(id: idea.id, credits: credits)])
        #expect(await service.orders.isEmpty)
        #expect(!form.isIdeaGone)
        #expect(!form.canMake, "It is made only once")
    }
    
    nonisolated enum Change: CaseIterable {
        case scene, words, kind, shape, length, photo
    }
    
    @Test("Once anything is changed it is ordered like any other, for the same chat", arguments: Change.allCases)
    func makeChangedIdea(change: Change) async throws {
        let form = await form(change == .length ? .video : .meme)
        switch change {
        case .scene: form.content.prompt = "Nobody claps"
        case .words: form.content.lettering = "TWO SONGS"
        case .kind: form.content.kind = .image
        case .shape: form.content.aspectRatio = "9:16"
        case .length: form.content.seconds = 7
        case .photo:
            form.content.photos = [.preview(.red)]
            form.content.isAgreed = true
        }
        #expect(await form.make() != nil)
        #expect(await service.ideaOrders.isEmpty)
        let order = try #require(await service.orders.first)
        #expect(order.roomID == "!a:b")
        #expect(order.ideaID == nil)
        #expect(order.orderID != nil)
        #expect(order.agreedCredits == form.price?.credits)
    }
    
    @Test("Changed back, it is the idea again")
    func changeBack() async {
        let form = await form(.meme)
        form.content.lettering = "TWO SONGS"
        form.content.kind = .video
        form.content.kind = .meme
        form.content.lettering = " JUST ONE SONG"
        #expect(await form.make() != nil)
        #expect(await service.ideaOrders.count == 1)
        #expect(await service.orders.isEmpty)
    }
    
    @Test("Price, credits and order are those of the last kind after quick changes, and none of the changes orders anything")
    func quickKindChanges() async {
        let form = await form(.meme, credits: 1500)
        #expect(form.price == .init(credits: 1000))
        #expect(form.canMake)
        for kind in [WitlyCreationKind.image, .video, .meme, .image, .video] {
            form.content.kind = kind
        }
        #expect(form.kind?.id == .video)
        #expect(form.price == .init(credits: 15000, seconds: 5))
        #expect(!form.canMake, "There are too few credits for a video")
        
        form.content.kind = .image
        #expect(form.price == .init(credits: 1000))
        #expect(form.canMake)
        #expect(await service.orders.isEmpty)
        #expect(await service.ideaOrders.isEmpty)
        #expect(await form.make() != nil)
        let orders = await service.orders
        #expect(orders.map(\.kind) == [.image])
        #expect(orders.map(\.agreedCredits) == [1000])
        #expect(orders.map(\.lettering) == [nil])
    }
    
    @Test("An idea that comes after a change of kind fills in nothing, and the kind stays the one that was chosen")
    func lateIdeaAfterKindChange() async {
        let ideas = WitlyMakeSheetIdeas([], isLooking: true)
        let form = await emptyForm(.meme)
        #expect(ideas.canFillIn)
        form.change(to: .video, beside: ideas)
        ideas.take([.meme])
        #expect(!ideas.canFillIn, "The sheet asks this before it fills in an idea by itself")
        #expect(form.kind?.id == .video)
        #expect(form.price == .init(credits: 15000, seconds: 5))
        #expect(form.content.prompt.isEmpty)
        #expect(await service.orders.isEmpty)
        #expect(await service.ideaOrders.isEmpty)
    }
    
    // MARK: - The answers
    
    @Test("An idea that has gone closes the sheet, which says nothing itself")
    func ideaGone() async {
        await service.refuse(with: .init(status: 404, detail: "", code: "idea_gone"))
        let store = WitlyCreationStore(service: service)
        let form = await form(.meme, store: store)
        #expect(await form.make() == nil)
        #expect(form.isIdeaGone)
        #expect(form.notice == nil)
        #expect(form.changeLine == nil)
        #expect(!form.canMake)
        #expect(!form.isUnsettled)
        #expect(store.makeKinds?.count == 3)
        #expect(await form.cancel())
    }
    
    @Test("One that was chosen in the sheet and is gone leaves the sheet open, and says so")
    func chosenIdeaGone() async {
        await service.dropIdeas()
        let form = await emptyForm(.meme)
        form.choose(.witly(.meme))
        #expect(await form.make() == nil)
        #expect(!form.isIdeaGone, "The sheet stays")
        #expect(form.goneIdeas == ["i1"])
        #expect(form.content.prompt.isEmpty && form.content.lettering.isEmpty, "What its words rest on can have been forgotten")
        #expect(form.changeLine == UntranslatedL10n.screenWitlyCreateSheetIdeaGone)
        #expect(!form.isUnsettled)
        
        // What is missing comes first.
        #expect(form.explainGap() == .prompt)
        #expect(form.quietLine != nil)
        #expect(form.changeLine == nil)
        
        form.choose(.snail)
        #expect(form.quietLine == nil)
        #expect(form.changeLine == nil)
        #expect(await form.make() != nil)
        #expect(await service.orders.map(\.prompt) == ["A snail racing down an empty motorway."])
    }
    
    @Test("Words of the user's own are never lost with the idea: they are made at the price on the button")
    func ideaGoneAfterChange() async throws {
        await service.dropIdeas()
        let form = await form(.meme)
        form.content.lettering = "TWO SONGS"
        let price = try #require(form.price)
        #expect(form.canMake)
        #expect(await form.make() != nil)
        #expect(!form.isIdeaGone)
        #expect(form.content.lettering == "TWO SONGS")
        
        #expect(await service.ideaOrders.isEmpty)
        let order = try #require(await service.orders.first)
        #expect(order.lettering == "TWO SONGS")
        #expect(order.agreedCredits == price.credits)
    }
    
    @Test("A new price is shown, and only the next tap agrees to it")
    func newPrice() async {
        await service.refuse(with: .init(status: 409, detail: "", code: "price_first", price: .init(credits: 17500, seconds: 5)))
        let form = await form(.video)
        #expect(await form.make() == nil)
        #expect(form.price == .init(credits: 17500, seconds: 5))
        #expect(form.changeLine == "The price changed to \(17500.formatted()) credits. Nothing was used.")
        #expect(form.canMake)
        #expect(await service.created.isEmpty)
        #expect(await service.ideaOrders.count == 1)
        
        await service.refuse(with: nil)
        #expect(await form.make() != nil)
        #expect(await service.ideaOrders.map(\.credits) == [15000, 17500])
        #expect(await service.orders.isEmpty)
    }
    
    @Test("The second tap of a double tap doesn't agree to a price that nobody has read")
    func newPriceUnderDoubleTap() async {
        await service.refuse(with: .init(status: 409, detail: "", code: "price_first", price: .init(credits: 17500, seconds: 5)))
        let form = await form(.video, priceReadingTime: .seconds(60))
        #expect(await form.make() == nil)
        await service.refuse(with: nil)
        
        #expect(form.canMake, "The button doesn't change")
        #expect(await form.make() == nil)
        #expect(form.changeLine == "The price changed to \(17500.formatted()) credits. Nothing was used.")
        #expect(await service.ideaOrders.map(\.credits) == [15000])
        #expect(await service.created.isEmpty)
    }
    
    @Test("A tap on Make while the keyboard cuts the price orders nothing, and neither does the second of a double tap")
    func cutPrice() async {
        let quick = await form(.video, priceReadingTime: .seconds(60))
        #expect(!quick.canOrder(whilePriceIsCut: true))
        #expect(quick.canMake, "The button doesn't change")
        #expect(quick.changeLine == nil, "Nothing is said either")
        #expect(quick.canOrder(whilePriceIsCut: false), "The keyboard is gone")
        #expect(await quick.make() == nil)
        #expect(await service.ideaOrders.isEmpty)
        
        let slow = await form(.video)
        #expect(!slow.canOrder(whilePriceIsCut: true))
        #expect(slow.canOrder(whilePriceIsCut: false))
        #expect(await slow.make() != nil, "The next tap orders")
        #expect(await service.ideaOrders.map(\.credits) == [15000])
    }
    
    @Test("A new price for another length is still for the idea, until the user chooses a length")
    func newLength() async {
        await service.refuse(with: .init(status: 409, detail: "", code: "price_first", price: .init(credits: 24000, seconds: 8)))
        let form = await form(.video)
        #expect(await form.make() == nil)
        #expect(form.seconds == 8)
        await service.refuse(with: nil)
        
        form.content.seconds = 5
        #expect(form.price == .init(credits: 15000, seconds: 5))
        form.content.seconds = 8
        #expect(await form.make() != nil)
        #expect(await service.ideaOrders.map(\.credits) == [15000, 24000])
        #expect(await service.orders.isEmpty)
    }
    
    @Test("When Witly can't check the idea just then, Make stays on and everything can still be made")
    func tryAgain() async {
        await service.refuse(with: .init(status: 503, detail: "", code: "try_again"))
        let store = WitlyCreationStore(service: service)
        let form = await form(.meme, store: store)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(.notNow))
        let texts = WitlyMakeNotice.texts(of: .problem(.notNow))
        #expect(texts.title == "Witly is busy")
        #expect(texts.message == "Wait a few seconds and try again. No credits were used.")
        #expect(store.makeKinds?.map(\.id) == [.meme, .image, .video], "The form would also show the kinds from before")
        #expect(form.canMake)
        #expect(!form.isIdeaGone)
        
        await service.refuse(with: nil)
        #expect(await form.make() != nil)
        #expect(await service.ideaOrders.count == 2)
    }
    
    @Test("A 503 without a code still means that nothing can be made")
    func makingIsOff() async {
        await service.refuse(with: .init(status: 503, detail: ""))
        let form = await form(.meme)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(.unavailable))
    }
    
    @Test("Other refusals say why and keep everything",
          arguments: [("still_busy", 429, WitlyCreationProblem.busy), ("daily_limit", 429, .dailyLimit), ("credit_exceeded", 402, .outOfCredits)]
          as [(String, Int, WitlyCreationProblem)])
    func refusal(code: String, status: Int, problem: WitlyCreationProblem) async {
        await service.refuse(with: .init(status: status, detail: "", code: code))
        let form = await form(.meme)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(problem))
        #expect(form.canMake == ![.outOfCredits, .dailyLimit].contains(problem))
        #expect(!form.isIdeaGone)
        #expect(form.content.lettering == "JUST ONE SONG")
        #expect(await service.created.isEmpty)
    }
    
    @Test("At the day's limit Make is off for an idea too, also with other words, and everything stays",
          arguments: [("daily_limit", WitlyCreationProblem.dailyLimit), ("total_limit", .totalLimit)] as [(String, WitlyCreationProblem)])
    func limit(code: String, problem: WitlyCreationProblem) async {
        await service.refuse(with: .init(status: 429, detail: "", code: code))
        let form = await form(.meme)
        #expect(await form.make() == nil)
        #expect(form.notice == .problem(problem))
        #expect(WitlyMakeNotice.texts(of: .problem(problem)).message == problem.message.replacing("'", with: "’"))
        #expect(!form.canMake)
        #expect(!form.isIdeaGone)
        #expect(form.content.prompt == "A singer takes the stage ")
        #expect(form.content.lettering == "JUST ONE SONG")
        
        form.content.lettering = "ONE MORE SONG"
        #expect(form.notice == .problem(problem))
        #expect(!form.canMake)
        #expect(await form.make() == nil)
        #expect(await service.ideaOrders.count == 1)
        #expect(await service.orders.isEmpty)
        #expect(await service.created.isEmpty)
        
        // The limit is for the kind that was refused.
        form.content.kind = .image
        #expect(form.notice == nil)
        #expect(form.canMake)
    }
    
    @Test("Without credits nothing is ordered")
    func noCredits() async {
        let form = await form(.meme, credits: 0)
        #expect(!form.canMake)
        #expect(await form.make() == nil)
        #expect(await service.ideaOrders.isEmpty)
    }
    
    // MARK: - An answer that is lost
    
    @Test("An idea whose answer was lost is found by its ID")
    func lostAnswer() async {
        await service.loseAnswer()
        let form = await form(.meme)
        #expect(await form.make()?.ideaID == "i1")
        #expect(await service.ideaOrders.count == 1)
        #expect(form.notice == nil)
    }
    
    @Test("An earlier try of the same idea that failed isn't taken for the lost one")
    func lostAnswerAfterFailure() async {
        await service.add(.init(id: "old", kind: .meme, status: .failed, reason: "timeout", ideaID: "i1", createdAt: .now))
        await service.loseOrders(1)
        let form = await form(.meme)
        let creation = await form.make()
        #expect(creation != nil && creation?.id != "old")
        #expect(await service.ideaOrders == [.init(id: "i1", credits: 1000), .init(id: "i1", credits: 1000)])
        #expect(await service.orders.isEmpty)
    }
    
    @Test("Cancel stops an idea that was just ordered")
    func cancel() async throws {
        await service.hold()
        let form = await form(.meme)
        let making = Task { await form.make() }
        try await waitUntil { form.isStarting }
        try await service.waitForOrder()
        let cancelling = Task { await form.cancel() }
        try await waitUntil { form.isCancelling }
        await service.release()
        #expect(await making.value == nil)
        #expect(await cancelling.value)
        #expect(await service.created.isEmpty)
        #expect(form.notice == nil)
    }
    
    // MARK: - One that wasn't made
    
    @Test("One that lost its words with its idea can't be changed or tried again",
          arguments: [("idea_gone", nil, true), ("check_failed", nil, true), ("check_failed", "A cat", false), ("timeout", "A cat", false)]
          as [(String, String?, Bool)])
    func failedCreation(reason: String, prompt: String?, isGone: Bool) throws {
        let creation = WitlyCreation(id: "1", kind: .meme, status: .failed, reason: reason, prompt: prompt, createdAt: .now)
        let problem = try #require(creation.problem)
        #expect((problem == .ideaGone) == isGone)
        #expect(problem.newTexts.title == "Nothing was made")
        #expect((problem.newTexts.message == nil) == isGone)
        #expect(problem.canTryAgain == !isGone)
    }
    
    // MARK: - Private
    
    private func emptyForm(_ kind: WitlyCreationKind, store: WitlyCreationStore? = nil, priceReadingTime: Duration = .zero) async -> WitlyMakeForm {
        let store = store ?? WitlyCreationStore(service: service)
        let credits = WitlyCredits { .init(tokensRemaining: 2_000_000, tokensAllocated: 2_000_000) }
        await store.refresh()
        await credits.refresh()
        return WitlyMakeForm(draft: .init(scope: .room(id: "!a:b"), kind: kind), store: store, credits: credits,
                             retryDelay: .milliseconds(1), priceReadingTime: priceReadingTime)
    }
    
    private func form(_ idea: WitlyIdea, credits left: Int = 2_000_000, store: WitlyCreationStore? = nil,
                      priceReadingTime: Duration = .zero) async -> WitlyMakeForm {
        let store = store ?? WitlyCreationStore(service: service)
        let credits = WitlyCredits { .init(tokensRemaining: left, tokensAllocated: max(left, 1)) }
        await store.refresh()
        await credits.refresh()
        return WitlyMakeForm(draft: .init(idea: idea, scope: .room(id: "!a:b")), store: store, credits: credits,
                             retryDelay: .milliseconds(1), cancelLimit: .seconds(5), priceReadingTime: priceReadingTime)
    }
}

private nonisolated extension WitlyIdea {
    static let meme = WitlyIdea(id: "i1", format: .meme, emoji: "🎤", words: "JUST ONE SONG", scene: "A singer takes the stage ")
    static let video = WitlyIdea(id: "i2", format: .video, words: "A red cape flies up", scene: "The spotlight swings onto a red cape")
    static let image = WitlyIdea(id: "i3", format: .image, words: "A trophy")
}

/// Makes ideas and orders, and keeps what was asked.
private actor IdeaServer: WitlyCreationServiceProtocol {
    nonisolated struct IdeaOrder: Equatable, Sendable {
        let id: String
        let credits: Int?
    }
    
    private(set) var ideaOrders: [IdeaOrder] = []
    private(set) var orders: [WitlyCreationOrder] = []
    private(set) var created: [WitlyCreation] = []
    private var refusal: AGChatAPIError?
    private var hasDroppedIdeas = false
    private var isAnswerLost = false
    private var lostOrders = 0
    private var isHeld = false
    
    private let kinds = """
    {"creations": [], "kinds": ["image", "video", "meme"], "kind_details": [
      {"kind": "meme", "name": "Meme", "icon": "face.smiling", "credits": 1000, "credits_per_second": null,
       "boxes": [{"field": "prompt", "max_chars": 200}, {"field": "lettering", "max_chars": 70}],
       "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 0, "seconds": null},
      {"kind": "image", "name": "Picture", "icon": "photo", "credits": 1000, "credits_per_second": null, "boxes": [{"field": "prompt", "max_chars": 2000}],
       "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 4, "seconds": null},
      {"kind": "video", "name": "Video", "icon": "video", "credits": null, "credits_per_second": 3000, "boxes": [{"field": "prompt", "max_chars": 2000}],
       "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "9:16", "shape_from_photo": true, "max_photos": 1,
       "seconds": {"min": 3, "max": 10, "default": 5}}
    ]}
    """
    
    func refuse(with error: AGChatAPIError?) {
        refusal = error
    }
    
    /// None of the ideas is there any more.
    func dropIdeas() {
        hasDroppedIdeas = true
    }
    
    /// It is made, but nobody hears of it.
    func loseAnswer() {
        isAnswerLost = true
    }
    
    /// The next ones don't reach the server.
    func loseOrders(_ count: Int) {
        lostOrders = count
    }
    
    func hold() {
        isHeld = true
    }
    
    func release() {
        isHeld = false
    }
    
    func waitForOrder() async throws {
        for _ in 0..<500 where ideaOrders.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
    }
    
    func add(_ creation: WitlyCreation) {
        created.append(creation)
    }
    
    func creations() async throws -> WitlyCreationList {
        let list = try JSONDecoder().decode(WitlyCreationList.self, from: Data(kinds.utf8))
        return .init(creations: created, kinds: list.kinds, makeKinds: list.makeKinds, hasOrderIDs: true)
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "")
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        .init(photoID: "photo", expiresAt: .now.addingTimeInterval(3600))
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        orders.append(order)
        return try answer(with: .init(id: UUID().uuidString, kind: order.kind, status: .queued, prompt: order.prompt, createdAt: .now))
    }
    
    /// The same creation again while it is being made or done.
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        ideaOrders.append(.init(id: ideaID, credits: agreedCredits))
        if hasDroppedIdeas {
            throw AGChatAPIError(status: 404, detail: "", code: "idea_gone")
        }
        while isHeld {
            try await Task.sleep(for: .milliseconds(5))
        }
        if let creation = created.first(where: { $0.ideaID == ideaID && $0.status != .failed }) {
            return creation
        }
        return try answer(with: .init(id: UUID().uuidString, kind: .meme, status: .queued, ideaID: ideaID, createdAt: .now))
    }
    
    func cancel(id: String) async throws -> WitlyCreation {
        guard let index = created.firstIndex(where: { $0.id == id }) else { throw AGChatAPIError(status: 404, detail: "") }
        created[index].status = .failed
        created[index].reason = "cancelled"
        return created[index]
    }
    
    func delete(id: String) async throws {
        created.removeAll { $0.id == id }
    }
    
    func file(id: String) async throws -> Data {
        Data()
    }
    
    private func answer(with creation: WitlyCreation) throws -> WitlyCreation {
        if lostOrders > 0 {
            lostOrders -= 1
            throw AGChatAPIError(status: -1, detail: "")
        }
        if let refusal {
            throw refusal
        }
        created.append(creation)
        if isAnswerLost {
            throw AGChatAPIError(status: -1, detail: "")
        }
        return creation
    }
}
