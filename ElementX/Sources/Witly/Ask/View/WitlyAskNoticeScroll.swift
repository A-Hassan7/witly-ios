//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

/// Decides when `WitlyAskPage` scrolls to "No signal". One scroll can stop too early: when the notice has no height yet, or the
/// question is still scrolling in. So it goes on until the notice has been in view once. After that all scrolling is the user's.
nonisolated struct WitlyAskNoticeScroll {
    /// In case the end never counts as in view.
    static let maxTries = 5
    
    private var triesLeft = 0
    
    mutating func start() {
        triesLeft = Self.maxTries
    }
    
    mutating func stop() {
        triesLeft = 0
    }
    
    /// Whether to scroll now. Ask again whenever one of these changes.
    mutating func shouldScroll(hasNoticeHeight: Bool, isEndHidden: Bool, isIdle: Bool) -> Bool {
        guard triesLeft > 0, hasNoticeHeight, isIdle else { return false }
        guard isEndHidden else {
            stop()
            return false
        }
        triesLeft -= 1
        return true
    }
}
