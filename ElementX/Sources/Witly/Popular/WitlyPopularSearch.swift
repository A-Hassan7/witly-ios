//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What the page for popular memes and GIFs shows: the results of the last search, or what is popular now. KLIPY is asked when the user
/// taps Search, and not at every letter: it only answers so many requests an hour.
@Observable
final class WitlyPopularSearch {
    enum Phase: Equatable {
        case searching
        case ready
        case loadingMore
        /// Results that were there before stay.
        case failed(WitlyKlipyError)
    }
    
    /// The results of one kind, in KLIPY's order, with nothing added or taken out.
    struct Feed: Equatable {
        var items: [WitlyKlipyItem] = []
        var phase = Phase.searching
        fileprivate var nextPage = 1
        fileprivate var hasMore = true
    }
    
    /// What is in the field. Nothing is asked for it before `search()`.
    var words: String
    private(set) var kind: WitlyKlipyKind
    /// What the results are for. Empty for what is popular now.
    private(set) var searchedWords = ""
    /// The quick word that was tapped, if the results are for one. The field stays empty then.
    private(set) var quickWord: WitlyPopularQuickWord?
    private var feeds: [WitlyKlipyKind: Feed] = [:]
    
    @ObservationIgnored private let popular: WitlyPopular
    /// Goes up whenever what was asked for isn't wanted any more, so that the answer to an older one is dropped however late it comes.
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var tasks: [WitlyKlipyKind: Task<Void, Never>] = [:]
    
    var feed: Feed {
        feeds[kind] ?? .init()
    }
    
    /// - Parameter words: what to search for at once, only for tests and made-up screens. The app opens with what is popular now.
    init(popular: WitlyPopular, kind: WitlyKlipyKind = .meme, words: String = "") {
        self.popular = popular
        self.kind = kind
        self.words = words
        searchedWords = Self.trimmed(words)
    }
    
    /// The page came up.
    func start() {
        guard feeds[kind] == nil else { return }
        load()
    }
    
    /// The user tapped Search. A second tap for the same words doesn't ask again, unless they had no answer.
    func search() {
        quickWord = nil
        ask(for: Self.trimmed(words))
    }
    
    /// A tap on a quick word. On the chosen one it brings back what is popular.
    func tap(_ word: WitlyPopularQuickWord) {
        words = ""
        quickWord = word == quickWord ? nil : word
        ask(for: quickWord?.title ?? "")
    }
    
    /// Back to what is popular, with an empty field.
    func clear() {
        words = ""
        search()
    }
    
    /// An empty field brings back what is popular, without a tap on Search. Once something is typed no quick word is chosen any more.
    func wordsChanged() {
        guard Self.trimmed(words).isEmpty else {
            quickWord = nil
            return
        }
        guard quickWord == nil, !searchedWords.isEmpty else { return }
        search()
    }
    
    /// The words stay, and each kind has its own results for them.
    func show(_ kind: WitlyKlipyKind) {
        self.kind = kind
        start()
    }
    
    /// What is popular of this kind, whatever was searched for or tapped before.
    func showPopular(_ kind: WitlyKlipyKind) {
        // First, or the other kind would be asked for.
        self.kind = kind
        clear()
    }
    
    /// The user has scrolled to the last one.
    func showMore() {
        guard let feed = feeds[kind], feed.phase == .ready, feed.hasMore else { return }
        load()
    }
    
    /// For what went wrong last, which can be the first page or a later one.
    func tryAgain() {
        guard case .failed = feeds[kind]?.phase else { return }
        load()
    }
    
    /// What was still loading is asked for again when the page comes back. It didn't fail.
    func stop() {
        round += 1
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        for (kind, feed) in feeds {
            switch feed.phase {
            case .searching: feeds[kind] = nil
            case .loadingMore: feeds[kind]?.phase = .ready
            case .ready, .failed: break
            }
        }
    }
    
    // MARK: - Private
    
    private func ask(for new: String) {
        if new == searchedWords, let feed = feeds[kind] {
            guard case .failed = feed.phase else { return }
        }
        searchedWords = new
        stop()
        feeds = [:]
        load()
    }
    
    private func load() {
        var feed = feeds[kind] ?? .init()
        feed.phase = feed.items.isEmpty ? .searching : .loadingMore
        feeds[kind] = feed
        tasks[kind] = Task { [weak self, popular, kind, round, searchedWords, page = feed.nextPage] in
            let answer: Result<WitlyKlipyPage, Error>
            do {
                answer = try await .success(popular.page(page, of: searchedWords, in: kind))
            } catch {
                answer = .failure(error)
            }
            self?.received(answer, of: kind, for: round)
        }
    }
    
    private func received(_ answer: Result<WitlyKlipyPage, Error>, of kind: WitlyKlipyKind, for round: Int) {
        guard round == self.round, var feed = feeds[kind] else { return }
        switch answer {
        case .success(let page):
            feed.items += page.items
            feed.nextPage += 1
            // An empty page would be asked for again and again.
            feed.hasMore = page.hasMore && !page.items.isEmpty
            feed.phase = .ready
        case .failure(let error):
            feed.phase = .failed(error as? WitlyKlipyError ?? .failed)
        }
        feeds[kind] = feed
    }
    
    private static func trimmed(_ words: String) -> String {
        words.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
