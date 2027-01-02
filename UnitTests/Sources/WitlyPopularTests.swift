//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import SwiftUI
import Testing

/// The page for popular memes and GIFs. Everything here is invented, and nothing asks the real KLIPY.
@Suite(.serialized)
struct WitlyPopularTests {
    private let klipy = PopularFake()
    private let files = WitlyCreationFiles(directory: .temporaryDirectory.appending(component: UUID().uuidString))
    private let popular: WitlyPopular
    private let actions = PassthroughSubject<WitlyAssistantAction, Never>()
    
    init() {
        popular = .init(client: klipy, files: files)
    }
    
    // MARK: - The pill
    
    @Test("The pill in the row is as wide as drawn, and only the accessibility text sizes make it wider")
    func pill() {
        #expect(pillSize(isNarrow: false, isLarge: false) == .init(width: 68, height: 44))
        #expect(pillSize(isNarrow: true, isLarge: false) == .init(width: 62, height: 44))
        let large = pillSize(isNarrow: false, isLarge: true)
        #expect(large.width > 78 && large.width < 84)
        #expect(large.height == 44)
    }
    
    private func pillSize(isNarrow: Bool, isLarge: Bool) -> CGSize {
        UIHostingController(rootView: WitlyPopularPill(isNarrow: isNarrow, isLarge: isLarge) { }).sizeThatFits(in: .init(width: 1000, height: 1000))
    }
    
    // MARK: - The place in the list
    
    @Test("The place is used once, or the list jumps back to it after the chat's info")
    func placeIsUsedOnce() {
        let place = WitlyPopularPlace()
        #expect(place.take() == nil)
        place.now = 300
        place.leave()
        #expect(place.take() == 300)
        place.now = 700
        #expect(place.take() == nil)
        place.leave()
        #expect(place.take() == 700)
    }
    
    @Test("Back leads to the same place also the second time, without a scroll between, and a page on top of the list moves nothing")
    func listComesBack() async throws {
        let pages = PlacePages()
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.rootViewController = UIHostingController(rootView: PlaceList(pages: pages))
        window.isHidden = false
        defer { window.isHidden = true }
        
        try await waitUntil { window.firstScrollView != nil }
        try #require(window.firstScrollView).setContentOffset(.init(x: 0, y: 600), animated: false)
        try await waitUntil { pages.place.now > 500 }
        let now = pages.place.now
        
        for _ in 0..<2 {
            pages.place.leave()
            pages.isOpen = true
            try await waitUntil { window.firstScrollView == nil }
            pages.isOpen = false
            try await waitUntil { window.firstScrollView != nil }
            try await waitUntil { abs(pages.place.now - now) <= 1 }
            // It stays there.
            try await Task.sleep(for: .milliseconds(200))
            #expect(abs(pages.place.now - now) <= 1)
        }
        
        try #require(window.firstScrollView).setContentOffset(.init(x: 0, y: 1500), animated: false)
        try await waitUntil { pages.place.now > 1400 }
        let further = pages.place.now
        let (count, gone) = (pages.appeared, pages.disappeared)
        pages.path = [1]
        try await waitUntil { pages.disappeared > gone }
        pages.path = []
        try await waitUntil { pages.appeared > count }
        try await Task.sleep(for: .milliseconds(300))
        #expect(abs(pages.place.now - further) <= 1)
    }
    
    // MARK: - Searching
    
    @Test("It opens with what is popular, and typing alone asks for nothing")
    func startsWithPopular() async throws {
        await klipy.answer("", in: .meme, with: ["a", "b"])
        let search = WitlyPopularSearch(popular: popular, kind: .meme)
        #expect(search.feed.phase == .searching)
        search.start()
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        #expect(search.feed.items.map(\.id) == ["a", "b"])
        
        for words in ["k", "ka", "karaoke"] {
            search.words = words
            search.wordsChanged()
        }
        #expect(search.feed.items.map(\.id) == ["a", "b"])
        #expect(await klipy.asked == ["static-memes  1"])
    }
    
    @Test("Search asks for the words, and a second tap doesn't ask again")
    func searchAsksOnce() async throws {
        await klipy.answer("karaoke", in: .meme, with: ["c"])
        let search = WitlyPopularSearch(popular: popular, kind: .meme)
        search.words = " karaoke "
        search.search()
        search.search()
        try await waitUntil { search.feed.phase == .ready }
        search.search()
        #expect(search.searchedWords == "karaoke")
        #expect(search.feed.items.map(\.id) == ["c"])
        #expect(await klipy.asked == ["static-memes karaoke 1"])
    }
    
    @Test("The answer to an older search never replaces a newer one, whichever comes first", arguments: [true, false])
    func oldAnswerIsDropped(isOldFirst: Bool) async throws {
        await klipy.answer("old", in: .meme, with: ["old"])
        await klipy.answer("new", in: .meme, with: ["new"])
        await klipy.hold(true)
        let search = WitlyPopularSearch(popular: popular, kind: .meme, words: "old")
        search.start()
        await klipy.waitUntilAsked(times: 1)
        search.words = "new"
        search.search()
        await klipy.waitUntilAsked(times: 2)
        
        await klipy.release(isOldFirst ? "old" : "new")
        if !isOldFirst {
            try await waitUntil { search.feed.phase == .ready }
        }
        await klipy.release(isOldFirst ? "new" : "old")
        try await waitUntil { search.feed.phase == .ready }
        
        // Something that is asked for later, so that both answers have come by now.
        await klipy.hold(false)
        search.show(.gif)
        try await waitUntil { search.feed.phase == .ready }
        search.show(.meme)
        #expect(search.feed.items.map(\.id) == ["new"])
        #expect(search.searchedWords == "new")
    }
    
    @Test("Clearing the field brings back what is popular at once")
    func clearField() async throws {
        await klipy.answer("", in: .meme, with: ["a"])
        await klipy.answer("karaoke", in: .meme, with: ["c"])
        let search = WitlyPopularSearch(popular: popular, kind: .meme, words: "karaoke")
        search.start()
        try await waitUntil { search.feed.items.map(\.id) == ["c"] }
        search.words = ""
        search.wordsChanged()
        #expect(search.feed.phase == .searching)
        #expect(search.feed.items.isEmpty)
        try await waitUntil { search.feed.items.map(\.id) == ["a"] }
    }
    
    @Test("Memes and GIFs share the words, and each keeps its own results")
    func otherKind() async throws {
        await klipy.answer("karaoke", in: .meme, with: ["meme"])
        await klipy.answer("karaoke", in: .gif, with: ["gif"])
        let search = WitlyPopularSearch(popular: popular, kind: .meme, words: "karaoke")
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        search.show(.gif)
        #expect(search.feed.phase == .searching)
        try await waitUntil { search.feed.items.map(\.id) == ["gif"] }
        search.show(.meme)
        #expect(search.feed.items.map(\.id) == ["meme"])
        #expect(await klipy.asked.count == 2)
    }
    
    @Test("A search that was stopped didn't fail, and starts again when the page comes back")
    func stoppedSearch() async throws {
        await klipy.answer("karaoke", in: .meme, with: ["c"], ["d"])
        await klipy.hold(true)
        await klipy.fail(with: .failed)
        let search = WitlyPopularSearch(popular: popular, kind: .meme, words: "karaoke")
        search.start()
        await klipy.waitUntilAsked(times: 1)
        search.stop()
        await klipy.release("karaoke")
        // Asked for later, so that the answer to the one that was stopped has come by then.
        _ = try? await popular.page(1, of: "karaoke", in: .gif)
        #expect(search.feed.phase == .searching)
        
        await klipy.fail(with: nil)
        search.start()
        try await waitUntil { search.feed.items.map(\.id) == ["c"] }
        
        search.showMore()
        search.stop()
        #expect(search.feed.phase == .ready, "What was there stays, and scrolling asks again")
        search.showMore()
        try await waitUntil { search.feed.items.map(\.id) == ["c", "d"] }
    }
    
    @Test("It opens on GIFs with an empty field and what is popular, whatever was searched for before, and asks KLIPY for nothing else")
    func opensWithoutWords() async throws {
        let search = WitlyPopularSearch(popular: popular, kind: .gif)
        search.showPopular(.gif)
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        search.show(.meme)
        try await waitUntil { search.feed.phase == .ready }
        search.stop()
        search.showPopular(.gif)
        #expect(search.kind == .gif)
        #expect(search.words.isEmpty)
        #expect(await klipy.asked == ["gifs  1", "static-memes  1"])
        
        search.words = "karaoke"
        search.search()
        search.showPopular(.gif)
        #expect(search.words.isEmpty)
        #expect(search.searchedWords.isEmpty)
        try await waitUntil { search.feed.phase == .ready }
        #expect(await klipy.asked.last == "gifs  1")
    }
    
    // MARK: - More
    
    @Test("Scrolling to the end adds the next page in KLIPY's order, also one that came before")
    func nextPage() async throws {
        await klipy.answer("", in: .meme, with: ["b", "a"], ["a", "c"])
        let search = WitlyPopularSearch(popular: popular, kind: .meme)
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        search.showMore()
        search.showMore()
        #expect(search.feed.phase == .loadingMore)
        #expect(search.feed.items.map(\.id) == ["b", "a"])
        try await waitUntil { search.feed.phase == .ready }
        #expect(search.feed.items.map(\.id) == ["b", "a", "a", "c"])
        
        search.showMore()
        #expect(search.feed.phase == .ready, "That was the last page")
        #expect(await klipy.asked == ["static-memes  1", "static-memes  2"])
    }
    
    @Test("When the next page doesn't come, the results stay, and only that page is asked for again", arguments: [WitlyKlipyError.limitReached, .noConnection, .failed])
    func nextPageFails(error: WitlyKlipyError) async throws {
        await klipy.answer("", in: .meme, with: ["a"], ["b"])
        let search = WitlyPopularSearch(popular: popular, kind: .meme)
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        await klipy.fail(with: error)
        search.showMore()
        try await waitUntil { search.feed.phase == .failed(error) }
        #expect(search.feed.items.map(\.id) == ["a"])
        
        await klipy.fail(with: nil)
        search.showMore()
        #expect(search.feed.phase == .failed(error), "Not by scrolling")
        search.tryAgain()
        try await waitUntil { search.feed.phase == .ready }
        #expect(search.feed.items.map(\.id) == ["a", "b"])
    }
    
    // MARK: - When there is nothing
    
    @Test("Nothing found is not a failure")
    func nothingFound() async throws {
        let search = WitlyPopularSearch(popular: popular, kind: .meme, words: "jazz walrus")
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        #expect(search.feed.items.isEmpty)
    }
    
    @Test("After the limit the same search can be tried again")
    func limitReached() async throws {
        await klipy.answer("karaoke", in: .meme, with: ["c"])
        await klipy.fail(with: .limitReached)
        let search = WitlyPopularSearch(popular: popular, kind: .meme, words: "karaoke")
        search.start()
        try await waitUntil { search.feed.phase == .failed(.limitReached) }
        await klipy.fail(with: nil)
        search.search()
        try await waitUntil { search.feed.items.map(\.id) == ["c"] }
    }
    
    @Test("What it says when nothing is found, and only a search can be cleared", arguments: [true, false])
    func nothingFoundMessage(isSearch: Bool) async throws {
        let search = WitlyPopularSearch(popular: popular, kind: .meme, words: isSearch ? "jazz walrus" : "")
        #expect(message(of: search)?.title == "Searching…")
        #expect(message(of: search)?.mascot == .think)
        #expect(message(of: search)?.button == nil)
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        let shown = message(of: search)
        #expect(shown?.title == "Nothing found")
        #expect(shown?.message == "Try different words or clear the search.")
        #expect(shown?.button == (isSearch ? .clearSearch : nil))
    }
    
    @Test("Without a connection it says so, all other failures but the limit have the same words, and Try again is there only where it can help", arguments: [
        (WitlyKlipyError.failed, "That didn’t work", true),
        (.noConnection, "No signal", true),
        (.unavailable, "That didn’t work", false),
        (.limitReached, "Limit reached", false)
    ])
    func failureMessage(error: WitlyKlipyError, title: String, canTryAgain: Bool) async throws {
        await klipy.fail(with: error)
        let search = WitlyPopularSearch(popular: popular, kind: .meme)
        search.start()
        try await waitUntil { search.feed.phase == .failed(error) }
        let shown = message(of: search)
        #expect(shown?.title == title)
        #expect(shown?.message == (error == .limitReached ? "Try KLIPY again later." : nil))
        #expect(shown?.button == (canTryAgain ? .tryAgain : nil))
        #expect(shown?.mascot == (error == .noConnection ? .off : WitlyMascotState.none))
    }
    
    @Test("When sending fails one line says so, as the button is still the one that sends", arguments: [WitlyKlipyError.failed, .noConnection])
    func sendingFailedMessage(error: WitlyKlipyError) {
        #expect(WitlyPopularMessage.Content(error: error, hasButton: false) == .init(title: "That didn’t work. Try again."))
    }
    
    @Test("Below results that stay there is no mascot, and results by themselves need no words")
    func messageBelowResults() async throws {
        await klipy.answer("", in: .meme, with: ["a"], ["b"])
        let search = WitlyPopularSearch(popular: popular, kind: .meme)
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        #expect(message(of: search) == nil)
        await klipy.fail(with: .failed)
        search.showMore()
        #expect(message(of: search) == nil, "Loading more is said in its own way")
        try await waitUntil { search.feed.phase == .failed(.failed) }
        #expect(message(of: search)?.button == .tryAgain)
        #expect(message(of: search)?.mascot == nil)
    }
    
    @Test("The mascot stands above the words, and goes where there is room only for those")
    func mascotNeedsRoom() {
        func height(in room: CGFloat, mascot: WitlyMascotState?) -> CGFloat {
            UIHostingController(rootView: WitlyPopularMessage(content: .init(title: "Nothing found", button: .clearSearch, mascot: mascot)) { _ in })
                .sizeThatFits(in: .init(width: 350, height: room)).height
        }
        let words = height(in: 600, mascot: nil)
        #expect(abs(height(in: 600, mascot: WitlyMascotState.none) - words - 94) < 1)
        #expect(abs(height(in: words + 40, mascot: WitlyMascotState.none) - words) < 1)
    }
    
    // MARK: - Sizes
    
    @Test("A result has the shape of its picture, up to twice as high as it is wide and never lower than a finger needs",
          arguments: [(1.0, 120.0), (4.0 / 3, 90), (0.6, 200), (0.5, 240), (0.2, 240), (2.5, 48), (4, 44)] as [(Double, Double)])
    func tileHeight(ratio: Double, height: Double) {
        #expect(abs(WitlyPopularLayout.tileHeight(of: ratio, inWidth: 120) - height) < 0.01)
    }
    
    @Test("The columns have the same width, 4 between all results, and the next one goes into the column that ends first")
    func columnsStayLevel() {
        let ratios: [CGFloat] = [1, 0.5, 2, 1, 1, 0.75, 1.6, 0.3, 5, 1]
        let places = WitlyPopularColumns(count: 3, ratios: ratios).places(inWidth: 368)
        let first = [CGRect(x: 0, y: 0, width: 120, height: 120), CGRect(x: 124, y: 0, width: 120, height: 240), CGRect(x: 248, y: 0, width: 120, height: 60),
                     CGRect(x: 248, y: 64, width: 120, height: 120), CGRect(x: 0, y: 124, width: 120, height: 120)]
        #expect(Array(places.prefix(5)) == first)
        // The order is also the order from the top down, which VoiceOver goes by.
        let tops = places.map(\.minY)
        #expect(tops == tops.sorted())
        for (index, place) in places.enumerated() {
            #expect(!places.prefix(index).contains { $0.insetBy(dx: -3.9, dy: -3.9).intersects(place) })
        }
    }
    
    @Test("More results at the end move none of those before")
    func moreMovesNothing() {
        let ratios = (0..<200).map { 0.4 + CGFloat($0 * 37 % 23) / 10 }
        let all = WitlyPopularColumns(count: 3, ratios: ratios).places(inWidth: 359)
        for count in [1, 24, 48, 199] {
            #expect(WitlyPopularColumns(count: 3, ratios: Array(ratios.prefix(count))).places(inWidth: 359) == Array(all.prefix(count)))
        }
        // No column runs on alone: each ends within one of the tallest results.
        let ends = Dictionary(grouping: all, by: \.minX).values.compactMap { $0.map(\.maxY).max() }
        #expect(ends.count == 3)
        #expect((ends.max() ?? 0) - (ends.min() ?? 0) <= 2 * all[0].width + 4)
    }
    
    @Test("Of many results only those in and near the part that can be seen are drawn")
    func onlyNearOnesAreDrawn() {
        let places = WitlyPopularColumns(count: 3, ratios: .init(repeating: 1, count: 300)).places(inWidth: 368)
        for top in [0.0, 5000, 11000] {
            let part = CGRect(x: 0, y: top, width: 368, height: 250)
            let seen = WitlyPopularGrid.Seen(width: 368, part: part)
            let drawn = places.filter { seen.isNear($0) }
            #expect(places.filter { $0.intersects(part) }.allSatisfy { drawn.contains($0) })
            #expect(drawn.count < 36)
        }
    }
    
    @Test("Three are beside each other, two with the largest text, and on its side as many as fit with 104 or more each",
          arguments: [(320.0, false, false, 3), (440, false, false, 3), (1024, false, false, 3), (375, false, true, 2), (320, true, false, 3),
                      (659, true, false, 5), (660, true, false, 6), (767, true, false, 6), (768, true, false, 7), (768, true, true, 7)])
    func columns(width: Double, isOnItsSide: Bool, isLargestText: Bool, count: Int) {
        #expect(WitlyPopularLayout.columns(inWidth: width, isOnItsSide: isOnItsSide, isLargestText: isLargestText) == count)
    }
    
    @Test("It is the full page at once on an iPhone on its side and with the largest text, and with no other")
    func alwaysFull() {
        #expect(!WitlyPopularLayout.isAlwaysFull(textSize: .large, isOnItsSide: false))
        #expect(!WitlyPopularLayout.isAlwaysFull(textSize: .xxxLarge, isOnItsSide: false))
        #expect(WitlyPopularLayout.isAlwaysFull(textSize: .accessibility1, isOnItsSide: false))
        #expect(WitlyPopularLayout.isAlwaysFull(textSize: .large, isOnItsSide: true))
    }
    
    // MARK: - Where it stands
    
    /// An iPhone 17, with the message field from 760 on.
    private func placement(isFull: Bool, pulled: CGFloat = 0, floats: Bool = true) -> WitlyPopularPlacement {
        .init(room: .init(x: 0, y: 229, width: 402, height: 531), height: 523, window: .init(width: 402, height: 874),
              insets: .init(top: 62, left: 0, bottom: 34, right: 0), floats: floats, isFull: isFull, pulled: pulled)
    }
    
    @Test("Floating it is 8 from the sides and ends where the field begins. The full page goes from the status bar to all edges")
    func places() {
        let floating = placement(isFull: false)
        #expect(floating.frame == .init(x: 8, y: 237, width: 386, height: 523))
        #expect(floating.lowerCorner == 26)
        #expect(floating.padding == .init())
        let full = placement(isFull: true)
        #expect(full.frame == .init(x: 0, y: 62, width: 402, height: 812))
        #expect(full.lowerCorner == 0)
        #expect(full.padding.bottom == 34)
    }
    
    @Test("Under the finger it goes from one to the other, and below the floating place all of it goes down")
    func pulledPlaces() {
        // Half of the way of 175.
        for half in [placement(isFull: false, pulled: -87.5), placement(isFull: true, pulled: 87.5)] {
            #expect(half.frame == .init(x: 4, y: 149.5, width: 394, height: 667.5))
            #expect(half.lowerCorner == 13)
        }
        #expect(placement(isFull: false, pulled: -400).frame == placement(isFull: true).frame)
        #expect(placement(isFull: false, pulled: 60).frame == placement(isFull: false).frame.offsetBy(dx: 0, dy: 60))
        #expect(placement(isFull: true, pulled: 235).frame == placement(isFull: false).frame.offsetBy(dx: 0, dy: 60))
        #expect(placement(isFull: true, pulled: 60, floats: false).frame == placement(isFull: true).frame.offsetBy(dx: 0, dy: 60), "It has no other height")
    }
    
    @Test("On an iPad the full page leaves the list of chats beside it, and on its side an iPhone keeps the results off the camera")
    func otherPlaces() {
        let pad = WitlyPopularPlacement(room: .init(x: 375, y: 400, width: 645, height: 300), height: 292, window: .init(width: 1020, height: 800),
                                        insets: .init(top: 24, left: 0, bottom: 20, right: 0), isFull: true)
        #expect(pad.frame == .init(x: 375, y: 24, width: 645, height: 776))
        let onItsSide = WitlyPopularPlacement(room: .init(x: 62, y: 300, width: 750, height: 0), height: 200, window: .init(width: 874, height: 402),
                                              insets: .init(top: 0, left: 62, bottom: 21, right: 62), floats: false, isFull: true)
        #expect(onItsSide.frame == .init(x: 0, y: 0, width: 874, height: 402))
        #expect(onItsSide.padding == .init(top: 0, leading: 62, bottom: 21, trailing: 62))
    }
    
    @Test("A pull up leads to the full page. Down it goes one step: to the floating sheet, and from there away")
    func endOfPull() {
        func end(_ distance: CGFloat, _ velocity: CGFloat = 0, isFull: Bool = false, isAlwaysFull: Bool = false) -> WitlyPopularPlacement.End {
            WitlyPopularPlacement.end(ofPull: distance, velocity: velocity, isFull: isFull, isAlwaysFull: isAlwaysFull)
        }
        #expect(end(-60) == .full)
        #expect(end(-10, -600) == .full)
        #expect(end(-20) == .floating)
        #expect(end(30) == .floating)
        #expect(end(120) == .closed)
        #expect(end(30, 800) == .closed)
        #expect(end(600, 2000, isFull: true) == .floating)
        #expect(end(30, isFull: true) == .full)
        #expect(end(200, isFull: true, isAlwaysFull: true) == .closed)
        #expect(end(30, isFull: true, isAlwaysFull: true) == .full)
    }
    
    @Test("On the results a pull down moves the sheet only once they are at their start, and up only while it floats. Sideways never")
    func resultsScrollFirst() {
        let rule = WitlyPopularPullRule()
        let results = UIScrollView(frame: .init(x: 0, y: 0, width: 300, height: 300))
        results.contentSize = .init(width: 300, height: 2000)
        let picture = UIView()
        results.addSubview(picture)
        let (up, down) = (CGPoint(x: 10, y: -300), CGPoint(x: 10, y: 300))
        
        rule.touched(picture)
        #expect(rule.scrollView === results)
        #expect(rule.pulls(velocity: up), "Floating it goes up first")
        #expect(rule.pulls(velocity: down))
        #expect(!rule.pulls(velocity: .init(x: 300, y: 10)))
        results.contentOffset.y = 40
        #expect(!rule.pulls(velocity: down), "They scroll up to their start")
        
        rule.isFull = true
        #expect(!rule.pulls(velocity: up), "They scroll")
        #expect(!rule.pulls(velocity: down))
        results.contentOffset.y = 0
        #expect(rule.pulls(velocity: down))
        
        // Above the results there is nothing that could scroll first, also where a page scrolls around the field.
        results.contentOffset.y = 40
        let field = UITextField()
        results.addSubview(field)
        rule.touched(field)
        #expect(rule.scrollView == nil)
        #expect(rule.pulls(velocity: down))
    }
    
    // MARK: - Whether it is there
    
    @Test("It is hidden until the server says that it is on, and again when KLIPY can't be used")
    func availability() async {
        #expect(!popular.isAvailable)
        await popular.refresh()
        #expect(popular.isAvailable)
        await klipy.fail(with: .limitReached)
        _ = try? await popular.page(1, of: "", in: .meme)
        #expect(popular.isAvailable)
        await klipy.fail(with: .unavailable)
        _ = try? await popular.page(1, of: "", in: .meme)
        #expect(!popular.isAvailable)
    }
    
    @Test("It stays hidden while the server says off, and with the switch off")
    func hidden() async {
        let off = WitlyPopular(client: PopularFake(isOn: false))
        await off.refresh()
        #expect(!off.isAvailable)
        #expect(!WitlyRedesign.showsPopular)
        let withoutSwitch = WitlyPopular()
        await withoutSwitch.refresh()
        #expect(!withoutSwitch.isAvailable)
    }
    
    // MARK: - Sending
    
    @Test("A GIF goes into the chat as a GIF file, and KLIPY hears of it only once its message is sent")
    func sendGIF() async throws {
        defer { files.removeAll() }
        var isInChat = false
        let (file, task) = try await send(PopularFake.item("cat", kind: .gif), foundWith: "karaoke") { isInChat = true }
        #expect(file.lastPathComponent == "GIF.gif")
        #expect(try Data(contentsOf: file) == Data("hd.gif".utf8))
        #expect(!isInChat)
        
        queue(file)
        #expect(isInChat)
        try await task.value
        #expect(await klipy.shared.isEmpty, "In the chat isn't sent yet")
        
        WitlySentFiles.heard(.sentEvent(transactionId: "file", eventId: "$1"), in: "!a:b")
        await klipy.waitUntilShared()
        #expect(await klipy.shared == ["cat karaoke"])
    }
    
    @Test("KLIPY never hears of one that ends as Not sent, and once if Try again then sends it", arguments: [false, true])
    func sendFails(isTriedAgain: Bool) async throws {
        defer { files.removeAll() }
        let (file, task) = try await send(PopularFake.item("cat", kind: .gif), foundWith: "karaoke")
        queue(file)
        try await task.value
        WitlySentFiles.heard(.sendError(transactionId: "file", error: .genericApiError(msg: ""), isRecoverable: false), in: "!a:b")
        // Long enough for a wrong one.
        try await Task.sleep(for: .milliseconds(100))
        #expect(await klipy.shared.isEmpty)
        guard isTriedAgain else { return }
        
        WitlySentFiles.heard(.retryEvent(transactionId: "file"), in: "!a:b")
        for _ in 0..<2 {
            WitlySentFiles.heard(.sentEvent(transactionId: "file", eventId: "$1"), in: "!a:b")
        }
        await klipy.waitUntilShared()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await klipy.shared == ["cat karaoke"])
    }
    
    @Test("One that was popular is shared without words, and a meme is a picture")
    func sendMeme() async throws {
        defer { files.removeAll() }
        let (file, task) = try await send(PopularFake.item("dog", kind: .meme), foundWith: "")
        #expect(file.lastPathComponent == "Meme.png")
        queue(file)
        WitlySentFiles.heard(.sentEvent(transactionId: "file", eventId: "$1"), in: "!a:b")
        await klipy.waitUntilShared()
        #expect(await klipy.shared == ["dog nil"])
        try await task.value
    }
    
    @Test("Nothing opens when the page was closed while the picture was loading")
    func closedWhileLoading() async {
        await klipy.hold(true)
        var hasOpened = false
        let cancellable = actions.sink { _ in hasOpened = true }
        defer { cancellable.cancel() }
        let task = Task { try await popular.send(PopularFake.item("cat", kind: .gif), foundWith: "", to: "!a:b", through: actions) { } }
        await klipy.waitUntilAsked(times: 1)
        task.cancel()
        await klipy.release("hd.gif")
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!hasOpened)
        files.removeAll()
    }
    
    @Test("What was put aside for sending goes with the account")
    func signOut() async throws {
        let sending = Sending(actions)
        let task = Task { try await popular.send(PopularFake.item("cat", kind: .gif), foundWith: "", to: "!a:b", through: actions) { } }
        try await waitUntil { sending.sent != nil }
        #expect(FileManager.default.fileExists(atPath: files.popular.path(percentEncoded: false)))
        files.removeAll()
        #expect(!FileManager.default.fileExists(atPath: files.popular.path(percentEncoded: false)))
        // The page is gone too, which ends the wait for its chat.
        task.cancel()
        try await task.value
    }
    
    @Test("The largest that loads quickly is sent, else the smallest a chat app takes, else a still", arguments: [
        ([("hd", "gif", 4_000_000), ("sm", "gif", 100_000)], "hd.gif"),
        ([("hd", "gif", 9_000_000), ("md", "gif", 5_000_000), ("sm", "gif", 100_000)], "md.gif"),
        ([("hd", "gif", 25_000_000), ("md", "gif", 9_000_000), ("sm", "gif", 6_000_000)], "sm.gif"),
        ([("hd", "gif", 25_000_000), ("hd", "jpg", 100_000), ("hd", "mp4", 100_000)], "hd.jpg"),
        ([("hd", "mp4", 100_000)], nil)
    ] as [([(String, String, Int)], String?)])
    func fileToSend(files: [(String, String, Int)], expected: String?) {
        let item = PopularFake.item("cat", kind: .gif, files: files)
        #expect(item.fileToSend?.file.url.lastPathComponent == expected)
    }
    
    // MARK: - As a reply
    
    @Test("It replies to the message in the quote, and only in that message's chat", arguments: [("!a:b", "$held"), ("!c:d", nil), (nil, nil)] as [(String?, String?)])
    func sendReply(chatOfMessage: String?, repliesTo: String?) async throws {
        let choice = WitlyPopularChoice(popular: popular)
        let sending = Sending(actions)
        choice.open(PopularFake.item("cat", kind: .gif), at: 0, foundWith: "")
        let opened = try #require(choice.opened)
        let task = Task { try await choice.confirm(opened, to: "!a:b", replyingTo: .init(reply: chatOfMessage.flatMap(reply)), through: actions) }
        try await waitUntil { sending.sent != nil }
        let file = try #require(sending.sent?.file)
        #expect(sending.sent?.roomID == "!a:b")
        #expect(answered(by: file, in: "!a:b") == repliesTo)
        #expect(answered(by: file, in: "!c:d") == nil)
        #expect(await klipy.shared.isEmpty)
        WitlySendAtOnce.finish(file)
        try await task.value
        #expect(answered(by: file, in: "!a:b") == nil)
    }
    
    @Test("After an error the next try replies to the same message, or to none once the quote was taken away", arguments: [true, false])
    func sendReplyAgain(isTakenAway: Bool) async throws {
        let choice = WitlyPopularChoice(popular: popular)
        let sending = Sending(actions)
        choice.open(PopularFake.item("cat", kind: .gif), at: 0, foundWith: "")
        let opened = try #require(choice.opened)
        let target = WitlyPopularTarget(reply: reply(in: "!a:b"))
        await klipy.fail(with: .noConnection)
        await #expect(throws: WitlyKlipyError.noConnection) { try await choice.confirm(opened, to: "!a:b", replyingTo: target, through: actions) }
        #expect(sending.sent == nil)
        #expect(!target.isSending)
        #expect(choice.opened == opened)
        
        await klipy.fail(with: nil)
        if isTakenAway {
            target.removeReply()
        }
        let task = Task { try await choice.confirm(opened, to: "!a:b", replyingTo: target, through: actions) }
        try await waitUntil { sending.sent != nil }
        let file = try #require(sending.sent?.file)
        #expect(answered(by: file, in: "!a:b") == (isTakenAway ? nil : "$held"))
        WitlySendAtOnce.finish(file)
        try await task.value
    }
    
    @Test("While it is being sent the × does nothing, and the card opens for no other message")
    func quoteWhileSending() async throws {
        let choice = WitlyPopularChoice(popular: popular)
        let sending = Sending(actions)
        choice.open(PopularFake.item("cat", kind: .gif), at: 0, foundWith: "")
        let opened = try #require(choice.opened)
        let target = WitlyPopularTarget(reply: reply(in: "!a:b"))
        let task = Task { try await choice.confirm(opened, to: "!a:b", replyingTo: target, through: actions) }
        try await waitUntil { sending.sent != nil }
        #expect(target.isSending)
        target.removeReply()
        #expect(!target.open(for: nil))
        #expect(target.reply?.eventID == "$held")
        let file = try #require(sending.sent?.file)
        #expect(answered(by: file, in: "!a:b") == "$held")
        WitlySendAtOnce.finish(file)
        try await task.value
        
        #expect(!target.isSending)
        target.removeReply()
        #expect(target.reply == nil)
    }
    
    @Test("When its message is deleted, before Send or during the download, nothing is sent and the user is told. The next tap sends it without a reply",
          arguments: [true, false])
    func messageIsDeleted(isDownloading: Bool) async throws {
        let sending = Sending(actions)
        let item = PopularFake.item("cat", kind: .gif)
        let target = WitlyPopularTarget(reply: reply(in: "!a:b"))
        let deleted = RedactedRoomTimelineItem(id: held.id, body: "", timestamp: .now, isOutgoing: false, isEditable: false, canBeRepliedTo: false, sender: held.sender)
        if !isDownloading {
            target.update(from: [deleted])
            #expect(target.reply == nil)
        }
        await #expect(throws: WitlyKlipyError.failed) {
            try await target.send { reply, check in
                // As when the deletion arrives before the picture does.
                target.update(from: [deleted])
                try await popular.send(item, foundWith: "", to: "!a:b", replyingTo: reply?.eventID, check: check, through: actions)
            }
        }
        #expect(sending.sent == nil)
        #expect(target.reply == nil)
        #expect(!target.isSending)
        
        let choice = WitlyPopularChoice(popular: popular)
        choice.open(item, at: 0, foundWith: "")
        let opened = try #require(choice.opened)
        let task = Task { try await choice.confirm(opened, to: "!a:b", replyingTo: target, through: actions) }
        try await waitUntil { sending.sent != nil }
        let file = try #require(sending.sent?.file)
        #expect(answered(by: file, in: "!a:b") == nil)
        WitlySendAtOnce.finish(file)
        try await task.value
    }
    
    private var held: TextRoomTimelineItem {
        .init(id: .event(uniqueID: .init("held"), eventOrTransactionID: .eventID("$held")), timestamp: .now, isOutgoing: false, isEditable: false,
              canBeRepliedTo: true, sender: .init(id: "@sam:b"), content: .init(body: "One song?"))
    }
    
    private func reply(in roomID: String) -> WitlyPopularReply? {
        .init(to: held, in: roomID)
    }
    
    /// The message that the chat sends the file as a reply to.
    private func answered(by file: URL, in roomID: String) -> String? {
        (WitlySendAtOnce.replySender(for: [file], in: JoinedRoomProxyMock(.init(id: roomID))) as? WitlyReplyMediaSender)?.eventID
    }
    
    // MARK: - Reporting
    
    @Test("A report goes to KLIPY, and a failure is not hidden")
    func report() async throws {
        let item = PopularFake.item("cat", kind: .gif)
        try await popular.report(item)
        #expect(await klipy.reported == ["cat offensive"])
        await klipy.fail(with: .failed)
        await #expect(throws: WitlyKlipyError.failed) { try await popular.report(item) }
    }
    
    // MARK: - Helpers
    
    private func message(of search: WitlyPopularSearch) -> WitlyPopularMessage.Content? {
        .init(feed: search.feed, isSearch: !search.searchedWords.isEmpty)
    }
    
    /// Taps Send. The task ends once the file is in the chat.
    private func send(_ item: WitlyKlipyItem, foundWith words: String,
                      onSent: @escaping () -> Void = { }) async throws -> (file: URL, task: Task<Void, Error>) {
        let sending = Sending(actions)
        let task = Task { try await popular.send(item, foundWith: words, to: "!a:b", through: actions, onSent: onSent) }
        try await waitUntil { sending.sent != nil }
        let (file, roomID) = try #require(sending.sent)
        #expect(roomID == "!a:b")
        return (file, task)
    }
    
    /// Puts it into its chat, as `WitlySendAtOnce` does.
    private func queue(_ file: URL) {
        WitlySentFiles.willTry([file])
        WitlySentFiles.heard(.newLocalEvent(transactionId: "file"), in: "!a:b")
        WitlySentFiles.inItsChat([file])
        WitlySentFiles.didTry([file])
        WitlySendAtOnce.finish(file)
    }
}

/// Takes what is sent, as its chat does. The test says when it is there.
private final class Sending {
    private(set) var sent: (file: URL, roomID: String)?
    private var cancellable: AnyCancellable?
    
    init(_ actions: PassthroughSubject<WitlyAssistantAction, Never>) {
        cancellable = actions.sink { [weak self] action in
            guard case .sendAtOnce(let file, let roomID) = action, WitlySendAtOnce.take([file]) != nil else { return }
            self?.sent = (file, roomID)
        }
    }
}

/// Stands in for KLIPY. What it wasn't told to find, it doesn't find.
actor PopularFake: WitlyKlipyProtocol {
    private let isSwitchedOn: Bool
    private var pages: [String: [[String]]] = [:]
    /// What every call gets.
    private var failure: WitlyKlipyError?
    private var isHeld = false
    private var released: Set<String> = []
    private var picture: Data?
    /// Kind, words and page of every search.
    private(set) var asked: [String] = []
    private(set) var shared: [String] = []
    private(set) var reported: [String] = []
    
    init(isOn: Bool = true) {
        isSwitchedOn = isOn
    }
    
    // MARK: - For the test
    
    func answer(_ words: String, in kind: WitlyKlipyKind, with pages: [String]...) {
        self.pages["\(kind.rawValue) \(words)"] = pages
    }
    
    /// Nil to answer again.
    func fail(with failure: WitlyKlipyError?) {
        self.failure = failure
    }
    
    /// Answers then come only after `release`.
    func hold(_ isHeld: Bool) {
        self.isHeld = isHeld
    }
    
    func release(_ words: String) {
        released.insert(words)
    }
    
    /// In place of something that is no picture.
    func draw(_ picture: Data) {
        self.picture = picture
    }
    
    func waitUntilAsked(times: Int) async {
        while asked.count < times {
            await Task.yield()
        }
    }
    
    func waitUntilShared() async {
        while shared.isEmpty {
            await Task.yield()
        }
    }
    
    static func item(_ slug: String, kind: WitlyKlipyKind, files: [(String, String, Int)]? = nil) -> WitlyKlipyItem {
        let files = files ?? [("hd", kind == .gif ? "gif" : "png", 1000), ("sm", "webp", 100)]
        var sizes: [String: [String: [String: Any]]] = [:]
        for (size, format, bytes) in files {
            sizes[size, default: [:]][format] = ["url": "https://static.klipy.com/\(slug)/\(size).\(format)", "width": 400, "height": 300, "size": bytes]
        }
        let answer: [String: Any] = ["result": true, "data": ["data": [["slug": slug, "title": slug, "type": "gif", "file": sizes] as [String: Any]]]]
        // swiftlint:disable:next force_try force_unwrapping
        return try! JSONDecoder().decode(WitlyKlipyResponse.self, from: JSONSerialization.data(withJSONObject: answer)).page(of: kind)!.items[0]
    }
    
    // MARK: - WitlyKlipyProtocol
    
    func isOn() async throws -> Bool {
        isSwitchedOn
    }
    
    func search(_ words: String, in kind: WitlyKlipyKind, page: Int) async throws -> WitlyKlipyPage {
        try await results(of: words, in: kind, page: page)
    }
    
    func trending(_ kind: WitlyKlipyKind, page: Int) async throws -> WitlyKlipyPage {
        try await results(of: "", in: kind, page: page)
    }
    
    func data(of file: WitlyKlipyItem.File) async throws -> Data {
        let name = file.url.lastPathComponent
        asked.append(name)
        try await wait(for: name)
        return picture ?? Data(name.utf8)
    }
    
    func shared(_ item: WitlyKlipyItem, foundWith words: String?) async throws {
        shared.append("\(item.id) \(words ?? "nil")")
    }
    
    func report(_ item: WitlyKlipyItem, reason: WitlyKlipyReportReason) async throws {
        if let failure {
            throw failure
        }
        reported.append("\(item.id) \(reason.rawValue)")
    }
    
    // MARK: - Private
    
    private func results(of words: String, in kind: WitlyKlipyKind, page: Int) async throws -> WitlyKlipyPage {
        asked.append("\(kind.rawValue) \(words) \(page)")
        try await wait(for: words)
        let pages = pages["\(kind.rawValue) \(words)"] ?? []
        guard pages.indices.contains(page - 1) else { return .init() }
        return .init(items: pages[page - 1].map { Self.item($0, kind: kind) }, hasMore: page < pages.count)
    }
    
    /// Also answers a call that was cancelled, as an answer can be on its way by then.
    private func wait(for words: String) async throws {
        while isHeld, !released.contains(words) {
            await Task.yield()
        }
        if let failure {
            throw failure
        }
    }
}

/// The results with one of them open in their place, or a page on top, as the chat's info.
@Observable
private final class PlacePages {
    let place = WitlyPopularPlace()
    var isOpen = false
    var path = [Int]()
    @ObservationIgnored var appeared = 0
    @ObservationIgnored var disappeared = 0
}

private struct PlaceList: View {
    @Bindable var pages: PlacePages
    
    var body: some View {
        NavigationStack(path: $pages.path) {
            ZStack {
                if pages.isOpen {
                    Text("One")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(0..<50, id: \.self) { Text("\($0)").frame(height: 100) }
                        }
                    }
                    .witlyComesBack(to: pages.place, among: 0)
                    .onAppear { pages.appeared += 1 }
                    .onDisappear { pages.disappeared += 1 }
                }
            }
            .navigationDestination(for: Int.self) { _ in Text("Info") }
        }
    }
}

private extension UIView {
    var firstScrollView: UIScrollView? {
        if let scrollView = self as? UIScrollView {
            return scrollView
        }
        for view in subviews {
            if let scrollView = view.firstScrollView {
                return scrollView
            }
        }
        return nil
    }
}
