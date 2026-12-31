//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

struct WitlyReceivedLocationTests {
    @Test
    func aTapLeadsToThePlaceInAppleMaps() throws {
        let url = WitlyReceivedLocation.appleMapsURL(for: .init(latitude: 51.5073, longitude: -0.1657))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        
        #expect(components.scheme == "https")
        #expect(components.host == "maps.apple.com")
        // Nothing but the place and what every such message is called.
        #expect(components.queryItems == [.init(name: "ll", value: "51.5073,-0.1657"), .init(name: "q", value: L10n.commonSharedLocation)])
    }
}
