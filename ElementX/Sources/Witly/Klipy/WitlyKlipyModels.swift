//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What KLIPY has that Witly uses.
nonisolated enum WitlyKlipyKind: String, CaseIterable, Sendable {
    /// Still pictures.
    case meme = "static-memes"
    case gif = "gifs"
}

/// A popular meme or GIF.
nonisolated struct WitlyKlipyItem: Identifiable, Equatable, Sendable {
    nonisolated enum Size: String, Sendable {
        case hd, md, sm, xs
    }
    
    /// Memes come as `png` and `webp`, GIFs as all but `png`.
    nonisolated enum Format: String, Sendable {
        case gif, webp, jpg, png, mp4, webm
    }
    
    nonisolated struct File: Equatable, Sendable, Decodable {
        /// To be loaded from KLIPY as it is: nothing may be changed in it.
        let url: URL
        let width: Int
        let height: Int
        /// In bytes.
        let size: Int
    }
    
    /// KLIPY's name for it.
    let id: String
    let kind: WitlyKlipyKind
    let title: String?
    fileprivate let files: [String: [String: File]]
    
    func file(_ size: Size, _ format: Format) -> File? {
        files[size.rawValue]?[format.rawValue]
    }
}

/// Results in KLIPY's order, which has to be kept.
nonisolated struct WitlyKlipyPage: Equatable, Sendable {
    var items: [WitlyKlipyItem] = []
    var hasMore = false
}

/// Why something is reported, in KLIPY's words. It also knows `other`, which asks for a text of the user's own.
nonisolated enum WitlyKlipyReportReason: String, CaseIterable, Sendable {
    case nudity, violence, harassment, spam, misinformation, copyright, offensive, illegal, broken, impersonation
    case hateSpeech = "hate_speech"
    case lowQuality = "low_quality"
    case notRelevant = "not_relevant"
}

/// Holds no address, as that would hold the key and the search words.
nonisolated enum WitlyKlipyError: Error, Equatable {
    /// Switched off, or KLIPY refuses the key. Hide everything that needs it: nothing is asked again until the next start.
    case unavailable
    /// Too many requests for now.
    case limitReached
    case failed
}

/// What `GET /klipy` hands out. The key stays in memory, and is left out when this is printed.
nonisolated struct WitlyKlipyAccess: Equatable, Sendable, Decodable, CustomStringConvertible {
    let isEnabled: Bool
    var key: String?
    var contentFilter: String?
    
    enum CodingKeys: String, CodingKey {
        case isEnabled = "enabled"
        case key = "api_key"
        case contentFilter = "content_filter"
    }
    
    var description: String {
        "WitlyKlipyAccess(isEnabled: \(isEnabled))"
    }
}

// MARK: - Reading KLIPY's answers

nonisolated struct WitlyKlipyResponse: Decodable {
    private struct Results: Decodable {
        let data: [Entry]
        let hasNext: Bool?
        
        enum CodingKeys: String, CodingKey {
            case data
            case hasNext = "has_next"
        }
    }
    
    /// One that can't be read, or is an advertisement, doesn't take the others with it.
    private struct Entry: Decodable {
        struct Item: Decodable {
            let slug: String
            let title: String?
            let file: [String: [String: WitlyKlipyItem.File]]
        }
        
        let item: Item?
        
        enum CodingKeys: String, CodingKey {
            case type
        }
        
        init(from decoder: Decoder) throws {
            let type = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
            item = type == "ad" ? nil : try? Item(from: decoder)
        }
    }
    
    let result: Bool
    private let data: Results?
    
    func page(of kind: WitlyKlipyKind) -> WitlyKlipyPage? {
        guard let data else { return nil }
        return .init(items: data.data.compactMap(\.item).map { .init(id: $0.slug, kind: kind, title: $0.title, files: $0.file) },
                     hasMore: data.hasNext ?? false)
    }
}
