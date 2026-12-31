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
        #expect(WitlyBubble.farSide(isOutgoing: true) == nil)
        #expect(WitlyBubble.dateColor == nil)
        #expect(AttributedString("Hello").witlyStyled(for: nil) == AttributedString("Hello"))
    }
    
    @Test("A chat has its new look only when the idea card is on as well")
    func onlyWithTheIdeaCard() {
        #expect(WitlyRedesign.chatAccent(.coral, showsIdeaCard: true) == .coral)
        #expect(WitlyRedesign.chatAccent(.coral, showsIdeaCard: false) == nil)
        #expect(WitlyRedesign.chatAccent(nil, showsIdeaCard: true) == nil)
    }
    
    @Test("The title of a thread says nothing about the history in the new look, and today's does as before",
          arguments: [RoomHistorySharingState.hidden, .shared, .worldReadable])
    func historyInTheTitle(state: RoomHistorySharingState) {
        #expect(RoomHeaderView.historySharingIcon(state, isNewLook: true) == nil)
        #expect((RoomHeaderView.historySharingIcon(state, isNewLook: false) != nil) == (state != .hidden))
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
    
    @Test("With the 12 at the edge, 72 stay free on the other side")
    func farSide() {
        #expect(WitlyBubble.farSide(isOutgoing: false, showsLook: true) == 60)
        // Element's `Spacer` takes 8.
        #expect(WitlyBubble.farSide(isOutgoing: true, showsLook: true) == 52)
    }
    
    // MARK: - Text
    
    @Test("The same text in the same bubble counts as equal, so it isn't made again", arguments: [true, false])
    func sameText(isOutgoing: Bool) {
        let text = AttributedString("Hello")
        let first = text.witlyStyled(for: .init(accent: .coral, isOutgoing: isOutgoing))
        #expect(first == text.witlyStyled(for: .init(accent: .coral, isOutgoing: isOutgoing)))
    }
    
    @Test("A quote in the user's own bubble can be read", arguments: WitlyAccent.allCases)
    func quote(accent: WitlyAccent) throws {
        let quote = try #require(WitlyBubble(accent: accent, isOutgoing: true).quoteColor)
        for style in [UIUserInterfaceStyle.light, .dark] {
            #expect(contrast(quote, on: UIColor(accent.bubble), style: style) >= 4.5)
        }
        #expect(WitlyBubble(accent: accent, isOutgoing: false).quoteColor == nil)
    }
    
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
    
    // MARK: - The time
    
    @Test("The time, a removed message and the second line of a notice can be read in every bubble", arguments: WitlyAccent.allCases)
    func quietText(accent: WitlyAccent) {
        for style in [UIUserInterfaceStyle.light, .dark] {
            #expect(contrast(UIColor(WitlyBubble(accent: accent, isOutgoing: true).time), on: UIColor(accent.bubble), style: style) >= 4.5)
            #expect(contrast(UIColor(WitlyBubble(accent: accent, isOutgoing: false).time), on: UIColor(WitlyTokens.input), style: style) >= 4.5)
        }
    }
    
    @Test("With the largest text the time stays on one line, so it never lies on the text")
    func timeOnOneLine() {
        #expect(size(of: time, in: 200).height <= size(of: time, in: 2000).height)
        #expect(size(of: time, in: 200).width <= 200)
    }
    
    @Test("A time that is wider than the bubble gets a line of its own below the text")
    func timeBelowText() {
        let text = size(of: FormattedBodyText(text: "booked it"), in: 250)
        let withTime = size(of: FormattedBodyText(text: "booked it", trailingReservedSize: CGSize(width: 400, height: 50)), in: 250)
        #expect(withTime.height >= text.height + 50)
    }
    
    @Test("A mention takes the room that its new name needs")
    func mentionChanges() throws {
        let data = PillTextAttachmentData(type: .user(userID: "@alice:example.com"), font: .preferredFont(forTextStyle: .body))
        let attachment = try #require(PillTextAttachment(attachmentData: data))
        // Without the pill itself, so that the width is only what the test says.
        attachment.allowsTextAttachmentView = false
        attachment.bounds = CGRect(x: 0, y: 0, width: 200, height: 20)
        let textView = textView(with: attachment)
        #expect(usedWidth(of: textView) >= 200)
        
        attachment.bounds.size.width = 50
        textView.invalidateTextAttachmentsDisplay()
        #expect(usedWidth(of: textView) < 100)
    }
    
    @Test("Anything else in a text, such as a custom emoji, is measured only once")
    func emojiIsNotMeasuredAgain() {
        let attachment = Attachment()
        let textView = textView(with: attachment)
        #expect(usedWidth(of: textView) >= 200)
        let count = attachment.measureCount
        
        textView.invalidateTextAttachmentsDisplay()
        #expect(usedWidth(of: textView) >= 200)
        #expect(attachment.measureCount == count)
    }
    
    // MARK: - Files and voice messages
    
    @Test("The time below a message is at the right, and only as wide as the two need")
    func timeBelow() {
        let layout = WitlyTimeBelowLayout()
        let below = layout {
            Color.red.frame(width: 100, height: 20)
            Color.blue.frame(width: 60, height: 10)
        }
        #expect(size(of: below, in: 250) == CGSize(width: 100, height: 34))
    }
    
    /// The room inside a bubble on a small iPhone.
    @Test("With the largest text a file and a voice message stay inside the bubble")
    func largestText() {
        for content in [AnyView(file("Friday set list with everybody's favourites.pdf")), AnyView(voiceMessage)] {
            let content = content.environment(\.witlyBubble, own)
            let large = size(of: content.dynamicTypeSize(.accessibility5), in: 250)
            #expect(large.width <= 250)
            #expect(large.height > size(of: content.dynamicTypeSize(.large), in: 250).height)
        }
    }
    
    @Test("Things go below each other only at the accessibility text sizes, and only in the new look")
    func stacking() {
        var environment = EnvironmentValues()
        environment.dynamicTypeSize = .accessibility1
        #expect(!environment.witlyStacksInBubble)
        environment.witlyBubble = own
        #expect(environment.witlyStacksInBubble)
        environment.dynamicTypeSize = .xxxLarge
        #expect(!environment.witlyStacksInBubble)
    }
    
    // MARK: - Not sent
    
    @Test("A message that wasn't sent says so in place of its time")
    func notSent() {
        #expect(message(.sendingFailed(.unknown(reason: nil))).properties.deliveryStatus.witlyNotSent(showsLook: true) == "Not sent")
        #expect(message(.sendingFailed(.unknown(reason: nil))).properties.deliveryStatus.witlyNotSent(showsLook: false) == nil)
        #expect(message(.sending).properties.deliveryStatus.witlyNotSent(showsLook: true) == nil)
        #expect(message(nil).properties.deliveryStatus.witlyNotSent(showsLook: true) == nil)
    }
    
    @Test("The words wait with the sign after a retry that failed at once")
    func notSentAfterRetry() {
        let item = message(.sendingFailed(.unknown(reason: nil)))
        #expect(item.localizedSendInfo(for: .sending) == item.timestamp.formattedTime())
        #expect(item.localizedSendInfo == item.localizedSendInfo(for: item.properties.deliveryStatus))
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
    
    private final nonisolated class Attachment: NSTextAttachment {
        private(set) var measureCount = 0
        
        override func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: CGRect,
                                       glyphPosition position: CGPoint, characterIndex charIndex: Int) -> CGRect {
            measureCount += 1
            return CGRect(x: 0, y: 0, width: 200, height: 20)
        }
    }
    
    private func textView(with attachment: NSTextAttachment) -> MessageTextView {
        let textView = MessageTextView(usingTextLayoutManager: false)
        textView.frame = CGRect(x: 0, y: 0, width: 400, height: 100)
        textView.attributedText = NSAttributedString(attachment: attachment)
        return textView
    }
    
    private func usedWidth(of textView: MessageTextView) -> CGFloat {
        textView.layoutManager.ensureLayout(for: textView.textContainer)
        return textView.layoutManager.usedRect(for: textView.textContainer).width
    }
    
    private var time: some View {
        WitlySendInfo(text: "(edited) 6:44 PM", icon: nil, iconLabel: nil, isWarning: false, isFailed: false, bubble: own)
            .dynamicTypeSize(.accessibility5)
    }
    
    private func file(_ name: String) -> some View {
        MediaFileRoomTimelineContent(filename: name, fileSize: 88000, caption: nil, formattedCaption: nil)
    }
    
    private var voiceMessage: some View {
        VoiceMessageRoomPlaybackView(playerState: .init(id: .timelineItemIdentifier(.randomEvent), title: "", duration: 599, waveform: .mockWaveform),
                                     onPlayPause: { }, onSeek: { _ in }, onScrubbing: { _ in }, onPlaybackSpeedChange: { })
            .fixedSize(horizontal: false, vertical: true)
    }
    
    /// Inside a bubble's limit, without its insets.
    private func width(of content: some View, in available: CGFloat) -> CGFloat {
        size(of: content.witlyWidthLimit(WitlyBubble.maxWidth), in: available).width
    }
    
    private func size(of content: some View, in available: CGFloat) -> CGSize {
        UIHostingController(rootView: content).sizeThatFits(in: CGSize(width: available, height: 500))
    }
    
    /// In light and in dark.
    private func resolved(_ color: Color) -> [UIColor] {
        [.light, .dark].map { UIColor(color).resolvedColor(with: .init(userInterfaceStyle: $0)) }
    }
    
    private func contrast(_ color: UIColor, on background: UIColor, style: UIUserInterfaceStyle) -> CGFloat {
        let traits = UITraitCollection(userInterfaceStyle: style)
        let below = components(background.resolvedColor(with: traits))
        let above = components(color.resolvedColor(with: traits))
        let mixed = zip(above, below).map { $0 * above[3] + $1 * (1 - above[3]) }
        let lights = [luminance(mixed), luminance(below)].sorted()
        return (lights[1] + 0.05) / (lights[0] + 0.05)
    }
    
    /// Red, green, blue and alpha.
    private func components(_ color: UIColor) -> [CGFloat] {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }
    
    private func luminance(_ color: [CGFloat]) -> CGFloat {
        let linear = color.map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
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
