//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

/// WITLY SEAM (identity-reset): Element's reset of the identity can't be finished in Witly, so nothing offers it for now.
/// Witly's own replaces this: delete the type, and the compiler shows every place that closed a way in.
nonisolated enum WitlyIdentityReset {
    static let isOffered = false
}
