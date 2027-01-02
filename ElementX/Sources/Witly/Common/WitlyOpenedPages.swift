//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Counts the pages that the app opens: on top, in a sheet, over everything, or a call. What lies over the whole screen without being a page,
/// as a held message does, closes when one comes. A call would open behind it.
@Observable
final class WitlyOpenedPages {
    static let shared = WitlyOpenedPages()
    
    private(set) var count = 0
    
    func opened() {
        count += 1
    }
}
