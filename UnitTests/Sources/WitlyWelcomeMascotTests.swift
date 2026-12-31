//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreGraphics
@testable import ElementX
import Testing

/// How large Dub is on Welcome.
struct WitlyWelcomeMascotTests {
    @Test("184 with its logos where there is room, then smaller down to 96, then gone", arguments: [
        (335, 350, 184), (284, 238, 184),
        (335, 237, 183), (283, 350, 183), (335, 150, 96), (196, 350, 96),
        (335, 149, nil), (195, 350, nil), (335, 0, nil), (0, 0, nil)
    ] as [(CGFloat, CGFloat, CGFloat?)])
    func size(width: CGFloat, height: CGFloat, expected: CGFloat?) {
        #expect(WitlyWelcomeMascot.size(in: .init(width: width, height: height)) == expected)
    }
}
