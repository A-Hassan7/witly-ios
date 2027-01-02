//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The way of a new pill to its place: when it starts, from where, and what the page shows meanwhile.
final class WitlyPillTravelTests {
    private let sam = "!sam:example.com"
    private let travel = WitlyPillTravel()
    private let pillSheet = WitlyPillSheet()
    private let window: UIWindow
    private let page = UIViewController()
    private let sheet = UIViewController()
    private let button = UIView(frame: .init(x: 16, y: 500, width: 288, height: 53))
    private var views: [UIView] = []
    private var appeared = 0
    
    init() async throws {
        window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        window.frame = .init(x: 0, y: 0, width: 320, height: 640)
        window.rootViewController = page
        window.isHidden = false
        sheet.modalPresentationStyle = .overFullScreen
        page.present(sheet, animated: false)
        sheet.view.addSubview(button)
        pillSheet.view = button
        try await waitForTheSheet()
    }
    
    isolated deinit {
        window.isHidden = true
        window.rootViewController = nil
    }
    
    @Test("In a chat the pill stands below the bars with buttons, and only below those that are there")
    func belowTheBars() {
        let bars = WitlyChatBars(catchingUp: 40, pinned: 72, location: 66, requests: 120)
        #expect(bars.end(isCatchingUp: false, isPinned: false, isLocation: false, isRequests: false) == 0)
        #expect(bars.end(isCatchingUp: false, isPinned: true, isLocation: false, isRequests: false) == 72)
        #expect(bars.end(isCatchingUp: false, isPinned: true, isLocation: true, isRequests: false) == 138)
        #expect(bars.end(isCatchingUp: true, isPinned: true, isLocation: false, isRequests: false) == 112, "It moves the pinned message down.")
        #expect(bars.end(isCatchingUp: true, isPinned: false, isLocation: false, isRequests: false) == 0, "It has no button itself.")
        #expect(bars.end(isCatchingUp: false, isPinned: true, isLocation: false, isRequests: true) == 120, "Requests lie over it.")
    }
    
    @Test("Nothing moves while the sheet is still there. Then it starts above the message field, rises, and has its full colour for a moment")
    func fromTheFieldToItsPlace() async throws {
        let place = addPlace(roomID: sam, y: 100)
        addField(y: 560)
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) === place)
        #expect(place.isAwaited, "Already before there is one.")
        #expect(place.isHidden, "It isn't drawn yet.")
        
        let going = go(to: place)
        for _ in 0..<50 {
            try await Task.sleep(for: .milliseconds(10))
            #expect(copy == nil)
        }
        #expect(appeared == 0 && place.isAwaited)
        
        sheet.dismiss(animated: false)
        try await waitUntil { copy != nil }
        let layer = try #require(copy)
        let pill = try #require(layer.subviews.first)
        #expect(appeared == 1)
        #expect(abs(pill.center.x - 160) < 0.5)
        #expect(abs(pill.center.y + 44 * 1.15 / 2 - 548) < 0.5, "Its lower edge is 12 above the field.")
        #expect(layer.hitTest(pill.center, with: nil) === layer, "It can be tapped.")
        #expect(layer.hitTest(.init(x: 160, y: 300), with: nil) == nil, "The chat can be used.")
        
        #expect(place.isHidden, "Only the copy is drawn.")
        try await waitUntil { !place.isAwaited }
        #expect(place.isFull)
        #expect(abs(pill.center.y - 128) < 0.5, "Where the pill itself stands.")
        await going.value
        #expect(!place.isFull)
        #expect(copy == nil)
        #expect(appeared == 1)
    }
    
    @Test("With Reduce Motion nothing rises, and it has its full colour at its place once the sheet has gone")
    func reduceMotion() async throws {
        let place = addPlace(roomID: sam, y: 100)
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) === place)
        let going = go(to: place, reduceMotion: true)
        try await Task.sleep(for: .milliseconds(300))
        #expect(place.isAwaited)
        sheet.dismiss(animated: false)
        try await waitUntil { !place.isAwaited }
        #expect(place.isFull && appeared == 1)
        #expect(copy == nil)
        await going.value
        #expect(!place.isFull)
    }
    
    @Test("A pill that is there stays as it is until the new one has come, and can't be swiped away with it")
    func ontoAnother() async throws {
        let place = addPlace(roomID: sam, y: 100)
        #expect(travel.expect(from: pillSheet, roomID: sam, held: other) === place)
        #expect(place.shown(of: making) == other && !place.isHidden)
        let going = go(to: place, held: other)
        sheet.dismiss(animated: false)
        try await waitUntil { copy != nil }
        #expect(place.shown(of: making) == other && !place.isHidden)
        #expect(!place.canPutAway)
        await going.value
        #expect(place.shown(of: making) == making)
        #expect(place.canPutAway)
    }
    
    @Test("Without a message field the keyboard of the page goes with the sheet. One of a message field stays", arguments: [false, true])
    func keyboard(hasMessageField: Bool) async throws {
        let place = addPlace(roomID: sam, y: 100)
        if hasMessageField {
            addField(y: 560)
        }
        let search = UITextField(frame: .init(x: 16, y: 160, width: 288, height: 44))
        page.view.addSubview(search)
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) === place)
        sheet.dismiss(animated: false)
        try await waitUntil { sheet.viewIfLoaded?.window == nil }
        window.makeKey()
        #expect(search.becomeFirstResponder())
        
        let going = go(to: place)
        try await waitUntil { copy != nil }
        #expect(search.isFirstResponder == hasMessageField)
        await going.value
    }
    
    @Test("If the user goes to another page on the way, nothing of it stays there")
    func leftOnTheWay() async throws {
        let place = addPlace(roomID: sam, y: 100)
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) === place)
        let going = go(to: place)
        sheet.dismiss(animated: false)
        try await waitUntil { copy != nil }
        place.view?.removeFromSuperview()
        await going.value
        #expect(copy == nil)
        #expect(!place.isAwaited && !place.isFull)
    }
    
    @Test("It starts straight below its end, and never above that, as where the keyboard leaves no room")
    func start() {
        let end = CGPoint(x: 160, y: 128)
        let size = CGSize(width: 120, height: 40)
        #expect(WitlyPillTravel.start(of: size, scale: 1, to: end, above: 500) == .init(x: 160, y: 468))
        #expect(WitlyPillTravel.start(of: size, scale: 1, to: end, above: 90) == end)
    }
    
    @Test("In Chats its end is at the right, 12 from the edge")
    func endAtTheRight() {
        let page = CGRect(x: 0, y: 60, width: 393, height: 0)
        let size = CGSize(width: 200, height: 44)
        #expect(WitlyPillTravel.end(of: size, in: page, below: 0, isTrailing: true) == .init(x: 281, y: 82))
        #expect(WitlyPillTravel.end(of: size, in: page, below: 6) == .init(x: 196.5, y: 88))
    }
    
    @Test("Swiped away it goes to the middle of the small sign, if that is on the screen")
    func intoTheTitleLine() async throws {
        sheet.dismiss(animated: false)
        try await waitUntil { sheet.viewIfLoaded?.window == nil }
        let place = addPlace(roomID: sam, y: 100)
        let pill = CGSize(width: 200, height: 44)
        #expect(place.wayToSmall(from: pill) == nil)
        let small = UIView(frame: .init(x: 220, y: 50, width: 44, height: 44))
        page.view.addSubview(small)
        place.smallView = small
        #expect(place.wayToSmall(from: pill) == .init(width: 242 - 160, height: 72 - 128))
    }
    
    @Test("With a row of buttons above the message field it starts above that row")
    func aboveTheRow() async throws {
        let place = addPlace(roomID: sam, y: 100)
        addField(y: 560)
        let row = UIView(frame: .init(x: 12, y: 504, width: 296, height: 48))
        page.view.addSubview(row)
        travel.add(row: row)
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) === place)
        let going = go(to: place)
        sheet.dismiss(animated: false)
        try await waitUntil { copy != nil }
        let pill = try #require(copy?.subviews.first)
        #expect(abs(pill.center.y + 44 * 1.15 / 2 - 492) < 0.5)
        place.view?.removeFromSuperview()
        await going.value
    }
    
    @Test("In a sheet with a pill of its own, such as Ask Witly over a chat, it goes there, from above the field there")
    func inASheetWithAPlace() async throws {
        let chat = addPlace(roomID: sam, y: 100)
        addField(y: 580)
        let ask = addPlace(roomID: sam, y: 60, in: sheet)
        addField(y: 540, in: sheet)
        let next = UIViewController()
        next.modalPresentationStyle = .overFullScreen
        sheet.present(next, animated: false)
        next.view.addSubview(button)
        try await waitForTheSheet()
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) === ask)
        #expect(!chat.isAwaited)
        
        let going = go(to: ask)
        next.dismiss(animated: false)
        try await waitUntil { copy != nil }
        let pill = try #require(copy?.subviews.first)
        #expect(abs(pill.center.y + 44 * 1.15 / 2 - 528) < 0.5)
        await going.value
        #expect(!ask.isAwaited)
    }
    
    @Test("Beside the chat an iPad has Chats, and the page of a chat goes first")
    func theChatItIsFor() {
        let chats = addPlace(roomID: nil, y: 60)
        let chat = addPlace(roomID: sam, y: 100)
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) === chat)
        #expect(!chats.isAwaited)
        travel.giveUp(chat)
        #expect(!chat.isAwaited)
        
        // From Ask Witly, which has only its own.
        chat.view?.removeFromSuperview()
        #expect(travel.expect(from: pillSheet, roomID: nil, held: nil) === chats)
    }
    
    @Test("From a sheet over another one, such as \"Your creations\", nothing travels, as that one covers the place")
    func overAnotherSheet() async throws {
        let place = addPlace(roomID: sam, y: 100)
        let next = UIViewController()
        next.modalPresentationStyle = .overFullScreen
        sheet.present(next, animated: false)
        next.view.addSubview(button)
        try await waitForTheSheet()
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) == nil)
        #expect(!place.isAwaited)
    }
    
    @Test("If its place is scrolled away, nothing travels and nothing stays hidden")
    func withoutAPlace() async {
        let place = addPlace(roomID: sam, y: 100)
        #expect(travel.expect(from: pillSheet, roomID: sam, held: nil) === place)
        place.view?.frame.origin.y = -200
        let going = go(to: place)
        sheet.dismiss(animated: false)
        await going.value
        #expect(!place.isAwaited)
        #expect(copy == nil && appeared == 0)
    }
    
    // MARK: - Helpers
    
    private let making = WitlyMakingStatus.Content.words([], title: "Making 2", opens: nil)
    private let other = WitlyMakingStatus.Content.words([], title: "Making your picture", opens: nil)
    
    /// The layer over the window with what travels.
    private var copy: UIView? {
        window.subviews.first(where: \.accessibilityElementsHidden)
    }
    
    private func go(to place: WitlyPillPlace, held: WitlyMakingStatus.Content? = nil, reduceMotion: Bool = false) -> Task<Void, Never> {
        Task {
            await travel.go(from: pillSheet, to: place, held: held, pill: Color.red.frame(width: 120, height: 44), reduceMotion: reduceMotion) {
                appeared += 1
            } onOpen: { }
        }
    }
    
    private func addField(y: CGFloat, in controller: UIViewController? = nil) {
        let field = UIView(frame: .init(x: 16, y: y, width: 288, height: 44))
        (controller ?? page).view.addSubview(field)
        views.append(field)
        travel.add(field: field)
    }
    
    /// Also without an animation a sheet is only in the window a moment after `present`, and its button with it. A user can't tap it before.
    private func waitForTheSheet() async throws {
        try await waitUntil { button.window === window }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    private func addPlace(roomID: String?, y: CGFloat, in controller: UIViewController? = nil) -> WitlyPillPlace {
        // As high as a container without a pill.
        let view = UIView(frame: .init(x: 0, y: y, width: 320, height: 0))
        (controller ?? page).view.addSubview(view)
        views.append(view)
        let place = WitlyPillPlace()
        place.view = view
        place.roomID = roomID
        place.paddingTop = 6
        travel.add(place)
        return place
    }
}
