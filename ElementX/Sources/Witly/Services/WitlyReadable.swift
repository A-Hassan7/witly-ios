//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// An entry of a list from the server. One that this build can't read is nil, and doesn't take the others with it.
nonisolated struct WitlyReadable<Value: Decodable>: Decodable {
    let value: Value?
    
    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

nonisolated extension KeyedDecodingContainer {
    /// Those of a list that this build can read. Nil if there is no list, as from an older server.
    func readable<Value: Decodable>(_ type: Value.Type, forKey key: Key) -> [Value]? {
        (try? decodeIfPresent([WitlyReadable<Value>].self, forKey: key))?.compactMap(\.value)
    }
}
