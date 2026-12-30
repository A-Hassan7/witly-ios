//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The message field and the idea card never show a line that is cut.
struct WitlyWholeLinesTests {
    @Test("As many whole lines as fit, and one if none does", arguments: [(178, 126), (126, 126), (125.67, 126), (125, 63), (73, 63), (20, 63), (0, 63)] as [(CGFloat, CGFloat)])
    func height(room: CGFloat, shown: CGFloat) {
        #expect(WitlyWholeLines.height(in: room, line: 63) == shown)
    }
    
    /// Seven lines, of which two show. A line is really 60.1 high, a little more than the font says.
    @Test("Scrolling stops with a whole line at the top, and at the end of the text",
          arguments: [(-30, 0), (0, 0), (29, 0), (31, 60.1), (190, 180.3), (290, 300.5), (900, 300.5)] as [(CGFloat, CGFloat)])
    func offset(target: CGFloat, stop: CGFloat) {
        let offset = WitlyWholeLines.offset(target, line: 60, textHeight: 60.1 * 7, visibleHeight: 60.1 * 2)
        #expect(abs(offset - stop) < 0.01)
    }
    
    @Test
    func aTextThatFitsDoesNotScroll() {
        #expect(WitlyWholeLines.offset(40, line: 60, textHeight: 60, visibleHeight: 120) == 0)
    }
    
    /// With the largest text the lines of a `Text` are closer than the font is high, and those of a text view aren't.
    @Test("The next line starts where it is counted from, on the card and in the field", arguments: DynamicTypeSize.allCases)
    func lineHeight(size: DynamicTypeSize) {
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: .init(preferredContentSizeCategory: .init(size)))
        func textHeight(_ lines: Int) -> CGFloat {
            UIHostingController(rootView: Text(words(lines)).font(WitlyTokens.Fonts.body).environment(\.dynamicTypeSize, size))
                .sizeThatFits(in: CGSize(width: 2000, height: 5000)).height
        }
        #expect(abs((textHeight(11) - textHeight(1)) / 10 - font.witlyTextLine) < 0.1)
        
        let textView = field(lines: 11, visible: 1, font: font)
        var tops = [CGFloat]()
        textView.layoutManager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: textView.layoutManager.numberOfGlyphs)) { line, _, _, _, _ in
            tops.append(line.minY)
        }
        #expect(abs((tops[10] - tops[0]) / 10 - font.witlyFieldLine) < 0.1)
    }
    
    // MARK: - The message field
    
    @Test("On an iPhone on its side the field has the whole lines that fit into the room it gets")
    func fieldHeight() {
        let line = UIFont.preferredFont(forTextStyle: .body).witlyFieldLine
        let largest = environment(.accessibility5, height: .compact)
        #expect(largest.witlyFieldTextHeight(in: line * 1.2) == line)
        #expect(largest.witlyFieldTextHeight(in: line * 2.2) == line * 2)
        // The space around large text gives a little, so that a line isn't lost for a few points.
        #expect(largest.witlyFieldTextHeight(in: line * 2 - 10) == line * 2)
        #expect(largest.witlyFieldTextHeight(in: nil) == .infinity)
        
        let normal = environment(.large, height: .compact)
        #expect(normal.witlyFieldTextHeight(in: line * 2 - 10) == line)
        #expect(normal.witlyFieldTextHeight(in: line * 3.5) == line * 3)
        // As high as Element's field may be, with only whole lines.
        #expect(normal.witlyFieldTextHeight(in: 900) <= ComposerConstant.maxHeight)
        #expect(normal.witlyFieldTextHeight(in: 900) > ComposerConstant.maxHeight - line)
    }
    
    @Test("Nothing changes with the phone upright and without the idea card")
    func fieldHeightElsewhere() {
        #expect(environment(.large, height: .regular).witlyFieldTextHeight(in: 30) == .infinity)
        #expect(!environment(.large, height: .regular).witlyShowsWholeLines)
        #expect(environment(.accessibility5, height: .regular).witlyFieldTextHeight(in: 30) == .infinity)
        var values = environment(.accessibility5, height: .compact)
        values.witlyMessageField = nil
        #expect(values.witlyFieldTextHeight(in: 30) == .infinity)
        #expect(!values.witlyShowsWholeLines)
    }
    
    @Test("Wherever the text in the field is let go, it stops with a whole line at the top")
    func scrollField() {
        let textView = field(lines: 5, visible: 1)
        let line = textView.contentSize.height / 5
        #expect(abs(textView.witlyWholeLine(at: line * 0.4)) < 1)
        #expect(abs(textView.witlyWholeLine(at: line * 1.6) - line * 2) < 1)
        #expect(abs(textView.witlyWholeLine(at: line * 9) - line * 4) < 2)
        #expect(field(lines: 1, visible: 2).witlyWholeLine(at: 10) == 0)
    }
    
    @Test("When the field gets lower, the line with the cursor is in it, as a whole")
    func showCursorLine() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        defer { window.isHidden = true }
        let textView = field(lines: 5, visible: 2)
        window.addSubview(textView)
        try #require(textView.becomeFirstResponder())
        let line = textView.contentSize.height / 5
        
        // At the end of the fourth line. Two lines show, the third at the top.
        textView.selectedRange = NSRange(location: 7, length: 0)
        textView.contentOffset.y = line * 2
        textView.frame.size.height = ceil(line)
        textView.witlyShowCursorLine()
        #expect(abs(textView.contentOffset.y - line * 3) < 1)
    }
    
    // MARK: - A chat that is only for reading
    
    @Test("What stands in place of the field is as wide as the screen, however few words there are", arguments: [DynamicTypeSize.large, .accessibility5])
    func noField(size: DynamicTypeSize) throws {
        let viewModel = makeViewModel()
        let image = try #require(ImageRenderer(content: WitlyNoFieldText()
                .witlyMessageField(viewModel, hasField: false, isShown: true)
                .environment(\.dynamicTypeSize, size)
                .frame(width: 900)).uiImage)
        #expect(image.size.width == 900)
        // The page of the field, also at the very edge.
        #expect(try opacity(of: image, x: 0) == 255)
        #expect(try opacity(of: image, x: 899) == 255)
    }
    
    // MARK: - Helpers
    
    private func words(_ lines: Int) -> String {
        Array(repeating: "a", count: lines).joined(separator: "\n")
    }
    
    private func field(lines: Int, visible: CGFloat, font: UIFont = .systemFont(ofSize: 50)) -> UITextView {
        let textView = UITextView(usingTextLayoutManager: false)
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.font = font
        textView.text = words(lines)
        textView.frame = CGRect(x: 0, y: 0, width: 300, height: ceil(font.lineHeight * visible))
        textView.layoutManager.ensureLayout(for: textView.textContainer)
        textView.layoutIfNeeded()
        return textView
    }
    
    private func opacity(of image: UIImage, x: Int) throws -> UInt8 {
        let picture = try #require(image.cgImage?.cropping(to: CGRect(x: x, y: 5, width: 1, height: 1)))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(picture, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel[3]
    }
    
    private func environment(_ size: DynamicTypeSize, height: UserInterfaceSizeClass) -> EnvironmentValues {
        var values = EnvironmentValues()
        values.verticalSizeClass = height
        values.dynamicTypeSize = size
        values.witlyMessageField = makeViewModel()
        return values
    }
    
    private func makeViewModel() -> WitlyRoomSuggestionsViewModel {
        let assistant = WitlyAssistant.inert()
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: TimelineControllerMock(.init()),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: assistant.styleControls,
                                                      assistant: assistant)
        viewModel.ideaCard = .init(composer: ComposerToolbarViewModel.mock().context)
        return viewModel
    }
}
