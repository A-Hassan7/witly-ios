//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What was typed to Ask Witly and not sent, so that closing the app doesn't lose it, as in a chat. One text for each place it is asked in.
///
/// It is one small file per account on this iPhone only: in no backup, not synced and never sent anywhere. A text leaves it once it is
/// sent or emptied, and that of a chat also when Witly is switched off there. All go when the user makes Witly forget, deletes all past
/// questions, signs out or deletes the app.
final class WitlyAskDrafts {
    /// The folder of the app itself, beside its chats.
    static var directory: URL {
        .applicationSupportBaseDirectory.appending(component: "WitlyAskDrafts", directoryHint: .isDirectory)
    }
    
    /// Those in use, so that a sign-out reaches them.
    private static let open = NSHashTable<WitlyAskDrafts>.weakObjects()
    
    private let userID: String
    private let directory: URL?
    private var texts: [String: String]
    /// Its account has signed out, so nothing is kept any more.
    private var isClosed = false
    
    /// - Parameters:
    ///   - userID: the account they belong to.
    ///   - directory: where they are kept, nil for only in memory.
    init(userID: String = "", directory: URL? = nil) {
        self.userID = userID
        self.directory = directory
        texts = directory.flatMap { try? Data(contentsOf: Self.file(of: userID, in: $0)) }
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        Self.open.add(self)
    }
    
    /// At a sign-out. A page that is still open can't bring anything back.
    static func remove(userID: String, from directory: URL) {
        for drafts in open.allObjects where drafts.userID == userID {
            drafts.isClosed = true
            drafts.texts = [:]
        }
        removeFile(of: userID, in: directory)
    }
    
    func text(for scope: WitlyAskScope) -> String {
        texts[Self.key(scope)] ?? ""
    }
    
    /// At every change, as the app can be closed at any time.
    func keep(_ text: String, for scope: WitlyAskScope) {
        guard !isClosed, text != self.text(for: scope) else { return }
        texts[Self.key(scope)] = text.isEmpty ? nil : text
        save()
    }
    
    func remove(roomID: String) {
        keep("", for: .room(id: roomID))
    }
    
    /// Also a file that couldn't be read.
    func removeAll() {
        texts = [:]
        save()
    }
    
    private func save() {
        guard let directory, !isClosed else { return }
        guard !texts.isEmpty else {
            Self.removeFile(of: userID, in: directory)
            return
        }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(texts).write(to: Self.file(of: userID, in: directory),
                                                  options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            WitlyLog.error("ask: couldn't keep what was typed: \(type(of: error))")
        }
    }
    
    private static func removeFile(of userID: String, in directory: URL) {
        let file = file(of: userID, in: directory)
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return }
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            WitlyLog.error("ask: couldn't remove what was typed: \(type(of: error))")
        }
    }
    
    private static func file(of userID: String, in directory: URL) -> URL {
        directory.appending(component: "\(Data(userID.utf8).map { String(format: "%02x", $0) }.joined()).json")
    }
    
    private static func key(_ scope: WitlyAskScope) -> String {
        scope.roomID ?? ""
    }
}
