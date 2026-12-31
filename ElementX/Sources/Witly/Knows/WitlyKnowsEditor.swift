//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Observation
import SwiftUI

/// One of the user's own texts while they edit it. Nothing is saved before `save()`.
@Observable
final class WitlyKnowsEditor: Identifiable {
    enum SaveProblem {
        case failed
        /// What another device added is in the text now.
        case addedElsewhere
    }
    
    enum DraftProblem {
        case notEnoughKnown
        /// What the user saved says it all already.
        case nothingToAdd
        /// The backend doesn't write drafts, or not for this user.
        case unavailable
        /// Witly is switched off in the chat.
        case off
        case outOfCredits
        case offline
        case failed
        
        /// Whether asking again could help.
        var canRetry: Bool {
            self == .offline || self == .failed
        }
    }
    
    private struct Draft {
        let text: String
        /// Everything in the box before it was added.
        let before: String
    }
    
    let note: WitlyKnowsNote
    var text: String
    private(set) var isSaving = false
    private(set) var isGenerating = false
    private(set) var saveProblem: SaveProblem?
    private(set) var draftProblem: DraftProblem?
    
    /// What is saved now.
    private var saved: String
    /// What Witly wrote last.
    private var draft: Draft?
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    
    init(note: WitlyKnowsNote, saved: String, loader: WitlyKnowsLoader) {
        self.note = note
        self.saved = saved
        self.loader = loader
        text = saved
    }
    
    // MARK: - Saving
    
    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    var hasChanges: Bool {
        trimmedText != saved
    }
    
    var length: Int {
        WitlyKnowsLoader.length(of: trimmedText)
    }
    
    /// An empty text can be saved too, which deletes what was there.
    var canSave: Bool {
        hasChanges && !isSaving && !isGenerating && length <= WitlyKnowsNote.maxLength
    }
    
    /// For a button that stays above the cover: nothing is saved while the lock is closed.
    func canSave(behind lock: WitlyKnowsLock) -> Bool {
        canSave && !lock.isCovered
    }
    
    /// What was saved, or nil when it wasn't. Then everything the user typed is still in the box.
    func save() async -> String? {
        guard canSave else { return nil }
        let new = trimmedText
        isSaving = true
        saveProblem = nil
        defer { isSaving = false }
        do {
            try await loader.save(new, as: note, over: saved)
            saved = new
            return new
        } catch WitlyKnowsSaveError.addedElsewhere(let rows, let current) {
            saved = current
            text = Self.join(text, rows.joined(separator: "\n"))
            saveProblem = .addedElsewhere
        } catch {
            // Never the error itself, which could quote the text.
            WitlyLog.warning("knows: saving failed: \(type(of: error))")
            saveProblem = .failed
        }
        return nil
    }
    
    // MARK: - Drafts
    
    /// Whether Witly is off in the chat that the text is about.
    var isOff: Bool {
        note.roomID.map(loader.chatsOff.isOff) ?? false
    }
    
    /// Witly has no drafts for the user's rules.
    var canGenerate: Bool {
        note.kind != .instructions && !isOff
    }
    
    var hasDraft: Bool {
        draft != nil
    }
    
    /// Whether the box says anything about drafts. Once Witly is off in the chat, only because the last try found that out.
    var showsDrafts: Bool {
        canGenerate || draftProblem == .off
    }
    
    /// Whether to offer a draft, the first one or another.
    var offersDraft: Bool {
        canGenerate && draftProblem?.canRetry != false
    }
    
    /// Also when there can't be another draft: what Witly wrote can always be taken out.
    var offersStartBlank: Bool {
        showsDrafts && hasDraft
    }
    
    /// Adds a draft below what is in the box. Another one takes the place of the last, as long as the user left that as it was.
    func generate() async {
        guard canGenerate, !isGenerating, !isSaving else { return }
        isGenerating = true
        draftProblem = nil
        defer { isGenerating = false }
        do {
            let new = try await loader.draft(of: note)
            guard !new.isEmpty else {
                draftProblem = saved.isEmpty ? .notEnoughKnown : .nothingToAdd
                return
            }
            if let draft, let range = text.range(of: draft.text, options: .backwards) {
                text.replaceSubrange(range, with: new)
                self.draft = .init(text: new, before: draft.before)
            } else {
                draft = .init(text: new, before: text)
                text = Self.join(text, new)
            }
        } catch {
            WitlyLog.warning("knows: no draft: \(type(of: error))")
            draftProblem = problem(for: error)
        }
    }
    
    /// Takes out what Witly wrote. What the user typed around it stays.
    func startBlank() {
        guard let draft else { return }
        if let range = text.range(of: draft.text, options: .backwards) {
            text.removeSubrange(range)
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            text = draft.before
        }
        self.draft = nil
        draftProblem = nil
    }
    
    private func problem(for error: Error) -> DraftProblem {
        if (error as? AGChatAPIError)?.code == "witly_off", let roomID = note.roomID {
            loader.chatsOff.changed(roomID, isOff: true)
            return .off
        }
        if (error as? URLError)?.isWitlyOffline == true {
            return .offline
        }
        return switch (error as? AGChatAPIError)?.status {
        case 409: saved.isEmpty ? .notEnoughKnown : .nothingToAdd
        case 404, 503: .unavailable
        case 402: .outOfCredits
        default: .failed
        }
    }
    
    private static func join(_ first: String, _ second: String) -> String {
        let first = first.trimmingCharacters(in: .whitespacesAndNewlines)
        return first.isEmpty ? second : first + "\n" + second
    }
}
