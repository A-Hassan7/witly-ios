//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing
import UIKit

struct WitlyAddressTextTests {
    // MARK: - Messages
    
    @Test("A link, an address, a file name or a number in a message gets no hyphen, wherever its line ends", arguments: [
        "https://example.com/table", "example.com/karaoke", "karaoke.friday@example.com", "Friday_set_list.pdf", "+447700900142",
        "@robin:example.com", "ABCD1234EFGH"
    ])
    func noHyphenInAnAddress(address: String) {
        let text = "Look (\(address)), please" as NSString
        let range = text.range(of: address)
        for index in range.location..<NSMaxRange(range) {
            #expect(!WitlyLineEnds.allowsHyphen(in: text, at: index))
        }
    }
    
    @Test("An ordinary word still gets one, also at the end of a sentence and beside a mention or the room for the time", arguments: [
        "incomprehensibilities", "Geburtstagsüberraschung", "well-intentioned", "everybody’s"
    ])
    func hyphenInAWord(word: String) {
        for text in [word, "Such \(word).", "“\(word)”, then", "\u{FFFC}\(word)\u{FFFC}", "example.com—\(word)"] {
            let text = text as NSString
            #expect(WitlyLineEnds.allowsHyphen(in: text, at: text.range(of: word).location + 5))
        }
    }
    
    @Test("A very long text without spaces gets none, and an index after the end is ignored")
    func limits() {
        let text = String(repeating: "a", count: 100_000) as NSString
        #expect(!WitlyLineEnds.allowsHyphen(in: text, at: 50000))
        #expect(WitlyLineEnds.allowsHyphen(in: text, at: text.length))
        #expect(WitlyLineEnds.allowsHyphen(in: "", at: 0))
    }
    
    @Test("Without the chat's new look only code has no hyphen, as in Element")
    func todaysLook() throws {
        let textView = MessageTextView(usingTextLayoutManager: false)
        textView.text = "https://example.com/table"
        try #require(!textView.witlyKeepsAddresses)
        #expect(textView.layoutManager(textView.layoutManager, shouldBreakLineByHyphenatingBeforeCharacterAt: 16))
    }
    
    // MARK: - File names, quotes and ideas
    
    /// "|" is where a line can end.
    @Test(arguments: [("Friday_set_list.pdf", "Friday_|set_|list|.pdf"), ("karaoke-2026.pdf", "karaoke-|2026|.pdf"),
                      ("rehearsals.pdf", "r|e|h|e|a|r|s|a|l|s|.pdf"), ("Set list.pdf", "Set list.pdf"),
                      ("Arrangements", "A|r|r|a|n|g|e|m|e|n|t|s"), ("تسجيلات_الموسيقى.pdf", "تسجيلات_|الموسيقى|.pdf")])
    func fileName(name: String, shown: String) {
        expectBreakable(name, isFileName: true, shown: shown)
    }
    
    @Test(arguments: [("booked it: https://example.com/table.", "booked it: https://|example|.com/|table."),
                      ("ask sam@example.com", "ask sam@|example|.com"),
                      ("incomprehensibilities", "incomprehensibilities"), ("wait...", "wait..."), ("", ""), ("two\nlines ", "two\nlines ")])
    func quoteOrIdea(text: String, shown: String) {
        expectBreakable(text, isFileName: false, shown: shown)
    }
    
    @Test
    func aWordThatFitsStaysWhole() {
        #expect(WitlyLineEnds.breakable("set_list_2.pdf", isFileName: true, longestWhole: 14) == "set_list_2.pdf")
    }
    
    @Test
    func theLongMadeUpNameIsBroken() {
        #expect(WitlyLineEnds.breakable(WitlyMadeUp.longFileName, isFileName: true, longestWhole: 14).contains(WitlyContactText.lineEnd))
    }
    
    // MARK: - Helpers
    
    private func expectBreakable(_ text: String, isFileName: Bool, shown: String) {
        let breakable = WitlyLineEnds.breakable(text, isFileName: isFileName, longestWhole: 8)
        #expect(breakable.replacingOccurrences(of: WitlyContactText.lineEnd, with: "|") == shown)
        #expect(breakable.replacingOccurrences(of: WitlyContactText.lineEnd, with: "") == text)
    }
}
