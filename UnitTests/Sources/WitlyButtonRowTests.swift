//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
@testable import ElementX
import SwiftUI
import Testing

/// The message field at the accessibility text sizes, with the buttons under it.
struct WitlyButtonRowTests {
    private let viewModel: WitlyRoomSuggestionsViewModel
    
    init() {
        let assistant = WitlyAssistant.inert()
        viewModel = .init(roomID: "!a:b",
                          timelineController: TimelineControllerMock(.init()),
                          apiClient: AGChatAPIClient(session: WitlySession()),
                          styleControlsStore: assistant.styleControls,
                          assistant: assistant)
        viewModel.ideaCard = .init(composer: ComposerToolbarViewModel.mock().context)
    }
    
    @Test("The buttons are under the field from AX1 on", arguments: DynamicTypeSize.allCases)
    func hasRow(size: DynamicTypeSize) {
        #expect(environment(size).witlyHasButtonRow == (size >= .accessibility1))
        #expect((environment(size).witlyFieldTextHeight != nil) == (size >= .accessibility1))
        // An iPhone on its side.
        #expect(!environment(size, height: .compact).witlyHasButtonRow)
        #expect(environment(size, height: .compact).witlyHasLargeText == (size >= .accessibility1))
    }
    
    @Test("Without the idea card, and in threads, everything is Element's")
    func hasNoRow() {
        var values = environment(.accessibility5)
        values.witlyMessageField = nil
        #expect(!values.witlyHasButtonRow)
        #expect(values.witlyFieldTextHeight == nil)
        
        viewModel.ideaCard = nil
        #expect(!environment(.accessibility5).witlyHasButtonRow)
    }
    
    @Test("The field shows three lines at most, and two on an iPhone on its side", arguments: [(.regular, 3), (.compact, 2)] as [(UserInterfaceSizeClass, CGFloat)])
    func lines(verticalSize: UserInterfaceSizeClass, lines: CGFloat) throws {
        let line = UIFont.preferredFont(forTextStyle: .body).witlyFieldLine
        let height = try #require(environment(.accessibility3, height: verticalSize).witlyFieldTextHeight)
        #expect(height == line * lines)
    }
    
    @Test("Turning the phone keeps the draft, the cursor and the text view, and so the keyboard")
    func turnPhone() async throws {
        let composer = ComposerToolbarViewModel.mock()
        composer.context.plainComposerText = .init(string: "not me, i like my knees")
        let phone = Phone()
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        let controller = UIHostingController(rootView: TurningField(phone: phone, viewModel: viewModel, context: composer.context))
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        
        try await waitUntil { textView(in: controller.view)?.text == "not me, i like my knees" }
        let field = try #require(textView(in: controller.view))
        try await waitUntil { field.frame.width > 300 }
        field.selectedRange = NSRange(location: 3, length: 0)
        
        phone.height = .compact
        // The buttons are beside it now.
        try await waitUntil { field.frame.width < 300 }
        #expect(textView(in: controller.view) === field)
        #expect(field.text == "not me, i like my knees")
        #expect(field.selectedRange == NSRange(location: 3, length: 0))
        
        phone.height = .regular
        try await waitUntil { field.frame.width > 300 }
        #expect(textView(in: controller.view) === field)
        #expect(composer.context.plainComposerText.string == "not me, i like my knees")
    }
    
    @Test("On an iPhone on its side what is changed or answered stands beside the text, as there is no room above it")
    func headerBesideText() async throws {
        let composer = ComposerToolbarViewModel.mock()
        composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("testID"), type: .default)))
        let phone = Phone()
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 800, height: 800)
        let controller = UIHostingController(rootView: TurningField(phone: phone, viewModel: viewModel, context: composer.context))
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        func left(of field: UIView) -> CGFloat {
            field.convert(field.bounds, to: controller.view).minX
        }
        
        try await waitUntil { textView(in: controller.view).map { $0.frame.width > 700 } ?? false }
        let field = try #require(textView(in: controller.view))
        #expect(left(of: field) < 60)
        
        phone.height = .compact
        try await waitUntil { left(of: field) > 230 }
        #expect(textView(in: controller.view) === field)
        
        phone.height = .regular
        try await waitUntil { left(of: field) < 60 }
        #expect(textView(in: controller.view) === field)
    }
    
    @Test("The x of a reply or an edit is a button of 44, which only the line above the text shortens", arguments: [(true, 44), (false, 39)] as [(Bool, CGFloat)])
    func closeArea(isInCorner: Bool, height: CGFloat) throws {
        let sign = Color.blue.frame(width: 28, height: 28).witlyHeaderCloseArea(isInCorner: isInCorner)
        let image = try #require(render(sign))
        #expect(image.size == CGSize(width: 44, height: height))
        // The sign stays where it was.
        #expect(try color(image, x: 40, y: isInCorner ? 2 : 20) == .blue)
        #expect(try color(image, x: 5, y: 20) == .nothing)
        
        let button = CGRect(x: 0, y: 0, width: 44, height: height)
        #expect(WitlyHeaderCloseShape().path(in: button).boundingRect == CGRect(x: 0, y: 0, width: 44, height: 44))
    }
    
    /// `WitlyFieldUITests` taps there.
    @Test("While a message is edited its text starts below the area of the x", arguments: [UserInterfaceSizeClass.regular, .compact])
    func textBelowCloseArea(height: UserInterfaceSizeClass) async throws {
        let composer = ComposerToolbarViewModel.mock()
        let phone = Phone()
        phone.height = height
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 800, height: 400)
        let controller = UIHostingController(rootView: TurningField(phone: phone, viewModel: viewModel, context: composer.context, size: .large))
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        func top(of field: UIView) -> CGFloat {
            field.convert(field.bounds, to: controller.view).minY
        }
        
        try await waitUntil { textView(in: controller.view).map { $0.frame.width > 300 } ?? false }
        let field = try #require(textView(in: controller.view))
        // Without a header the text starts 11 below the top of the field, and with it at least 44.
        let topWithout = top(of: field)
        composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("testID"), type: .default)))
        try await waitUntil { top(of: field) >= topWithout + 32.5 }
    }
    
    /// On an iPhone on its side the keyboard leaves less room than a reply needs.
    @Test("A quoted message keeps its height, however little room there is", arguments: [400, 60] as [CGFloat])
    func replyKeepsItsHeight(room: CGFloat) async throws {
        let composer = ComposerToolbarViewModel.mock()
        let phone = Phone()
        phone.height = .compact
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 800, height: room)
        let field = TurningField(phone: phone, viewModel: viewModel, context: composer.context, size: .large)
            .environmentObject(TimelineViewModel.mock.context)
        let controller = UIHostingController(rootView: field)
        controller.safeAreaRegions = []
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        
        try await waitUntil { textView(in: controller.view).map { $0.frame.width > 300 } ?? false }
        let text = try #require(textView(in: controller.view))
        func top() -> CGFloat {
            text.convert(text.bounds, to: controller.view).minY
        }
        let topWithout = top()
        let reply = TimelineItemReplyDetails.loaded(sender: .init(id: "@priya:example.com", displayName: "Priya"),
                                                    eventID: "testID",
                                                    eventContent: .message(.text(.init(body: "ok but who's telling him"))))
        composer.process(timelineAction: .setMode(mode: .reply(eventID: "testID", replyDetails: reply, isThread: false)))
        // The name and one line of the message, with the space around them. Squeezed it was 33.
        try await waitUntil { top() >= topWithout + 45 }
    }
    
    @Test("After several empty lines the cursor is in the field, as a whole")
    func emptyLastLines() async throws {
        let composer = ComposerToolbarViewModel.mock()
        let phone = Phone()
        phone.height = .compact
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 800, height: 400)
        let controller = UIHostingController(rootView: TurningField(phone: phone, viewModel: viewModel, context: composer.context))
        window.rootViewController = controller
        // The key window, or another test's window can take the focus from the field.
        let keyWindow = window.windowScene?.keyWindow
        window.makeKeyAndVisible()
        defer {
            window.endEditing(true)
            window.isHidden = true
            keyWindow?.makeKey()
        }
        try await waitUntil { textView(in: controller.view).map { $0.frame.width > 300 } ?? false }
        let field = try #require(textView(in: controller.view))
        try #require(field.becomeFirstResponder())
        
        for text in ["one", "\n", "two", "\n", "three", "\n", "\n", "\n"] {
            field.insertText(text)
        }
        // iOS scrolls first, and the field lines its text up a moment later. So the place counts once it has stayed for 20 looks, 0.2 seconds.
        var place = field.contentOffset.y
        var looks = 0
        try await waitUntil {
            let cursor = field.caretRect(for: field.endOfDocument)
            let isWhole = field.contentOffset.y > 0 && cursor.minY >= field.bounds.minY && cursor.maxY <= field.bounds.maxY + 1
            looks = isWhole && field.contentOffset.y == place ? looks + 1 : 0
            place = field.contentOffset.y
            return looks >= 20
        }
        #expect(field.text == "one\ntwo\nthree\n\n\n")
        
        // As iOS leaves it after a new line, which it may not do here by itself.
        let whole = field.contentOffset.y
        field.contentOffset.y = whole - 8
        field.delegate?.textViewDidChange?(field)
        try await waitUntil { abs(field.contentOffset.y - whole) < 1 }
    }
    
    @Test("The field has the full width, and the button is under it at the left")
    func fieldAboveButtons() throws {
        let image = try #require(render(WitlyFieldAboveButtons {
            Color.blue.frame(width: 50, height: 50)
            Color.red.frame(height: 90)
        }
        .frame(width: 400)))
        #expect(image.size == CGSize(width: 400, height: 148))
        #expect(try color(image, x: 5, y: 45) == .red)
        #expect(try color(image, x: 395, y: 45) == .red)
        #expect(try color(image, x: 25, y: 123) == .blue)
        #expect(try color(image, x: 200, y: 123) == .nothing)
    }
    
    @Test("A round button is between 44 and 52 in the row", arguments: DynamicTypeSize.allCases.filter(\.isAccessibilitySize), [true, false])
    func largestButton(size: DynamicTypeSize, isSmall: Bool) throws {
        let image = try #require(render(button(isSmall: isSmall).witlyRoundButton(isSmall: isSmall), size: size))
        #expect(image.size.width >= 44)
        #expect(image.size.width <= 52)
        #expect(image.size.height == 52)
        #expect(render(button(isSmall: isSmall).witlyRoundButton(isSmall: isSmall), size: size, height: .compact)?.size == image.size)
    }
    
    @Test("Below AX1 a round button is as large as Element's", arguments: DynamicTypeSize.allCases.filter { !$0.isAccessibilitySize })
    func buttonBelow(size: DynamicTypeSize) throws {
        let elements = try #require(render(button(isSmall: true), size: size))
        #expect(render(button(isSmall: true).witlyRoundButton(isSmall: true), size: size)?.size == elements.size)
        #expect(render(button(isSmall: true).witlyButtonRowStart(), size: size)?.size == elements.size)
    }
    
    @Test("The mascot is after the first button, and isn't there while Witly is off")
    func mascot() throws {
        let alone = try #require(render(button(isSmall: true).witlyRoundButton(isSmall: true), size: .accessibility1))
        let first = try #require(render(button(isSmall: true).witlyButtonRowStart(), size: .accessibility1))
        #expect(abs(first.size.width - alone.size.width - 12 - WitlyFieldMascotButton.sizeInRow) <= 1)
        
        // In the field, on an iPhone on its side.
        #expect(render(button(isSmall: true).witlyButtonRowStart(), size: .accessibility1, height: .compact)?.size.width == alone.size.width)
        
        viewModel.assistant.knows.loader.chatsOff.changed(viewModel.roomID, isOff: true)
        #expect(!viewModel.hasFieldMascot)
        #expect(render(button(isSmall: true).witlyButtonRowStart(), size: .accessibility1)?.size.width == alone.size.width)
    }
    
    // MARK: - Helpers
    
    @Observable
    final class Phone {
        var height = UserInterfaceSizeClass.regular
    }
    
    private struct TurningField: View {
        let phone: Phone
        let viewModel: WitlyRoomSuggestionsViewModel
        let context: ComposerToolbarViewModel.Context
        var size = DynamicTypeSize.accessibility1
        
        var body: some View {
            ComposerToolbar(context: context)
                // From the top, also when it is higher than the window. Without the 0 it is centred then.
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                .environment(\.witlyMessageField, viewModel)
                .environment(\.dynamicTypeSize, size)
                .environment(\.verticalSizeClass, phone.height)
        }
    }
    
    private func textView(in view: UIView) -> UITextView? {
        view as? UITextView ?? view.subviews.lazy.compactMap { textView(in: $0) }.first
    }
    
    private enum Seen {
        case red, blue, nothing
    }
    
    /// As large as Element's: plus is a small one.
    private func button(isSmall: Bool) -> some View {
        Color.blue.scaledFrame(size: Compound.supportsGlass ? 44 : isSmall ? 30 : 36, relativeTo: .compound.headingLG)
    }
    
    private func environment(_ size: DynamicTypeSize, height: UserInterfaceSizeClass = .regular) -> EnvironmentValues {
        var values = EnvironmentValues()
        values.verticalSizeClass = height
        values.dynamicTypeSize = size
        values.witlyMessageField = viewModel
        return values
    }
    
    private func render(_ view: some View, size: DynamicTypeSize = .large, height: UserInterfaceSizeClass = .regular) -> UIImage? {
        ImageRenderer(content: view
            .environment(\.witlyMessageField, viewModel)
            .environment(\.verticalSizeClass, height)
            .environment(\.dynamicTypeSize, size)).uiImage
    }
    
    private func color(_ image: UIImage, x: Int, y: Int) throws -> Seen {
        let picture = try #require(image.cgImage?.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(picture, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard pixel[3] > 200 else { return .nothing }
        return pixel[0] > pixel[2] ? .red : .blue
    }
}
