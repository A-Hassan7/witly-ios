//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Tells when Element's media preview has really sent a file that Witly handed to it. Opening the preview isn't sending yet.
enum WitlySentFiles {
    private static var waiting: [URL: () -> Void] = [:]
    
    static func whenSent(_ file: URL, _ action: @escaping () -> Void) {
        waiting[file] = action
    }
    
    /// Called by `MediaUploadPreviewScreenViewModel`, for any files.
    static func sent(_ files: [URL]) {
        files.forEach { waiting.removeValue(forKey: $0)?() }
    }
    
    /// At a sign-out, those that were never sent.
    static func forgetAll() {
        waiting = [:]
    }
}
