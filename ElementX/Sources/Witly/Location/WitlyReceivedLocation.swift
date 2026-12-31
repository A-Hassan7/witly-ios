//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreLocation
import SwiftUI

/// A location that somebody sent, in an app without a key for maps: it says what it is, and a tap opens it in Apple Maps.
nonisolated enum WitlyReceivedLocation {
    /// The place in Apple Maps. It says nothing about who sent it, as Apple gets what is in the address.
    static func appleMapsURL(for geoURI: GeoURI) -> URL {
        ShareToMapsAppActivity.MapsAppType.apple.activityURL(for: .init(latitude: geoURI.latitude, longitude: geoURI.longitude),
                                                             senderName: L10n.commonSharedLocation)
    }
}

/// "Shared location", on the picture that stands where the map would be.
struct WitlyReceivedLocationLabel: View {
    var body: some View {
        Text(L10n.commonSharedLocation)
            .font(.compound.bodySMSemibold)
            .foregroundStyle(.compound.textPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.compound.bgCanvasDefault, in: .rect(cornerRadius: 8))
            .padding(8)
    }
}
