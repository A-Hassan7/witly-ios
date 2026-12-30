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
    
    @Test("The field shows three lines at most")
    func threeLines() throws {
        let line = UIFont.preferredFont(forTextStyle: .body).lineHeight
        let height = try #require(environment(.accessibility3).witlyFieldTextHeight)
        #expect(height >= line * 3)
        #expect(height < line * 3 + 1)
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
    
    @Test("A round button is never larger than 52 in the row", arguments: DynamicTypeSize.allCases.filter(\.isAccessibilitySize))
    func largestButton(size: DynamicTypeSize) throws {
        let image = try #require(render(button.witlyRoundButton(), size: size))
        #expect(image.size.width >= 44)
        #expect(image.size.width <= 52)
    }
    
    @Test("Below AX1 a round button is as large as Element's", arguments: DynamicTypeSize.allCases.filter { !$0.isAccessibilitySize })
    func buttonBelow(size: DynamicTypeSize) throws {
        let elements = try #require(render(button, size: size))
        #expect(render(button.witlyRoundButton(), size: size)?.size == elements.size)
        #expect(render(button.witlyButtonRowStart(), size: size)?.size == elements.size)
    }
    
    @Test("The mascot is after the first button, and isn't there while Witly is off")
    func mascot() throws {
        let alone = try #require(render(button.witlyRoundButton(), size: .accessibility1))
        let first = try #require(render(button.witlyButtonRowStart(), size: .accessibility1))
        #expect(abs(first.size.width - alone.size.width - 12 - WitlyFieldMascotButton.sizeInRow) <= 1)
        
        viewModel.assistant.knows.loader.chatsOff.changed(viewModel.roomID, isOff: true)
        #expect(!viewModel.hasFieldMascot)
        #expect(render(button.witlyButtonRowStart(), size: .accessibility1)?.size.width == alone.size.width)
    }
    
    // MARK: - Helpers
    
    private enum Seen {
        case red, blue, nothing
    }
    
    /// As large as the largest of Element's.
    private var button: some View {
        Color.blue.scaledFrame(size: Compound.supportsGlass ? 44 : 36, relativeTo: .compound.headingLG)
    }
    
    private func environment(_ size: DynamicTypeSize) -> EnvironmentValues {
        var values = EnvironmentValues()
        values.dynamicTypeSize = size
        values.witlyMessageField = viewModel
        return values
    }
    
    private func render(_ view: some View, size: DynamicTypeSize = .large) -> UIImage? {
        ImageRenderer(content: view
            .environment(\.witlyMessageField, viewModel)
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
