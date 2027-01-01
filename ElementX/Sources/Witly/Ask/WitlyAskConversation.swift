//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Observation
import SwiftUI

/// One conversation with Ask Witly. It lives in memory for as long as the session, not as long as its screen,
/// so an answer still arrives after the screen was closed. It is saved to the user's history, and never logged.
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
    /// Where it is saved.
    private(set) var id = UUID().uuidString.lowercased()
    /// The chat it is about. One from the history that was opened over the inbox can still have one.
    private(set) var roomID: String?
    /// What is made here is for the chat it is about.
    var creationScope: WitlyAskScope {
        roomID.map { .room(id: $0) } ?? scope
    }
    
    /// The chat that "Your creations" is limited to: the one Ask Witly is open in. A past question about a chat that was
    /// opened over the inbox has everything there.
    var creationsRoomID: String? {
        scope.roomID
    }
    
    private(set) var entries: [Entry] = []
    /// Without a question that has neither words nor a photo: that of a meme made from a photo alone, once it is opened again.
    var shownEntries: [Entry] {
        entries.filter { entry in
            if case .question("", photo: nil) = entry.content { false } else { true }
        }
    }
    
    private(set) var isAnswering = false
    /// The answer takes longer than most.
    private(set) var isSlow = false
    /// The last question was refused. Not kept: asking again or opening the screen again tries the server again.
    private(set) var isUnavailable = false
    /// The question in the field couldn't be sent, see `takeBackUnsentQuestion()`.
    private(set) var isOffline = false
    /// Nothing more can be asked in it, see `WitlyAskSavedConversation`.
    private(set) var isEnded = false
    /// The references that show below each answer. None do until the user asks for them.
    var references: [Entry.ID: WitlyAskReferences] = [:]
    /// The one answer under which the user is asked for their general area, once per conversation.
    private(set) var areaPrompt: Entry.ID?
    var text = "" {
        didSet {
            // "Undo" would throw away what was typed since.
            if text != oldValue {
                replacedDraft = nil
                drafts.keep(text, for: scope)
            }
            // "Try again" would have nothing to send.
            if !hasText {
                isOffline = false
                unsentQuestion = nil
            }
        }
    }
    
    /// Spaces and line breaks alone are nothing, as they are never sent.
    var hasText: Bool {
        !trimmedText.isEmpty
    }
    
    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// What stood in the field before `replaceText(with:)`, for as long as it can be brought back.
    private(set) var replacedDraft: String?
    
    var photo: WitlyCreationPhoto?
    private(set) var photoProblem: WitlyCreationProblem?
    
    @ObservationIgnored private let service: WitlyAskServiceProtocol
    @ObservationIgnored private let credits: WitlyCredits
    @ObservationIgnored private let creations: WitlyCreationStore
    @ObservationIgnored private let history: WitlyAskHistory
    @ObservationIgnored private let area: WitlyAskArea
    @ObservationIgnored private let kept: WitlyKeptQuestions
    @ObservationIgnored private let drafts: WitlyAskDrafts
    /// The user went on to something else before the answer to this was saved.
    @ObservationIgnored var onLeft: (WitlyKeptQuestion) -> Void = { _ in }
    /// The same before the server has taken the question of this conversation. The task ends with `onLeft` once it has.
    @ObservationIgnored var onLeftWhileAsking: (String, Task<Void, Never>) -> Void = { $1.cancel() }
    /// The question that the server has taken and not answered yet.
    @ObservationIgnored private var awaited: WitlyKeptQuestion?
    /// The question that couldn't be sent and was put into the field. The user may have changed the text since.
    @ObservationIgnored private var unsentQuestion: WitlyKeptQuestion?
    /// The question that got no answer because the conversation has ended.
    @ObservationIgnored private var refusedQuestion: String?
    @ObservationIgnored private var hasAskedForArea = false
    @ObservationIgnored private var isDeleted = false
    /// Those that came from the history. What Witly knew then isn't kept.
    @ObservationIgnored private var pastEntries: Set<Entry.ID> = []
    @ObservationIgnored private var task: Task<Void, Never>?
    
    var isEmpty: Bool {
        entries.isEmpty
    }
    
    init(scope: WitlyAskScope, service: WitlyAskServiceProtocol, credits: WitlyCredits, creations: WitlyCreationStore, history: WitlyAskHistory,
         area: WitlyAskArea, kept: WitlyKeptQuestions = .init(), drafts: WitlyAskDrafts = .init()) {
        self.area = area
        self.kept = kept
        self.drafts = drafts
        self.scope = scope
        self.service = service
        self.credits = credits
        self.creations = creations
        self.history = history
        roomID = scope.roomID
        text = drafts.text(for: scope)
    }
    
    deinit {
        task?.cancel()
    }
    
    // MARK: - Asking
    
    /// Sends what is in the field. With a photo it can only be about making something, so the tool opens right away.
    func send() {
        let question = String(trimmedText.prefix(Self.maxQuestionLength))
        guard !isAnswering, !isSecondTap, !question.isEmpty || photo != nil else { return }
        
        if let photo {
            entries.append(.init(content: .question(question, photo: photo)))
            entries.append(.init(content: .tool(.init(scope: creationScope, prompt: question, photos: [photo]))))
            self.photo = nil
            save()
        } else {
            // Should the server have taken it after all, it knows it by its ID and doesn't charge it twice.
            ask(question, questionID: unsentQuestionInField?.questionID)
        }
        text = ""
    }
    
    /// Right after "Ask Witly instead" a tap can still be the second of a double tap on that. Send, or a question to start with, may
    /// stand in the same place, and both cost credits.
    func openedFromSearch(now: Date = .now) {
        searchOpened = now
    }
    
    private static let secondTap: TimeInterval = 1
    @ObservationIgnored private var searchOpened: Date?
    
    private var isSecondTap: Bool {
        searchOpened.map { (0..<Self.secondTap).contains(Date.now.timeIntervalSince($0)) } ?? false
    }
    
    /// Puts words from elsewhere into the field. The user's own draft can be brought back.
    func replaceText(with words: String) {
        // Words that were put there before, and not touched since, are no draft.
        let draft = replacedDraft ?? text
        text = words
        let isLost = draft != words && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        replacedDraft = isLost ? draft : nil
    }
    
    func bringBackDraft() {
        guard let replacedDraft else { return }
        text = replacedDraft
    }
    
    /// Also when Ask Witly is closed meanwhile, which cancels the wait: the notice shouldn't be back hours later. But words
    /// that came from elsewhere during the wait have a notice of their own.
    func forgetReplacedDraft(after delay: Duration) async {
        let words = text
        try? await Task.sleep(for: delay)
        if text == words {
            replacedDraft = nil
        }
    }
    
    /// - Parameter questionID: of the same question from before, if it never got to the server. Otherwise it is a new one.
    func ask(_ question: String, questionID: String? = nil) {
        guard !isAnswering, !isSecondTap, !isEnded else { return }
        let history = Self.history(from: entries)
        entries.append(.init(content: .question(question, photo: nil)))
        start(question, history: history, questionID: questionID)
    }
    
    /// Asks the question before this entry again.
    func tryAgain(_ id: Entry.ID) {
        guard !isAnswering, !isSecondTap, !isEnded, let index = entries.firstIndex(where: { $0.id == id }), index > 0,
              case let .question(question, _) = entries[index - 1].content else { return }
        if case .problem(.undecided) = entries[index].content, let asked = kept.question(in: self.id), asked.question == question {
            // It may have been answered and charged, so it isn't asked anew.
            wait(for: asked)
            return
        }
        entries.remove(at: index)
        start(question, history: Self.history(from: Array(entries.prefix(index - 1))), at: index)
    }
    
    /// Leaves this conversation in the history for a new one. When it has ended, the words that can't be sent in it any more come along.
    /// They wait in the field, and are never sent by themselves.
    func newQuestion() {
        let unsent = isEnded ? [refusedQuestion ?? "", text].filter { !$0.isEmpty }.joined(separator: "\n") : ""
        let unsentPhoto = isEnded ? photo : nil
        startOver()
        text = unsent
        photo = unsentPhoto
    }
    
    func startOver() {
        let isAsking = isAnswering && awaited == nil
        let leftQuestion = isAsking ? nil : kept.question(in: id)
        defer { leftQuestion.map(onLeft) }
        if let task, isAsking {
            onLeftWhileAsking(id, task)
        } else {
            task?.cancel()
        }
        task = nil
        awaited = nil
        entries = []
        pastEntries = []
        references = [:]
        areaPrompt = nil
        hasAskedForArea = false
        isAnswering = false
        isSlow = false
        isUnavailable = false
        isOffline = false
        isEnded = false
        refusedQuestion = nil
        text = ""
        photo = nil
        photoProblem = nil
        id = UUID().uuidString.lowercased()
        roomID = scope.roomID
        isDeleted = false
    }
    
    /// Closes the conversation, such as for the start page. What is typed stays, as it isn't part of it yet.
    func leave() {
        let draft = text
        let unsent = unsentQuestion
        unsentQuestion = nil
        startOver()
        text = draft
        unsentQuestion = unsent
    }
    
    /// The same as `startOver()` without going on for an answer that is still to come.
    func forget() {
        task?.cancel()
        task = nil
        startOver()
    }
    
    /// A refusal may be over by now, such as once a new account is set up. Nothing is sent by itself.
    func screenOpened() {
        isUnavailable = false
    }
    
    /// Puts a question that never left the phone back into the field, where it can be sent as it was. If something else
    /// was typed meanwhile, both stay where they are.
    func takeBackUnsentQuestion() {
        guard !isAnswering, text.isEmpty, entries.count >= 2, case .problem(.offline) = entries.last?.content,
              case let .question(question, _) = entries[entries.count - 2].content else { return }
        entries.removeLast(2)
        text = question
        isOffline = true
        if let unsent = kept.question(in: id), unsent.isUnsent == true {
            isInField(unsent)
        }
        save()
    }
    
    /// The same for one from before the app was closed. It never takes the place of something else, and is kept until there is room for it.
    func bringBack(_ question: WitlyKeptQuestion) {
        // The app can be closed after it was put there, and before it left the kept questions.
        if trimmedText != question.question {
            guard isEmpty, !hasText, photo == nil else { return }
            text = question.question
        }
        isInField(question)
    }
    
    /// From here on it is a text like any other that was typed: `WitlyAskDrafts` keeps it, with what the user changes. In both places it
    /// would come back after it was sent.
    private func isInField(_ question: WitlyKeptQuestion) {
        unsentQuestion = question
        kept.remove(question)
    }
    
    /// The question that couldn't be sent, while it stands in the field as it was.
    var unsentQuestionInField: WitlyKeptQuestion? {
        unsentQuestion.flatMap { $0.question == trimmedText ? $0 : nil }
    }
    
    /// The conversation that it was asked in was deleted. What the user typed since stays.
    func dropUnsentQuestion(of conversationID: String) {
        guard unsentQuestionInField?.conversationID == conversationID else { return }
        text = ""
    }
    
    /// The Make sheet that Witly suggested in its latest answer, until something was made with it.
    var latestTool: (id: Entry.ID, draft: WitlyCreationDraft)? {
        guard let entry = entries.last, case let .tool(draft) = entry.content else { return nil }
        return (entry.id, draft)
    }
    
    /// The Make sheet that belongs to this answer, until something was made with it.
    func tool(after id: Entry.ID) -> (id: Entry.ID, draft: WitlyCreationDraft)? {
        guard let index = entries.firstIndex(where: { $0.id == id }), entries.indices.contains(index + 1),
              case .answer = entries[index].content, case let .tool(draft) = entries[index + 1].content else { return nil }
        return (entries[index + 1].id, draft)
    }
    
    /// Whether a tool has no answer above it that could show it.
    func isToolOnItsOwn(_ id: Entry.ID) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }), index > 0, case .answer = entries[index - 1].content else { return true }
        return false
    }
    
    // MARK: - General area
    
    /// Whether to ask under this entry: only while it is the latest, as the question is asked again in its place.
    func showsAreaPrompt(under id: Entry.ID) -> Bool {
        areaPrompt == id && entries.last?.id == id && !area.isOn && !isEnded
    }
    
    /// Asks the question again with the area, unless the iPhone says no, which leaves the prompt to say so.
    func useArea(for id: Entry.ID) async {
        guard await area.turnOn(), entries.last?.id == id else { return }
        areaPrompt = nil
        tryAgain(id)
    }
    
    func declineArea() {
        areaPrompt = nil
    }
    
    /// Goes on with a past conversation, and with waiting for its answer. The one that was here stays in the history, and what is
    /// typed in the field.
    func open(id: String, roomID: String?, saved: WitlyAskSavedConversation) {
        leave()
        self.id = id
        self.roomID = roomID
        entries = Self.entries(from: saved.entries, scope: creationScope)
        pastEntries = Set(entries.map(\.id))
        // One that wasn't sent isn't sent by opening its conversation.
        if let question = kept.question(in: id), question.isUnsent != true {
            wait(for: question)
        }
        if saved.isEnded {
            end()
        }
    }
    
    /// What to explain about an answer, if anything. Without references Witly may have looked in any chat and doesn't say
    /// which, and outside a chat there is no "this chat".
    func traceSubject(of answer: WitlyAskAnswer, in entryID: Entry.ID) -> WitlyKnowsTraceSubject? {
        guard let roomID, roomID == scope.roomID, !answer.sources.isEmpty, !pastEntries.contains(entryID) else { return nil }
        var otherRoomIDs = [String]()
        for source in answer.sources where source.roomID != roomID && !otherRoomIDs.contains(source.roomID) {
            otherRoomIDs.append(source.roomID)
        }
        return .answer(roomID: roomID, otherRoomIDs: otherRoomIDs)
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
        save()
    }
    
    /// Something was made for this conversation in a sheet: it shows as if it was asked for here.
    func add(_ creation: WitlyCreation) {
        entries.append(.init(content: .question(creation.prompt ?? "", photo: creations.origin(of: creation.id)?.photos.first)))
        entries.append(.init(content: Self.content(for: creation)))
        save()
    }
    
    /// It was cancelled or deleted.
    func remove(creationID: WitlyCreation.ID) {
        guard let index = entries.firstIndex(where: { $0.creationID == creationID }) else { return }
        entries.remove(at: index)
        save()
    }
    
    func contains(creationID: WitlyCreation.ID) -> Bool {
        entries.contains { $0.creationID == creationID }
    }
    
    /// The user doesn't want to make this after all.
    func closeTool(_ id: Entry.ID) {
        guard let index = entries.firstIndex(where: { $0.id == id }), case .tool = entries[index].content else { return }
        entries.remove(at: index)
        save()
    }
    
    // MARK: - Private
    
    private func save() {
        guard !isDeleted else { return }
        // Its answer is among the entries, or it was replaced by another question.
        let answered = isAnswering || isUndecided ? nil : kept.question(in: id).flatMap { $0.isUnsent == true ? nil : $0 }
        guard let save = history.save(id: id, roomID: roomID, entries: Self.savedEntries(from: entries)) else { return }
        Task { [weak self, kept, id] in
            let result = await save.value
            if let answered, result != .failed {
                kept.remove(answered)
            }
            guard let self, self.id == id else { return }
            switch result {
            case .deleted: isDeleted = true
            case .ended: end()
            case .saved, .failed: break
            }
        }
    }
    
    private var isUndecided: Bool {
        entries.contains {
            if case .problem(.undecided) = $0.content {
                true
            } else {
                false
            }
        }
    }
    
    /// An answer that is on its way still comes. A question without one stays, but not its "Try again".
    private func end() {
        isEnded = true
        isUnavailable = false
        isOffline = false
        entries.removeAll {
            if case .problem = $0.content {
                true
            } else {
                false
            }
        }
    }
    
    private static func content(for creation: WitlyCreation) -> Entry.Content {
        .creation(id: creation.id, kind: creation.kind, prompt: creation.prompt ?? "")
    }
    
    private func start(_ question: String, history: [WitlyAskTurn], at index: Int? = nil, questionID: String? = nil) {
        let entry = Entry(content: .progress([]))
        entries.insert(entry, at: index ?? entries.endIndex)
        isAnswering = true
        save()
        var ids = WitlyAskIDs(conversationID: id)
        if let questionID {
            ids.questionID = questionID
        }
        let asked = WitlyKeptQuestion(question: question, conversationID: id, roomID: roomID, questionID: ids.questionID, sentAt: .now)
        // The app can be closed while the area is looked up.
        kept.keep(asked.unsent())
        listen(in: entry.id, for: asked) { [weak self, service, kept, area, ids] in
            let rough = await area.current()
            // Nothing was sent yet, so it can still be dropped.
            guard !Task.isCancelled, self?.isWaiting(in: entry.id) == true else {
                kept.remove(asked)
                return nil
            }
            // Before it is sent: the app can be closed before the server says that it took it.
            kept.keep(asked)
            return service.ask(question, ids: ids, roomID: asked.roomID, history: history, area: rough)
        }
    }
    
    /// Goes on waiting for an answer after the app was closed, or after another conversation was open here.
    private func wait(for question: WitlyKeptQuestion) {
        let isQuestion = { (entry: Entry) in
            guard case .question(question.question, _) = entry.content else { return false }
            return true
        }
        let isOpen = { [entries] (index: Int) in
            guard entries.indices.contains(index + 1), case .problem = entries[index + 1].content else { return false }
            return true
        }
        let entry = Entry(content: .progress([]))
        var before = entries
        if let index = entries.indices.last(where: { isQuestion(entries[$0]) && isOpen($0) }) {
            before = Array(entries.prefix(index))
            entries[index + 1] = entry
        } else if entries.contains(where: isQuestion) {
            // Saved, but the app was closed before it knew.
            kept.remove(question)
            return
        } else {
            entries += [.init(content: .question(question.question, photo: nil)), entry]
        }
        isAnswering = true
        awaited = question
        let history = Self.history(from: before)
        listen(in: entry.id, for: question, waited: .seconds(max(0, Date.now.timeIntervalSince(question.askedAt)))) { [service] in
            service.answer(to: question, history: history)
        }
    }
    
    private func saysItIsSlow(in id: Entry.ID, after delay: Duration) -> Task<Void, Error> {
        Task { [weak self] in
            try await Task.sleep(for: max(.zero, delay))
            guard let self, isWaiting(in: id) else { return }
            isSlow = true
        }
    }
    
    private func isWaiting(in id: Entry.ID) -> Bool {
        entries.contains { $0.id == id }
    }
    
    private func listen(in id: Entry.ID, for asked: WitlyKeptQuestion, waited: Duration = .zero,
                        to makeEvents: @escaping () async -> AsyncThrowingStream<WitlyAskEvent, Error>?) {
        isSlow = false
        isUnavailable = false
        isOffline = false
        
        task = Task { [weak self, kept, onLeft] in
            let slowTimer = self?.saysItIsSlow(in: id, after: Self.slowAfter - waited)
            defer { slowTimer?.cancel() }
            
            guard let events = await makeEvents() else { return }
            do {
                for try await event in events {
                    guard !Task.isCancelled else { return }
                    switch event {
                    case .sentAgain(let date):
                        kept.sentAgain(asked, at: date)
                    case .taken(let request):
                        let taken = asked.taken(as: request)
                        kept.keep(taken)
                        guard let self, isWaiting(in: id) else { return onLeft(taken) }
                        awaited = taken
                    case .saved(let error):
                        guard let self, isWaiting(in: id) else { return kept.remove(asked) }
                        try await takeSavedAnswer(to: asked, in: id, orElse: error)
                    case .unknown:
                        guard let self, isWaiting(in: id) else { return kept.remove(asked) }
                        try await takeSavedAnswer(to: asked, in: id, orElse: .failed)
                    case .step, .answer:
                        await self?.received(event, in: id)
                    }
                }
                guard !Task.isCancelled, self?.isWaiting(in: id) == true else { return }
                self?.finished(id, error: nil)
            } catch {
                guard !Task.isCancelled else { return }
                let error = error as? WitlyAskError ?? .failed
                if let self, isWaiting(in: id) {
                    finished(id, error: error)
                } else if error == .offline {
                    kept.keepUnsent(asked)
                } else if error != .undecided {
                    // The user left it before the server had taken it.
                    kept.remove(asked)
                }
            }
        }
    }
    
    private func received(_ event: WitlyAskEvent, in id: Entry.ID) async {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        switch event {
        case .sentAgain, .taken, .saved, .unknown:
            break
        case .step(let step):
            // The stream sends a step again after the connection was lost.
            guard case let .progress(steps) = entries[index].content, !steps.contains(step) else { return }
            entries[index].content = .progress(steps + [step])
        case .answer(let answer):
            entries[index].content = .answer(answer)
            // Also when the iPhone already allows it for chats: that isn't a yes to this.
            if answer.wantsArea, !area.isOn, !hasAskedForArea {
                areaPrompt = id
                hasAskedForArea = true
            }
            if let request = answer.create {
                let (photos, missing) = await startingPhotos(for: request)
                guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
                let draft = WitlyCreationDraft(request: request, scope: creationScope, photos: photos, missingPhotos: missing, requestID: answer.requestID)
                entries.insert(.init(content: .tool(draft)), at: index + 1)
            }
            AccessibilityNotification.Announcement(answer.textWithoutNumbers).post()
        }
    }
    
    /// The stream is gone, and the server has saved the answer. The rest of the page stays as it is.
    private func takeSavedAnswer(to asked: WitlyKeptQuestion, in id: Entry.ID, orElse problem: WitlyAskError) async throws {
        let saved: WitlyAskSavedConversation
        do {
            saved = try await history.service.conversation(id: asked.conversationID)
        } catch where [404, 410].contains((error as? AGChatAPIError)?.status) {
            throw problem
        } catch {
            throw WitlyAskError.undecided
        }
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        if saved.isEnded {
            end()
        }
        let found = Self.answer(to: asked.question, in: saved.entries, scope: creationScope)
        guard let first = found.first, case .answer(let answer) = first.content else { throw problem }
        entries[index].content = first.content
        entries.insert(contentsOf: found.dropFirst(), at: index + 1)
        pastEntries.formUnion(found.dropFirst().map(\.id) + [id])
        AccessibilityNotification.Announcement(answer.textWithoutNumbers).post()
    }
    
    private func finished(_ id: Entry.ID, error: WitlyAskError?) {
        isAnswering = false
        isSlow = false
        defer { awaited = nil }
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        
        if case .progress = entries[index].content {
            entries[index].content = .problem(error ?? .failed)
            if error == .offline, !isEnded {
                kept.question(in: self.id).map(kept.keepUnsent)
            } else if error != .undecided {
                kept.question(in: self.id).map(kept.remove)
            }
            if isEnded || error == .ended {
                if error != .undecided, index > 0, case let .question(question, _) = entries[index - 1].content {
                    refusedQuestion = question
                }
                end()
            }
        } else {
            save()
        }
        if error == .unavailable {
            isUnavailable = true
        }
        Task { [credits] in
            switch error {
            case .helpLimit(let limit):
                credits.requestWasRefused(helpLimit: limit)
                AccessibilityNotification.Announcement("\(limit.title). \(limit.message(at: .now))").post()
            case .outOfCredits:
                // The server would have said that today's free questions are used up.
                credits.helpWasPossible()
                credits.requestWasRefused()
            case nil:
                credits.helpWasPossible()
                await credits.refresh()
            default:
                await credits.refresh()
            }
        }
    }
    
    /// For what is about the last creation: the finished image for a video, and the original photos to change an image, while they last.
    /// Also what of that is missing, as it can be gone by now, or deleted.
    private func startingPhotos(for request: WitlyCreationRequest) async -> (photos: [WitlyCreationPhoto], missing: WitlyCreationDraft.MissingPhotos?) {
        guard request.fromLast else { return ([], nil) }
        for entry in entries.reversed() {
            if case let .creation(id, lastKind, _) = entry.content {
                return await creations.photos(for: request.kind, from: id, madeAs: lastKind)
            }
        }
        return ([], nil)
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
    var isQuestion: Bool {
        if case .question = content {
            true
        } else {
            false
        }
    }
    
    var creationID: WitlyCreation.ID? {
        if case let .creation(id, _, _) = content {
            id
        } else {
            nil
        }
    }
}
