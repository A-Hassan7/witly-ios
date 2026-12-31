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

nonisolated extension WitlyKlipyItem {
    /// Chat apps refuse larger ones.
    static let maxBytes = 20 * 1024 * 1024
    /// A larger one takes long on a slow connection, so a smaller size of it is better.
    private static let goodBytes = 5 * 1024 * 1024
    
    /// What is sent, and the same in the preview: a GIF as a GIF file, which moves on WhatsApp and Instagram, or a still one if every GIF
    /// file is too large, and a meme as a picture. Nil if there is none that a chat app takes.
    var fileToSend: (file: File, format: Format)? {
        let formats: [Format] = kind == .gif ? [.gif, .jpg] : [.png, .jpg, .webp]
        for format in formats {
            let files = [Size.hd, .md, .sm, .xs].compactMap { file($0, format) }.filter { $0.size < Self.maxBytes }.sorted { $0.size > $1.size }
            if let file = files.first(where: { $0.size <= Self.goodBytes }) ?? files.last {
                return (file, format)
            }
        }
        return nil
    }
    
    /// For the list, where it is about half as wide as the phone.
    var fileForList: File? {
        let formats: [Format] = kind == .gif ? [.gif] : [.webp, .png, .jpg]
        for size in [Size.sm, .md, .xs, .hd] {
            if let file = formats.lazy.compactMap({ file(size, $0) }).first {
                return file
            }
        }
        return nil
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
    /// The phone reached nobody.
    case noConnection
    case failed
    
    /// For a request that got no answer.
    init(noAnswer error: Error) {
        let codes: [URLError.Code] = [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
                                      .dataNotAllowed, .internationalRoamingOff, .callIsActive]
        self = (error as? URLError).map { codes.contains($0.code) } ?? false ? .noConnection : .failed
    }
    
    /// Whether another try can help at once.
    var canTryAgain: Bool {
        switch self {
        case .noConnection, .failed: true
        case .unavailable, .limitReached: false
        }
    }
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
    
    /// Not without the filter.
    var canBeUsed: Bool {
        isEnabled && key?.isEmpty == false && contentFilter?.isEmpty == false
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
