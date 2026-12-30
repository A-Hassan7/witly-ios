//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

nonisolated extension NSAttributedString.Key {
    /// On the text of a message whose links and addresses get no hyphen. It is on the text and not a property of
    /// `MessageTextView`, as `init(usingTextLayoutManager:)` skips the values that those start with.
    static let witlyKeepsAddresses = NSAttributedString.Key("WitlyKeepsAddresses")
}

/// Where links, email addresses, file names and numbers in a chat go on to the next line. iOS adds a hyphen when a word is longer
/// than a line, and in these it would look like a part of them.
nonisolated enum WitlyLineEnds {
    /// Whether a word may get a hyphen before this character: only an ordinary one, made of letters.
    static func allowsHyphen(in text: NSString, at index: Int) -> Bool {
        guard index < text.length else { return true }
        var start = index
        while start > 0, !isGap(text.character(at: start - 1)) {
            start -= 1
            // No ordinary word is that long. It also keeps a text without any spaces quick.
            guard index - start < longestWord else { return false }
        }
        var end = index
        while end < text.length, !isGap(text.character(at: end)) {
            end += 1
            guard end - start < longestWord else { return false }
        }
        return !isAddress(text.substring(with: NSRange(location: start, length: end - start)))
    }
    
    /// The text with places where a line can end, which don't show, for a `Text`: at the signs in a link, an address or a file
    /// name, and anywhere in a part of it that is too long for a line.
    /// - Parameters:
    ///   - text: What is shown.
    ///   - isFileName: Whether none of its words may get a hyphen.
    ///   - longestWhole: How many characters fit on a line for certain. A word that isn't longer stays whole.
    static func breakable(_ text: String, isFileName: Bool = false, longestWhole: Int) -> String {
        var result = ""
        var word = ""
        for character in text {
            if character.isWhitespace {
                result += breakableWord(word, isFileName: isFileName, longestWhole: longestWhole)
                result.append(character)
                word = ""
            } else {
                word.append(character)
            }
        }
        return result + breakableWord(word, isFileName: isFileName, longestWhole: longestWhole)
    }
    
    private static let longestWord = 100
    
    private static func breakableWord(_ word: String, isFileName: Bool, longestWhole: Int) -> String {
        guard word.count > longestWhole, isFileName || isAddress(word) else { return word }
        var parts = [""]
        let characters = Array(word)
        for (index, character) in characters.enumerated() {
            // After a sign, but not between the two in "//", and before the dot of an ending, but not before one that ends a sentence.
            let isAfterSign = index > 0 && signsBeforeLineEnd.contains(characters[index - 1]) && !signsBeforeLineEnd.contains(character)
            let isBeforeEnding = character == "." && index + 1 < characters.count && (characters[index + 1].isLetter || characters[index + 1].isNumber)
            if isAfterSign || isBeforeEnding {
                parts.append("")
            }
            parts[parts.count - 1].append(character)
        }
        return parts.filter { !$0.isEmpty }
            .map { $0.count > longestWhole && !hasJoinedLetters($0) ? $0.map(String.init).joined(separator: WitlyContactText.lineEnd) : $0 }
            .joined(separator: WitlyContactText.lineEnd)
    }
    
    /// A sign or a digit inside a word makes it one. What stands around a word in a sentence doesn't count.
    private static func isAddress(_ word: String) -> Bool {
        word.trimmingCharacters(in: aroundWord).contains { $0.isNumber || signs.contains($0) }
    }
    
    /// A space, a dash, or the sign for something that isn't text, such as a mention or the room for the time.
    private static func isGap(_ character: unichar) -> Bool {
        guard let scalar = Unicode.Scalar(character) else { return false }
        return scalar.properties.isWhitespace || ["\u{200B}", "\u{2013}", "\u{2014}", "\u{FFFC}"].contains(scalar)
    }
    
    /// From Hebrew and Arabic on, letters may change their shape when something stands between them. iOS adds no hyphen there.
    private static func hasJoinedLetters(_ part: String) -> Bool {
        part.unicodeScalars.contains { $0.value >= 0x0590 }
    }
    
    private static let aroundWord = CharacterSet(charactersIn: "\"'“”‘’«»()[]{}<>.,;:!?…*")
    private static let signs: Set<Character> = ["@", "#", "/", "\\", ".", "_", "~", ":", "=", "&", "%", "+", "$", "?"]
    private static let signsBeforeLineEnd: Set<Character> = ["@", "/", "\\", "_", "-", "=", "&", "?", "+"]
}

/// A text in a chat that may hold a link, an address or a file name. Without the chat's new look it is a plain `Text`.
struct WitlyAddressText: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let text: String
    let isFileName: Bool
    
    init(_ text: String, isFileName: Bool = false) {
        self.text = text
        self.isFileName = isFileName
    }
    
    var body: some View {
        if WitlyRedesign.chatAccent() == nil {
            Text(text)
        } else {
            Text(WitlyLineEnds.breakable(text, isFileName: isFileName, longestWhole: dynamicTypeSize.isAccessibilitySize ? 8 : 14))
                .accessibilityLabel(text)
        }
    }
}
