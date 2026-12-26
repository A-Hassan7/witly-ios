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
}

nonisolated struct WitlyPreviewAskService: WitlyAskServiceProtocol {
    var events: [WitlyAskEvent] = []
    var error: WitlyAskError?
    
    func ask(_ question: String, roomID: String?, history: [WitlyAskTurn]) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            events.forEach { continuation.yield($0) }
            continuation.finish(throwing: error)
        }
    }
}

nonisolated struct WitlyPreviewCreationService: WitlyCreationServiceProtocol {
    static let samples = [
        WitlyCreation(id: "making", kind: .video, status: .running, prompt: "They laugh and wave at the camera", createdAt: .now),
        WitlyCreation(id: "refused", kind: .image, status: .refused, reason: "deceptive", prompt: "Us on the front page", createdAt: .now),
        WitlyCreation(id: "done", kind: .image, status: .done, prompt: "The two of us as astronauts on the moon", createdAt: .now,
                      result: .init(fileID: "done", mediaType: "image/jpeg", width: 300, height: 400, expiresAt: .now.addingTimeInterval(5 * 24 * 60 * 60)))
    ]
    
    var creations = Self.samples
    
    func creations() async throws -> WitlyCreationList {
        .init(creations: creations)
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
    
    func delete(id: String) async throws { }
    
    func file(id: String) async throws -> Data {
        await UIImage.witlyPreview(.systemIndigo).jpegData(compressionQuality: 0.8) ?? Data()
    }
}

struct WitlyPreviewSourceLoader: WitlyAskSourceLoaderProtocol {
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
    static func preview(events: [WitlyAskEvent] = [], error: WitlyAskError? = nil) -> WitlyAssistant {
        let assistant = WitlyAssistant(askService: WitlyPreviewAskService(events: events, error: error),
                                       creationService: WitlyPreviewCreationService(),
                                       loadCredits: { throw CancellationError() },
                                       sources: WitlyPreviewSourceLoader())
        Task { await assistant.refresh() }
        return assistant
    }
}
