//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The text of a mention that was written in the formatting editor. Element puts the ID there, and it is sent with the message.
nonisolated enum WitlyMentionText {
    /// A name as such a text. The editor writes it into HTML as it is, so nothing in it may be read as a tag or as "&lt;".
    static func text(_ name: String) -> String {
        let text = name.components(separatedBy: .newlines).joined(separator: " ")
            .filter { !"<>".contains($0) }
            .replacingOccurrences(of: "&(?=[A-Za-z0-9#])", with: "& ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? WitlyPersonName.unknown : text
    }
    
    /// The plain text of a message for the plain message field, with its mentions as links, as that field writes them itself. It makes a
    /// mention only from a link, and an edited message would lose the mention without one.
    static func restoringMentions(in plainText: String, from html: String?) -> String {
        guard let html, let link = try? NSRegularExpression(pattern: #"<a href="(https://matrix\.to/#/@[^"]+|matrix:u/[^"]+)"[^>]*>([^<]+)</a>"#) else { return plainText }
        let source = html as NSString
        let found = link.matches(in: html, range: NSRange(location: 0, length: source.length)).compactMap { match -> (range: Range<String.Index>, link: String)? in
            let url = source.substring(with: match.range(at: 1))
            let name = unescaped(source.substring(with: match.range(at: 2)))
            // The plain field wrote it, so the link is there already.
            guard !plainText.contains(url) else { return nil }
            // The same name may stand before it as a word.
            let before = unescaped(source.substring(to: match.range.location).replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression))
            let places = plainText.ranges(of: name)
            let index = before.ranges(of: name).count
            return places.indices.contains(index) ? (range: places[index], link: "[\(name)](\(url))") : nil
        }
        // From the end, so that the places before stay right.
        return found.sorted { $0.range.lowerBound > $1.range.lowerBound }.reduce(into: plainText) { $0.replaceSubrange($1.range, with: $1.link) }
    }
    
    /// Whether the text of a mention is the ID that its link goes to, and not a name such as "@ndrew".
    static func isID(_ text: String, in url: URL) -> Bool {
        guard text.hasPrefix("@"), text.contains(":"), let link = url.absoluteString.removingPercentEncoding else { return false }
        // "matrix:u/" leaves out the "@".
        return link.hasSuffix("/" + text) || link.hasSuffix("/" + text.dropFirst())
    }
    
    private static func unescaped(_ html: String) -> String {
        [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", " "), ("&amp;", "&")].reduce(html) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}
