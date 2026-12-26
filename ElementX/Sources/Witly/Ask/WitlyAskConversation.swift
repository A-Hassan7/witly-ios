//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Observation
import SwiftUI

/// One conversation with Ask Witly. It lives in memory for as long as the session, not as long as its screen,
/// so an answer still arrives after the screen was closed. Nothing of it is stored or logged.
@Observable
final class WitlyAskConversation {
    struct Entry: Identifiable {
        enum Content {
            /// What the user said, with the photo they added to it.
            case question(String, photo: WitlyCreationPhoto?)
            case progress([WitlyAskStep])
            case answer(WitlyAskAnswer)
            case problem(WitlyAskError)
            /// The creation tool, waiting for the user to press Make.
            case tool(WitlyCreationDraft)
            /// Something that is being made or is ready.
            case creation(id: WitlyCreation.ID, kind: WitlyCreationKind, prompt: String)
        }
        
        let id = UUID()
        var content: Content
    }
    
    static let slowAfter: Duration = .seconds(20)
    static let maxQuestionLength = 2000
    static let maxTurns = 20
    
    let scope: WitlyAskScope
    private(set) var entries: [Entry] = []
    private(set) var isAnswering = false
    /// The answer takes longer than most.
    private(set) var isSlow = false
    private(set) var isUnavailable = false
    /// The references that show below each answer. None do until the user asks for them.
    var references: [Entry.ID: WitlyAskReferences] = [:]
    var text = ""
    var photo: WitlyCreationPhoto?
    private(set) var photoProblem: WitlyCreationProblem?
    
    @ObservationIgnored private let service: WitlyAskServiceProtocol
    @ObservationIgnored private let credits: WitlyCredits
    @ObservationIgnored private let creations: WitlyCreationStore
    @ObservationIgnored private var task: Task<Void, Never>?
    
    var isEmpty: Bool {
        entries.isEmpty
    }
    
    init(scope: WitlyAskScope, service: WitlyAskServiceProtocol, credits: WitlyCredits, creations: WitlyCreationStore) {
        self.scope = scope
        self.service = service
        self.credits = credits
        self.creations = creations
    }
    
    deinit {
        task?.cancel()
    }
    
    // MARK: - Asking
    
    /// Sends what is in the field. With a photo it can only be about making something, so the tool opens right away.
    func send() {
        let question = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxQuestionLength))
        guard !isAnswering, !question.isEmpty || photo != nil else { return }
        
        if let photo {
            entries.append(.init(content: .question(question, photo: photo)))
            entries.append(.init(content: .tool(.init(scope: scope, prompt: question, photos: [photo]))))
            self.photo = nil
        } else {
            ask(question)
        }
        text = ""
    }
    
    func ask(_ question: String) {
        guard !isAnswering else { return }
        let history = Self.history(from: entries)
        entries.append(.init(content: .question(question, photo: nil)))
        start(question, history: history)
    }
    
    /// Asks the question before this entry again.
    func tryAgain(_ id: Entry.ID) {
        guard !isAnswering, let index = entries.firstIndex(where: { $0.id == id }), index > 0,
              case let .question(question, _) = entries[index - 1].content else { return }
        entries.remove(at: index)
        start(question, history: Self.history(from: Array(entries.prefix(index - 1))), at: index)
    }
    
    func startOver() {
        task?.cancel()
        task = nil
        entries = []
        references = [:]
        isAnswering = false
        isSlow = false
        text = ""
        photo = nil
        photoProblem = nil
    }
    
    // MARK: - Photos and creations
    
    func addPhoto(_ data: Data) async {
        do {
            photo = try await .load(data)
            photoProblem = nil
        } catch {
            photoProblem = WitlyCreationProblem(error)
        }
    }
    
    func removePhoto() {
        photo = nil
        photoProblem = nil
    }
    
    /// The tool in this entry made something, which takes its place.
    func toolMade(_ creation: WitlyCreation, in id: Entry.ID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].content = Self.content(for: creation)
    }
    
    /// Something was made for this conversation in a sheet: it shows as if it was asked for here.
    func add(_ creation: WitlyCreation) {
        entries.append(.init(content: .question(creation.prompt ?? "", photo: creations.origin(of: creation.id)?.photos.first)))
        entries.append(.init(content: Self.content(for: creation)))
    }
    
    /// It was cancelled or deleted.
    func remove(creationID: WitlyCreation.ID) {
        guard let index = entries.firstIndex(where: { $0.creationID == creationID }) else { return }
        entries.remove(at: index)
    }
    
    func contains(creationID: WitlyCreation.ID) -> Bool {
        entries.contains { $0.creationID == creationID }
    }
    
    /// Opens the tool to change this or to make a video of it.
    func openTool(_ draft: WitlyCreationDraft) {
        entries.append(.init(content: .tool(draft)))
    }
    
    // MARK: - Private
    
    private static func content(for creation: WitlyCreation) -> Entry.Content {
        .creation(id: creation.id, kind: creation.kind, prompt: creation.prompt ?? "")
    }
    
    private func start(_ question: String, history: [WitlyAskTurn], at index: Int? = nil) {
        let entry = Entry(content: .progress([]))
        entries.insert(entry, at: index ?? entries.endIndex)
        isAnswering = true
        isSlow = false
        
        task = Task { [weak self, service, scope] in
            let slowTimer = Task { [weak self] in
                try await Task.sleep(for: Self.slowAfter)
                self?.isSlow = true
            }
            defer { slowTimer.cancel() }
            
            do {
                for try await event in service.ask(question, roomID: scope.roomID, history: history) {
                    guard !Task.isCancelled else { return }
                    await self?.received(event, in: entry.id)
                }
                guard !Task.isCancelled else { return }
                self?.finished(entry.id, error: nil)
            } catch {
                guard !Task.isCancelled else { return }
                self?.finished(entry.id, error: error as? WitlyAskError ?? .failed)
            }
        }
    }
    
    private func received(_ event: WitlyAskEvent, in id: Entry.ID) async {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        switch event {
        case .step(let step):
            // The stream sends a step again after the connection was lost.
            guard case let .progress(steps) = entries[index].content, !steps.contains(step) else { return }
            entries[index].content = .progress(steps + [step])
        case .answer(let answer):
            entries[index].content = .answer(answer)
            if let request = answer.create {
                let photos = await request.fromLast ? photosOfLastCreation(for: request.kind) : []
                guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
                entries.insert(.init(content: .tool(.init(request: request, scope: scope, photos: photos))), at: index + 1)
            }
            AccessibilityNotification.Announcement(answer.textWithoutNumbers).post()
        }
    }
    
    private func finished(_ id: Entry.ID, error: WitlyAskError?) {
        isAnswering = false
        isSlow = false
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        
        if case .progress = entries[index].content {
            entries[index].content = .problem(error ?? .failed)
        }
        if error == .unavailable {
            isUnavailable = true
        }
        Task { [credits] in
            if error == .outOfCredits {
                await credits.requestWasRefused()
            } else {
                await credits.refresh()
            }
        }
    }
    
    /// The finished image for a video, and the original photos to change an image, while they last.
    private func photosOfLastCreation(for kind: WitlyCreationKind) async -> [WitlyCreationPhoto] {
        guard let id = entries.reversed().lazy.compactMap(\.creationID).first else { return [] }
        return await creations.photos(for: kind, from: id)
    }
}

extension WitlyAskConversation {
    /// The conversation as the backend wants it. A question without an answer is left out.
    static func history(from entries: [Entry]) -> [WitlyAskTurn] {
        var turns: [WitlyAskTurn] = []
        var question: String?
        
        func addQuestion() {
            if let text = question, !text.isEmpty {
                turns.append(.init(role: .user, text: text))
            }
            question = nil
        }
        
        func addCreation(_ creation: WitlyAskTurn.Creation) {
            addQuestion()
            guard !creation.prompt.isEmpty else { return }
            if let last = turns.last, last.role == .witly, last.creation == nil {
                turns[turns.count - 1].creation = creation
            } else {
                turns.append(.init(role: .witly, text: creation.made ? "Made it." : "Opened the tool.", creation: creation))
            }
        }
        
        for entry in entries {
            switch entry.content {
            case .question(let text, _):
                question = text
            case .answer(let answer):
                addQuestion()
                turns.append(.init(role: .witly, text: answer.text))
            case .tool(let draft):
                addCreation(.init(kind: draft.kind, prompt: draft.trimmedPrompt, made: false))
            case .creation(_, let kind, let prompt):
                addCreation(.init(kind: kind, prompt: prompt, made: true))
            case .progress, .problem:
                question = nil
            }
        }
        return Array(turns.suffix(maxTurns))
    }
}

extension WitlyAskConversation.Entry {
    var creationID: WitlyCreation.ID? {
        if case let .creation(id, _, _) = content {
            id
        } else {
            nil
        }
    }
}
