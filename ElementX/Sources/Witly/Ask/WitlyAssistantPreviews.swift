//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

// Made-up data for previews. Never put anything from a real chat here.

extension UIImage {
    static func witlyPreview(_ color: UIColor, size: CGSize = .init(width: 300, height: 400)) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }
}

extension WitlyCreationPhoto {
    static func preview(_ color: UIColor) -> WitlyCreationPhoto {
        let image = UIImage.witlyPreview(color)
        return .init(image: image, data: image.jpegData(compressionQuality: 0.8) ?? Data())
    }
}

nonisolated extension WitlyAskAnswer {
    static let preview = WitlyAskAnswer(text: "Sam lands on Friday at 18:40 [1] and is getting a taxi, so nobody needs to pick them up [2].",
                                        sources: [.init(number: 1, roomID: "!sam:example.com", eventID: "$1"),
                                                  .init(number: 2, roomID: "!trip:example.com", eventID: "$2")])
    
    static let webPreview = WitlyAskAnswer(text: "The Copper Kettle and Nonna's both take bookings for Friday, and both are a short walk from the station.",
                                           webSources: [.init(number: 1, title: "The Copper Kettle, book a table",
                                                              url: URL(string: "https://example.com/kettle")!, site: "example.com"),
                                                        .init(number: 2, title: "Nonna's opening hours",
                                                              url: URL(string: "https://example.org/nonnas")!, site: "example.org"),
                                                        .init(number: 3, title: "Ten places to eat near the station, from noodles to Sunday roasts",
                                                              url: URL(string: "https://example.net/eating")!, site: "example.net")],
                                           searches: ["restaurants near the station", "Nonna's opening hours"])
    
    static let picturesPreview = WitlyAskAnswer(text: "Here are a few mustard sofas like the one you described.",
                                                webSources: [.init(number: 1, title: "Mustard sofas", url: URL(string: "https://example.com/sofas")!,
                                                                   site: "example.com")],
                                                images: (1...5).map { .init(title: "Mustard sofa \($0)", url: URL(string: "https://example.com/sofa\($0)")!,
                                                                            thumbnailURL: URL(string: "https://example.com/sofa\($0).jpg")!,
                                                                            site: "example.com") },
                                                searches: ["mustard velvet sofa"])
}

nonisolated struct WitlyPreviewAskService: WitlyAskServiceProtocol {
    var events: [WitlyAskEvent] = []
    var error: WitlyAskError?
    
    func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            events.forEach { continuation.yield($0) }
            continuation.finish(throwing: error)
        }
    }
}

/// Keeps what is saved in memory.
final class WitlyPreviewAskHistoryService {
    struct Saved {
        let conversation: WitlyAskPastConversation
        var entries: [WitlyAskSavedEntry]
    }
    
    /// The latest first.
    private(set) var saved: [Saved]
    var isBroken: Bool
    /// Those that take no more questions.
    var endedIDs: Set<String> = []
    private var deletedIDs: Set<String> = []
    
    init(saved: [Saved] = [], isBroken: Bool = false) {
        self.saved = saved
        self.isBroken = isBroken
    }
    
    func conversations(roomID: String?, before: String?) async throws -> WitlyAskHistoryPage {
        try check()
        return .init(conversations: saved.map(\.conversation).filter { roomID == nil || $0.roomID == roomID })
    }
    
    func conversation(id: String) async throws -> WitlyAskSavedConversation {
        try check()
        guard let found = saved.first(where: { $0.conversation.id == id }) else { throw AGChatAPIError(status: 404, detail: "") }
        return .init(entries: found.entries, isEnded: endedIDs.contains(id))
    }
    
    @discardableResult
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws -> Bool {
        try check()
        guard !deletedIDs.contains(id) else { throw AGChatAPIError(status: 410, detail: "") }
        saved.removeAll { $0.conversation.id == id }
        saved.insert(.init(conversation: .init(id: id, title: entries.first?.text ?? "", roomID: roomID, updatedAt: .now), entries: entries), at: 0)
        return endedIDs.contains(id)
    }
    
    func delete(id: String) async throws {
        try check()
        saved.removeAll { $0.conversation.id == id }
        deletedIDs.insert(id)
    }
    
    func deleteAll() async throws {
        try check()
        deletedIDs.formUnion(saved.map(\.conversation.id))
        saved = []
    }
    
    private func check() throws {
        if isBroken {
            throw WitlyAskError.failed
        }
    }
}

/// Apart from the class, which would leave the main actor otherwise.
extension WitlyPreviewAskHistoryService: WitlyAskHistoryServiceProtocol { }

extension [WitlyPreviewAskHistoryService.Saved] {
    static var samples: Self {
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        return [
            .init(conversation: .init(id: "1", title: "When does Sam land?", updatedAt: date),
                  entries: WitlyAskConversation.savedEntries(from: [.init(content: .question("When does Sam land?", photo: nil)),
                                                                    .init(content: .answer(.preview))])),
            .init(conversation: .init(id: "2", title: "What have we agreed on for the trip, and who is bringing what?", roomID: "!sam:example.com",
                                      updatedAt: date.addingTimeInterval(-26 * 60 * 60)),
                  entries: [.init(type: "question", text: "What have we agreed on for the trip, and who is bringing what?")])
        ]
    }
}

nonisolated struct WitlyPreviewCreationService: WitlyCreationServiceProtocol {
    static let samples = [
        WitlyCreation(id: "making", kind: .video, status: .running, prompt: "They laugh and wave at the camera", createdAt: .now),
        WitlyCreation(id: "refused", kind: .image, status: .refused, reason: "deceptive", prompt: "Us on the front page", createdAt: .now),
        WitlyCreation(id: "refused by the model", kind: .video, status: .refused, reason: "model_refused",
                      refusal: .init(maker: "Kling", said: "The input or output was flagged as sensitive.",
                                     why: "Jumping out of a window may look like someone getting hurt.",
                                     tryInstead: "A superhero takes off from a rooftop and flies over the city"),
                      prompt: "A superhero jumps out of the window", createdAt: .now),
        WitlyCreation(id: "done", kind: .image, status: .done,
                      prompt: "The two of us as astronauts on the moon, with the Earth in the sky behind us and a small dog in a space suit of its own",
                      credits: 1000, createdAt: Date(timeIntervalSince1970: 1_790_000_000), finishedAt: Date(timeIntervalSince1970: 1_790_000_040),
                      result: .init(fileID: "done", mediaType: "image/jpeg", width: 300, height: 400, expiresAt: .now.addingTimeInterval(5 * 24 * 60 * 60)))
    ]
    
    var creations = Self.samples
    var makeKinds: [WitlyMakeKind]?
    
    func creations() async throws -> WitlyCreationList {
        .init(creations: creations, makeKinds: makeKinds)
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        guard let creation = creations.first(where: { $0.id == id }) else { throw WitlyCreationProblem.expired }
        return creation
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        .init(photoID: "photo", expiresAt: .now.addingTimeInterval(24 * 60 * 60))
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        .init(id: UUID().uuidString, kind: order.kind, status: .queued, prompt: order.prompt, createdAt: .now)
    }
    
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        .init(id: UUID().uuidString, kind: .image, status: .queued, ideaID: ideaID, createdAt: .now)
    }
    
    func cancel(id: String) async throws -> WitlyCreation {
        try await creation(id: id)
    }
    
    func delete(id: String) async throws { }
    
    func file(id: String) async throws -> Data {
        await UIImage.witlyPreview(.systemIndigo).jpegData(compressionQuality: 0.8) ?? Data()
    }
}

struct WitlyPreviewThumbnailLoader: WitlyAskThumbnailLoaderProtocol {
    func thumbnail(at url: URL) async -> UIImage? {
        let colors: [UIColor] = [.systemYellow, .systemOrange, .systemBrown, .systemTeal, .systemIndigo]
        return .witlyPreview(colors[abs(url.lastPathComponent.unicodeScalars.reduce(0) { $0 + Int($1.value) }) % colors.count])
    }
}

struct WitlyPreviewSourceLoader: WitlyAskSourceLoaderProtocol {
    func roomName(for roomID: String) -> String? {
        "Sam"
    }
    
    func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview? {
        switch source.number {
        case 1:
            .init(name: "Sam", avatar: .room(id: source.roomID, name: "Sam", avatarURL: nil), platform: .whatsapp,
                  date: Date(timeIntervalSince1970: 1_790_000_000), text: "Landing Friday 18:40, getting a taxi so don't worry about picking me up")
        case 2:
            .init(name: "Lisbon trip", avatar: .room(id: source.roomID, name: "Lisbon trip", avatarURL: nil), platform: .instagram,
                  date: Date(timeIntervalSince1970: 1_790_003_600), text: "Sam's getting a taxi, so we can all meet at the flat")
        default:
            nil
        }
    }
}

extension WitlyAssistant {
    static func preview(events: [WitlyAskEvent] = [], error: WitlyAskError? = nil,
                        history: WitlyPreviewAskHistoryService = .init()) -> WitlyAssistant {
        let assistant = WitlyAssistant(askService: WitlyPreviewAskService(events: events, error: error),
                                       creationService: WitlyPreviewCreationService(),
                                       historyService: history,
                                       loadCredits: { throw CancellationError() },
                                       sources: WitlyPreviewSourceLoader(),
                                       thumbnails: WitlyPreviewThumbnailLoader())
        Task { await assistant.refresh() }
        return assistant
    }
}
