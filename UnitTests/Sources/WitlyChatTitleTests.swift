//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

struct WitlyChatTitleTests {
    private let longName = "Priya Chandrasekhar from the choir"
    
    @Test("The words are 14 from the picture, and 10 in a chat without an app")
    func spaceBesideThePicture() {
        let name = "Priya Chandrasekhar"
        let words = UIHostingController(rootView: Text(name).font(WitlyTokens.Fonts.bodyStrong).dynamicTypeSize(.large))
            .sizeThatFits(in: .init(width: 2000, height: 2000)).width
        // In iOS's capsule, which is 2 larger, the picture has 2 more on its left.
        let left: CGFloat = if #available(iOS 26.0, *) { 2 } else { 0 }
        #expect(abs(width(of: name, platform: .whatsapp) - (left + 36 + 14 + words)) < 1)
        #expect(abs(width(of: name, platform: .unknown) - (left + 36 + 10 + words)) < 1)
    }
    
    @Test("The smaller picture leaves the title as high as it was, with the logo and without")
    func heightStays() {
        #expect(height(of: "Priya", in: 1000) == 40, "\(parts)")
        #expect(height(of: "Priya", in: 1000, platform: .unknown) == 40, "\(parts)")
    }
    
    @Test("A name of two lines is as high as its words, and the picture adds nothing")
    func heightOfTwoLines() {
        guard WitlyChatTitle.hasRoomForTwoLines else { return }
        let words = VStack(alignment: .leading, spacing: 0) {
            Text(longName).font(WitlyTokens.Fonts.bodyStrong.leading(.tight)).lineLimit(2)
            Text("WhatsApp").font(WitlyTokens.Fonts.note.leading(.tight))
        }
        .fixedSize(horizontal: false, vertical: true)
        .dynamicTypeSize(.large)
        #expect(abs(height(of: longName, in: 240) - height(of: words, in: 240 - 2 - 36 - 14)) < 1)
    }
    
    @Test("The logo is 16, level with the picture's lower edge and 4 beyond its right one, with a gap of 2 that shows what is behind",
          arguments: [WitlyPlatformIdentity.whatsapp, .instagram, .slack])
    func logoOnThePicture(platform: WitlyPlatformIdentity) throws {
        // The logo's middle is at 32, 28. Every point is 1 away from an edge.
        let isDrawn = try drawing(of: platform)
        #expect(isDrawn(10, 10))
        // On its left: the picture, the gap and the logo.
        #expect(isDrawn(21, 28))
        #expect(!isDrawn(23, 28))
        #expect(isDrawn(25, 28))
        // Above it.
        #expect(isDrawn(32, 17))
        #expect(!isDrawn(32, 19))
        #expect(isDrawn(32, 21))
        // Its right and lower edges, without a ring.
        #expect(isDrawn(39, 28))
        #expect(!isDrawn(41, 28))
        #expect(isDrawn(32, 35))
        #expect(!isDrawn(32, 37))
    }
    
    @Test("Nothing is cut out of the picture of a chat without an app")
    func pictureWithoutALogo() throws {
        let isDrawn = try drawing(of: .unknown)
        #expect(isDrawn(23, 28))
        #expect(isDrawn(32, 19))
        #expect(isDrawn(35, 35))
        #expect(!isDrawn(38, 28))
    }
    
    @Test("A long name gets a second line where the bar has room for one")
    func longNameTakesTwoLines() {
        let oneLine = height(of: longName, in: 1000)
        let narrow = height(of: longName, in: 240)
        if WitlyChatTitle.hasRoomForTwoLines {
            #expect(narrow > oneLine)
        } else {
            #expect(narrow == oneLine)
        }
    }
    
    @Test("On an iPhone on its side the bar is low, so a long name stays on one line")
    func longNameInALowBar() {
        #expect(height(of: longName, in: 240, isLow: true) == height(of: longName, in: 1000, isLow: true))
    }
    
    @Test("The title is never wider than the bar allows")
    func fits() {
        let size = host(longName, platform: .whatsapp).sizeThatFits(in: .init(width: 200, height: CGFloat.greatestFiniteMagnitude))
        #expect(size.width <= 200)
    }
    
    @Test("The name grows with the text, but only up to 19")
    func largeText() {
        let usual = width(of: longName, platform: .whatsapp)
        let large = width(of: longName, platform: .whatsapp, textSize: .xLarge)
        #expect(large > usual)
        #expect(width(of: longName, platform: .whatsapp, textSize: .accessibility5) == large)
        #expect(width(of: longName, platform: .whatsapp, textSize: .xSmall) == usual)
    }
    
    // MARK: - Helpers
    
    /// Whether something is drawn at a point, counted from the upper left corner of a square picture with the app's logo.
    private func drawing(of platform: WitlyPlatformIdentity) throws -> (CGFloat, CGFloat) -> Bool {
        let margin: CGFloat = 8
        let side = WitlyTitlePicture.size + 2 * margin
        let scale: CGFloat = 4
        let renderer = ImageRenderer(content: Color.red
            .frame(width: WitlyTitlePicture.size, height: WitlyTitlePicture.size)
            .witlyTitleLogo(of: platform)
            .padding(margin))
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        let pixels = Int(side * scale)
        try #require(image.width == pixels && image.height == pixels)
        
        var alpha = [UInt8](repeating: 0, count: pixels * pixels)
        try alpha.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels,
                                                 space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue))
            context.draw(image, in: .init(x: 0, y: 0, width: pixels, height: pixels))
        }
        return { [alpha] x, y in
            alpha[Int((y + margin) * scale) * pixels + Int((x + margin) * scale)] > 127
        }
    }
    
    private func width(of name: String, platform: WitlyPlatformIdentity, textSize: DynamicTypeSize = .large) -> CGFloat {
        host(name, platform: platform, textSize: textSize).sizeThatFits(in: .init(width: 2000, height: CGFloat.greatestFiniteMagnitude)).width
    }
    
    private func height(of name: String, in width: CGFloat, isLow: Bool = false, platform: WitlyPlatformIdentity = .whatsapp) -> CGFloat {
        height(of: host(name, platform: platform, isLow: isLow).rootView, in: width)
    }
    
    private func height(of view: some View, in width: CGFloat) -> CGFloat {
        let host = UIHostingController(rootView: pinned(view))
        host.safeAreaRegions = []
        return host.sizeThatFits(in: .init(width: width, height: CGFloat.greatestFiniteMagnitude)).height
    }
    
    /// What the height of a line can depend on is set here, and not taken from the simulator or from what another test left behind: once in
    /// Xcode Cloud, on iOS 27.3, the title was 44 high.
    private func pinned(_ view: some View) -> some View {
        view
            .typesettingLanguage(.init(languageCode: .english))
            .environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.layoutDirection, .leftToRight)
            .environment(\.legibilityWeight, .regular)
    }
    
    /// Which part has grown, should it happen again.
    private var parts: String {
        let picture = RoomAvatarImage(avatar: .room(id: "!a:b", name: "Priya", avatarURL: nil), avatarSize: .custom(36), mediaProvider: nil)
        let name = Text("Priya").font(WitlyTokens.Fonts.bodyStrong)
        let app = Text("WhatsApp").font(WitlyTokens.Fonts.note)
        return """
        picture \(height(of: picture.dynamicTypeSize(.large), in: 1000)), name \(height(of: name.dynamicTypeSize(.large), in: 1000)), \
        app \(height(of: app.dynamicTypeSize(.large), in: 1000)), 10 points \(height(of: Color.clear.frame(height: 10), in: 1000)); \
        iOS \(UIDevice.current.systemVersion), \(Locale.preferredLanguages), text size \(UIApplication.shared.preferredContentSizeCategory.rawValue)
        """
    }
    
    private func host(_ name: String, platform: WitlyPlatformIdentity, textSize: DynamicTypeSize = .large, isLow: Bool = false) -> UIHostingController<some View> {
        let assistant = WitlyAssistant.inert()
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: TimelineControllerMock(.init()),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: assistant.styleControls,
                                                      assistant: assistant)
        viewModel.platform = platform
        let title = WitlyChatTitle(viewModel: viewModel, name: name, avatar: .room(id: "!a:b", name: name, avatarURL: nil), details: .init(),
                                   mediaProvider: nil)
            .environment(\.verticalSizeClass, isLow ? .compact : .regular)
            .dynamicTypeSize(textSize)
        return UIHostingController(rootView: title)
    }
}
