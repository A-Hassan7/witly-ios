//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

// What Witly found on the web. Addresses are only taken from these fields, never from an answer's text.

/// A page an answer rests on.
nonisolated struct WitlyAskWebSource: Equatable, Sendable, Identifiable {
    let number: Int
    /// Empty in a past conversation, as titles aren't saved.
    var title = ""
    let url: URL
    let site: String
    
    var id: Int {
        number
    }
}

/// A picture that was found, with the page it is on.
nonisolated struct WitlyAskImage: Equatable, Sendable, Identifiable {
    var title = ""
    /// The page.
    let url: URL
    let thumbnailURL: URL
    var site = ""
    
    var id: URL {
        thumbnailURL
    }
}

nonisolated enum WitlyAskLink {
    /// A web page. Nothing else is opened.
    static func page(_ string: String) -> URL? {
        url(string, schemes: ["https", "http"])
    }
    
    /// A picture is only loaded over an encrypted connection.
    static func picture(_ string: String) -> URL? {
        url(string, schemes: ["https"])
    }
    
    private static func url(_ string: String, schemes: Set<String>) -> URL? {
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased(), schemes.contains(scheme),
              let host = url.host(), !host.isEmpty, url.user() == nil, url.password() == nil else { return nil }
        return url
    }
}

/// As `POST /ask` sends it, and as a past conversation holds it, which has no title.
nonisolated extension WitlyAskWebSource: Codable {
    private enum CodingKeys: String, CodingKey {
        case number, title, url, site
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        number = try container.decode(Int.self, forKey: .number)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        let address = try container.decode(String.self, forKey: .url)
        guard let page = WitlyAskLink.page(address) else {
            throw DecodingError.dataCorruptedError(forKey: .url, in: container, debugDescription: "Not a web page")
        }
        url = page
        let name = try container.decodeIfPresent(String.self, forKey: .site) ?? ""
        site = name.isEmpty ? page.host() ?? "" : name
    }
    
    /// What may be saved: the search provider's terms don't allow titles to be kept.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(number, forKey: .number)
        try container.encode(url.absoluteString, forKey: .url)
        try container.encode(site, forKey: .site)
    }
}

nonisolated extension WitlyAskImage: Decodable {
    private enum CodingKeys: String, CodingKey {
        case title, url, site
        case thumbnailURL = "thumbnail_url"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let page = try WitlyAskLink.page(container.decode(String.self, forKey: .url)),
              let thumbnail = try WitlyAskLink.picture(container.decode(String.self, forKey: .thumbnailURL)) else {
            throw DecodingError.dataCorruptedError(forKey: .url, in: container, debugDescription: "Not a web page with a picture")
        }
        url = page
        thumbnailURL = thumbnail
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        site = try container.decodeIfPresent(String.self, forKey: .site) ?? page.host() ?? ""
    }
}

/// A list in which what can't be read, or isn't safe to open, is left out.
nonisolated struct WitlyLossyArray<Element: Decodable>: Decodable {
    let elements: [Element]
    
    private struct Item: Decodable {
        let element: Element?
        
        init(from decoder: Decoder) throws {
            element = try? Element(from: decoder)
        }
    }
    
    init(from decoder: Decoder) throws {
        elements = try [Item](from: decoder).compactMap(\.element)
    }
}
