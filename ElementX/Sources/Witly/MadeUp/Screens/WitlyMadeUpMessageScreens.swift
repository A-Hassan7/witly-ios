//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import MatrixRustSDK
import MatrixRustSDKMocks
import SwiftUI

/// A chat with the menu of its last message open. `WITLY_MESSAGE=<case>` says which message. It takes `WITLY_MESSAGE_MENU=1`, and
/// `WITLY_MAKE=1` for "Make something" from words. Without them it shows today's menu.
class WitlyMadeUpMessageScreen: WitlyMadeUpScreen {
    enum Case: String {
        /// Somebody else's words.
        case theirs
        /// The same, with the user's own reaction.
        case reacted
        /// The user's own on WhatsApp, for 12 more minutes.
        case own
        /// On Instagram, which also counts edits.
        case instagram
        /// The same, edited once.
        case edited
        /// The same, edited five times.
        case editedOut
        /// On WhatsApp, too old to edit.
        case late
        /// On WhatsApp, too old to delete for everyone.
        case old
        case slack
        case photo
        case ownPhoto
        /// On Instagram, and on WhatsApp when it is too late for a caption.
        case ownPhotoInstagram
        case ownPhotoLate
        /// "Try again" sends it.
        case failed
        /// For the card over the chat, with `WITLY_HELD_MESSAGE=1`: a voice message, one at the top with long ones below it, one that
        /// is longer than the screen, and somebody's words with the rows behind "More".
        case voice
        case top
        case long
        case more
        /// Somebody's words in a group, where the name stands above them.
        case group
        /// Somebody's words with a link, and with code.
        case link
        case code
        /// Witly is off in the chat.
        case off
        /// "Seen by", in a group.
        case seen
        /// The Make sheet from words, and from a photo.
        case make
        case makePhoto
        
        var chat: WitlyMadeUp.Chat {
            switch self {
            case .instagram, .edited, .editedOut, .ownPhotoInstagram: WitlyMadeUp.chats[2]
            case .slack: WitlyMadeUp.chats[5]
            case .seen, .group: WitlyMadeUp.chats[1]
            default: WitlyMadeUp.chats[0]
            }
        }
        
        var isOwn: Bool {
            switch self {
            case .theirs, .reacted, .photo, .off, .make, .makePhoto, .voice, .top, .long, .more, .group, .link, .code: false
            default: true
            }
        }
        
        var isPhoto: Bool {
            [.photo, .ownPhoto, .ownPhotoInstagram, .ownPhotoLate, .makePhoto].contains(self)
        }
        
        /// How long ago it was sent. After 200 seconds 12 minutes are left to edit.
        var age: TimeInterval {
            switch self {
            case .late, .ownPhotoLate: 20 * 60
            case .old: 48 * 60 * 60
            default: 200
            }
        }
        
        var editCount: Int {
            switch self {
            case .edited: 1
            case .editedOut: 5
            default: 0
            }
        }
    }
    
    var shown: Case {
        ProcessInfo.witlySetting("WITLY_MESSAGE").flatMap(Case.init) ?? .theirs
    }
    
    override class var name: String {
        "message"
    }
    
    /// "GIFs & memes" is only in the card over the chat and in the menu that stands in for it.
    override var answers: [String: WitlyMadeUpAnswer] {
        WitlyRedesign.showsHeldMessage ? super.answers.merging(WitlyMadeUp.popularAnswers) { $1 } : super.answers
    }
    
    override var view: AnyView {
        WitlyMakeSomething.isAvailable = true
        return AnyView(WitlyMadeUpMessageView(shown: shown))
    }
}

// Names that `scripts/cloud-pictures.py` of AGChat can take, as it sets no `WITLY_MESSAGE`.

final class WitlyMadeUpMessageGroupScreen: WitlyMadeUpMessageScreen {
    override static var name: String {
        "message-group"
    }
    
    override var shown: Case {
        .group
    }
}

final class WitlyMadeUpMessagePhotoScreen: WitlyMadeUpMessageScreen {
    override static var name: String {
        "message-photo"
    }
    
    override var shown: Case {
        .photo
    }
}

final class WitlyMadeUpMessageLongScreen: WitlyMadeUpMessageScreen {
    override static var name: String {
        "message-long"
    }
    
    override var shown: Case {
        .long
    }
}

final class WitlyMadeUpMessageMoreScreen: WitlyMadeUpMessageScreen {
    override static var name: String {
        "message-more"
    }
    
    override var shown: Case {
        .more
    }
}

final class WitlyMadeUpMessageOwnScreen: WitlyMadeUpMessageScreen {
    override static var name: String {
        "message-own"
    }
    
    override var shown: Case {
        .own
    }
}

/// The chats to forward a message to. With `WITLY_MESSAGE=chosen` two are chosen, and with `sending` it goes to them and never ends.
final class WitlyMadeUpForwardScreen: WitlyMadeUpScreen {
    override class var name: String {
        "message-forward"
    }
    
    override var view: AnyView {
        WitlyMadeUpForwardView().witlyMadeUpSheetIfAsked()
    }
}

private struct WitlyMadeUpForwardView: View {
    @State private var viewModel = Self.makeViewModel()
    
    var body: some View {
        ElementNavigationStack {
            WitlyForwardScreen(context: viewModel.context)
        }
    }
    
    /// The fourth is with somebody of whom only the number is known, an invented one.
    private static let chats: [WitlyMadeUp.Chat] = {
        let number = "+44 7700 900142"
        let withNumber = WitlyMadeUp.Chat(id: "!number:example.com", name: number, platform: .whatsapp, people: [.init(name: number)], messages: [])
        var chats = WitlyMadeUp.chats
        chats.insert(withNumber, at: 3)
        return chats
    }()
    
    private static func makeViewModel() -> MessageForwardingScreenViewModel {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.recentlyVisitedRoomIDsReturnValue = .success([])
        let payload = MessageForwardingPayload(ids: [.randomEvent], roomID: WitlyMadeUp.chats[0].id,
                                               contents: [RoomMessageEventContentWithoutRelationSDKMock()])
        let viewModel = MessageForwardingScreenViewModel(forwardingPayload: payload,
                                                         userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                         roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(chats.map(\.summary)))),
                                                         userIndicatorController: UserIndicatorControllerMock())
        let setting = ProcessInfo.witlySetting("WITLY_MESSAGE")
        if setting == "chosen" || setting == "sending" {
            WitlyMadeUp.chats[1...2].forEach { viewModel.context.send(viewAction: .selectRoom(roomID: $0.id)) }
        }
        if setting == "sending" {
            clientProxy.roomForIdentifierClosure = { _ in
                try? await Task.sleep(for: .seconds(3600))
                return nil
            }
            viewModel.context.send(viewAction: .send)
        }
        return viewModel
    }
}

private struct WitlyMadeUpMessageView: View {
    @State private var chat: HeldChat
    
    init(shown: WitlyMadeUpMessageScreen.Case) {
        _chat = State(initialValue: HeldChat(shown: shown))
    }
    
    var body: some View {
        ElementNavigationStack {
            VStack(spacing: 0) {
                TimelineView(timelineContext: chat.timeline.context)
                WitlySuggestionsBarContainer(viewModel: chat.suggestions)
            }
            .navigationTitle(chat.shown.chat.name)
            .navigationBarTitleDisplayMode(.inline)
        }
        .environment(\.witlyOpensMore, chat.shown == .more)
        .environment(\.witlyHeldMessageChat, chat.suggestions)
        .task { await chat.open() }
    }
}

/// A chat whose last message is the one that is held, with what makes something from it.
private final class HeldChat {
    let shown: WitlyMadeUpMessageScreen.Case
    let timeline: TimelineViewModel
    let suggestions: WitlyRoomSuggestionsViewModel
    private let held: EventBasedTimelineItemProtocol
    private let composer = ComposerToolbarViewModel.mock()
    private var cancellables = Set<AnyCancellable>()
    
    init(shown: WitlyMadeUpMessageScreen.Case) {
        self.shown = shown
        let chat = shown.chat
        let held = Self.heldItem(shown)
        self.held = held
        let roomProxy = chat.roomProxy
        let clientProxy = WitlyMadeUp.clientProxy
        let summary = chat.summary
        if let room = summary.room as? RoomSDKMock {
            room.loadOrFetchEventWithRelationsEventIdRelationFilterReturnValue = .init(event: Self.event(), relatedEvents: (0..<shown.editCount).map { _ in Self.event() })
        }
        clientProxy.roomSummaryForIdentifierClosure = { $0 == chat.id ? summary : nil }
        let userSession = UserSessionMock(.init(clientProxy: clientProxy, userSettings: .mock()))
        let timelineController = TimelineControllerMock(.init(roomProxy: roomProxy, timelineItems: Self.items(around: held, in: chat, shown: shown),
                                                              paginationState: .init(backward: .endReached, forward: .endReached)))
        timelineController.toggleReactionToClosure = { [weak timelineController] key, id in
            guard let timelineController else { return }
            Self.toggle(key, on: id, in: timelineController)
        }
        if shown == .failed {
            timelineController.pendingSendTargetForReturnValue = .event
            timelineController.retrySendTargetClosure = { [weak timelineController] _, _ in
                guard let timelineController else { return }
                Self.sendLast(in: timelineController)
            }
        }
        // The mock's own is an icon, too small to make something from, where the app was built without the files of its pictures.
        let photo = Self.photo
        let mediaProvider = userSession.mediaProvider as? MediaProviderMock
        mediaProvider?.imageFromSourceSizeClosure = { source, _ in source?.url == .mockMXCImage ? photo : nil }
        mediaProvider?.loadImageDataFromSourceClosure = { _ in photo.pngData().map { .success($0) } ?? .failure(.failedRetrievingImage) }
        timeline = TimelineViewModel(roomProxy: roomProxy,
                                     timelineController: timelineController,
                                     userSession: userSession,
                                     mediaPlayerProvider: MediaPlayerProviderMock(),
                                     userIndicatorController: UserIndicatorControllerMock(),
                                     appMediator: AppMediatorMock(.init()),
                                     analyticsService: AnalyticsServiceMock(.init()),
                                     emojiProvider: EmojiProvider(userSettings: .mock()),
                                     linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                     timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        let assistant = WitlyMadeUp.assistant(clientProxy: clientProxy)
        suggestions = WitlyRoomSuggestionsViewModel(roomID: chat.id,
                                                    timelineController: timelineController,
                                                    apiClient: AGChatAPIClient(session: WitlySession()),
                                                    styleControlsStore: assistant.styleControls,
                                                    assistant: assistant,
                                                    mediaProvider: userSession.mediaProvider)
        if WitlyRedesign.showsHeldMessage {
            suggestions.ideaCard = .init(composer: composer.context)
        }
        if shown == .off {
            assistant.knows.loader.chatsOff.changed(chat.id, isOff: true)
        }
        
        // As `RoomScreenCoordinator` does.
        timeline.actions
            .sink { [weak self] action in
                if case .makeSomething(let item) = action {
                    self?.suggestions.makeSomething(from: item)
                }
            }
            .store(in: &cancellables)
    }
    
    func open() async {
        await suggestions.assistant.popular.refresh()
        // The menu comes up over the chat, not with it.
        try? await Task.sleep(for: .milliseconds(600))
        switch shown {
        case .seen: timeline.context.send(viewAction: .displayReadReceipts(itemID: held.id))
        case .make, .makePhoto: suggestions.makeSomething(from: held)
        default: timeline.context.send(viewAction: .displayTimelineItemMenu(itemID: held.id))
        }
    }
    
    /// The evening sun over two hills.
    private static let photo: UIImage = {
        let size = CGSize(width: 1200, height: 900)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let colors = [UIColor.systemIndigo.cgColor, UIColor.systemOrange.cgColor] as CFArray
            if let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                context.cgContext.drawLinearGradient(sky, start: .zero, end: .init(x: 0, y: size.height), options: [])
            }
            UIColor.systemYellow.setFill()
            UIBezierPath(ovalIn: .init(x: 700, y: 330, width: 220, height: 220)).fill()
            UIColor(red: 0.16, green: 0.3, blue: 0.26, alpha: 1).setFill()
            UIBezierPath(ovalIn: .init(x: -300, y: 560, width: 1100, height: 900)).fill()
            UIColor(red: 0.1, green: 0.2, blue: 0.2, alpha: 1).setFill()
            UIBezierPath(ovalIn: .init(x: 450, y: 640, width: 1200, height: 900)).fill()
        }
    }()
    
    /// The user's own reaction, which stays in the chat until it is taken away.
    private static func toggle(_ key: String, on id: TimelineItemIdentifier.EventOrTransactionID, in timelineController: TimelineControllerMock) {
        let index = timelineController.timelineItems.firstIndex {
            if case .event(_, let itemID) = $0.id {
                itemID == id
            } else {
                false
            }
        }
        guard let index else { return }
        switch timelineController.timelineItems[index] {
        case var item as TextRoomTimelineItem:
            toggle(key, in: &item.properties)
            timelineController.timelineItems[index] = item
        case var item as ImageRoomTimelineItem:
            toggle(key, in: &item.properties)
            timelineController.timelineItems[index] = item
        default:
            return
        }
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: timelineController.timelineItems, isSwitchingTimelines: false))
    }
    
    /// The held message, which is the last, isn't marked as failed any more.
    private static func sendLast(in timelineController: TimelineControllerMock) {
        guard var item = timelineController.timelineItems.last as? TextRoomTimelineItem else { return }
        item.properties.deliveryStatus = .sent
        timelineController.timelineItems[timelineController.timelineItems.count - 1] = item
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: timelineController.timelineItems, isSwitchingTimelines: false))
    }
    
    private static func toggle(_ key: String, in properties: inout RoomTimelineItemProperties) {
        if let index = properties.reactions.firstIndex(where: { $0.key == key }) {
            properties.reactions.remove(at: index)
        } else {
            properties.reactions.append(.init(accountOwnerID: WitlyMadeUp.me.id, key: key, senders: [.init(id: WitlyMadeUp.me.id, timestamp: .now)]))
        }
    }
    
    private static func items(around held: EventBasedTimelineItemProtocol, in chat: WitlyMadeUp.Chat, shown: WitlyMadeUpMessageScreen.Case) -> [RoomTimelineItemProtocol] {
        guard shown == .top else { return Array(chat.timelineItems.dropLast()) + [held as RoomTimelineItemProtocol] }
        let below = TextRoomTimelineItem(id: .event(uniqueID: .init("below"), eventOrTransactionID: .eventID("$below")), timestamp: .now, isOutgoing: true,
                                         isEditable: false, canBeRepliedTo: true, sender: .init(id: WitlyMadeUp.me.id, displayName: WitlyMadeUp.me.name),
                                         content: .init(body: Array(repeating: "and then he sang it again", count: 20).joined(separator: "\n")))
        return [held, below]
    }
    
    private static func heldItem(_ shown: WitlyMadeUpMessageScreen.Case) -> EventBasedTimelineItemProtocol {
        let id = TimelineItemIdentifier.event(uniqueID: .init("held"), eventOrTransactionID: shown == .failed ? .transactionID("held") : .eventID("$held"))
        let sentAt = Date.now.addingTimeInterval(-shown.age)
        let person = shown.isOwn ? WitlyMadeUp.me : shown == .group ? WitlyMadeUp.tess : WitlyMadeUp.priya
        let sender = TimelineItemSender(id: person.id, displayName: person.name)
        var properties = RoomTimelineItemProperties(isEdited: shown.editCount > 0)
        if shown == .failed {
            properties.deliveryStatus = .sendingFailed(.unknown(reason: nil))
        }
        if shown == .reacted {
            toggle(WitlyMessageMenu.reactions[0], in: &properties)
        }
        if shown == .seen {
            properties.orderedReadReceipts = [(WitlyMadeUp.priya.id, "18:44"), (WitlyMadeUp.kofi.id, "18:45"), (WitlyMadeUp.leila.id, "18:50"),
                                              ("@whatsapp_447700900142:example.com", "18:51"), ("@whatsapp_lid-8812:example.com", "18:52")]
                .map { ReadReceipt(userID: $0.0, formattedTimestamp: $0.1) }
        }
        if shown.isPhoto {
            guard let source = try? MediaSourceProxy(url: .mockMXCImage, mimeType: "image/jpeg") else { fatalError("Not the address of a picture") }
            return ImageRoomTimelineItem(id: id, timestamp: sentAt, isOutgoing: shown.isOwn, isEditable: shown.isOwn, canBeRepliedTo: true, sender: sender,
                                         content: .init(filename: "karaoke.jpg", caption: shown == .makePhoto ? "The stage is ready" : nil,
                                                        source: source, imageInfo: .mockImage(withThumbnail: false)),
                                         properties: properties)
        }
        if shown == .voice {
            return VoiceMessageRoomTimelineItem(id: id, timestamp: sentAt, isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: sender,
                                                content: .init(filename: "voice.ogg", duration: 12, waveform: EstimatedWaveform.mockWaveform,
                                                               source: nil, fileSize: nil, contentType: nil), properties: properties)
        }
        let words = switch shown {
        case .long: Array(repeating: "ok so the whole karaoke story, from the start", count: 60).joined(separator: "\n")
        case .group: "whoever took my oat milk, i know"
        case _ where shown.isOwn: "too late, i already told him"
        default: "ok but who's telling him 😭"
        }
        let html: String? = switch shown {
        case .link: #"<a href="https://example.com/karaoke">example.com/karaoke</a>"#
        case .code: "<pre><code>sing(louder: true)</code></pre>"
        default: nil
        }
        let formatted = html.flatMap { AttributedStringBuilder(cacheKey: "WitlyMadeUp", mentionBuilder: MentionBuilder(), permalinkBuilder: .mock).fromHTML($0) }
        return TextRoomTimelineItem(id: id, timestamp: sentAt, isOutgoing: shown.isOwn, isEditable: shown.isOwn, canBeRepliedTo: shown != .failed, sender: sender,
                                    content: .init(body: formatted.map { String($0.characters) } ?? words, formattedBody: formatted), properties: properties)
    }
    
    private static func event() -> TimelineEventSDKMock {
        let event = TimelineEventSDKMock()
        event.senderIdReturnValue = WitlyMadeUp.me.id
        return event
    }
}
#endif
