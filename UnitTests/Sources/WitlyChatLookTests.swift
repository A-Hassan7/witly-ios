//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

struct WitlyChatLookTests {
    private let theirs = WitlyBubble(accent: .coral, isOutgoing: false)
    private let own = WitlyBubble(accent: .coral, isOutgoing: true)
    private let builder = AttributedStringBuilder(cacheKey: "WitlyChatLookTests", mentionBuilder: MentionBuilder(), permalinkBuilder: .mock)
    
    // MARK: - Bubbles
    
    @Test("Today's themes keep Element's bubbles")
    func otherThemes() {
        #expect(WitlyBubble(isOutgoing: true) == nil)
        #expect(WitlyBubble.spacing == nil)
        #expect(WitlyBubble.farSide == nil)
        #expect(WitlyBubble.dateColor == nil)
        #expect(AttributedString("Hello").witlyStyled(for: nil) == AttributedString("Hello"))
    }
    
    @Test("The small corner is at the bottom on the sender's side")
    func corners() {
        #expect(own.shape.cornerRadii == .init(topLeading: 19, bottomLeading: 19, bottomTrailing: 6, topTrailing: 19))
        #expect(theirs.shape.cornerRadii == .init(topLeading: 19, bottomLeading: 6, bottomTrailing: 19, topTrailing: 19))
    }
    
    @Test("A text gets more room, and anything with its own insets keeps them")
    func insets() {
        #expect(own.insets(.init(top: 8, leading: 8, bottom: 8, trailing: 8)) == EdgeInsets(top: 10, leading: 9, bottom: 10, trailing: 9))
        let poll = EdgeInsets(top: 12, leading: 12, bottom: 4, trailing: 12)
        #expect(own.insets(poll) == poll)
    }
    
    @Test("A bubble is never wider than 560, and only as wide as it needs to be")
    func width() {
        #expect(width(of: Color.red.frame(height: 20), in: 1000) == 560)
        #expect(width(of: Color.red.frame(height: 20), in: 300) == 300)
        #expect(width(of: Color.red.frame(width: 80, height: 20), in: 1000) == 80)
    }
    
    // MARK: - Text
    
    @Test("A link has the colour of the text in the user's own bubble, and the accent's in the others")
    func linkColour() {
        #expect(resolved(own.link) == resolved(own.text))
        #expect(resolved(theirs.link) == resolved(WitlyAccent.coral.text))
    }
    
    @Test("Only the link is underlined")
    func link() throws {
        let text = try #require(builder.fromHTML("Look at https://example.com/karaoke now"))
        let styled = NSAttributedString(text.witlyStyled(for: own))
        #expect(underlined(styled) == ["https://example.com/karaoke"])
        let color = try #require(styled.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)
        #expect(resolved(Color(uiColor: color)) == resolved(own.text))
    }
    
    @Test("A mention isn't underlined")
    func mention() throws {
        let text = try #require(builder.fromHTML(#"<a href="https://matrix.to/#/@alice:example.com">Alice</a> hello"#))
        #expect(text.runs.contains { $0.link != nil })
        #expect(underlined(NSAttributedString(text.witlyStyled(for: theirs))).isEmpty)
    }
    
    // MARK: - Not sent
    
    @Test("A message that wasn't sent says so in place of its time")
    func notSent() {
        #expect(message(.sendingFailed(.unknown(reason: nil))).witlyNotSent(showsLook: true) == "Not sent")
        #expect(message(.sendingFailed(.unknown(reason: nil))).witlyNotSent(showsLook: false) == nil)
        #expect(message(.sending).witlyNotSent(showsLook: true) == nil)
        #expect(message(nil).witlyNotSent(showsLook: true) == nil)
    }
    
    // MARK: - The top bar
    
    @Test("The top bar learns which app the chat is from")
    func platform() async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: TimelineControllerMock(.init()),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: assistant.styleControls,
                                                      assistant: assistant)
        #expect(viewModel.forChatTitle == nil)
        #expect(viewModel.platform == .unknown)
        
        let evidence = WitlyPlatformEvidence(id: "!a:b", creators: ["@slackbot:b"], serviceMembers: ["@slackbot:b"], isSpace: false)
        let signal = CurrentValueSubject<WitlyPlatformIndexSignal, Never>(.init(isRoomListLoaded: true, platforms: [:]))
        let index = WitlyPlatformIndex(listing: Listing(evidence: evidence), ownUserID: "@me:b", signal: signal.eraseToAnyPublisher(), debounce: .zero)
        viewModel.followPlatform(in: index)
        try await waitUntil { viewModel.platform == .slack }
        withExtendedLifetime(index) { }
    }
    
    // MARK: - Helpers
    
    private nonisolated struct Listing: WitlyPlatformRoomListing {
        let evidence: WitlyPlatformEvidence
        
        func rooms() -> [WitlyPlatformRoomSource] {
            [.init(id: evidence.id) { [evidence] in evidence }]
        }
    }
    
    /// Inside a bubble's limit, without its insets.
    private func width(of content: some View, in available: CGFloat) -> CGFloat {
        UIHostingController(rootView: content.witlyWidthLimit(WitlyBubble.maxWidth))
            .sizeThatFits(in: CGSize(width: available, height: 500)).width
    }
    
    /// In light and in dark.
    private func resolved(_ color: Color) -> [UIColor] {
        [.light, .dark].map { UIColor(color).resolvedColor(with: .init(userInterfaceStyle: $0)) }
    }
    
    private func underlined(_ text: NSAttributedString) -> [String] {
        var underlined: [String] = []
        text.enumerateAttribute(.underlineStyle, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            if value != nil {
                underlined.append(text.attributedSubstring(from: range).string)
            }
        }
        return underlined
    }
    
    private func message(_ status: TimelineItemDeliveryStatus?) -> TextRoomTimelineItem {
        TextRoomTimelineItem(id: .randomEvent, timestamp: .mock, isOutgoing: true, isEditable: true, canBeRepliedTo: true,
                             sender: .init(id: "@me:b"), content: .init(body: "Hello"), properties: .init(deliveryStatus: status))
    }
}
