//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

nonisolated extension URLSession {
    /// For every request to Witly's own services. `URLSession.shared` keeps answers in a cache on disk; this one keeps nothing.
    static let witly = URLSession(configuration: .witly)
}

nonisolated extension URLSessionConfiguration {
    /// A new one each time, to change where needed.
    static var witly: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        #if DEBUG
        if WitlyMadeUp.isShown {
            configuration.protocolClasses = [WitlyMadeUpServer.self]
        }
        #endif
        return configuration
    }
}

/// Empties the cache on disk that `URLSession.shared` uses: at every logout, and once after an update.
@MainActor
struct WitlySharedCache {
    static let clearedKey = "witlySharedCacheCleared"
    
    var cache = URLCache.shared
    var defaults = UserDefaults.standard
    /// The system empties the files in the background, which takes a moment.
    var settlingTime = Duration.seconds(10)
    
    func clear() {
        cache.removeAllCachedResponses()
    }
    
    /// Remembered only after `settlingTime`: if the app is closed before, the next start does it again.
    @discardableResult
    func clearOnce() -> Task<Void, Never>? {
        guard !defaults.bool(forKey: Self.clearedKey) else { return nil }
        clear()
        return Task {
            guard await (try? Task.sleep(for: settlingTime)) != nil else { return }
            defaults.set(true, forKey: Self.clearedKey)
        }
    }
}
