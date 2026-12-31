//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The way of the pill from the button Make to its place: when it goes, from where, and what is left then.
@MainActor
final class WitlyPillTravelTests {
    private let sam = "!sam:example.com"
    private let travel = WitlyPillTravel()
    private let start = WitlyPillStart()
    private let window: UIWindow
    private let page = UIViewController()
    private let sheet = UIViewController()
    private let button = UIView(frame: .init(x: 16, y: 500, width: 288, height: 53))
    private var views: [UIView] = []
    
    init() throws {
        window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        window.frame = .init(x: 0, y: 0, width: 320, height: 640)
        window.rootViewController = page
        window.isHidden = false
        sheet.modalPresentationStyle = .overFullScreen
        page.present(sheet, animated: false)
        sheet.view.addSubview(button)
        start.view = button
    }
    
    isolated deinit {
        window.isHidden = true
        window.rootViewController = nil
    }
    
    @Test("It starts at the button, over the sheet, and the pill is drawn once it is there")
    func fromTheButtonToItsPlace() async throws {
        let place = addPlace(roomID: sam, y: 100)
        #expect(travel.expect(from: start, roomID: sam, reduceMotion: false) === place)
        #expect(place.isAwaited, "Already before there is one.")
        let before = window.subviews.count
        
        travel.go(from: start, to: place, pill: Color.red.frame(width: 120, height: 44))
        #expect(window.subviews.count == before + 1)
        let pill = try #require(window.subviews.last)
        #expect(!pill.isUserInteractionEnabled && pill.accessibilityElementsHidden)
        #expect(pill.center == .init(x: 160, y: 100 + 6 + 22), "Where the pill itself stands.")
        let way = try #require(pill.layer.animation(forKey: "position") as? CABasicAnimation)
        #expect(way.fromValue as? CGPoint == .init(x: 160, y: 526.5), "The middle of the button.")
        #expect(way.duration == 0.45)
        let growth = try #require(pill.layer.animation(forKey: "transform.scale") as? CABasicAnimation)
        #expect(growth.fromValue as? CGFloat == 0.6)
        #expect(abs(growth.duration - 0.2) < 0.001)
        let fade = try #require(pill.layer.animation(forKey: "opacity") as? CABasicAnimation)
        #expect(abs(fade.duration - 0.08) < 0.001)
        #expect(place.isAwaited)
        
        try await waitUntil { !place.isAwaited && pill.superview == nil }
        #expect(window.subviews.count == before)
    }
    
    @Test("It goes to where the page is once the sheet has closed, not to where it is while iOS makes it smaller")
    func underASheetOfFullHeight() throws {
        let place = addPlace(roomID: sam, y: 100)
        page.view.transform = .init(translationX: 0, y: 20).scaledBy(x: 0.9, y: 0.9)
        #expect(travel.expect(from: start, roomID: sam, reduceMotion: false) === place)
        travel.go(from: start, to: place, pill: Color.red.frame(width: 120, height: 44))
        let pill = try #require(window.subviews.last)
        #expect(pill.center == .init(x: 160, y: 100 + 6 + 22))
        #expect(pill.bounds.width == 320)
    }
    
    @Test("A pill that is there stays as it is, and with Reduce Motion each fades in")
    func onlyANewOne() {
        let place = addPlace(roomID: sam, y: 100)
        #expect(travel.expect(from: start, roomID: sam, reduceMotion: true) == nil)
        place.isFree = false
        #expect(travel.expect(from: start, roomID: sam, reduceMotion: false) == nil)
        #expect(!place.isAwaited)
    }
    
    @Test("Beside the chat an iPad has Chats, and the page of a chat goes first")
    func theChatItIsFor() {
        let chats = addPlace(roomID: nil, y: 60)
        let chat = addPlace(roomID: sam, y: 100)
        #expect(travel.expect(from: start, roomID: sam, reduceMotion: false) === chat)
        #expect(!chats.isAwaited)
        travel.giveUp(chat)
        #expect(!chat.isAwaited)
        
        // From Ask Witly, which has only its own.
        chat.view?.removeFromSuperview()
        #expect(travel.expect(from: start, roomID: nil, reduceMotion: false) === chats)
    }
    
    /// Such as "Your creations", which covers the place.
    @Test
    func notOverAnotherSheet() {
        let place = addPlace(roomID: sam, y: 100)
        let next = UIViewController()
        next.modalPresentationStyle = .overFullScreen
        sheet.present(next, animated: false)
        next.view.addSubview(button)
        #expect(travel.expect(from: start, roomID: sam, reduceMotion: false) == nil)
        #expect(!place.isAwaited)
    }
    
    @Test("If its place went meanwhile, or is scrolled away, nothing travels and nothing stays hidden")
    func withoutAPlace() {
        let place = addPlace(roomID: sam, y: 100)
        let before = window.subviews.count
        #expect(travel.expect(from: start, roomID: sam, reduceMotion: false) === place)
        place.view?.frame.origin.y = -200
        travel.go(from: start, to: place, pill: Color.red.frame(width: 120, height: 44))
        #expect(!place.isAwaited)
        
        #expect(travel.expect(from: start, roomID: sam, reduceMotion: false) === place)
        place.view?.removeFromSuperview()
        travel.go(from: start, to: place, pill: Color.red.frame(width: 120, height: 44))
        #expect(!place.isAwaited)
        #expect(window.subviews.count == before)
    }
    
    // MARK: - Helpers
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    private func addPlace(roomID: String?, y: CGFloat) -> WitlyPillPlace {
        // As high as a container without a pill.
        let view = UIView(frame: .init(x: 0, y: y, width: 320, height: 0))
        page.view.addSubview(view)
        views.append(view)
        let place = WitlyPillPlace()
        place.view = view
        place.roomID = roomID
        place.isFree = true
        place.paddingTop = 6
        travel.add(place)
        return place
    }
}
