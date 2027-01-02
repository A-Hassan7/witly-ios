//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Which tab of the card with popular memes and GIFs an account used last on this phone, in all of its chats. Only its name is kept.
final class WitlyPopularTabMemory {
    private static let names: [WitlyKlipyKind: String] = [.gif: "GIFs", .meme: "Memes"]
    
    private let defaults: UserDefaults?
    private let userID: String
    
    var kind: WitlyKlipyKind {
        didSet { defaults?.set(Self.names[kind], forKey: Self.key(userID)) }
    }
    
    /// - Parameter defaults: where it is kept, nil for nowhere.
    init(userID: String = "", defaults: UserDefaults? = nil) {
        self.userID = userID
        self.defaults = defaults
        let name = defaults?.string(forKey: Self.key(userID))
        kind = Self.names.first { $0.value == name }?.key ?? .gif
    }
    
    /// The account leaves this phone.
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: key(userID))
    }
    
    private static func key(_ userID: String) -> String {
        "witly.popular_tab.\(userID)"
    }
}
