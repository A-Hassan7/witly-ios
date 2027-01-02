//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

struct MessageComposerTextField: View {
    let placeholder: String
    @Binding var text: NSAttributedString
    @Binding var presendCallback: (() -> Void)?
    @Binding var selectedRange: NSRange
    
    let maxHeight: CGFloat
    let keyHandler: GenericKeyHandler
    let pasteHandler: PasteHandler
    // WITLY SEAM (message field): it has the hint itself, which needs more room at large text sizes.
    @Environment(\.witlyMessageField) private var witlyMessageField
    @Environment(\.witlyFieldTextHeight) private var witlyFieldTextHeight // WITLY SEAM (large text)
    // WITLY SEAM (plus menu)
    @Environment(\.witlyIsUnderVoiceBar) private var witlyIsUnderVoiceBar
    @State private var witlyHeight: CGFloat = 0
    @State private var witlyCursor: WitlyCursorBeforeVoiceBar?
    
    var body: some View {
        // WITLY SEAM (plus menu): under our bar only the height is left, as a test found the text view even switched off for accessibility. `text` keeps the words.
        ZStack {
            if witlyIsUnderVoiceBar {
                Color.clear.frame(height: witlyHeight)
            } else {
                textView
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { witlyHeight = $0 }
            }
        }
        .onChange(of: witlyIsUnderVoiceBar) {
            if witlyIsUnderVoiceBar {
                witlyCursor = .init(text: text.string, range: selectedRange)
            }
        }
    }
    
    private var textView: some View {
        UITextViewWrapper(text: $text,
                          presendCallback: $presendCallback,
                          selectedRange: $selectedRange,
                          maxHeight: witlyFieldTextHeight ?? maxHeight,
                          keyHandler: keyHandler,
                          pasteHandler: pasteHandler,
                          witlyCursor: witlyCursor) // WITLY SEAM (plus menu)
            .accessibilityLabel(placeholder)
            .background(placeholderView, alignment: .topLeading)
            .background { keyboardShortcuts }
    }
    
    @ViewBuilder
    private var placeholderView: some View {
        if text.string.isEmpty, witlyMessageField == nil {
            Text(placeholder)
                .font(Font(UIFont.preferredFont(forTextStyle: .body)))
                .foregroundColor(.compound.textSecondary)
                .accessibilityHidden(true)
        }
    }
    
    private var keyboardShortcuts: some View {
        Button("") {
            keyHandler(.keyboardEscape)
        }
        // Need this to enable escape on the textView and forward the presses
        .keyboardShortcut(.escape, modifiers: [])
    }
}

private struct UITextViewWrapper: UIViewRepresentable {
    @Environment(\.timelineContext) private var timelineContext
    
    @Binding var text: NSAttributedString
    @Binding var presendCallback: (() -> Void)?
    @Binding var selectedRange: NSRange
    
    let maxHeight: CGFloat
    
    let keyHandler: GenericKeyHandler
    let pasteHandler: PasteHandler
    let witlyCursor: WitlyCursorBeforeVoiceBar? // WITLY SEAM (plus menu)
    
    private let font = UIFont.preferredFont(forTextStyle: .body)
    
    func makeUIView(context: UIViewRepresentableContext<UITextViewWrapper>) -> UITextView {
        // Need to use TextKit 1 for mentions
        let textView = ElementTextView(timelineContext: timelineContext,
                                       presendCallback: $presendCallback)
        textView.witlyCursor = witlyCursor // WITLY SEAM (plus menu)
        
        textView.delegate = context.coordinator
        textView.elementDelegate = context.coordinator
        textView.textColor = .compound.textPrimary
        textView.isEditable = true
        textView.font = font
        textView.isSelectable = true
        textView.isUserInteractionEnabled = true
        textView.backgroundColor = UIColor.clear
        textView.returnKeyType = .default
        textView.textContainer.lineFragmentPadding = 0.0
        textView.textContainerInset = .zero
        textView.keyboardType = .default
        
        // AutoCorrection doesn't work properly when running on the Mac
        // https://github.com/element-hq/element-x-ios/issues/1786
        if ProcessInfo.processInfo.isiOSAppOnMac {
            textView.autocorrectionType = .no
        }
        
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        
        return textView
    }
    
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let maxHeight = min(maxHeight, context.environment.witlyFieldTextHeight(in: proposal.height)) // WITLY SEAM (large text)
        // Note: Coalescing a width of zero here returns a size for the view with 1 line of text visible.
        let newSize = uiView.sizeThatFits(CGSize(width: proposal.width ?? .zero, height: maxHeight))
        let width = proposal.width ?? newSize.width
        let height = min(maxHeight, newSize.height)
        
        return CGSize(width: width, height: height)
    }
    
    func updateUIView(_ textView: UITextView, context: UIViewRepresentableContext<UITextViewWrapper>) {
        (textView as? ElementTextView)?.witlyShowsWholeLines = context.environment.witlyShowsWholeLines // WITLY SEAM (large text)
        
        // Prevent the textView from inheriting attributes from mention pills, keeping the current paragraph's direction.
        textView.typingAttributes = [.font: font,
                                     .foregroundColor: UIColor.compound.textPrimary,
                                     .paragraphStyle: textView.typingAttributes[.paragraphStyle] ?? NSParagraphStyle.default]
        
        let directedText = text.applyingParagraphWritingDirections()
        if textView.attributedText != directedText {
            // Remember the selection if only the attributes have changed.
            let selection = textView.attributedText.string == text.string ? textView.selectedTextRange : nil
            
            // Fixes pill views not loading on the first attempt on iOS 18
            // because the textContainers's superview comes in as nil
            // https://github.com/element-hq/element-x-ios/issues/3369
            _ = textView.layoutManager
            
            textView.attributedText = directedText
            
            // Re-apply the default font when setting text for e.g. edits.
            textView.font = font
            textView.textColor = .compound.textPrimary
            
            if text.string.isEmpty {
                // text cleared, probably because the written text is sent
                // reload keyboard type
                if textView.isFirstResponder {
                    textView.keyboardType = .twitter
                    textView.reloadInputViews()
                    textView.keyboardType = .default
                    textView.reloadInputViews()
                }
            } else if let selection {
                // Fixes a bug where pressing Return in the middle of two paragraphs
                // moves the caret back to the bottom of the composer.
                // https://github.com/element-hq/element-x-ios/issues/3104
                textView.selectedTextRange = selection
            } else {
                // Re-setting the selected range is important when inserting pills
                // but we need to not do that when entering edit mode, where the
                // cursor needs to stay at the end of the text
                // https://github.com/element-hq/element-x-ios/issues/3830
                if textView.selectedRange.location != text.length {
                    textView.selectedRange = selectedRange
                }
            }
            (textView as? ElementTextView)?.witlyPutCursorBack() // WITLY SEAM (plus menu)
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text,
                    selectedRange: $selectedRange,
                    keyHandler: keyHandler,
                    pasteHandler: pasteHandler)
    }
    
    final class Coordinator: NSObject, UITextViewDelegate, ElementTextViewDelegate {
        private var text: Binding<NSAttributedString>
        private var selectedRange: Binding<NSRange>
        
        private let keyHandler: GenericKeyHandler
        private let pasteHandler: PasteHandler
        
        init(text: Binding<NSAttributedString>,
             selectedRange: Binding<NSRange>,
             keyHandler: @escaping GenericKeyHandler,
             pasteHandler: @escaping PasteHandler) {
            self.text = text
            self.selectedRange = selectedRange
            self.keyHandler = keyHandler
            self.pasteHandler = pasteHandler
        }
        
        func textViewDidChange(_ textView: UITextView) {
            textView.textStorage.applyParagraphWritingDirections()
            text.wrappedValue = textView.attributedText
            (textView as? ElementTextView)?.witlyTextChanged() // WITLY SEAM (large text)
        }
        
        func textViewDidReceiveKeyPress(_ textView: UITextView, key: UIKeyboardHIDUsage) {
            keyHandler(key)
        }
        
        func textViewDidReceiveShiftEnterKeyPress(_ textView: UITextView) {
            textView.insertText("\n")
        }
        
        func textView(_ textView: UITextView, didReceivePasteWith providers: [NSItemProvider]) {
            pasteHandler(providers)
        }
        
        // WITLY SEAM (large text): it scrolls line by line.
        func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
            guard let textView = scrollView as? ElementTextView, textView.witlyShowsWholeLines else { return }
            targetContentOffset.pointee.y = textView.witlyWholeLine(at: targetContentOffset.pointee.y)
        }
        
        func textViewDidChangeSelection(_ textView: UITextView) {
            DispatchQueue.main.async {
                if self.selectedRange.wrappedValue != textView.selectedRange {
                    self.selectedRange.wrappedValue = textView.selectedRange
                }
            }
        }
    }
}

private protocol ElementTextViewDelegate: AnyObject {
    func textViewDidReceiveShiftEnterKeyPress(_ textView: UITextView)
    func textViewDidReceiveKeyPress(_ textView: UITextView, key: UIKeyboardHIDUsage)
    func textView(_ textView: UITextView, didReceivePasteWith providers: [NSItemProvider])
}

private class ElementTextView: UITextView, TextAttachmentViewProviderDelegate {
    private(set) var timelineContext: TimelineViewModel.Context?
    
    weak var elementDelegate: ElementTextViewDelegate?
    
    init(timelineContext: TimelineViewModel.Context?,
         presendCallback: Binding<(() -> Void)?>) {
        self.timelineContext = timelineContext
        
        super.init(frame: .zero, textContainer: nil)
        
        // Avoid `Publishing changes from within view update` warnings
        DispatchQueue.main.async { [self] in
            presendCallback.wrappedValue = { [weak self] in
                self?.acceptCurrentSuggestion()
            }
        }
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }
    
    // WITLY SEAM (large text)
    var witlyShowsWholeLines = false {
        didSet {
            guard witlyShowsWholeLines, !oldValue else { return }
            // Reading it makes this a TextKit 1 view for good. Better now than while somebody types or scrolls.
            _ = layoutManager
        }
    }
    
    /// WITLY SEAM (plus menu): only for the first text of this view.
    var witlyCursor: WitlyCursorBeforeVoiceBar?
    
    func witlyPutCursorBack() {
        if let range = witlyCursor?.range(in: attributedText.string) {
            selectedRange = range
        }
        witlyCursor = nil
    }
    
    private var witlyHeight: CGFloat = 0
    
    /// The cursor starts a little above its line. Below the last whole line that showed as a dot.
    override func caretRect(for position: UITextPosition) -> CGRect {
        let cursor = super.caretRect(for: position)
        guard witlyShowsWholeLines else { return cursor }
        return CGRect(x: cursor.minX, y: cursor.minY + 2, width: cursor.width, height: max(0, cursor.height - 2))
    }
    
    /// iOS scrolls to an empty last line as if it were lower than it is, and cuts the cursor there. This comes after that.
    func witlyTextChanged() {
        guard witlyShowsWholeLines else { return }
        DispatchQueue.main.async { [weak self] in
            self?.layoutIfNeeded()
            self?.witlyShowCursorLine()
        }
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        guard witlyShowsWholeLines, witlyHeight != bounds.height else { return }
        witlyHeight = bounds.height
        witlyShowCursorLine()
    }
    
    override var keyCommands: [UIKeyCommand]? {
        [UIKeyCommand(input: "\r", modifierFlags: .shift, action: #selector(shiftEnterKeyPressed)),
         UIKeyCommand(input: "\r", modifierFlags: [], action: #selector(enterKeyPressed))]
    }
    
    // periphery:ignore:parameters sender - required for objc selector
    @objc func shiftEnterKeyPressed(sender: UIKeyCommand) {
        elementDelegate?.textViewDidReceiveShiftEnterKeyPress(self)
    }
    
    // periphery:ignore:parameters sender - required for objc selector
    @objc func enterKeyPressed(sender: UIKeyCommand) {
        elementDelegate?.textViewDidReceiveKeyPress(self, key: .keyboardReturnOrEnter)
    }
    
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let key = presses.first?.key else {
            super.pressesBegan(presses, with: event)
            return
        }
        
        if key.keyCode == .keyboardUpArrow, selectedRange.location == 0 {
            elementDelegate?.textViewDidReceiveKeyPress(self, key: key.keyCode)
            return
        }
        
        if key.keyCode == .keyboardEscape {
            elementDelegate?.textViewDidReceiveKeyPress(self, key: key.keyCode)
            return
        }
        
        super.pressesBegan(presses, with: event)
    }
    
    // Pasting support
    
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if super.canPerformAction(action, withSender: sender) {
            return true
        }
        
        guard action == #selector(paste(_:)) else {
            return false
        }
        
        return !UIPasteboard.general.itemProviders.contains { !$0.isSupportedForPasteOrDrop }
    }
    
    override func paste(_ sender: Any?) {
        // When pasting a link over a selection, wrap the selection in a markdown link.
        if selectedRange.length > 0, let link = UIPasteboard.general.pastedLink {
            let selectedText = (attributedText.string as NSString).substring(with: selectedRange)
            insertText("[\(selectedText)](\(link))")
            return
        }
        
        let providers = UIPasteboard.general.itemProviders
        
        // Use the default behavior if there are any unsupported providers
        guard !providers.contains(where: { !$0.isSupportedForPasteOrDrop }) else {
            super.paste(sender)
            return
        }
        
        elementDelegate?.textView(self, didReceivePasteWith: providers)
    }
    
    // MARK: TextAttachmentViewProviderDelegate
    
    func invalidateTextAttachmentsDisplay() {
        attributedText.enumerateAttribute(.attachment,
                                          in: NSRange(location: 0, length: attributedText.length),
                                          options: []) { value, range, _ in
            guard value != nil else { return }
            
            self.layoutManager.invalidateLayout(forCharacterRange: range, actualCharacterRange: nil)
            self.layoutManager.invalidateDisplay(forCharacterRange: range)
        }
    }
    
    /// UIKit removes old pill views from this text view when its text changes, so there's nothing to track.
    func registerPillView(_ pillView: UIView) { }
    
    // MARK: - Private
    
    private func acceptCurrentSuggestion() {
        guard isFirstResponder else {
            return
        }
        
        inputDelegate?.selectionWillChange(self)
        inputDelegate?.selectionDidChange(self)
    }
}

private extension UIPasteboard {
    /// The pasteboard's string contents when they consist of a single link and nothing else.
    var pastedLink: String? {
        guard let string = string?.trimmingCharacters(in: .whitespacesAndNewlines), !string.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        
        let range = NSRange(string.startIndex..., in: string)
        let matches = detector.matches(in: string, range: range)
        
        guard matches.count == 1, matches[0].range == range else {
            return nil
        }
        
        return string
    }
}

struct MessageComposerTextField_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        VStack(spacing: 16) {
            PreviewWrapper(text: "123")
            PreviewWrapper(text: "")
            PreviewWrapper(text: "A really long message that will wrap to multiple lines on a phone in portrait.")
        }
    }
    
    struct PreviewWrapper: View {
        @State var text: NSAttributedString
        
        init(text: String) {
            self.text = .init(string: text, attributes: [.font: UIFont.preferredFont(forTextStyle: .body),
                                                         .foregroundColor: UIColor.compound.textPrimary])
        }
        
        var body: some View {
            MessageComposerTextField(placeholder: "Placeholder",
                                     text: $text,
                                     presendCallback: .constant(nil),
                                     selectedRange: .constant(NSRange(location: 0, length: 0)),
                                     maxHeight: 300,
                                     keyHandler: { _ in },
                                     pasteHandler: { _ in })
        }
    }
}
