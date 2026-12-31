//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
@preconcurrency import KeychainAccess

/// A question that the server took, whose answer isn't saved yet.
nonisolated struct WitlyKeptQuestion: Codable, Equatable, Sendable, CustomStringConvertible {
    let request: WitlyAskRequest
    let question: String
    /// The past conversation that it belongs to.
    let conversationID: String
    let roomID: String?
    
    /// Never what was asked or the key.
    var description: String {
        "WitlyKeptQuestion(redacted)"
    }
}

/// The questions whose answers are still to come, so that closing the app or losing the connection doesn't lose an answer that
/// was charged. The past conversations themselves are on the server, which can't be asked for an answer without its key.
///
/// It is one entry per account in the keychain of this iPhone only: encrypted, in no backup and not synced. A question
/// leaves it once its answer is saved, once there is none, and when the user makes Witly forget, deletes the conversation or
/// signs out.
final class WitlyKeptQuestions {
    nonisolated static var keychain: Keychain {
        Keychain(service: "\(InfoPlistReader.main.baseBundleIdentifier).witly.keptQuestions")
            .accessibility(.afterFirstUnlockThisDeviceOnly)
            .synchronizable(false)
    }
    
    /// Those in use, so that a sign-out reaches them.
    private static let open = NSHashTable<WitlyKeptQuestions>.weakObjects()
    
    private(set) var questions: [WitlyKeptQuestion]
    
    private let userID: String
    private let keychain: Keychain?
    /// Its account has signed out, so nothing is kept any more.
    private var isClosed = false
    /// Nothing may go on for that account then.
    var onClosed: () -> Void = { }
    
    /// - Parameter keychain: where they are kept, nil for only in memory.
    init(userID: String = "", keychain: Keychain? = nil, questions: [WitlyKeptQuestion] = []) {
        self.userID = userID
        self.keychain = keychain
        let saved = keychain.flatMap { try? $0.getData(userID) }.flatMap { try? JSONDecoder().decode([WitlyKeptQuestion].self, from: $0) } ?? []
        self.questions = questions + saved
        Self.open.add(self)
    }
    
    /// At a sign-out. An answer that is still on its way by then can't bring anything back.
    static func remove(userID: String, from keychain: Keychain) {
        for kept in open.allObjects where kept.userID == userID {
            kept.isClosed = true
            kept.questions = []
            kept.onClosed()
        }
        do {
            try keychain.remove(userID)
        } catch {
            WitlyLog.error("ask: couldn't remove the questions of an account that signed out")
        }
    }
    
    func question(in conversationID: String) -> WitlyKeptQuestion? {
        questions.first { $0.conversationID == conversationID }
    }
    
    /// A conversation waits for one answer at a time.
    func keep(_ question: WitlyKeptQuestion) {
        guard !isClosed else { return }
        questions.removeAll { $0.conversationID == question.conversationID }
        questions.append(question)
        save()
    }
    
    func remove(_ question: WitlyKeptQuestion) {
        remove { $0 == question }
    }
    
    func remove(where isRemoved: (WitlyKeptQuestion) -> Bool) {
        guard questions.contains(where: isRemoved) else { return }
        questions.removeAll(where: isRemoved)
        save()
    }
    
    private func save() {
        guard let keychain, !isClosed else { return }
        do {
            if questions.isEmpty {
                try keychain.remove(userID)
            } else {
                try keychain.set(JSONEncoder().encode(questions), key: userID)
            }
        } catch {
            WitlyLog.error("ask: couldn't keep a question: \(type(of: error))")
        }
    }
}
