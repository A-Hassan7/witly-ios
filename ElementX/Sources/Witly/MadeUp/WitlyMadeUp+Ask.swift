//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import CoreLocation
import Foundation

/// Invented questions and answers for Ask Witly, mostly those of the drawing.
extension WitlyMadeUp {
    static let question = "What did we say about Friday?"
    
    static let answer = WitlyAskAnswer(text: "Karaoke on Friday with Priya and Jonah. Priya is in. Nobody has booked a room or picked a time yet.",
                                       sources: [.init(number: 1, roomID: "!priya:example.com", eventID: "$priya-0")])
    
    /// From messages and from the web, with a number in the text.
    static let mixedAnswer = WitlyAskAnswer(text: "Priya wants karaoke on Friday [1], and Jonah has already picked his song [2]. The Lark has a room free from eight.",
                                            sources: [.init(number: 1, roomID: "!priya:example.com", eventID: "$priya-0"),
                                                      .init(number: 2, roomID: "!priya:example.com", eventID: "$priya-2")],
                                            webSources: [website(1, "The Lark · Friday nights", "https://example.com/lark"),
                                                         website(2, "Karaoke rooms by the hour", "https://example.org/karaoke"),
                                                         // With a word that is too long beside the arrow with very large text.
                                                         website(3, "Neighbourhood karaoke nights", "https://example.net/nights")],
                                            searches: ["karaoke room friday"])
    
    /// With a list.
    static let listAnswer = WitlyAskAnswer(text: """
    Priya and Jonah are both in for Friday. Three things are still open:
    
    - Nobody has booked a room yet [1].
    - There is no time.
    - Somebody has to have a quiet word with Jonah about his song [2].
    
    Priya asked who tells him, so she may be waiting for you.
    """, sources: mixedAnswer.sources)
    
    /// Fills the screen.
    static let longAnswer = WitlyAskAnswer(text: """
    Quite a lot, as it turns out.
    
    Priya wants karaoke on Friday. Jonah has told everyone that he is doing Bohemian Rhapsody, and not half of it: the whole thing. Nobody has told him how long that is.
    
    In the flat, the bins are out, which made you a hero for about a minute. Tess is missing her oat milk and says that she knows who took it. She hasn’t said who.
    
    Mum expects you for dinner. You told her that you would be home by eight, so Friday and dinner don’t get in each other’s way.
    
    On Sunday there is five-a-side. They are still short of players, and Jonah is asking around. If he sings on Friday the way he says he will, he may have no voice left for that.
    
    Nobody has booked a room for the karaoke yet, and nobody has picked a time. Priya asked who is telling Jonah, and there is no answer to that either.
    
    So there are two things to do: book a room, and have a quiet word with Jonah.
    """, sources: answer.sources)
    
    static let generalAnswer = WitlyAskAnswer(text: "About six minutes. It is one of the longer songs that people pick for karaoke.")
    static let greetingAnswer = WitlyAskAnswer(text: "Hi! What can I do for you?", hasNothingToCheck: true)
    static let messageAnswer = WitlyAskAnswer(text: "How about “I can’t do Friday, but I’d love to join next time”?", hasNothingToCheck: true)
    static let helpAnswer = WitlyAskAnswer(text: "In Witly, open Settings. Every app that you can add is in the list there.",
                                           isFromHelp: true, helpTitles: ["How do I add a chat app to Witly?"])
    /// Two sections. The server sends their titles in the text too.
    static let helpAnswerOfTwo = WitlyAskAnswer(text: """
    How do I add a chat app to Witly?
    
    1. In Witly, open Settings.
    2. Choose the app.
    
    Can I take a chat app out of Witly again, and what happens to its chats then?
    
    Yes. Its chats go from Witly and stay in the app.
    """, isFromHelp: true, helpTitles: ["How do I add a chat app to Witly?", "Can I take a chat app out of Witly again, and what happens to its chats then?"])
    static let areaAnswer = WitlyAskAnswer(text: "Which neighbourhood should I look in? You can also share your general area.", found: false, wantsArea: true)
    static let makeAnswer = WitlyAskAnswer(text: "You’ll see a preview here. You choose whether to send it.",
                                           create: .init(kind: .image, prompt: "Jonah in a cape at karaoke"))
    
    /// The free questions about Witly are used up until midnight UTC, as on the server.
    static var helpLimit: WitlyHelpLimit {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return .init(questions: 30, resetsAt: calendar.startOfDay(for: .now).addingTimeInterval(24 * 60 * 60))
    }
    
    static var pastQuestions: [WitlyPreviewAskHistoryService.Saved] {
        [("What did we say about Friday?", "!priya:example.com", 40), ("Who’s bringing the cake?", nil, 4 * 24 * 60),
         ("What was that café called?", "!flatnodrama:example.com", 400 * 24 * 60)].map { title, roomID, minutes in
            .init(conversation: .init(id: title, title: title, roomID: roomID, updatedAt: .now.addingTimeInterval(-60 * minutes)),
                  entries: [.init(type: "question", text: title), .init(type: "answer", text: answer.text, sources: answer.sources, found: true)])
        }
    }
    
    /// Everything behind Ask Witly, without a server. Every question gets the same `events`, and then stays without an end
    /// if `isEndless`.
    static func askAssistant(events: [WitlyAskEvent] = [], error: WitlyAskError? = nil, followUpError: WitlyAskError? = nil, isEndless: Bool = false,
                             past: [WitlyPreviewAskHistoryService.Saved] = [], credits: Int = 1_981_816) -> WitlyAssistant {
        WitlyAssistant(askService: MadeUpAskService(events: events, error: error, followUpError: followUpError, isEndless: isEndless),
                       creationService: WitlyPreviewCreationService(creations: []),
                       historyService: WitlyPreviewAskHistoryService(saved: past),
                       loadCredits: { .init(tokensRemaining: credits, tokensAllocated: 2_000_000,
                                            lastResetAt: try? Date("2026-12-01T00:00:00Z", strategy: .iso8601), resetPeriod: "month", helpAnswers: true) },
                       sources: MadeUpSourceLoader(),
                       area: WitlyAskArea(userID: me.id, locator: MadeUpLocator(), defaults: nil),
                       thumbnails: WitlyPreviewThumbnailLoader())
    }
    
    private static func website(_ number: Int, _ title: String, _ address: String) -> WitlyAskWebSource {
        guard let url = URL(string: address) else { fatalError("Not an address: \(address)") }
        return .init(number: number, title: title, url: url, site: url.host() ?? "")
    }
}

private nonisolated struct MadeUpAskService: WitlyAskServiceProtocol {
    let events: [WitlyAskEvent]
    let error: WitlyAskError?
    /// What every question after the first gets.
    let followUpError: WitlyAskError?
    let isEndless: Bool
    
    func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            if let followUpError, !history.isEmpty {
                continuation.finish(throwing: followUpError)
                return
            }
            events.forEach { continuation.yield($0) }
            if !isEndless {
                continuation.finish(throwing: error)
            }
        }
    }
}

/// Finds the messages in the invented chats.
private struct MadeUpSourceLoader: WitlyAskSourceLoaderProtocol {
    func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview? {
        guard let chat = WitlyMadeUp.chats.first(where: { $0.id == source.roomID }),
              let message = chat.messages.first(where: { $0.id == source.eventID }) else { return nil }
        return .init(name: chat.name, avatar: .room(id: chat.id, name: chat.name, avatarURL: nil), platform: chat.platform,
                     date: message.date, text: message.text)
    }
    
    func roomName(for roomID: String) -> String? {
        WitlyMadeUp.chats.first { $0.id == roomID }?.name
    }
}

/// Never asked yet, so the offer shows.
private final class MadeUpLocator: WitlyLocating {
    let access = WitlyLocationAccess.notAsked
    
    func requestAccess() async -> WitlyLocationAccess {
        .refused
    }
    
    func coordinate() async -> CLLocationCoordinate2D? {
        nil
    }
}
#endif
