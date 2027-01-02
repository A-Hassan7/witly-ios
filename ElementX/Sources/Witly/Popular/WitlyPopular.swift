//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

extension WitlyRedesign {
    /// The page for popular memes and GIFs. Reached from the Make sheet and the mascot.
    static let showsPopular = isOn("WITLY_POPULAR")
}

/// Popular memes and GIFs for the signed-in user: whether there are any, their pictures, sending and reporting. Never logs a search
/// word or an address.
@Observable
final class WitlyPopular {
    /// Everything that needs it is hidden until our server has said that it is on.
    private(set) var isAvailable = false
    
    @ObservationIgnored private let client: WitlyKlipyProtocol?
    @ObservationIgnored private let files: WitlyCreationFiles
    
    /// - Parameters:
    ///   - client: nil while the part is switched off. Then nothing is asked.
    ///   - files: where a picture is put on its way into a chat.
    init(client: WitlyKlipyProtocol? = nil, files: WitlyCreationFiles = .shared) {
        self.client = client
        self.files = files
    }
    
    /// Asks our server, once per start unless that failed. Doesn't ask KLIPY.
    func refresh() async {
        guard let client, let isOn = try? await client.isOn(), isAvailable != isOn else { return }
        isAvailable = isOn
    }
    
    /// - Parameter words: empty for what is popular now.
    func page(_ number: Int, of words: String, in kind: WitlyKlipyKind) async throws -> WitlyKlipyPage {
        try await ask { client in
            try await words.isEmpty ? client.trending(kind, page: number) : client.search(words, in: kind, page: number)
        }
    }
    
    func data(of file: WitlyKlipyItem.File) async throws -> Data {
        try await ask { try await $0.data(of: file) }
    }
    
    /// KLIPY wants one of its reasons, and the page has no choice of them.
    func report(_ item: WitlyKlipyItem) async throws {
        try await ask { try await $0.report(item, reason: .offensive) }
    }
    
    /// Closes the page, opens the chat and sends it there. KLIPY hears of it once its message is really sent. Returns once it is in the chat,
    /// or the page is gone.
    /// - Parameters:
    ///   - words: the search that found it. Empty if it was among the popular ones.
    ///   - eventID: the message of that chat that it replies to.
    ///   - check: is asked once the picture is downloaded. Nothing is sent if it throws.
    ///   - onSent: is called once it is in the chat.
    func send(_ item: WitlyKlipyItem, foundWith words: String, to roomID: String, replyingTo eventID: String? = nil,
              check: @MainActor () throws -> Void = { }, through actions: PassthroughSubject<WitlyAssistantAction, Never>, onSent: @escaping () -> Void = { }) async throws {
        guard let (file, format) = item.fileToSend else { throw WitlyKlipyError.failed }
        let round = files.round
        let picture = try await data(of: file)
        let copy = try files.keep(Self.write(picture, as: "\(item.kind == .gif ? "GIF" : "Meme").\(format.rawValue)", in: files.popular), from: round)
        // The user may have closed the page meanwhile.
        try Task.checkCancellation()
        try check()
        WitlySentFiles.whenInItsChat(copy, onSent)
        WitlySentFiles.whenReallySent(copy, to: roomID) { [client] in
            Task { try? await client?.shared(item, foundWith: words.isEmpty ? nil : words) }
        }
        await WitlySendAtOnce.send(copy, to: roomID, replyingTo: eventID, through: actions)
    }
    
    // MARK: - Private
    
    private func ask<Answer: Sendable>(_ question: (WitlyKlipyProtocol) async throws -> Answer) async throws -> Answer {
        guard let client else { throw WitlyKlipyError.unavailable }
        do {
            return try await question(client)
        } catch WitlyKlipyError.unavailable {
            isAvailable = false
            throw WitlyKlipyError.unavailable
        }
    }
    
    /// A chat takes a file. It is still read while it is being sent, so an older one goes with the next one.
    private static func write(_ picture: Data, as name: String, in folder: URL) throws -> URL {
        let manager = FileManager.default
        for old in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? [] {
            let date = try? old.resourceValues(forKeys: [.creationDateKey]).creationDate
            if (date ?? .distantPast).timeIntervalSinceNow < -3600 {
                try? manager.removeItem(at: old)
            }
        }
        let own = folder.appending(component: UUID().uuidString)
        try manager.createDirectory(at: own, withIntermediateDirectories: true)
        let file = own.appending(component: name)
        try picture.write(to: file, options: .completeFileProtection)
        return file
    }
}
