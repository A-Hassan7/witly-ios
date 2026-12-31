//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import CompoundDesignTokens
import SwiftUI

public extension Color {
    /// The colours used by Element as defined in Compound Design Tokens.
    static let compound = CompoundColors()
}

public extension ShapeStyle where Self == Color {
    /// The colours used by Element as defined in Compound Design Tokens.
    static var compound: CompoundColors {
        Self.compound
    }
}

/// The colours used by Element as defined in Compound Design Tokens.
/// This struct contains only the colour tokens in a more usable form.
@Observable
@dynamicMemberLookup
public class CompoundColors {
    /// The base colour tokens that form the palette of available colours.
    ///
    /// Normally these shouldn't be necessary, however in practice we may need
    /// access for temporary tokens while waiting for official ones to be formalised.
    private static let coreTokens = CompoundCoreColorTokens.self
    /// The main semantic tokens generated from the Style Dictionary.
    private let tokens: CompoundColorTokens
    /// Runtime overrides for the `tokens` property.
    private var overrides = [KeyPath<CompoundColorTokens, Color>: Color]()
    
    public subscript(dynamicMember keyPath: KeyPath<CompoundColorTokens, Color>) -> Color {
        overrides[keyPath] ?? tokens[keyPath: keyPath]
    }
    
    /// Customise the colour at the specified key path with the supplied colour.
    /// Supplying `nil` as the colour will remove any existing customisation.
    public func override(_ keyPath: KeyPath<CompoundColorTokens, Color>, with color: Color?) {
        overrides[keyPath] = color
    }
    
    init() {
        let tokens = CompoundColorTokens()
        self.tokens = tokens
        
        decorativeColors = [
            .init(background: tokens.bgDecorative1, text: tokens.textDecorative1),
            .init(background: tokens.bgDecorative2, text: tokens.textDecorative2),
            .init(background: tokens.bgDecorative3, text: tokens.textDecorative3),
            .init(background: tokens.bgDecorative4, text: tokens.textDecorative4),
            .init(background: tokens.bgDecorative5, text: tokens.textDecorative5),
            .init(background: tokens.bgDecorative6, text: tokens.textDecorative6)
        ]
    }
    
    // MARK: - Decorative Colors
    
    // Used to determine the background and text colors of avatars, usernames etc.
    
    let decorativeColors: [DecorativeColor]
    
    public func decorativeColor(for contentID: String) -> DecorativeColor {
        decorativeColors[contentID.hashCode]
    }
    
    // MARK: - Fork Tokens
    
    /// What an enabled, non-destructive primary button writes on its fill, for a theme whose accent
    /// `textOnSolidPrimary` can't be read on. `nil` keeps `textOnSolidPrimary`.
    public var _textOnActionPrimary: Color?
    
    /// What stands on a fill, for a theme that has a colour for each. `nil` keeps `textOnSolidPrimary` and `iconOnSolidPrimary`.
    public var _fillColors: FillColors?
    
    /// Whether the theme has page colours of its own. Compound sometimes uses the colour of one part for another, such as that
    /// of a group for the lines in it, which works only with Compound's own.
    public var _hasOwnPageColors: Bool {
        _fillColors != nil
    }
    
    public struct FillColors {
        let onAccent: Color
        let onCritical: Color
        let onDisabled: Color
        
        public init(onAccent: Color, onCritical: Color, onDisabled: Color) {
            self.onAccent = onAccent
            self.onCritical = onCritical
            self.onDisabled = onDisabled
        }
    }
    
    /// An icon or text on `bgActionPrimaryRest` or `bgAccentRest`.
    public var _onAccentFill: Color {
        _fillColors?.onAccent ?? self[dynamicMember: \.iconOnSolidPrimary]
    }
    
    /// An icon or text on `bgCriticalPrimary`.
    public var _onCriticalFill: Color {
        _fillColors?.onCritical ?? self[dynamicMember: \.iconOnSolidPrimary]
    }
    
    /// An icon or text on `bgActionPrimaryDisabled`.
    public var _onDisabledFill: Color {
        _fillColors?.onDisabled ?? self[dynamicMember: \.iconOnSolidPrimary]
    }
    
    // A theme with page colours of its own keeps green for what is good, and writes what is chosen and what a row does in its accent.
    
    /// The tick of what is chosen in a multiple choice.
    public var _iconMultiSelected: Color {
        _hasOwnPageColors ? self[dynamicMember: \.iconAccentPrimary] : self[dynamicMember: \.iconSuccessPrimary]
    }
    
    /// The title of a row that does something, instead of opening a page or showing a value.
    public var _textRowAction: Color {
        _hasOwnPageColors ? self[dynamicMember: \.textActionAccent] : self[dynamicMember: \.textPrimary]
    }
    
    /// The icon of a row that does something.
    public var _iconRowAction: Color {
        _hasOwnPageColors ? self[dynamicMember: \.iconAccentPrimary] : self[dynamicMember: \.iconTertiaryAlpha]
    }
    
    /// The clock beside a chat's name, which says that new members see older messages.
    public var _iconSharedHistory: Color {
        _hasOwnPageColors ? self[dynamicMember: \.iconSecondary] : self[dynamicMember: \.iconInfoPrimary]
    }
    
    // MARK: - Awaiting Semantic Tokens
    
    // swiftformat:disable numberFormatting
    /// This token is a placeholder and hasn't been finalised.
    @available(iOS, deprecated: 100000.0, message: "This token should be generated by now.")
    public var _bgBubbleIncoming = Color(light: UIColor(coreTokens.gray300), dark: UIColor(coreTokens.gray400))
    /// This token is a placeholder and hasn't been finalised.
    @available(iOS, deprecated: 100000.0, message: "This token should be generated by now.")
    public var _bgBubbleOutgoing = Color(light: UIColor(coreTokens.gray400), dark: UIColor(coreTokens.gray500))
    /// This token is a placeholder and hasn't been finalised.
    @available(iOS, deprecated: 100000.0, message: "This token should be generated by now.")
    public let _bgCodeBlock = coreTokens.gray100
    /// This token is a placeholder and hasn't been finalised.
    @available(iOS, deprecated: 100000.0, message: "This token should be generated by now.")
    public let _borderInteractiveSecondaryAlpha = coreTokens.alphaGray600
    /// This token is a placeholder and hasn't been finalised.
    @available(iOS, deprecated: 100000.0, message: "This token should be generated by now.")
    public let _bgSubtleSecondaryAlpha = coreTokens.alphaGray300
    /// This token is a placeholder and hasn't been finalised.
    @available(iOS, deprecated: 100000.0, message: "This token should be generated by now.")
    public let _bgCriticalSubtleAlpha = coreTokens.alphaRed300
    /// This token is a placeholder and hasn't been finalised.
    @available(iOS, deprecated: 100000.0, message: "This token should be generated by now.")
    public let _bgEmptyItemAlpha = coreTokens.alphaGray500
    // swiftformat:enable numberFormatting
}

private nonisolated extension Color {
    /// Nonisolated as SwiftUI may resolve the colour on a background thread.
    init(light: UIColor, dark: UIColor) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .light ? light : dark })
    }
}

public struct DecorativeColor: Equatable {
    public let background: Color
    public let text: Color
}

private extension String {
    /// Calculates a numeric hash same as Element Web
    /// See original function here https://github.com/matrix-org/matrix-react-sdk/blob/321dd49db4fbe360fc2ff109ac117305c955b061/src/utils/FormattingUtils.js#L47
    var hashCode: Int {
        let characterCodeSum = reduce(0) { sum, character in
            sum + Int(character.unicodeScalars.first?.value ?? 0)
        }
        return characterCodeSum % Color.compound.decorativeColors.count
    }
}
