//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// How the title and the filters of Chats become one bar while the list scrolls.
struct WitlyInboxBarTests {
    private static let topHeight: CGFloat = 60
    /// "Chats" at 34, and "Instagram".
    private static let titleSize: CGFloat = 34
    private static let chats = CGRect(x: 18, y: 6, width: 97, height: 44)
    private static let instagram = CGRect(x: 18, y: 6, width: 170, height: 44)
    private static let noSignal = CGSize(width: 90, height: 24)
    private static let sign: CGFloat = 52
    
    // MARK: - The way
    
    @Test
    func atTheTopNothingHasMoved() {
        for offset in [0, -80] as [CGFloat] {
            let shape = shape(offset)
            #expect(shape.title == 0)
            #expect(shape.filters == 0)
            #expect(shape.travel == 0)
            #expect(shape.beside == 0)
            #expect(shape.sign == 0)
        }
    }
    
    @Test
    func after58PointsItIsSlim() {
        #expect(shape(29).title == 0.5)
        #expect(shape(57).title < 1)
        for offset in [58, 600] as [CGFloat] {
            let shape = shape(offset)
            #expect(shape.title == 1)
            #expect(shape.filters == 1)
            #expect(shape.travel == Self.topHeight - WitlyInboxBarRoom.lineTop)
            #expect(shape.sign == 1)
        }
    }
    
    @Test("The search field before iOS 26 scrolls away first, and only then the filters come beside the title")
    func theSearchFieldGoesFirst() {
        #expect(shape(58, gap: 60).title == 1)
        #expect(shape(56, gap: 60).filters == 0)
        #expect(shape(58, gap: 60).travel == 58)
        #expect(shape(114, gap: 60).filters == 1)
        #expect(shape(114, gap: 60).travel == 114)
    }
    
    @Test
    func withReduceMotionItChangesAtOnce() {
        #expect(shape(31, reduceMotion: true).title == 0)
        #expect(shape(31, reduceMotion: true).travel == 0)
        #expect(shape(32, reduceMotion: true).title == 1)
        #expect(shape(32, reduceMotion: true).travel == Self.topHeight - WitlyInboxBarRoom.lineTop)
        #expect(shape(40, gap: 60, reduceMotion: true).travel == 40)
        #expect(shape(80, gap: 60, reduceMotion: true).travel == 60)
        #expect(shape(92, gap: 60, reduceMotion: true).filters == 1)
    }
    
    @Test("The filters never lie over the title", arguments: [0, 60] as [CGFloat], [31, 34, 40] as [CGFloat])
    func neverOverTheTitle(gap: CGFloat, titleSize: CGFloat) throws {
        let title = CGRect(x: 18, y: 6, width: Self.chats.width * titleSize / Self.titleSize, height: 44)
        let room = room(393, title: title, titleSize: titleSize)
        for offset in stride(from: 0, through: 200, by: 1) as StrideThrough<CGFloat> {
            let shape = shape(offset, gap: gap, titleSize: titleSize)
            let filters = try #require(layout(room, shape, gap: gap).frames(width: 393, topHeight: Self.topHeight, hasFilters: true, sign: nil).frames[.filters])
            let size = titleSize - shape.title * (titleSize - WitlyInboxBarRoom.slimTitleSize)
            let titleEnd = title.minX + title.width * size / titleSize
            // The words are 1.2 times their size high, and a filter is as high as its row.
            let titleBottom = title.midY + size * 0.6
            #expect(filters.minY >= titleBottom - 0.5 || filters.minX + WitlyInboxBarRoom.edge >= titleEnd, "Scrolled by \(offset)")
        }
    }
    
    // MARK: - The slim bar
    
    @Test
    func theSlimBarIs53High() throws {
        let room = room(393, sign: Self.sign)
        let slim = layout(room, shape(300)).frames(width: 393, topHeight: Self.topHeight, hasFilters: true, sign: .init(width: Self.sign, height: 44))
        let line = try #require(slim.frames[.line])
        #expect(line.maxY == 53)
        #expect(slim.frames[.back]?.maxY == line.minY)
        
        let filters = try #require(slim.frames[.filters])
        // 10 after the title, and their margin before that.
        let titleEnd = Self.chats.minX + Self.chats.width * 18 / 34
        #expect(abs(filters.minX + WitlyInboxBarRoom.edge - titleEnd - 10) < 0.01)
        let sign = try #require(slim.frames[.sign])
        #expect(sign.maxX == 393 - WitlyInboxBarRoom.edge)
        #expect(abs(sign.minX - filters.maxX - WitlyInboxBarRoom.beforeSign) < 0.01)
        #expect(sign.minY == filters.minY)
    }
    
    @Test
    func atTheTopTheFiltersAreWhereTheListKeepsTheirPlace() {
        for gap in [0, 60] as [CGFloat] {
            let frames = layout(room(393), shape(0, gap: gap), gap: gap).frames(width: 393, topHeight: Self.topHeight, hasFilters: true, sign: nil).frames
            #expect(frames[.filters]?.minY == Self.topHeight + gap)
            #expect(frames[.filters]?.minX == 0)
            #expect(frames[.filters]?.width == 393)
        }
    }
    
    // MARK: - The search field before iOS 26
    
    @Test
    func theSearchFieldScrollsAwayWithTheList() throws {
        for offset in [0, 20, 40, 300] as [CGFloat] {
            let shape = shape(offset, gap: 60)
            let frames = layout(room(393), shape, gap: 60).frames(width: 393, topHeight: Self.topHeight, field: 60, hasFilters: true, sign: nil).frames
            #expect(frames[.field]?.minY == Self.topHeight - offset)
            #expect(shape.isFieldInView == (offset < 30))
            // Nothing of it shows below the filters.
            let filters = try #require(frames[.filters])
            #expect(filters.minY >= Self.topHeight + 60 - offset)
        }
    }
    
    @Test("During a search the field stays, and the paper is behind all of it")
    func theSearchFieldStaysDuringASearch() {
        let layout = layout(room(393), shape(0, gap: 60), gap: 60, isFieldPinned: true)
        let searching = layout.frames(width: 393, topHeight: Self.topHeight, field: 60, hasFilters: false, sign: nil)
        #expect(searching.frames[.field]?.minY == Self.topHeight)
        #expect(searching.frames[.back]?.maxY == 120)
        #expect(searching.frames[.line]?.minY == 120)
        // Before anything is typed the filters are still below it.
        let empty = layout.frames(width: 393, topHeight: Self.topHeight, field: 60, hasFilters: true, sign: nil)
        #expect(empty.frames[.filters]?.minY == 120)
        #expect(empty.frames[.back]?.maxY == 120)
    }
    
    @Test("With the accessibility text sizes \"Cancel\" or \"No signal\" is under the title, and no name shows through it")
    func thePaperIsBehindTheLineUnderTheTitle() {
        let topHeight: CGFloat = 126
        for hasFilters in [false, true] {
            // On the way, before the filters are there.
            let layout = layout(room(393, topHeight: topHeight), shape(20, gap: 90), gap: 90, hasLineBelowTitle: true)
            let frames = layout.frames(width: 393, topHeight: topHeight, field: 90, hasFilters: hasFilters, sign: nil).frames
            #expect(frames[.back] == CGRect(x: 0, y: 0, width: 393, height: topHeight))
            #expect(hasFilters || frames[.line]?.minY == topHeight)
        }
        // Without that line it is the slim bar.
        let slim = layout(room(393), shape(300)).frames(width: 393, topHeight: Self.topHeight, hasFilters: false, sign: nil).frames
        #expect(slim[.back]?.maxY == 52)
        #expect(slim[.line]?.minY == 52)
    }
    
    // MARK: - The line about the phone
    
    @Test("It is under the title and above the search field, and scrolls away with them", arguments: [0, 60] as [CGFloat])
    func itScrollsAwayWithTheList(gap: CGFloat) throws {
        let phoneLine: CGFloat = 56
        for offset in [0, 20, 40, 300] as [CGFloat] {
            let shape = shape(offset, phoneLine: phoneLine, gap: gap)
            let frames = layout(room(393), shape, gap: gap)
                .frames(width: 393, topHeight: Self.topHeight, phoneLine: phoneLine, field: gap > 0 ? gap : nil, hasFilters: true, sign: nil).frames
            #expect(frames[.phoneLine] == CGRect(x: 0, y: Self.topHeight - offset, width: 393, height: phoneLine))
            #expect(shape.isPhoneLineInView == (offset < 36))
            #expect(gap == 0 || frames[.field]?.minY == Self.topHeight + phoneLine - offset)
            // Nothing of it shows below the filters.
            let filters = try #require(frames[.filters])
            #expect(filters.minY >= Self.topHeight + phoneLine + gap - offset)
        }
        // Then the bar is slim, as without it.
        #expect(shape(300, phoneLine: phoneLine, gap: gap).filters == 1)
        #expect(shape(300, phoneLine: phoneLine, gap: gap).travel == Self.topHeight + phoneLine + gap - WitlyInboxBarRoom.lineTop)
    }
    
    // MARK: - What is being made
    
    @Test("The pill stands beside the title only if it covers nothing there")
    func thePillBesideTheTitle() {
        let pill = CGSize(width: 214, height: 44)
        #expect(WitlyInboxBarRoom.hasRoom(for: pill, beside: Self.chats, in: 393))
        #expect(WitlyInboxBarRoom.hasRoom(for: pill, beside: Self.chats, in: 349))
        #expect(!WitlyInboxBarRoom.hasRoom(for: pill, beside: Self.chats, in: 348))
        #expect(!WitlyInboxBarRoom.hasRoom(for: pill, beside: Self.instagram, in: 393))
        #expect(!WitlyInboxBarRoom.hasRoom(for: .init(width: 214, height: 70), beside: Self.chats, in: 393), "Two lines of large text.")
    }
    
    @Test("The small sign is at the right of the title, and left of the sign for requests in the slim bar", arguments: [320, 393] as [CGFloat])
    func theSmallSign(width: CGFloat) throws {
        for sign in [nil, Self.sign] {
            let room = room(width, sign: sign, hasSmall: true)
            for (offset, isSlim) in [(0, false), (300, true)] as [(CGFloat, Bool)] {
                let shape = shape(offset)
                let frames = layout(room, shape).frames(width: width, topHeight: Self.topHeight, hasFilters: true,
                                                        sign: isSlim ? sign.map { .init(width: $0, height: 44) } : nil, hasSmall: true).frames
                let small = try #require(frames[.small])
                #expect(small.size == .init(width: 44, height: 44))
                #expect(small.minX > Self.chats.maxX)
                let filters = try #require(frames[.filters])
                #expect(!small.insetBy(dx: 0.5, dy: 0.5).intersects(filters), "Scrolled by \(offset)")
                if isSlim, sign != nil {
                    let requests = try #require(frames[.sign])
                    #expect(small.maxX <= requests.minX)
                } else {
                    #expect(small.maxX == width - WitlyInboxBarRoom.smallEdge)
                }
            }
        }
    }
    
    @Test("\"No signal\" stays left of the small sign")
    func theSmallSignAndNoSignal() {
        let room = room(430, noSignal: Self.noSignal, sign: Self.sign, hasSmall: true)
        #expect(room.smallEnd(sign: 1) == WitlyInboxBarRoom.smallEdge)
        #expect(room.signEnd == WitlyInboxBarRoom.edge + WitlyInboxBarRoom.smallOutside + Self.noSignal.width + WitlyInboxBarRoom.beforeSign)
    }
    
    // MARK: - Who gets the room
    
    @Test
    func noSignalGoesBeforeTheSign() {
        let wide = room(430, noSignal: Self.noSignal, sign: Self.sign)
        #expect(wide.isBesideTitle)
        #expect(wide.showsSign)
        #expect(wide.signEnd == WitlyInboxBarRoom.edge + Self.noSignal.width + WitlyInboxBarRoom.beforeSign)
        
        let narrow = room(320, noSignal: Self.noSignal, sign: Self.sign)
        #expect(narrow.isBesideTitle)
        #expect(!narrow.showsSign)
    }
    
    @Test("Without room for one filter beside the title they have a line of their own, and the sign stays")
    func aLineOfTheirOwn() {
        let long = CGRect(x: 18, y: 6, width: 420, height: 44)
        let room = room(320, title: long)
        #expect(!room.isBesideTitle)
        #expect(room.filtersY >= Self.chats.maxY)
        #expect(room.end(beside: 1, sign: 1) == 0)
        let wider = self.room(340, title: long, sign: Self.sign)
        #expect(!wider.isBesideTitle)
        #expect(wider.showsSign)
    }
    
    @Test
    func onTheNarrowestIPhoneAnAppsNameAndTheSignFit() {
        let room = room(320, title: Self.instagram, sign: Self.sign)
        #expect(room.isBesideTitle)
        #expect(room.showsSign)
    }
    
    /// With the accessibility text sizes.
    @Test
    func noSignalUnderTheTitleStaysThere() {
        let room = room(393, noSignal: .init(width: 260, height: 60), topHeight: 126)
        #expect(!room.isBesideTitle)
        #expect(room.filtersY == 120)
    }
    
    @Test("As large as the title of You, and no larger with the accessibility text sizes")
    @MainActor
    func theTitleGrowsWithTheText() {
        #expect(WitlyInboxBarRoom.titleSize(at: .large) == 34)
        #expect(WitlyInboxBarRoom.titleSize(at: .small) < 34)
        let largest = WitlyInboxBarRoom.titleSize(at: .xxxLarge)
        #expect(largest > 34)
        #expect(WitlyInboxBarRoom.titleSize(at: .accessibility5) == largest)
    }
    
    // MARK: - Helpers
    
    private func shape(_ scrolled: CGFloat, phoneLine: CGFloat = 0, gap: CGFloat = 0, titleSize: CGFloat = Self.titleSize,
                       reduceMotion: Bool = false) -> WitlyInboxBarShape {
        .init(scrolled: scrolled, topHeight: Self.topHeight, phoneLine: phoneLine, gap: gap, compactY: WitlyInboxBarRoom.lineTop, titleSize: titleSize,
              reduceMotion: reduceMotion)
    }
    
    private func room(_ width: CGFloat, title: CGRect = Self.chats, titleSize: CGFloat = Self.titleSize, noSignal: CGSize? = nil, sign: CGFloat? = nil,
                      topHeight: CGFloat = Self.topHeight, hasSmall: Bool = false) -> WitlyInboxBarRoom {
        .init(width: width, title: title, titleSize: titleSize, noSignal: noSignal, sign: sign, topHeight: topHeight, hasSmall: hasSmall)
    }
    
    private func layout(_ room: WitlyInboxBarRoom, _ shape: WitlyInboxBarShape, gap: CGFloat = 0, isFieldPinned: Bool = false,
                        hasLineBelowTitle: Bool = false) -> WitlyInboxBarLayout {
        .init(travel: shape.travel, gap: gap, fieldTravel: shape.fieldTravel, isFieldPinned: isFieldPinned, hasLineBelowTitle: hasLineBelowTitle,
              compactY: room.filtersY, filtersX: room.filtersStart(shrunk: shape.title) * shape.beside,
              filtersEnd: room.end(beside: shape.beside, sign: shape.sign), signEnd: room.signEnd, smallEnd: room.smallEnd(sign: shape.sign),
              isSignBesideFilters: room.isBesideTitle)
    }
}
