//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The Witly bottom sheet's tabs (product-spec §7.3).
enum WitlyPanelTab: CaseIterable, Identifiable {
    case suggestions
    case askWitly
    case settings
    
    /// The page "Witly in this chat" takes the place of the settings here.
    static func shown(withInChatPage: Bool = WitlyRedesign.showsWitlyInChat) -> [Self] {
        allCases.filter { $0 != .settings || !withInChatPage }
    }
    
    var id: Self {
        self
    }
    
    var title: String {
        switch self {
        case .suggestions: UntranslatedL10n.screenWitlySuggestionsTitle
        case .askWitly: UntranslatedL10n.screenWitlyAskTitle
        case .settings: "Settings"
        }
    }
    
    var systemImage: String {
        switch self {
        case .suggestions: "sparkles"
        case .askWitly: "bubble.left.and.bubble.right"
        case .settings: "slider.horizontal.3"
        }
    }
}
