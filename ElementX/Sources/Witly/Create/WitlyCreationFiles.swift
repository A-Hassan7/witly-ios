//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import os

/// The images and videos the app has downloaded, the marked copies made of them, and popular memes and GIFs on their way into a
/// chat. They belong to the signed-in account and go with it.
final nonisolated class WitlyCreationFiles: Sendable {
    static let shared = WitlyCreationFiles(directory: .temporaryDirectory)
    
    let downloads: URL
    let markedCopies: URL
    let popular: URL
    /// Goes up when everything is removed, so that a file that was still on its way isn't kept.
    private let rounds = OSAllocatedUnfairLock(initialState: 0)
    
    var round: Int {
        rounds.withLock { $0 }
    }
    
    init(directory: URL) {
        downloads = directory.appending(component: "witly-creations")
        markedCopies = directory.appending(component: "witly-marked")
        popular = directory.appending(component: "witly-popular")
    }
    
    /// Hands a new file on, or removes it when its account has left since `round`.
    func keep(_ file: URL, from round: Int) throws -> URL {
        guard round == self.round else {
            try? FileManager.default.removeItem(at: file)
            throw CancellationError()
        }
        return file
    }
    
    func removeAll() {
        rounds.withLock { $0 += 1 }
        for folder in [downloads, markedCopies, popular] where FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) {
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                WitlyLog.error("create: couldn't remove the files: \(type(of: error))")
            }
        }
    }
}
