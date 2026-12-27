//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Observation
import SwiftUI

/// Adds, changes and removes the user's own lines on one card. What Witly worked out can't be changed.
///
/// A change is saved at once, and can be undone for a few seconds.
@Observable
final class WitlyKnowsEditor {
    typealias Section = WitlyKnowsCardModel.Section
    
    /// The line that is open for typing.
    struct Edit: Equatable {
        let section: Section
        /// Nil for a new line.
        var line: WitlyKnowsLine?
        var text = ""
        var isSaving = false
    }
    
    enum Message: Equatable {
        case saved(count: Int)
        case removed
        case failed
    }
    
    private struct Undo {
        let section: Section
        let note: WitlyKnowsNote
        let change: WitlyKnowsChange
    }
    
    private(set) var edit: Edit?
    private(set) var message: Message?
    private(set) var canUndo = false
    
    @ObservationIgnored private let subject: WitlyKnowsSubject
    @ObservationIgnored private let loader: WitlyKnowsLoader
    @ObservationIgnored private let messageDuration: Duration
    @ObservationIgnored private var undoable: Undo? {
        didSet { canUndo = undoable != nil }
    }
    
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    /// The user's own lines on the card now, and what to do with new ones.
    @ObservationIgnored var ownLines: (Section) -> [WitlyKnowsLine] = { _ in [] }
    @ObservationIgnored var onChange: (Section, [WitlyKnowsLine]) -> Void = { _, _ in }
    
    init(subject: WitlyKnowsSubject, loader: WitlyKnowsLoader, messageDuration: Duration = .seconds(5)) {
        self.subject = subject
        self.loader = loader
        self.messageDuration = messageDuration
    }
    
    /// Whether the user can write in a section. The backend has no rules for one chat.
    func canEdit(_ section: Section) -> Bool {
        note(for: section) != nil
    }
    
    // MARK: - Typing
    
    func isEditing(_ line: WitlyKnowsLine) -> Bool {
        edit?.line?.id == line.id
    }
    
    func isAdding(to section: Section) -> Bool {
        edit.map { $0.section == section && $0.line == nil } ?? false
    }
    
    func change(_ line: WitlyKnowsLine, in section: Section) async {
        guard line.origin == .own, await finish() else { return }
        edit = .init(section: section, line: line, text: line.text)
    }
    
    func add(to section: Section) async {
        guard canEdit(section), await finish() else { return }
        edit = .init(section: section)
    }
    
    /// A line has no line breaks, so the return key means done.
    func setText(_ text: String) {
        guard edit?.isSaving == false else { return }
        edit?.text = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        if text.contains(where: \.isNewline) {
            Task { await finish() }
        }
    }
    
    /// Saves the line that is open. It stays open with what was typed when that fails.
    @discardableResult
    func finish() async -> Bool {
        guard let edit else { return true }
        guard !edit.isSaving else { return false }
        let text = edit.text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if text == (edit.line?.text ?? "") {
            self.edit = nil
            return true
        }
        if let line = edit.line, text.isEmpty {
            return await remove(line, in: edit.section)
        }
        
        self.edit?.isSaving = true
        let isSaved = await save(in: edit.section, message: .saved(count: 1)) { lines in
            var lines = lines
            if let old = edit.line, let index = lines.firstIndex(of: old.text) {
                lines[index] = text
            } else {
                lines.append(text)
            }
            return lines
        }
        if isSaved {
            self.edit = nil
        } else {
            self.edit?.isSaving = false
        }
        return isSaved
    }
    
    // MARK: - Changing
    
    @discardableResult
    func remove(_ line: WitlyKnowsLine, in section: Section) async -> Bool {
        if isEditing(line) {
            edit = nil
        }
        return await save(in: section, message: .removed) { lines in
            var lines = lines
            if let index = lines.firstIndex(of: line.text) {
                lines.remove(at: index)
            }
            return lines
        }
    }
    
    func undo() async {
        guard let undoable else { return }
        show(nil)
        await save(in: undoable.section, message: nil) { lines in
            // Never puts an old text over something written since.
            guard lines == undoable.change.after else { throw WitlyKnowsSaveError.changedElsewhere }
            return undoable.change.before
        }
    }
    
    // MARK: - Length
    
    /// How long the text on the backend gets with the line that is open.
    var editLength: Int {
        guard let edit else { return 0 }
        return Self.length(ownLines(edit.section).filter { $0.id != edit.line?.id }.map(\.text) + [edit.text])
    }
    
    /// As the backend counts them.
    static func length(_ lines: [String]) -> Int {
        lines.joined(separator: "\n").unicodeScalars.count
    }
    
    // MARK: - Saving
    
    @discardableResult
    func save(in section: Section, message: Message?, _ change: @escaping ([String]) throws -> [String]) async -> Bool {
        guard let note = note(for: section) else { return false }
        do {
            let saved = try await loader.change(note, change)
            onChange(section, saved.lines)
            show(message, undo: message == nil || saved.before == saved.after ? nil : .init(section: section, note: note, change: saved))
            return true
        } catch {
            // Never the error itself, which could quote a line.
            WitlyLog.warning("knows: saving failed: \(type(of: error))")
            show(.failed)
            return false
        }
    }
    
    private func note(for section: Section) -> WitlyKnowsNote? {
        switch (section, subject) {
        case (.about, .you): .init(kind: .aboutMe)
        case (.rules, .you): .init(kind: .instructions)
        case (.about, .chat(let roomID)): .init(kind: .chat, roomID: roomID)
        case (.rules, .chat): nil
        }
    }
    
    private func show(_ message: Message?, undo: Undo? = nil) {
        messageTask?.cancel()
        self.message = message
        undoable = undo
        guard let message else { return }
        AccessibilityNotification.Announcement(message.text).post()
        messageTask = Task { [weak self, messageDuration] in
            try? await Task.sleep(for: messageDuration)
            guard !Task.isCancelled else { return }
            self?.show(nil)
        }
    }
}

extension WitlyKnowsEditor.Message {
    var text: String {
        switch self {
        case .saved(let count) where count > 1: UntranslatedL10n.screenWitlyKnowsSavedCount(count)
        case .saved: UntranslatedL10n.screenWitlyKnowsSaved
        case .removed: UntranslatedL10n.screenWitlyKnowsRemoved
        case .failed: UntranslatedL10n.screenWitlyKnowsSaveFailed
        }
    }
}
