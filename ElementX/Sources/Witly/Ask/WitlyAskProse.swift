//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The parts of an answer, for how it is laid out. The server is told to write plain text with at most a short list, so that is all it
/// looks for: paragraphs, and lines that start with "-", "•", "*" or a number. No Markdown and no links, and every word stays.
nonisolated struct WitlyAskProse: Equatable {
    struct Item: Equatable {
        /// As it was written, such as "2.". Nil for a dot.
        let number: String?
        var text: String
    }
    
    enum Block: Equatable {
        /// `lead` is the first sentence of the whole answer, when more follows. Both together are the paragraph.
        case paragraph(lead: String, rest: String)
        case list([Item])
    }
    
    let blocks: [Block]
    
    /// - Parameter hasLead: False under a title, which leads already.
    init(_ text: String, hasLead: Bool = true) {
        let blocks = Self.blocks(of: text)
        self.blocks = hasLead ? Self.withLead(blocks) : blocks
    }
    
    private static func blocks(of text: String) -> [Block] {
        var blocks: [Block] = []
        var lines: [String] = []
        var items: [Item] = []
        
        func endParagraph() {
            guard !lines.isEmpty else { return }
            blocks.append(.paragraph(lead: "", rest: lines.joined(separator: "\n")))
            lines = []
        }
        
        func endList() {
            guard !items.isEmpty else { return }
            blocks.append(.list(items))
            items = []
        }
        
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let words = line.trimmingCharacters(in: .whitespaces)
            if words.isEmpty {
                // An empty line between two items doesn't end their list.
                endParagraph()
            } else if let item = item(in: words) {
                endParagraph()
                items.append(item)
            } else if !items.isEmpty, line.first?.isWhitespace == true {
                // The next line of an item.
                items[items.count - 1].text += "\n" + words
            } else {
                endList()
                lines.append(String(line))
            }
        }
        endParagraph()
        endList()
        return blocks
    }
    
    private static func item(in line: String) -> Item? {
        guard let match = line.wholeMatch(of: #/(?:[-•*]|(\d{1,2}[.)]))\s+(.+)/#) else { return nil }
        return .init(number: match.1.map { String($0) }, text: String(match.2))
    }
    
    private static func withLead(_ blocks: [Block]) -> [Block] {
        guard case .paragraph(_, let text) = blocks.first else { return blocks }
        let line = text.prefix { !$0.isNewline }
        var end = line.endIndex
        line.enumerateSubstrings(in: line.startIndex..<line.endIndex, options: .bySentences) { _, range, _, stop in
            end = range.upperBound
            stop = true
        }
        // The number of its source belongs to it, also after the full stop.
        if let numbers = text[end...].prefixMatch(of: #/(?: *\[\d+\])+ */#) {
            end = numbers.range.upperBound
        }
        let rest = String(text[end...])
        guard blocks.count > 1 || !rest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return blocks }
        return [.paragraph(lead: String(text[..<end]), rest: rest)] + blocks.dropFirst()
    }
}
