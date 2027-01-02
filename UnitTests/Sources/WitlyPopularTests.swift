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
    
    // MARK: - Tabs
    
    @Test("Where \"Memes\" doesn't fit, \"GIFs\" gets smaller with it, and at the usual sizes nothing does")
    func tabsAreEquallyLarge() {
        // What an iPhone SE has beside the button to close.
        let narrow = tabsHeight(inWidth: 299, textSize: .accessibility5)
        #expect(narrow < tabsHeight(inWidth: 600, textSize: .accessibility5) - 2)
        #expect(narrow > tabsHeight(inWidth: 600, textSize: .accessibility1))
        
        #expect(tabsHeight(inWidth: 260, textSize: .large) == 44)
        #expect(tabsHeight(inWidth: 260, textSize: .xxxLarge) == tabsHeight(inWidth: 600, textSize: .xxxLarge))
    }
    
    /// The higher of the two counts.
    private func tabsHeight(inWidth width: CGFloat, textSize: DynamicTypeSize) -> CGFloat {
        let tabs = WitlyPopularTabs(chosen: .meme) { _ in }
        return UIHostingController(rootView: tabs.environment(\.dynamicTypeSize, textSize)).sizeThatFits(in: .init(width: width, height: 1000)).height
    }
    
    @Test("Where \"Search KLIPY\" doesn't fit on the card, the magnifier goes first, and only then do the words get smaller")
    func magnifierGoesFirst() {
        let whole = searchWords(inWidth: 2000)
        #expect(searchWords(inWidth: whole.width.rounded(.up)).width > whole.width - 1)
        
        let words = searchWords(inWidth: whole.width - 2)
        #expect(words.width < whole.width - 19)
        #expect(words.height > whole.height - 1)
        
        let small = searchWords(inWidth: words.width * 0.7)
        #expect(small.width <= words.width * 0.7 + 1)
        #expect(small.height < words.height - 2)
    }
    
    private func searchWords(inWidth width: CGFloat) -> CGSize {
        let words = WitlyPopularSearchWords().environment(\.dynamicTypeSize, .accessibility5)
        return UIHostingController(rootView: words).sizeThatFits(in: .init(width: width, height: 1000))
    }
    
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
    
    @Test("The tab used last is kept by its name for each account, and goes when the account leaves the phone")
    func tabUsedLast() throws {
        let suite = "WitlyPopularTests.tabUsedLast"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(WitlyPopularTabMemory(userID: "@a:b", defaults: defaults).kind == .gif)
        
        WitlyPopularTabMemory(userID: "@a:b", defaults: defaults).kind = .meme
        #expect(defaults.persistentDomain(forName: suite) as? [String: String] == ["witly.popular_tab.@a:b": "Memes"])
        #expect(WitlyPopularTabMemory(userID: "@a:b", defaults: defaults).kind == .meme)
        #expect(WitlyPopularTabMemory(userID: "@other:b", defaults: defaults).kind == .gif)
        
        WitlyPopularTabMemory.forget(userID: "@a:b", defaults: defaults)
        #expect(WitlyPopularTabMemory(userID: "@a:b", defaults: defaults).kind == .gif)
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
        let search = WitlyPopularSearch(popular: popular)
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
        let search = WitlyPopularSearch(popular: popular)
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
        let search = WitlyPopularSearch(popular: popular, words: "old")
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
        let search = WitlyPopularSearch(popular: popular, words: "karaoke")
        search.start()
        try await waitUntil { search.feed.items.map(\.id) == ["c"] }
        search.words = ""
        search.wordsChanged()
        #expect(search.feed.phase == .searching)
        #expect(search.feed.items.isEmpty)
        try await waitUntil { search.feed.items.map(\.id) == ["a"] }
    }
    
    @Test("A quick word shows its results with an empty field, for both kinds, and a second tap brings back what is popular")
    func quickWord() async throws {
        await klipy.answer("", in: .gif, with: ["popular"])
        await klipy.answer("Haha", in: .gif, with: ["gif"])
        await klipy.answer("Haha", in: .meme, with: ["meme"])
        let search = WitlyPopularSearch(popular: popular, kind: .gif)
        search.start()
        try await waitUntil { search.feed.items.map(\.id) == ["popular"] }
        // Nothing is asked for a word before its tap.
        #expect(await klipy.asked == ["gifs  1"])
        search.tap(.haha)
        #expect(search.quickWord == .haha)
        #expect(search.words.isEmpty)
        try await waitUntil { search.feed.items.map(\.id) == ["gif"] }
        search.show(.meme)
        #expect(search.quickWord == .haha)
        try await waitUntil { search.feed.items.map(\.id) == ["meme"] }
        search.show(.gif)
        search.tap(.haha)
        #expect(search.quickWord == nil)
        try await waitUntil { search.feed.items.map(\.id) == ["popular"] }
    }
    
    @Test("Typing takes the chosen look from a quick word, and an empty field then brings back what is popular")
    func quickWordAndTyping() async throws {
        await klipy.answer("", in: .gif, with: ["popular"])
        await klipy.answer("Wow", in: .gif, with: ["wow"])
        let search = WitlyPopularSearch(popular: popular, kind: .gif)
        search.tap(.wow)
        try await waitUntil { search.feed.items.map(\.id) == ["wow"] }
        search.wordsChanged()
        #expect(search.quickWord == .wow, "The field was empty before too")
        search.words = "k"
        search.wordsChanged()
        #expect(search.quickWord == nil)
        #expect(search.feed.items.map(\.id) == ["wow"])
        search.words = ""
        search.wordsChanged()
        try await waitUntil { search.feed.items.map(\.id) == ["popular"] }
    }
    
    @Test("The quick words, in their order")
    func quickWords() {
        #expect(WitlyPopularQuickWord.allCases.map { $0.title } == ["Haha", "Yes", "No", "Love", "Thanks", "Wow", "Sad", "Hi"])
    }
    
    @Test("Memes and GIFs share the words, and each keeps its own results")
    func otherKind() async throws {
        await klipy.answer("karaoke", in: .meme, with: ["meme"])
        await klipy.answer("karaoke", in: .gif, with: ["gif"])
        let search = WitlyPopularSearch(popular: popular, words: "karaoke")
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
        let search = WitlyPopularSearch(popular: popular, words: "karaoke")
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
    
    @Test("The page opens with an empty field and what is popular, so no word goes to KLIPY that the user didn't type")
    func opensWithoutWords() async throws {
        let search = WitlyPopularSearch(popular: popular)
        #expect(search.words.isEmpty)
        #expect(search.kind == .meme)
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        search.show(.gif)
        try await waitUntil { search.feed.phase == .ready }
        #expect(await klipy.asked == ["static-memes  1", "gifs  1"])
    }
    
    // MARK: - More
    
    @Test("Scrolling to the end adds the next page in KLIPY's order, also one that came before")
    func nextPage() async throws {
        await klipy.answer("", in: .meme, with: ["b", "a"], ["a", "c"])
        let search = WitlyPopularSearch(popular: popular)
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
        let search = WitlyPopularSearch(popular: popular)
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
        let search = WitlyPopularSearch(popular: popular, words: "jazz walrus")
        search.start()
        try await waitUntil { search.feed.phase == .ready }
        #expect(search.feed.items.isEmpty)
    }
    
    @Test("After the limit the same search can be tried again")
    func limitReached() async throws {
        await klipy.answer("karaoke", in: .meme, with: ["c"])
        await klipy.fail(with: .limitReached)
        let search = WitlyPopularSearch(popular: popular, words: "karaoke")
        search.start()
        try await waitUntil { search.feed.phase == .failed(.limitReached) }
        await klipy.fail(with: nil)
        search.search()
        try await waitUntil { search.feed.items.map(\.id) == ["c"] }
    }
    
    @Test("What it says when nothing is found, and only a search can be cleared", arguments: [true, false])
    func nothingFoundMessage(isSearch: Bool) async throws {
        let search = WitlyPopularSearch(popular: popular, words: isSearch ? "jazz walrus" : "")
        #expect(message(of: search)?.title == "Searching…")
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
        let search = WitlyPopularSearch(popular: popular)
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
        let search = WitlyPopularSearch(popular: popular)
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
    
    @Test("The low sheet has room for four usual results and 21 of a fifth. iOS adds 34 for the home indicator", arguments: [(375.0, 812.0, 630.0), (402, 874, 644), (440, 956, 644)])
    func lowHeight(width: Double, height: Double, whole: Double) {
        #expect(abs(WitlyPopularLayout.lowHeight(windowSize: .init(width: width, height: height)) + 34 - whole) < 0.01)
        // While the phone is turned back, its window can still be the wide one.
        #expect(abs(WitlyPopularLayout.lowHeight(windowSize: .init(width: height, height: width)) + 34 - whole) < 0.01)
    }
    
    @Test("Three are beside each other, two with the largest text, and on its side as many as fit with 104 or more each",
          arguments: [(320.0, false, false, 3), (440, false, false, 3), (1024, false, false, 3), (375, false, true, 2), (320, true, false, 3),
                      (659, true, false, 5), (660, true, false, 6), (767, true, false, 6), (768, true, false, 7), (768, true, true, 7)])
    func columns(width: Double, isOnItsSide: Bool, isLargestText: Bool, count: Int) {
        #expect(WitlyPopularLayout.columns(inWidth: width, isOnItsSide: isOnItsSide, isLargestText: isLargestText) == count)
    }
    
    @Test("The sheet is at its full height at once on a short phone, on its side and with large text")
    func alwaysFull() {
        let usual = CGSize(width: 375, height: 812)
        #expect(!WitlyPopularLayout.isAlwaysFull(windowSize: usual, textSize: .large, isOnItsSide: false))
        #expect(!WitlyPopularLayout.isAlwaysFull(windowSize: usual, textSize: .xxLarge, isOnItsSide: false))
        #expect(WitlyPopularLayout.isAlwaysFull(windowSize: usual, textSize: .xxxLarge, isOnItsSide: false))
        #expect(WitlyPopularLayout.isAlwaysFull(windowSize: .init(width: 812, height: 375), textSize: .large, isOnItsSide: true))
        #expect(WitlyPopularLayout.isAlwaysFull(windowSize: .init(width: 375, height: 667), textSize: .large, isOnItsSide: false))
        // While the phone is turned back, its window can still be the wide one.
        #expect(!WitlyPopularLayout.isAlwaysFull(windowSize: .init(width: 812, height: 375), textSize: .large, isOnItsSide: false))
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
    
    /// With the 8 above and below it.
    private func quoteHeight(_ text: String, textSize: DynamicTypeSize) throws -> CGFloat {
        let item = TextRoomTimelineItem(id: held.id, timestamp: .now, isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: held.sender,
                                        content: .init(body: text))
        return try height(of: WitlyPopularQuote(reply: #require(.init(to: item, in: "!a:b"))) { }, textSize: textSize)
    }
    
    private func elementsQuoteHeight(_ text: String, textSize: DynamicTypeSize) -> CGFloat {
        let details = TimelineItemReplyDetails.loaded(sender: held.sender, eventID: "$held", eventContent: .message(.text(.init(body: text))))
        return height(of: TimelineReplyView(placement: .composer, timelineItemReplyDetails: details, maxWidth: .infinity), textSize: textSize)
    }
    
    private func height(of quote: some View, textSize: DynamicTypeSize) -> CGFloat {
        let context = TimelineViewModel.mock.context
        let view = quote
            .environmentObject(context)
            .environment(\.timelineContext, context)
            .environment(\.dynamicTypeSize, textSize)
        return UIHostingController(rootView: view).sizeThatFits(in: .init(width: 360, height: 2000)).height
    }
    
    private func reply(in roomID: String) -> WitlyPopularReply? {
        .init(to: held, in: roomID)
    }
    
    /// The message that the chat sends the file as a reply to.
    private func answered(by file: URL, in roomID: String) -> String? {
        (WitlySendAtOnce.replySender(for: [file], in: JoinedRoomProxyMock(.init(id: roomID))) as? WitlyReplyMediaSender)?.eventID
    }
    
    @Test("With the largest text the quote has one line of the message, and with smaller text two. It is never lower than its ×",
          arguments: [(.xSmall, 2), (.xxxLarge, 2), (.accessibility1, 1), (.accessibility5, 1)] as [(DynamicTypeSize, Int)])
    func quoteLines(textSize: DynamicTypeSize, lines: Int) throws {
        let long = String(repeating: "who's telling him ", count: 20)
        let (one, all) = try (quoteHeight("One", textSize: textSize), quoteHeight(long, textSize: textSize))
        #expect(one >= 44 + 2 * 8)
        #expect((all > one + 1) == (lines == 2))
        // The quote in the message field stays as it was.
        #expect(elementsQuoteHeight(long, textSize: textSize) > elementsQuoteHeight("One", textSize: textSize) + 1)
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
