//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The four colours to choose from under Look, with the drawing's values. Not in use yet: the app still draws with
/// `WitlyColorScheme`, until the step that brings the new colours in.
///
/// Read the chosen one with `@Environment(\.witlyAccent)`.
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
        Color(witlyLight: 0x16130F, dark: 0xFFFFFF)
    }
}

extension EnvironmentValues {
    @Entry var witlyAccent: WitlyAccent = .coral
}

/// The colours and sizes that are the same with every accent. The names of the colours are those of the drawing.
/// Text takes Compound's fonts, `Font.compound`, and is never smaller than 12.
nonisolated enum WitlyTokens {
    /// The page.
    static let paper = Color(witlyLight: 0xFFFFFF, dark: 0x0F1013)
    static let ink = Color(witlyLight: 0x151518, dark: 0xF6F6F7)
    /// A second line, a time, a hint.
    static let muted = Color(witlyLight: 0x61656D, dark: 0xB7B8C0)
    /// Lines between rows.
    static let edge = Color(witlyLight: 0xE6E6E7, dark: 0x303136)
    /// Groups, tiles and quiet buttons.
    static let soft = Color(witlyLight: 0xF3F4F6, dark: 0x202125)
    /// Text fields and search.
    static let field = Color(witlyLight: 0xEDEFF2, dark: 0x26282E)
    /// The bubbles of others, and the boxes in What Witly knows.
    static let input = Color(witlyLight: 0xFFFFFF, dark: 0x26272D)
    /// The wallpaper.
    static let wall = Color(witlyLight: 0xF5F2EE, dark: 0x151619)
    /// Text of what deletes, blocks or leaves, and of what is too dear.
    static let danger = Color(witlyLight: 0xBB2429, dark: 0xFF9698)
    /// The fill of the button that deletes or blocks. Its text is white.
    static let destroy = Color(witlyHex: 0xB9202C)
    /// The fill of a switch that is off.
    static let switchOff = Color(witlyHex: 0x888A92).opacity(0.47)
    /// Behind an open sheet.
    static let scrim = Color(witlyHex: 0x11131A).opacity(0.32)
    
    /// An open chat, which is a little darker in dark mode than the other screens. The other colours are the same there.
    enum Chat {
        static let paper = Color(witlyLight: 0xFFFFFF, dark: 0x0E0F11)
        static let field = Color(witlyLight: 0xEDEFF2, dark: 0x212328)
        static let wall = Color(witlyLight: 0xF5F2EE, dark: 0x121315)
    }
    
    /// Only for What Witly knows. The square behind an icon is the same colour at 15%.
    enum Knows {
        static let blue = Color(witlyLight: 0x2854AB, dark: 0xA3C7FF)
        static let rust = Color(witlyLight: 0xA64222, dark: 0xFFB092)
        static let jade = Color(witlyLight: 0x287866, dark: 0x83D7BE)
        static let lilac = Color(witlyLight: 0x5844B5, dark: 0xC5ACFF)
        static let rose = Color(witlyLight: 0xA4315C, dark: 0xFFB6CF)
    }
    
    enum Radius {
        /// A sheet from below, at the top only.
        static let sheet: CGFloat = 30
        static let dialog: CGFloat = 26
        static let tile: CGFloat = 21
        /// A group of rows, the idea card, and the boxes in What Witly knows.
        static let group: CGFloat = 20
        /// 6 at the bottom on the sender's side.
        static let bubble: CGFloat = 19
        /// A quick button, a large picture, a map.
        static let quickButton: CGFloat = 18
        static let notice: CGFloat = 17
        /// A text box on a form.
        static let textBox: CGFloat = 16
    }
    
    enum Space {
        /// Between the content and the side of the screen.
        static let screenEdge: CGFloat = 16
        /// The same in a chat.
        static let chatEdge: CGFloat = 12
        static let betweenGroups: CGFloat = 12
        static let betweenTiles: CGFloat = 10
        static let insideTile: CGFloat = 14
    }
    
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
