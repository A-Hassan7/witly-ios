//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

struct WitlyChatTitleTests {
    private let longName = "Priya Chandrasekhar from the choir"
    
    @Test("The logo needs no width of its own, and a chat without an app keeps its name in the same place")
    func logoStandsOnThePicture() {
        #expect(width(of: "Priya Chandrasekhar", platform: .whatsapp) == width(of: "Priya Chandrasekhar", platform: .unknown))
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
    
    private func width(of name: String, platform: WitlyPlatformIdentity, textSize: DynamicTypeSize = .large) -> CGFloat {
        host(name, platform: platform, textSize: textSize).sizeThatFits(in: .init(width: 2000, height: CGFloat.greatestFiniteMagnitude)).width
    }
    
    private func height(of name: String, in width: CGFloat, isLow: Bool = false) -> CGFloat {
        host(name, platform: .whatsapp, isLow: isLow).sizeThatFits(in: .init(width: width, height: CGFloat.greatestFiniteMagnitude)).height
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
