//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Foundation

enum ReportContentScreenViewModelAction: Equatable {
    case cancel
    case submitStarted
    case witlyBlocked(WitlyBlocking.Change) // WITLY SEAM (real block)
    case witlyBlockedOnlyInWitly // WITLY SEAM (real block)
    case submitFinished
    case submitFailed(message: String)
}

struct ReportContentScreenViewState: BindableState {
    var witlyBlockHint = L10n.screenReportContentBlockUserHint // WITLY SEAM (real block)
    var bindings: ReportContentScreenViewStateBindings
}

struct ReportContentScreenViewStateBindings {
    var reasonText: String
    var ignoreUser: Bool
    var witlyAlert: AlertInfo<String>? // WITLY SEAM (real block)
}

enum ReportContentScreenViewAction {
    case cancel
    case submit
}
