//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Something that can be made, as the Make sheet shows it. Names, prices, limits and shapes come from the server, so they need
/// no new app. A new kind does, as the app has to show what was made.
///
/// AGChat's `docs/mobile-integration.md`, "What can be made, and what it costs". `WitlyCreationList` reads them.
nonisolated struct WitlyMakeKind: Identifiable, Equatable, Sendable, Decodable {
    /// Something to write, all of which has to be.
    struct Box: Identifiable, Equatable, Sendable, Decodable {
        /// The field of `POST /create` it goes into. Its label isn't sent, so a kind with another one can't be shown.
        enum Field: String, Sendable, Decodable {
            case prompt
            case lettering
        }
        
        let id: Field
        /// The most it takes, in Unicode code points as the server counts them. See `left(in:)`.
        let limit: Int
        
        enum CodingKeys: String, CodingKey {
            case id = "field"
            case limit = "max_chars"
        }
        
        /// How many more fit. Negative when there are too many.
        func left(in text: String) -> Int {
            limit - text.unicodeScalars.count
        }
    }
    
    struct Length: Equatable, Sendable, Decodable {
        let min: Int
        let max: Int
        let `default`: Int
    }
    
    let id: WitlyCreationKind
    let name: String
    /// The name of an SF Symbol. See `image`.
    let icon: String
    /// What one costs. Nil if it is paid for by its length.
    let credits: Int?
    /// What each second of one costs. Nil if it has one price.
    let creditsPerSecond: Int?
    /// In the order to show them.
    let boxes: [Box]
    /// Such as `1:1`, as `POST /create` takes them.
    let shapes: [String]
    /// The one it gets when none is chosen and there is no photo.
    let defaultShape: String
    /// With a photo it has the photo's shape, so there is nothing to choose then.
    let hasShapeOfPhoto: Bool
    /// How many photos it can be made from. 0 if it takes none.
    let maxPhotos: Int
    /// Nil if it has none.
    let seconds: Length?
    
    enum CodingKeys: String, CodingKey {
        case id = "kind"
        case name, icon, credits, boxes, seconds
        case creditsPerSecond = "credits_per_second"
        case shapes = "aspect_ratios"
        case defaultShape = "default_aspect_ratio"
        case hasShapeOfPhoto = "shape_from_photo"
        case maxPhotos = "max_photos"
    }
    
    var takesPhotos: Bool {
        maxPhotos > 0
    }
    
    /// The price to show, and to send as `WitlyCreationOrder.agreedCredits`.
    func price(seconds chosen: Int? = nil) -> Int? {
        guard let creditsPerSecond else { return credits }
        return (chosen ?? seconds?.default).map { creditsPerSecond * $0 }
    }
}

extension WitlyMakeKind {
    /// A picture stands in for a symbol that this phone doesn't have.
    var image: Image {
        Image(systemName: UIImage(systemName: icon) == nil ? "photo" : icon)
    }
}
