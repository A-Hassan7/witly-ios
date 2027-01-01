//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Where a conversation with Ask Witly takes place. Each place has its own conversation.
nonisolated enum WitlyAskScope: Hashable, Sendable {
    case inbox
    case room(id: String)
    
    var roomID: String? {
        switch self {
        case .inbox: nil
        case .room(let id): id
        }
    }
}

/// A message an answer is based on.
nonisolated struct WitlyAskSource: Equatable, Sendable, Codable, Identifiable {
    /// The number the answer's text refers to it with: `[1]`.
    let number: Int
    let roomID: String
    let eventID: String
    
    var id: Int {
        number
    }
    
    enum CodingKeys: String, CodingKey {
        case number
        case roomID = "room_id"
        case eventID = "event_id"
    }
}

/// An image or video that the user asked for in words. Nothing has been made yet.
nonisolated struct WitlyCreationRequest: Equatable, Sendable, Decodable {
    let kind: WitlyCreationKind
    let prompt: String
    var aspectRatio: String?
    var seconds: Int?
    /// It is about the last thing made in this conversation, so its photo is filled in.
    var fromLast = false
    
    enum CodingKeys: String, CodingKey {
        case kind, prompt, seconds
        case aspectRatio = "aspect_ratio"
        case fromLast = "from_last"
    }
}

nonisolated extension WitlyCreationRequest {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(WitlyCreationKind.self, forKey: .kind)
        guard WitlyCreationKind.askable.contains(kind) else {
            throw DecodingError.dataCorruptedError(forKey: .kind, in: container, debugDescription: "The tool can't make this kind")
        }
        prompt = try container.decode(String.self, forKey: .prompt)
        aspectRatio = try container.decodeIfPresent(String.self, forKey: .aspectRatio)
        seconds = try container.decodeIfPresent(Int.self, forKey: .seconds)
        fromLast = try container.decodeIfPresent(Bool.self, forKey: .fromLast) ?? false
    }
}

/// The quiet line under an answer that has no messages or websites to show.
nonisolated enum WitlyAskOrigin: Equatable, Sendable {
    case fromHelp
    case notFromChats
    
    var text: String {
        switch self {
        case .fromHelp: UntranslatedL10n.screenWitlyAskFromHelp
        case .notFromChats: UntranslatedL10n.screenWitlyAskNotFromChats
        }
    }
}

/// One of the texts of Witly's help, with the question that it answers.
nonisolated struct WitlyAskHelpSection: Equatable, Sendable {
    let title: String
    let text: String
}

nonisolated struct WitlyAskAnswer: Equatable, Sendable, Decodable {
    let text: String
    var sources: [WitlyAskSource] = []
    /// False when the answer isn't in the user's chats, or they couldn't be read.
    var found = true
    var create: WitlyCreationRequest?
    var webSources: [WitlyAskWebSource] = []
    var images: [WitlyAskImage] = []
    /// What was searched for on the web.
    var searches: [String] = []
    /// The answer would have been better with the user's general area.
    var wantsArea = false
    /// Only a greeting, small talk, a message for the user to send or that the help has no answer. Only the server decides that:
    /// without its mark, as from an older one, there may be something to check.
    var hasNothingToCheck = false
    /// The text is from Witly's help, word for word.
    var isFromHelp = false
    /// The title of each section of the help in the text, as the server has them. An older one sends none.
    var helpTitles: [String] = []
    /// The question's, from the reply to `POST /ask`. Not part of the answer itself.
    var requestID: String?
    
    enum CodingKeys: String, CodingKey {
        case text, sources, found, create, images, searches, help
        case webSources = "web_sources"
        case wantsArea = "wants_area"
        case hasNothingToCheck = "nothing_to_check"
    }
    
    var isFromWeb: Bool {
        !webSources.isEmpty || !images.isEmpty
    }
    
    /// General knowledge and advice have no message to point to, so say the user's chats aren't behind it.
    /// Not when something was looked for in them and not found (`found` is false): the text says that itself.
    /// The help says with the server's mark that it has no answer, so nothing of it is shown.
    var note: WitlyAskOrigin? {
        guard !isFromHelp else { return hasNothingToCheck ? nil : .fromHelp }
        guard sources.isEmpty, !isFromWeb, found, create == nil, !hasNothingToCheck else { return nil }
        return .notFromChats
    }
    
    /// The line on the new page. It has one under an answer that used the web too, and tells whether messages are behind that as well.
    var outsideNote: String? {
        if let note {
            note.text
        } else if isFromWeb {
            sources.isEmpty ? UntranslatedL10n.screenWitlyAskNotFromChats : UntranslatedL10n.screenWitlyAskNotAllFromChats
        } else {
            nil
        }
    }
    
    /// Whether the text has numbers that point to its sources.
    var hasSourceNumbers: Bool {
        text.matches(of: #/\[(\d+)\]/#).contains { match in
            sources.contains { $0.number == Int(match.1) }
        }
    }
    
    /// The sections of the help with their titles. Empty for any other answer, and when the text doesn't fit the titles: then it is
    /// shown as it is.
    ///
    /// The text of a single section comes without its title, and that of several with theirs, each between empty lines.
    var helpSections: [WitlyAskHelpSection] {
        guard isFromHelp, let first = helpTitles.first, !helpTitles.contains("") else { return [] }
        guard helpTitles.count > 1 else { return [.init(title: first, text: text)] }
        guard text.hasPrefix("\(first)\n\n") else { return [] }
        
        var sections: [WitlyAskHelpSection] = []
        var title = first
        var rest = text.dropFirst(first.count + 2)
        for next in helpTitles.dropFirst() {
            guard let range = rest.range(of: "\n\n\(next)\n\n") else { return [] }
            sections.append(.init(title: title, text: String(rest[..<range.lowerBound])))
            title = next
            rest = rest[range.upperBound...]
        }
        return sections + [.init(title: title, text: String(rest))]
    }
    
    /// The text without its source numbers and with the titles of the help, as it is copied and read out.
    var textWithoutNumbers: String {
        let sections = helpSections
        let words = sections.isEmpty ? text : sections.map { "\($0.title)\n\n\($0.text)" }.joined(separator: "\n\n")
        return words.replacing(#/ ?\[\d+\]/#, with: "")
    }
}

nonisolated extension WitlyAskAnswer {
    private nonisolated struct Help: Decodable {
        let titles: [String]
        
        enum CodingKeys: String, CodingKey {
            case titles
        }
        
        /// Whatever it holds, the answer is from the help.
        init(from decoder: Decoder) {
            titles = (try? decoder.container(keyedBy: CodingKeys.self).decodeIfPresent([String].self, forKey: .titles)) ?? []
        }
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decode(String.self, forKey: .text)
        sources = try container.decodeIfPresent([WitlyAskSource].self, forKey: .sources) ?? []
        found = try container.decodeIfPresent(Bool.self, forKey: .found) ?? true
        // A kind the tool can't make leaves the text, which still makes sense.
        create = try? container.decodeIfPresent(WitlyCreationRequest.self, forKey: .create)
        webSources = (try? container.decodeIfPresent(WitlyLossyArray<WitlyAskWebSource>.self, forKey: .webSources))?.elements ?? []
        images = (try? container.decodeIfPresent(WitlyLossyArray<WitlyAskImage>.self, forKey: .images))?.elements ?? []
        searches = (try? container.decodeIfPresent(WitlyLossyArray<String>.self, forKey: .searches))?.elements ?? []
        wantsArea = (try? container.decodeIfPresent(Bool.self, forKey: .wantsArea)) ?? false
        hasNothingToCheck = (try? container.decodeIfPresent(Bool.self, forKey: .hasNothingToCheck)) ?? false
        // An object with more about it, of which only the titles are used.
        let help = try? container.decodeIfPresent(Help.self, forKey: .help)
        isFromHelp = help != nil
        helpTitles = help?.titles ?? []
    }
}

/// Which of the messages an answer is based on show below it.
nonisolated enum WitlyAskReferences: Equatable, Sendable {
    case hidden
    /// The one whose number was tapped in the text.
    case one(Int)
    case all
    
    func shows(_ number: Int) -> Bool {
        switch self {
        case .hidden: false
        case .one(let shown): shown == number
        case .all: true
        }
    }
    
    /// Shows only this one, or hides it again.
    mutating func toggle(_ number: Int) {
        self = self == .one(number) ? .hidden : .one(number)
    }
}

nonisolated enum WitlyAskStep: String, Sendable, Decodable {
    case searching
    case reading
    case searchingWeb = "searching_web"
}

nonisolated enum WitlyAskEvent: Equatable, Sendable {
    /// The same question is sent once more, so it can still arrive for a while from here on.
    case sentAgain(at: Date)
    /// The server has the question, so it can be charged from here on.
    case taken(WitlyAskRequest)
    case step(WitlyAskStep)
    case answer(WitlyAskAnswer)
    /// The question is finished, and the stream is gone. If it was answered, the answer is in its saved conversation. Otherwise
    /// `orElse` is what went wrong.
    case saved(orElse: WitlyAskError)
    /// The server doesn't know the question: it never arrived, or it was so long ago that only its conversation is left.
    case unknown
    
    /// Returns nil for an event this app doesn't know. Throws for an answer it can't read and for `error`.
    init?(_ event: WitlyAIRawStreamEvent) throws {
        switch event.name {
        case "step":
            guard let step = try? JSONDecoder().decode(StepPayload.self, from: event.data) else { return nil }
            self = .step(step.kind)
        case "answer":
            self = try .answer(JSONDecoder().decode(WitlyAskAnswer.self, from: event.data))
        case "error":
            // The question was accepted, and then turned down for what is a 402 or 503 when asking.
            throw WitlyAskError(code: (try? JSONDecoder().decode(ErrorPayload.self, from: event.data))?.code)
        default:
            return nil
        }
    }
    
    private struct StepPayload: Decodable {
        let kind: WitlyAskStep
    }
    
    private struct ErrorPayload: Decodable {
        let code: String
    }
}

nonisolated enum WitlyAskError: Error, Equatable {
    case failed
    case busy
    case outOfCredits
    /// The same, and today's free questions about Witly are used up too.
    case helpLimit(WitlyHelpLimit)
    /// Ask Witly isn't switched on for this account.
    case unavailable
    /// There is no connection, so the question never left the phone.
    case offline
    /// The conversation takes no more questions, see `WitlyAskSavedConversation`. Nothing was charged, and asking there again is
    /// always refused.
    case ended
    /// The server couldn't be asked for long enough, so it isn't known whether the question was taken or answered. It is still kept
    /// (`WitlyKeptQuestions`), and trying again asks about the same question.
    case undecided
    
    /// The server's code for a question that it took and then didn't answer.
    init(code: String?) {
        self = switch code {
        case "credit_exceeded": .outOfCredits
        case "not_ready": .unavailable
        case AGChatAPIError.conversationEnded: .ended
        default: .failed
        }
    }
}

/// Which question it is, chosen by the app. The server saves the answer with the conversation, and never answers or charges the same
/// question twice, however often it is sent.
nonisolated struct WitlyAskIDs: Equatable, Sendable {
    let conversationID: String
    /// A new one for every question, also for one that is asked again. Only one that never got to the server keeps its own.
    var questionID = UUID().uuidString.lowercased()
}

/// One earlier message of the conversation, as the backend wants it.
nonisolated struct WitlyAskTurn: Equatable, Sendable {
    nonisolated struct Creation: Equatable, Sendable {
        let kind: WitlyCreationKind
        let prompt: String
        let made: Bool
    }
    
    enum Role: String {
        case user
        case witly
    }
    
    let role: Role
    var text: String?
    var creation: Creation?
    
    var jsonObject: [String: Any] {
        var object: [String: Any] = ["role": role.rawValue]
        if let text {
            object["text"] = String(text.prefix(4000))
        }
        if let creation {
            object["create"] = ["kind": creation.kind.rawValue, "prompt": creation.prompt, "made": creation.made] as [String: Any]
        }
        return object
    }
}

/// The message behind a source, read from the user's own chats on this device.
struct WitlyAskSourcePreview: Equatable {
    /// "Sam", or "Priya in Lisbon trip" for a group.
    let name: String
    let avatar: RoomAvatar
    var platform = WitlyPlatformIdentity.unknown
    let date: Date
    let text: String
    /// Only who wrote it, for a page that is about one chat.
    var sender: String?
}
