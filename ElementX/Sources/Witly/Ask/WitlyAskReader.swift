//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Reads the answers that no page waits for, and adds them to their past conversations: after the app was closed, or after
/// the user went on to another question.
final class WitlyAskReader {
    private let service: WitlyAskServiceProtocol
    private let history: WitlyAskHistory
    private let kept: WitlyKeptQuestions
    private let patience: WitlyAskPatience
    private let onEnded: () -> Void
    private var tasks: [String: Task<Void, Never>] = [:]
    /// Questions that the user left before the server had taken them.
    private var asking: [String: Task<Void, Never>] = [:]
    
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
            let isAnswered = await Self.read(question, service: service, history: history, kept: kept, patience: patience)
            guard !Task.isCancelled else { return }
            kept.remove(question)
            if !isAnswered {
                WitlyLog.info("ask: a kept question got no answer")
            }
            self?.tasks[id] = nil
            self?.onEnded()
        }
    }
    
    /// Lets a question that the user left get to the server, as it can be charged by now. It ends once its key is there.
    func finish(_ task: Task<Void, Never>, in conversationID: String) {
        asking[conversationID] = task
    }
    
    func waitUntilAsked(_ conversationID: String) async {
        // Stays there meanwhile, so that it can be stopped.
        await asking[conversationID]?.value
        asking[conversationID] = nil
    }
    
    func stop(_ conversationID: String) {
        tasks.removeValue(forKey: conversationID)?.cancel()
        asking.removeValue(forKey: conversationID)?.cancel()
    }
    
    func stopAll() {
        Set(tasks.keys).union(asking.keys).forEach(stop)
    }
    
    // MARK: - Private
    
    /// False if there is no answer, or none that could be saved.
    private static func read(_ question: WitlyKeptQuestion, service: WitlyAskServiceProtocol, history: WitlyAskHistory, kept: WitlyKeptQuestions,
                             patience: WitlyAskPatience) async -> Bool {
        var answer: WitlyAskAnswer?
        do {
            for try await event in service.answer(to: question.request) {
                if case .answer(let found) = event {
                    answer = found
                }
            }
        } catch {
            return false
        }
        guard let answer else { return false }
        
        var retry = 0
        while !Task.isCancelled {
            if await add(answer, to: question, in: history, kept: kept) {
                return true
            }
            guard !patience.isOver(question.request) else { return false }
            let isEarly = await (try? patience.wait(patience.delay(beforeRetry: retry))) ?? false
            retry = isEarly ? 0 : retry + 1
        }
        return false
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
        guard !Task.isCancelled, kept.questions.contains(question), let entries = WitlyAskConversation.savedEntries(saved, adding: answer, to: question) else { return true }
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
