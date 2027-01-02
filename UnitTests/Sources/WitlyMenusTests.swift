//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreGraphics
@testable import ElementX
import Foundation
import Testing

/// The menu of the mascot, of ⋯ and of a held chat: the finger that opened it, where it stands, and what it offers.
/// `WitlyMenusUITests` goes through them with a real finger.
struct WitlyMenusTests {
    private final class Choices {
        var rows: [AnyHashable] = []
    }
    
    private let choices = Choices()
    private let finger = WitlyFinger()
    /// Three rows of 50 points from 100 down.
    private let slide = WitlyMenuSlide { point in
        (100..<250).contains(point.y) ? AnyHashable(Int((point.y - 100) / 50)) : nil
    }
    
    init() {
        slide.onChoose = { [choices] in choices.rows.append($0) }
    }
    
    // MARK: - The finger that holds
    
    /// It held something at 120, so the first row opened under it.
    private func hold() {
        finger.touched(at: 120, x: 50)
        #expect(finger.holds())
        finger.follow(slide)
    }
    
    @Test("Lifting the finger right after the hold keeps the menu open, also if it shook a little", arguments: [0, 10, -10] as [CGFloat])
    func liftKeepsOpen(distance: CGFloat) {
        hold()
        finger.moved(to: 120 + distance, x: 50)
        #expect(slide.highlighted == nil)
        finger.lifted()
        #expect(choices.rows.isEmpty)
    }
    
    @Test("A row that opened under the finger isn't chosen by a shake, only after the finger has left it")
    func rowUnderTheFinger() {
        hold()
        finger.moved(to: 132, x: 50)
        #expect(slide.highlighted == nil)
        finger.lifted()
        #expect(choices.rows.isEmpty)
        
        hold()
        finger.moved(to: 160, x: 50)
        finger.moved(to: 120, x: 50)
        #expect(slide.highlighted == AnyHashable(0))
        finger.lifted()
        #expect(choices.rows == [AnyHashable(0)])
    }
    
    @Test("The row under the finger shows, and lifting there chooses it once")
    func slideToARow() {
        hold()
        finger.moved(to: 160, x: 50)
        #expect(slide.highlighted == AnyHashable(1))
        finger.moved(to: 210, x: 50)
        #expect(slide.highlighted == AnyHashable(2))
        #expect(choices.rows.isEmpty)
        
        finger.lifted()
        #expect(choices.rows == [AnyHashable(2)])
        #expect(slide.highlighted == nil)
        // UIKit resets the recogniser after that.
        finger.lifted(isCancelled: true)
        #expect(choices.rows.count == 1)
    }
    
    @Test("Beside the rows nothing is chosen, also after the finger was over one")
    func liftBeside() {
        hold()
        finger.moved(to: 160, x: 50)
        finger.moved(to: 300, x: 50)
        #expect(slide.highlighted == nil)
        finger.lifted()
        #expect(choices.rows.isEmpty)
    }
    
    @Test("A finger that something else took chooses nothing")
    func cancelled() {
        hold()
        finger.moved(to: 160, x: 50)
        finger.lifted(isCancelled: true)
        #expect(choices.rows.isEmpty)
        #expect(slide.highlighted == nil)
    }
    
    @Test("A finger that comes down on the open menu chooses nothing by sliding, however slowly")
    func slowDrag() {
        hold()
        finger.lifted()
        finger.touched(at: 120, x: 50)
        for y in 121...220 {
            finger.moved(to: CGFloat(y), x: 50)
        }
        #expect(slide.highlighted == nil)
        finger.lifted()
        #expect(choices.rows.isEmpty)
    }
    
    @Test("A finger that moved before the time was over opens no menu to slide in")
    func movedBefore() {
        finger.touched(at: 120, x: 50)
        finger.moved(to: 131, x: 50)
        #expect(!finger.holds())
        finger.follow(slide)
        finger.moved(to: 160, x: 50)
        #expect(slide.highlighted == nil)
    }
    
    @Test("Holding takes 450 milliseconds")
    func holdTime() {
        #expect(WitlyChatSwipe.holdTime == .milliseconds(450))
    }
    
    @Test("VoiceOver says of Mute and Favourite that they only change Witly, and nothing of the others")
    func hints() {
        for action in [WitlyChatAction.mute(true), .mute(false), .favourite(true), .favourite(false)] {
            #expect(action.hint == "Mute and favourite only change Witly.")
        }
        for action in [WitlyChatAction.markAsRead, .markAsUnread, .showInfo, .report] {
            #expect(action.hint == nil)
        }
    }
    
    // MARK: - Where a held chat stands
    
    private func place(rowY: CGFloat?, rowHeight: CGFloat = 74, menuHeight: CGFloat = 268, height: CGFloat = 844) -> WitlyHeldChatPlace {
        .init(rowY: rowY, rowHeight: rowHeight, menuHeight: menuHeight, height: height, top: 59, bottom: 34)
    }
    
    @Test("The chat stays where it was, with its menu below it")
    func menuBelow() {
        let place = place(rowY: 200)
        #expect(place.rowY == 200)
        #expect(place.menuY == CGFloat(282))
        #expect(!place.isMenuAbove)
    }
    
    @Test("The menu of a chat low on the screen stands above it")
    func menuAbove() {
        let place = place(rowY: 650)
        #expect(place.isMenuAbove)
        #expect(place.rowY == 650)
        #expect(place.menuY == CGFloat(374))
    }
    
    @Test("Both stay on the part of the screen that can be used", arguments: [-40, 20, 66, 380, 421, 500, 700, 790, 900] as [CGFloat],
          [(74, 268), (74, 900), (240, 700), (700, 700)] as [(CGFloat, CGFloat)])
    func inside(rowY: CGFloat, sizes: (CGFloat, CGFloat)) {
        for height in [390, 568, 667, 844] as [CGFloat] {
            let place = place(rowY: rowY, rowHeight: sizes.0, menuHeight: sizes.1, height: height)
            let row = min(sizes.0, place.maxRowHeight)
            let menu = min(sizes.1, place.maxMenuHeight)
            #expect(menu >= min(sizes.1, 132) - 0.5)
            #expect(min(place.rowY, place.menuY) >= CGFloat(67) - 0.5)
            #expect(max(place.rowY + row, place.menuY + menu) <= height - 34 + 0.5)
            // They never cover each other.
            let gap = place.isMenuAbove ? place.rowY - place.menuY - menu : place.menuY - place.rowY - row
            #expect(abs(gap - WitlyHeldChatPlace.gap) < 0.5)
        }
    }
    
    @Test("A chat that has just left the list stands at the top")
    func noFrame() {
        #expect(place(rowY: nil).rowY == CGFloat(67))
    }
    
    // MARK: - Sizes
    
    @Test("A small iPhone has smaller rows, and so has one on its side")
    func metrics() {
        let usual = WitlyMenuMetrics(screen: .init(width: 375, height: 812))
        #expect(usual.firstHeight == 58)
        #expect(usual.rowHeight == 49)
        #expect(usual.side == 13)
        #expect(usual.textSize == 17)
        
        let small = WitlyMenuMetrics(screen: .init(width: 320, height: 568))
        #expect(small.firstHeight == 48)
        #expect(small.rowHeight == 44)
        #expect(small.side == 9)
        #expect(small.textSize == 16)
        
        let onItsSide = WitlyMenuMetrics(screen: .init(width: 844, height: 390))
        #expect(onItsSide.rowHeight == 44)
        #expect(onItsSide.textSize == 17)
        #expect(usual.height(rows: 5) == CGFloat(58 + 4 * 49))
    }
    
    // MARK: - The menu of the mascot
    
    @Test("What can't be made or looked up now isn't offered")
    func mascotRows() {
        #expect(WitlyMascotCardRow.rows(canMake: true, hasPopular: true) == [.make, .popular, .chat, .ask])
        #expect(WitlyMascotCardRow.rows(canMake: false, hasPopular: false) == [.chat, .ask])
    }
    
    @Test("The menu takes the place of the card, and an idea that comes meanwhile waits")
    func ideaMeanwhile() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        card.roundStarted(isAsked: true, isForNews: false)
        card.openMenu()
        #expect(card.isMenuShown)
        card.ideaArrived()
        #expect(!card.isOpen)
        #expect(card.isWaiting)
        
        card.closeMenu()
        #expect(!card.isMenuShown)
        #expect(card.isWaiting, "the next tap on the mascot shows it")
    }
    
    @Test("Writing in the message field closes the menu, and so does a field that is gone")
    func menuGoes() {
        let composer = ComposerToolbarViewModel.mock()
        let card = WitlyIdeaCard(composer: composer.context)
        card.openMenu()
        composer.context.plainComposerText = .init(string: "ok")
        #expect(!card.isMenuShown)
        
        card.openMenu()
        composer.context.composerFocused = true
        #expect(!card.isMenuShown)
        
        card.openMenu()
        card.isFieldShown = false
        #expect(!card.isMenuShown)
    }
    
    @Test("The keyboard goes only where it leaves too little room for the menu")
    func keyboard() {
        let composer = ComposerToolbarViewModel.mock()
        let card = WitlyIdeaCard(composer: composer.context)
        card.fieldHeight = 60
        composer.context.composerFocused = true
        card.roomHeight = 400
        card.openMenu()
        #expect(composer.context.composerFocused)
        
        card.closeMenu()
        card.roomHeight = 160
        card.openMenu()
        #expect(!composer.context.composerFocused)
        #expect(card.isMenuShown)
    }
    
    @Test("Where the keyboard leaves no room for the hint and the message field, the message field gives way while the hint is written",
          arguments: [(false, 58), (true, 80)] as [(Bool, CGFloat)])
    func hintInPlaceOfField(hasLargestText: Bool, height: CGFloat) {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        card.hasLargestText = hasLargestText
        card.fieldHeight = 60
        card.roomHeight = 300
        card.openMenu()
        card.isHintFocused = true
        #expect(!card.isHintInPlaceOfField, "there is room for both")
        
        // With the space around the menu.
        card.roomHeight = 60 + 24 + height
        #expect(!card.isHintInPlaceOfField)
        card.roomHeight = 60 + 24 + height - 1
        #expect(card.isHintInPlaceOfField)
        #expect(card.maxMenuHeight == height)
        #expect(card.isMenuShown)
        
        card.isHintFocused = false
        #expect(!card.isHintInPlaceOfField)
        card.isHintFocused = true
        card.closeMenu()
        #expect(!card.isHintInPlaceOfField, "it is back with the answer")
    }
    
    @Test("The same for the hint in the row under the card")
    func hintOfTheRowInPlaceOfField() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        card.fieldHeight = 60
        card.roomHeight = 400
        card.roundStarted(isAsked: true, isForNews: false)
        card.openWithRoom()
        #expect(card.isOpen)
        card.show(.hint)
        card.isRowHintFocused = true
        #expect(!card.isHintInPlaceOfField, "there is room for both")
        
        // The row with 8 above and below it.
        card.roomHeight = 60 + 64
        #expect(!card.isHintInPlaceOfField)
        card.roomHeight = 60 + 63
        #expect(card.isOpen)
        #expect(card.isHintInPlaceOfField)
        
        card.isRowHintFocused = false
        #expect(!card.isHintInPlaceOfField)
        card.isRowHintFocused = true
        card.show(.moods)
        #expect(!card.isHintInPlaceOfField, "it is back with the moods")
        card.show(.hint)
        #expect(!card.isHintInPlaceOfField, "until the cursor is in the hint again")
    }
    
    @Test("A reply takes the cursor from the hint in the row, and the message field is back for it")
    func replyWhileHintIsInPlaceOfField() {
        let composer = ComposerToolbarViewModel.mock()
        composer.context.composerFocused = false
        let card = WitlyIdeaCard(composer: composer.context)
        card.fieldHeight = 60
        card.roomHeight = 400
        card.roundStarted(isAsked: true, isForNews: false)
        card.openWithRoom()
        card.show(.hint)
        card.isRowHintFocused = true
        card.roomHeight = 60 + 63
        #expect(card.isHintInPlaceOfField)
        
        composer.process(timelineAction: .setMode(mode: .reply(eventID: "$message", replyDetails: .notLoaded(eventID: "$message"), isThread: false)))
        #expect(composer.context.composerFocused)
        #expect(!card.isHintInPlaceOfField)
    }
    
    @Test("VoiceOver goes to the new mascot once, if the menu closed while its hint had the place of the message field")
    func mascotAfterHint() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        card.fieldHeight = 60
        card.roomHeight = 300
        card.openMenu()
        card.isHintFocused = true
        card.closeMenu()
        #expect(!card.takesMascotToFocus(), "the field was there, and the mascot in it saw the menu close")
        
        card.openMenu()
        card.isHintFocused = true
        card.roomHeight = 60 + 24 + 57
        #expect(card.isHintInPlaceOfField)
        card.closeMenu()
        #expect(card.takesMascotToFocus())
        #expect(!card.takesMascotToFocus())
    }
    
    @Test("The field for a hint is higher only at the accessibility text sizes, and where the idea and the message field still fit")
    func heightOfTheHintInTheRow() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        card.fieldHeight = 60
        card.leastHeight = 83
        card.roundStarted(isAsked: true, isForNews: false)
        card.openWithRoom()
        card.show(.hint)
        #expect(card.dubRowHeight == 48)
        
        card.hasLargestText = true
        #expect(card.dubRowHeight == 54)
        // The message field, the card with 10 above and 8 below it, and the row with 8 below it.
        card.roomHeight = 60 + 83 + 18 + 62
        #expect(card.dubRowHeight == 54)
        card.roomHeight = 60 + 83 + 18 + 61
        #expect(card.dubRowHeight == 48)
        
        card.roomHeight = 600
        card.show(.moods)
        #expect(card.dubRowHeight == 48, "the moods stay as they are")
    }
    
    @Test("The hint is a new one each time")
    func hintIsForgotten() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        card.openMenu()
        card.menuHint = "Keep it kind"
        card.closeMenu()
        card.openMenu()
        #expect(card.menuHint.isEmpty)
    }
}
