//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Phone numbers and email addresses as they are shown: each character counts, so a line may only end where nobody misreads that.
nonisolated enum WitlyContactText {
    /// "+447700900142" as "+44 7700 900142", so that a line ends at a space. The number has its country code, with or without
    /// the plus. Anything else, such as a name or a number that has spaces already, stays as it is.
    static func phone(_ value: String) -> String {
        let digits = value.hasPrefix("+") ? value.dropFirst() : value[...]
        guard (7...15).contains(digits.count), digits.first != "0", digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return value }
        let country = digits.prefix(countryCodeLength(digits))
        var rest = digits.dropFirst(country.count)
        var groups = ["+\(country)"]
        for length in groupLengths(country: country, count: rest.count) {
            groups.append(String(rest.prefix(length)))
            rest = rest.dropFirst(length)
        }
        return groups.joined(separator: " ")
    }
    
    /// With places where a line can end, which don't show: after the @ of an email address and before its dots. A long part can
    /// end anywhere, as it would otherwise get a hyphen that isn't in the address. Text without an @ stays as it is.
    static func breakable(_ value: String) -> String {
        guard value.contains("@"), !value.contains(where: \.isWhitespace) else { return value }
        var parts = [""]
        for character in value {
            if character == "." {
                parts.append("")
            }
            parts[parts.count - 1].append(character)
            // Not after the one that a username starts with.
            if character == "@", parts != ["@"] {
                parts.append("")
            }
        }
        return parts.filter { !$0.isEmpty }
            .map { $0.count > longestWhole ? $0.map(String.init).joined(separator: lineEnd) : $0 }
            .joined(separator: lineEnd)
    }
    
    static let lineEnd = "\u{200B}"
    
    /// Fits on a line of a row at the largest text size.
    private static let longestWhole = 8
    
    private static let twoDigitCountryCodes: Set = [20, 27, 30, 31, 32, 33, 34, 36, 39, 40, 41, 43, 44, 45, 46, 47, 48, 49,
                                                    51, 52, 53, 54, 55, 56, 57, 58, 60, 61, 62, 63, 64, 65, 66,
                                                    81, 82, 84, 86, 90, 91, 92, 93, 94, 95, 98]
    
    private static func countryCodeLength(_ digits: Substring) -> Int {
        if digits.hasPrefix("1") || digits.hasPrefix("7") {
            1
        } else if let code = Int(digits.prefix(2)), twoDigitCountryCodes.contains(code) {
            2
        } else {
            3
        }
    }
    
    /// British numbers as people there write them. Others in groups of three and four, with the fours at the end.
    private static func groupLengths(country: Substring, count: Int) -> [Int] {
        if country == "44", count == 10 {
            return [4, 6]
        }
        var lengths = [Int]()
        var left = count
        while left > 5, left != 8 {
            lengths.append(3)
            left -= 3
        }
        return lengths + (left == 8 ? [4, 4] : left > 0 ? [left] : [])
    }
}
