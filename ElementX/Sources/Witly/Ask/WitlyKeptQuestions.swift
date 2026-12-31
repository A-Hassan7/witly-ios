//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
@preconcurrency import KeychainAccess

/// A question whose answer isn't here and saved yet, or that never got to the server.
nonisolated struct WitlyKeptQuestion: Codable, Equatable, Sendable, CustomStringConvertible {
    /// Nil until the server has said that it took the question.
    var request: WitlyAskRequest?
    let question: String
    /// The past conversation that it belongs to.
    let conversationID: String
    let roomID: String?
    /// How the server knows it. Nil for one that an older version of the app asked.
    var questionID: String?
    /// Nil for the same ones.
    var sentAt: Date?
    /// When the same question was last sent once more. Nil if it was sent once.
    var lastSentAt: Date?
    /// It never got to the server, so there is no answer to look for. Its text waits for room in the field, and only the user sends it again.
    var isUnsent: Bool?
    
    var askedAt: Date {
        sentAt ?? request?.askedAt ?? .distantPast
    }
    
    /// Its answer is in the conversation without the app's doing. If it isn't there, the user has deleted or forgotten it, or switched
    /// Witly off in a chat, so the app may not add it.
    var isSavedByServer: Bool {
        questionID.map { request?.isQuestion($0) == true } ?? false
    }
    
    func taken(as request: WitlyAskRequest) -> WitlyKeptQuestion {
        var question = self
        question.request = request
        return question
    }
    
    func unsent() -> WitlyKeptQuestion {
        var question = self
        question.isUnsent = true
        return question
    }
    
    /// Also once the server has taken it.
    func isSame(as other: WitlyKeptQuestion) -> Bool {
        questionID == nil ? self == other : questionID == other.questionID
    }
    
    /// Never what was asked or the key.
    var description: String {
        "WitlyKeptQuestion(redacted)"
    }
}

/// The questions whose answers are still to come, so that closing the app or losing the connection doesn't lose an answer that
/// was charged. And those that never got to the server, so that the user finds them again. The past conversations themselves are
/// on the server.
///
/// It is one entry per account in the keychain of this iPhone only: encrypted, in no backup and not synced. A question
/// leaves it once its answer is saved, once there is none, and when the user makes Witly forget, deletes the conversation or
/// signs out. One that wasn't sent leaves it once its text is in the field: from there on `WitlyAskDrafts` keeps it.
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
    
    func isKept(_ question: WitlyKeptQuestion) -> Bool {
        questions.contains { $0.isSame(as: question) }
    }
    
    /// A conversation waits for one answer at a time.
    func keep(_ question: WitlyKeptQuestion) {
        guard !isClosed else { return }
        questions.removeAll { $0.conversationID == question.conversationID }
        questions.append(question)
        save()
    }
    
    func sentAgain(_ question: WitlyKeptQuestion, at date: Date) {
        guard var sent = questions.first(where: { $0.isSame(as: question) }) else { return }
        sent.lastSentAt = date
        keep(sent)
    }
    
    /// It never got to the server. One that was forgotten or deleted meanwhile doesn't come back.
    func keepUnsent(_ question: WitlyKeptQuestion) {
        guard isKept(question) else { return }
        keep(question.unsent())
    }
    
    func remove(_ question: WitlyKeptQuestion) {
        remove { $0.isSame(as: question) }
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
