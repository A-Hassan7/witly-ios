//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The four colours to choose from under Look, with the values of the design's tables. `WitlyThemeContrastTests` holds their
/// text at 4.5 to 1.
///
/// Read the chosen one with `@Environment(\.witlyAccent)`. Element's screens and Compound get it from `WitlyCompoundHook`.
nonisolated enum WitlyAccent: String, CaseIterable, Identifiable, Sendable {
    case coral
    case violet
    case blue
    case mint
    
    var id: String {
        rawValue
    }
    
    /// A strong fill, such as the main button. For fills only: too light for text, icons and lines. The same in light and dark.
    var fill: Color {
        switch self {
        case .coral: Color(witlyHex: 0xFF6B4A)
        case .violet: Color(witlyHex: 0x6A48F2)
        case .blue: Color(witlyHex: 0x1F5EFF)
        case .mint: Color(witlyHex: 0x3ECF9B)
        }
    }
    
    /// Text and icons on `fill`.
    var onFill: Color {
        switch self {
        case .coral: Color(witlyHex: 0x1D1712)
        case .violet, .blue: .white
        case .mint: Color(witlyHex: 0x06281D)
        }
    }
    
    /// Text, icons and lines in the colour, on `tint` or on the page, and the fill of a switch that is on.
    var text: Color {
        switch self {
        case .coral: Color(witlyLight: 0xA82F0E, dark: 0xFF9A80)
        case .violet: Color(witlyLight: 0x5A37D8, dark: 0xB3A1FF)
        case .blue: Color(witlyLight: 0x1648CC, dark: 0x9DB8FF)
        case .mint: Color(witlyLight: 0x0A6549, dark: 0x7DE8C0)
        }
    }
    
    /// A soft fill, such as a chip or a card that needs the user.
    var tint: Color {
        switch self {
        case .coral: Color(witlyLight: 0xFFE6DD, dark: 0x47261C)
        case .violet: Color(witlyLight: 0xEEEAFE, dark: 0x2F2660)
        case .blue: Color(witlyLight: 0xE3EBFF, dark: 0x1B2D5C)
        case .mint: Color(witlyLight: 0xDBF6EA, dark: 0x17392D)
        }
    }
    
    /// The user's own bubbles.
    var bubble: Color {
        switch self {
        case .coral: Color(witlyLight: 0xFFD3C4, dark: 0x7A3422)
        case .violet: Color(witlyLight: 0xE2DAFD, dark: 0x46339A)
        case .blue: Color(witlyLight: 0xD3E1FF, dark: 0x1F4193)
        case .mint: Color(witlyLight: 0xC6F2DF, dark: 0x15573F)
        }
    }
    
    /// Text in the user's own bubbles.
    var onBubble: Color {
        WitlyTokens.onBubble
    }
}

extension EnvironmentValues {
    @Entry var witlyAccent: WitlyAccent = .coral
}

/// The colours, sizes, fonts and movements that are the same with every accent. The names of the colours are those of the
/// drawing.
nonisolated enum WitlyTokens {
    /// The page.
    static let paper = Color(witlyLight: 0xFFFFFF, dark: 0x0F1013)
    static let ink = Color(witlyLight: 0x151518, dark: 0xF6F6F7)
    /// A second line, a time, a hint.
    static let muted = Color(witlyLight: 0x61656D, dark: 0xB7B8C0)
    /// Cancel in a question with a red button, under a white word. Never the accent.
    static let quietFill = Color(witlyLight: 0x61656D, dark: 0x61656D)
    /// The buttons of a small card on `input`, each with a word in `ink` or `danger`.
    static let quietButton = Color(witlyLight: 0xEDEFF2, dark: 0x424550)
    /// Lines between rows.
    static let edge = Color(witlyLight: 0xE6E6E7, dark: 0x303136)
    /// Groups, tiles and quiet buttons.
    static let soft = Color(witlyLight: 0xF3F4F6, dark: 0x202125)
    /// Text fields and search.
    static let field = Color(witlyLight: 0xEDEFF2, dark: 0x26282E)
    /// The bubbles of others, and the boxes in What Witly knows.
    static let input = Color(witlyLight: 0xFFFFFF, dark: 0x26272D)
    /// Text in the user's own bubbles, and a quote there.
    static let onBubble = Color(witlyLight: 0x16130F, dark: 0xFFFFFF)
    static let onBubbleQuiet = Color(light: UIColor(witlyHex: 0x16130F).withAlphaComponent(0.78), dark: UIColor.white.withAlphaComponent(0.78))
    /// The wallpaper.
    static let wall = Color(witlyLight: 0xF5F2EE, dark: 0x151619)
    /// Text of what deletes, blocks or leaves, and of what is too dear.
    static let danger = Color(witlyLight: 0xBB2429, dark: 0xFF9698)
    /// The fill of the button that deletes or blocks. Its text is white.
    static let destroy = Color(witlyHex: 0xB9202C)
    /// A main button that does nothing yet. To be seen on a page and on a sheet.
    static let inactive = Color(witlyLight: 0xEDEFF2, dark: 0x393B42)
    static let onInactive = Color(witlyLight: 0x585B62, dark: 0xC4C6CD)
    /// The fill of a switch that is off.
    static let switchOff = Color(witlyHex: 0x888A92).opacity(0.47)
    /// The line around a menu.
    static let menuEdge = Color(witlyHex: 0x888888).opacity(0.13)
    /// Behind an open sheet.
    static let scrim = Color(witlyHex: 0x11131A).opacity(0.32)
    /// Behind a held message and its card.
    static let heldMessageScrim = Color(witlyHex: 0x11131A).opacity(0.36)
    /// Behind a small card, whose page has to stay easy to see.
    static let veil = Color(witlyHex: 0x11131A).opacity(0.125)
    
    /// An open chat, which is a little darker in dark mode than the other screens. The other colours are the same there.
    enum Chat {
        static let paper = Color(witlyLight: 0xFFFFFF, dark: 0x0E0F11)
        static let field = Color(witlyLight: 0xEDEFF2, dark: 0x212328)
        static let wall = Color(witlyLight: 0xF5F2EE, dark: 0x121315)
    }
    
    /// A photo or video in a chat.
    enum Picture {
        static let corner: CGFloat = 20
        /// Behind the play sign, which is white.
        static let play = Color(witlyHex: 0x11131A).opacity(0.6)
    }
    
    /// Only for the Make sheet, whose page is `input`.
    enum Make {
        /// Behind what is written.
        static let note = Color(witlyLight: 0xF3F4F6, dark: 0x0F1013)
        static let quote = Color(witlyLight: 0xEDEFF2, dark: 0x424550)
        /// What is not written yet, the price, and other small lines.
        static let quiet = WitlyTokens.onInactive
        /// Behind the emoji of an idea, in turn. The same in light and dark, as pictures are.
        static let grounds = [Color(witlyHex: 0xFFAF8C), Color(witlyHex: 0xA896EF), Color(witlyHex: 0xA6E4DC),
                              Color(witlyHex: 0xFFCB55), Color(witlyHex: 0xA2C9FF), Color(witlyHex: 0xF6ABC3)]
        static let onGround = Color(witlyHex: 0x251F36)
        static let corner: CGFloat = 29
        static let edge: CGFloat = 20
        static let noteCorner: CGFloat = 20
        static let kindChange = Animation.easeInOut(duration: 0.15)
        /// Witly's ideas take the places of the two for everybody.
        static let ideasCome = Animation.easeInOut(duration: 0.3)
    }
    
    /// Only for What Witly knows. The square behind an icon is the same colour at 15%.
    enum Knows {
        static let blue = Color(witlyLight: 0x2854AB, dark: 0xA3C7FF)
        static let rust = Color(witlyLight: 0xA64222, dark: 0xFFB092)
        static let jade = Color(witlyLight: 0x287866, dark: 0x83D7BE)
        static let lilac = Color(witlyLight: 0x5844B5, dark: 0xC5ACFF)
        static let rose = Color(witlyLight: 0xA4315C, dark: 0xFFB6CF)
    }
    
    /// The mascot on a page filled with the accent, as Welcome is.
    enum OnAccent {
        static let mascotBody = Color(witlyHex: 0xFFF9ED)
        static let mascotFace = Color(witlyHex: 0x1D1712)
    }
    
    /// The discs behind the logos of the apps. The logo is white.
    enum Logo {
        static let whatsApp = Color(witlyHex: 0x1B9F4E)
        static let instagram = LinearGradient(colors: [Color(witlyHex: 0xF58529), Color(witlyHex: 0xDD2A7B), Color(witlyHex: 0x8134AF)],
                                              startPoint: .bottomLeading, endPoint: .topTrailing)
        static let slack = Color(witlyHex: 0x4A154B)
        /// Of an app that isn't connected.
        static let grey = Color(witlyHex: 0x888A92)
    }
    
    /// Apple's text styles closest to the drawing's sizes, through Compound, so that text grows with the phone's setting.
    @MainActor enum Fonts {
        /// The headline of Welcome and of the other entry pages, and the page title on Chats and You.
        static let pageTitle = Font.compound.headingXLBold
        /// The page title on Ask Witly.
        static let askTitle = Font.compound.headingMDBold
        /// The name in chat info, and the message on an empty or quiet page.
        static let message = Font.compound.headingMDBold
        /// The title of a dialog and of the Make sheet.
        static let dialogTitle = Font.compound.headingSM.bold()
        /// The name of the user and "Your rules" on You.
        static let tileTitle = Font.compound.headingSMSemibold
        /// The title in a page's top bar.
        static let barTitle = Font.compound.bodyLG.bold()
        /// Rows, bubbles and fields.
        static let body = Font.compound.bodyLG
        /// The name in a row, and the smaller buttons.
        static let bodyStrong = Font.compound.bodyLGSemibold
        /// The main button, and the last line of a sum.
        static let mainButton = Font.compound.headingSMSemibold
        /// The preview in a chat row.
        static let preview = Font.compound.bodyMD
        /// The heading of a group, and chips.
        static let heading = Font.compound.bodyMDSemibold
        /// The word in the mood row.
        static let mood = Font.compound.bodyMD.bold()
        /// A second line, a note, and the time in a chat row.
        static let note = Font.compound.bodySM
        /// The number of unread messages in a chat row.
        static let count = Font.compound.bodySM.bold()
        /// The time in a bubble. Nothing is smaller.
        static let smallest = Font.compound.bodyXS
    }
    
    /// Big buttons, chips, the search field and the message field are a `.capsule`, and have no corner here.
    enum Radius {
        /// A sheet from below, at the top only.
        static let sheet: CGFloat = 30
        static let dialog: CGFloat = 26
        static let tile: CGFloat = 21
        /// A group of rows, the idea card, and the boxes in What Witly knows.
        static let group: CGFloat = 20
        /// At the bottom right of the idea card.
        static let ideaCardTail: CGFloat = 7
        static let bubble: CGFloat = 19
        /// At the bottom of a bubble, on the sender's side.
        static let bubbleTail: CGFloat = 6
        /// A quick button, a large picture, a map.
        static let quickButton: CGFloat = 18
        static let notice: CGFloat = 17
        /// A text box on a form.
        static let textBox: CGFloat = 16
        static let smallPicture: CGFloat = 14
        static let tickBox: CGFloat = 7
    }
    
    enum Space {
        /// Between the content and the side of the screen.
        static let screenEdge: CGFloat = 16
        /// The same in a chat.
        static let chatEdge: CGFloat = 12
        static let betweenGroups: CGFloat = 12
        static let betweenTiles: CGFloat = 10
        static let betweenQuickButtons: CGFloat = 7
        static let betweenBubbles: CGFloat = 5
        static let insideTile: CGFloat = 14
        /// Above and below the content of a row.
        static let insideRowVertical: CGFloat = 10
        static let insideRowHorizontal: CGFloat = 14
    }
    
    /// With Reduce Motion none of these is used, except `dubRow(reduceMotion:)`: what changes is swapped at once.
    /// How a new pill about what is being made comes up after a tap on Make (`WitlyPillTravel`), in seconds and points. The UX Officer's. If it is
    /// still hard to spot, `waits` and `rises` are the ones to change: the rest follows them.
    enum Pill {
        /// Instead of the rise, with Reduce Motion.
        enum Reduced {
            static let appears: TimeInterval = 0.3
            static let staysFull: TimeInterval = 1.2
            static let calms: TimeInterval = 0.5
        }
        
        /// From when the Make sheet has gone completely.
        static let afterSheet: TimeInterval = 0.1
        static let appears: TimeInterval = 0.25
        static let waits: TimeInterval = 0.35
        static let rises: TimeInterval = 0.9
        /// From `tooHigh` down into its place.
        static let settles: TimeInterval = 0.2
        static let staysFull: TimeInterval = 0.3
        /// From the full colour to the soft one.
        static let calms: TimeInterval = 0.5
        /// From where it was swiped away into the title line. The small sign shows in the last part.
        static let shrinks: TimeInterval = 0.32
        static let smallComes: TimeInterval = 0.1
        
        /// Its size when it starts to appear, and while it waits.
        static let startsAt: CGFloat = 0.8
        static let scale: CGFloat = 1.15
        static let aboveField: CGFloat = 12
        static let tooHigh: CGFloat = 4
        /// While it has its full colour.
        static let shadow = (color: Color.black.opacity(0.18), radius: CGFloat(10), y: CGFloat(6))
        /// As it floats over the page after that. Drawn with a blur of 14, which is twice this radius.
        static let floating = (color: Color.black.opacity(0.18), radius: CGFloat(7), y: CGFloat(4))
        
        static let risesAt = appears + waits
        static let arrivesAt = risesAt + rises
        static let calmsAt = arrivesAt + settles + staysFull
        static let all = calmsAt + calms
    }
    
    enum Motion {
        /// Once, when the mascot gets an idea.
        static let wink: TimeInterval = 0.5
        /// From the moment the mascot gets the idea to that of all that comes with it: the card, its moods, the stickers and the room for them.
        /// The mascot is at the top of its hop then. `WitlyIdeaCard` waits for it, so none of these has a delay of its own.
        static let cardDelay: TimeInterval = 0.29
        /// The same after a tap on the mascot, from when the finger lifts. That hop is shorter. With Reduce Motion the card waits for neither.
        static let cardDelayAfterTap: TimeInterval = 0.14
        /// The idea card grows out of the mascot. It starts while the mascot still winks.
        static let cardGrows = Animation.timingCurve(0.3, 1.35, 0.5, 1, duration: 0.55)
        /// The card goes from the accent to the colour of the page meanwhile.
        static let cardColour = Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.75)
        /// The messages glide up for the card, or down once its room isn't needed any more.
        static let cardRoom = Animation.easeOut(duration: 0.25)
        /// The row of moods under the card, from the same moment.
        static let moodsCome = Animation.easeIn(duration: 0.25)
        /// Another row comes in place of the one under the card. With Reduce Motion it only fades.
        static func dubRow(reduceMotion: Bool) -> Animation {
            reduceMotion ? .easeInOut(duration: 0.12) : .timingCurve(0.2, 0.75, 0.25, 1, duration: 0.21)
        }
        
        /// The next mood or a new idea comes in from the side, from `nextIdeaOffset` away.
        static let nextIdea = (curve: UnitCurve.bezier(startControlPoint: .init(x: 0.3, y: 1.2), endControlPoint: .init(x: 0.5, y: 1)), duration: 0.3)
        static let nextIdeaOffset: CGFloat = 70
        /// The card shrinks into the mascot.
        static let putAway = Animation.easeIn(duration: 0.24)
        /// A sheet of our own, which rises by `sheetOffset`. Apple's sheets have their own movement.
        static let sheet = Animation.easeOut(duration: 0.19)
        static let sheetOffset: CGFloat = 20
        static let toggle = Animation.easeInOut(duration: 0.18)
        /// The dot on the arrow of a chat comes or goes.
        static let dot = Animation.easeInOut(duration: 0.15)
        /// A menu unfolds from what was tapped or held.
        static let menu = Animation.easeOut(duration: 0.2)
        /// One loop of the "z" of the dozing mascot.
        static let doze: TimeInterval = 3.7
        /// One loop of a dot of the thinking mascot. Each starts `thinkingDotDelay` after the one before.
        static let thinkingDot: TimeInterval = 1.2
        static let thinkingDotDelay: TimeInterval = 0.14
        /// One loop of the breathing mascot, up to 2% of its height.
        static let breath: TimeInterval = 5.6
        
        /// Without a movement in unit and preview tests, as `withElementAnimation`. That has none on made-up data either, where this one
        /// moves as in the app, so that it can be filmed.
        @MainActor static func play(_ animation: Animation?, _ changes: () -> Void) {
            if ProcessInfo.showsWitlyMadeUp {
                withAnimation(animation, changes)
            } else {
                withElementAnimation(animation, changes)
            }
        }
    }
    
    /// How long something stays.
    enum Stay {
        static let shortMessage: Duration = .seconds(2.2)
        static let messageWithUndo: Duration = .seconds(5)
        static let recoveryCode: Duration = .seconds(30)
    }
    
    /// The least height of a row.
    static let rowHeight: CGFloat = 51
    
    /// The smallest side of anything to tap.
    static let tapSize: CGFloat = 44
}

private nonisolated extension Color {
    init(witlyHex hex: UInt32) {
        self.init(uiColor: UIColor(witlyHex: hex))
    }
    
    init(witlyLight light: UInt32, dark: UInt32) {
        self.init(light: UIColor(witlyHex: light), dark: UIColor(witlyHex: dark))
    }
}

private nonisolated extension UIColor {
    convenience init(witlyHex hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
