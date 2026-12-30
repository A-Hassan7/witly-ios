//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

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
    
    /// In a bubble with the largest text, so that every line that ends inside an address might get a hyphen.
    @Test("In the message as it is drawn, no line that ends inside a link or an address gets a hyphen", arguments: [
        "booked it: https://example.com/table", "please send it to karaoke.friday@example.com"
    ])
    func drawnMessage(text: String) async throws {
        let newLook = try await hyphens(in: text, keepsAddresses: true)
        #expect(newLook.isEmpty)
        // Today's look has them, so this test sees a hyphen where there is one.
        let todaysLook = try await hyphens(in: text, keepsAddresses: false)
        #expect(!todaysLook.isEmpty)
    }
    
    @Test("Without the switches a message is Element's")
    func todaysLook() {
        #expect(!MessageText(attributedString: "https://example.com/table").witlyKeepsAddresses)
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
    
    /// Shows the message as the chat does. Gives the lines that end inside its last word with a hyphen that isn't in the text:
    /// those are drawn wider than their own characters.
    private func hyphens(in text: String, keepsAddresses: Bool) async throws -> [String] {
        var attributedText = AttributedString(text)
        let font = UIFont.systemFont(ofSize: 53)
        attributedText.uiKit.font = font
        let message = MessageText(attributedString: attributedText, witlyKeepsAddresses: keepsAddresses).frame(width: 235)
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        let controller = UIHostingController(rootView: message)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        // It is only as wide as its widest line.
        try await waitUntil { textView(in: controller.view).map { $0.frame.width > 100 } ?? false }
        
        let textView = try #require(textView(in: controller.view))
        let layoutManager = textView.layoutManager
        try #require(textView.text == text)
        try #require(layoutManager.delegate === textView)
        // iOS decides itself when to hyphenate. Here it always may, so that only the rule can stop it.
        layoutManager.usesDefaultHyphenation = true
        layoutManager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: textView.textStorage.length), actualCharacterRange: nil)
        layoutManager.ensureLayout(for: textView.textContainer)
        
        var lines = [(text: String, width: CGFloat)]()
        layoutManager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: layoutManager.numberOfGlyphs)) { _, used, _, glyphs, _ in
            let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            lines.append(((text as NSString).substring(with: characters), used.width))
        }
        try #require(lines.count > 2)
        return lines.dropLast().filter { line in
            !line.text.hasSuffix(" ") && line.width > (line.text as NSString).size(withAttributes: [.font: font]).width + 8
        }
        .map(\.text)
    }
    
    private func textView(in view: UIView) -> MessageTextView? {
        view as? MessageTextView ?? view.subviews.lazy.compactMap { textView(in: $0) }.first
    }
    
    private func expectBreakable(_ text: String, isFileName: Bool, shown: String) {
        let breakable = WitlyLineEnds.breakable(text, isFileName: isFileName, longestWhole: 8)
        #expect(breakable.replacingOccurrences(of: WitlyContactText.lineEnd, with: "|") == shown)
        #expect(breakable.replacingOccurrences(of: WitlyContactText.lineEnd, with: "") == text)
    }
}
