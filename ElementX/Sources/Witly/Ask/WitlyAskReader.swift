//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Follows the questions that no page waits for until they are answered: after the app was closed, or after the user went on to
/// another question. The server saves their answers. Those of an older server, or of an older version of the app, are added to their past
/// conversations here.
final class WitlyAskReader {
    private let service: WitlyAskServiceProtocol
    private let history: WitlyAskHistory
    private let kept: WitlyKeptQuestions
    private let patience: WitlyAskPatience
    private let onEnded: () -> Void
    private var tasks: [String: Task<Void, Never>] = [:]
    /// Questions that the user left before the server had taken them.
    private var asking: [String: Task<Void, Never>] = [:]
    /// The question never got to the server. It is still kept.
    var onUnsent: (WitlyKeptQuestion) -> Void = { _ in }
    
    /// - Parameter onEnded: a question has its answer or gets none, so the credits may have changed.
    init(service: WitlyAskServiceProtocol, history: WitlyAskHistory, kept: WitlyKeptQuestions, patience: WitlyAskPatience, onEnded: @escaping () -> Void) {
        self.service = service
        self.history = history
        self.kept = kept
        self.patience = patience
        self.onEnded = onEnded
    }
    
    deinit {
        tasks.values.forEach { $0.cancel() }
        asking.values.forEach { $0.cancel() }
    }
    
    func isReading(_ conversationID: String) -> Bool {
        tasks[conversationID] != nil
    }
    
    /// Only for a conversation that no page shows, as both would save it.
    func read(_ question: WitlyKeptQuestion) {
        let id = question.conversationID
        guard tasks[id] == nil else { return }
        asking[id] = nil
        tasks[id] = Task { [weak self, service, history, kept, patience] in
            let result = await Self.read(question, service: service, history: history, kept: kept, patience: patience)
            guard !Task.isCancelled else { return }
            switch result {
            case .answered, .failed: kept.remove(question)
            case .unsent: kept.keepUnsent(question)
            // The app looks again when it is started the next time, or when the question is opened.
            case .undecided: break
            }
            if result != .answered {
                WitlyLog.info("ask: a kept question got no answer")
            }
            self?.tasks[id] = nil
            if result == .unsent {
                self?.onUnsent(question)
            }
            self?.onEnded()
        }
    }
    
    /// Lets a question that the user left get to the server, as it can be charged by now. It ends once its key is there.
    func finish(_ task: Task<Void, Never>, in conversationID: String) {
        asking[conversationID] = task
    }
    
    func stop(_ conversationID: String) {
        tasks.removeValue(forKey: conversationID)?.cancel()
        asking.removeValue(forKey: conversationID)?.cancel()
    }
    
    func stopAll() {
        Set(tasks.keys).union(asking.keys).forEach(stop)
    }
    
    // MARK: - Private
    
    private enum Result {
        case answered
        /// Or it couldn't be saved.
        case failed
        /// It never got to the server.
        case unsent
        /// The server couldn't be asked.
        case undecided
    }
    
    private static func read(_ question: WitlyKeptQuestion, service: WitlyAskServiceProtocol, history: WitlyAskHistory, kept: WitlyKeptQuestions,
                             patience: WitlyAskPatience) async -> Result {
        var answer: WitlyAskAnswer?
        var taken = question
        do {
            for try await event in service.answer(to: question, history: nil) {
                switch event {
                case .taken(let request): taken = question.taken(as: request)
                case .answer(let found): answer = found
                case .saved: return .answered
                case .unknown: return await resultOfUnknown(taken, history: history)
                case .sentAgain, .step: break
                }
            }
        } catch {
            return error as? WitlyAskError == .undecided ? .undecided : .failed
        }
        guard let answer else { return .failed }
        guard !taken.isSavedByServer else { return .answered }
        
        var retry = 0
        while !Task.isCancelled {
            if await add(answer, to: question, in: history, kept: kept) {
                return .answered
            }
            guard !patience.isOver(askedAt: question.askedAt) else { return .failed }
            let isEarly = await (try? patience.wait(patience.delay(beforeRetry: retry))) ?? false
            retry = isEarly ? 0 : retry + 1
        }
        return .failed
    }
    
    /// The server doesn't know the question. Only one that it never took, and whose conversation has no answer, wasn't sent.
    private static func resultOfUnknown(_ question: WitlyKeptQuestion, history: WitlyAskHistory) async -> Result {
        guard question.request == nil else { return .failed }
        do {
            let conversation = try await history.service.conversation(id: question.conversationID)
            let scope = question.roomID.map { WitlyAskScope.room(id: $0) } ?? .inbox
            guard !conversation.isEnded,
                  WitlyAskConversation.answer(to: question.question, in: conversation.entries, scope: scope).isEmpty else { return .failed }
            return .unsent
        } catch {
            return switch (error as? AGChatAPIError)?.status {
            // The connection was gone before the conversation was saved.
            case 404: .unsent
            case 410: .failed
            default: .undecided
            }
        }
    }
    
    /// False if the server couldn't be reached. One that refuses the conversation, as it was deleted, is done as well.
    private static func add(_ answer: WitlyAskAnswer, to question: WitlyKeptQuestion, in history: WitlyAskHistory, kept: WitlyKeptQuestions) async -> Bool {
        await history.waitForSaves()
        let saved: [WitlyAskSavedEntry]
        do {
            let conversation = try await history.service.conversation(id: question.conversationID)
            // It has ended and nothing is left of it, so nothing can be added.
            guard !conversation.isEnded || !conversation.entries.isEmpty else { return true }
            saved = conversation.entries
        } catch where (error as? AGChatAPIError)?.status == 404 {
            // The connection was gone before the question was saved. If it was deleted instead, saving it is refused.
            saved = []
        } catch where (error as? AGChatAPIError)?.status == 410 {
            return true
        } catch {
            return false
        }
        // It may have been deleted or forgotten meanwhile.
        guard !Task.isCancelled, kept.isKept(question), let entries = WitlyAskConversation.savedEntries(saved, adding: answer, to: question) else { return true }
        return await history.save(id: question.conversationID, roomID: question.roomID, entries: entries)?.value != .failed
    }
}

extension WitlyAskConversation {
    /// The conversation with the answer below its question, or nil if it is there already.
    static func savedEntries(_ saved: [WitlyAskSavedEntry], adding answer: WitlyAskAnswer, to question: WitlyKeptQuestion) -> [WitlyAskSavedEntry]? {
        var entries: [Entry] = [.init(content: .answer(answer))]
        if let request = answer.create {
            let scope = question.roomID.map { WitlyAskScope.room(id: $0) } ?? .inbox
            entries.append(.init(content: .tool(.init(request: request, scope: scope, photos: [], requestID: answer.requestID))))
        }
        let new = savedEntries(from: entries)
        
        let isQuestion = { (entry: WitlyAskSavedEntry) in entry.type == "question" && entry.text == question.question }
        let isOpen = { (index: Int) in index + 1 == saved.count || saved[index + 1].type == "question" }
        if let index = saved.indices.last(where: { isQuestion(saved[$0]) && isOpen($0) }) {
            return Array(saved[...index]) + new + Array(saved[(index + 1)...])
        }
        guard !saved.contains(where: isQuestion) else { return nil }
        return saved + [.init(type: "question", text: question.question)] + new
    }
}
