//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

enum WitlyOnboardingAccountSetupViewModelAction: Equatable {
    /// The account is ready.
    case finished
    case logOut
}

struct WitlyOnboardingAccountSetupViewState: BindableState {
    var phase = WitlyAccountSetupPhase.working
}

nonisolated enum WitlyAccountSetupPhase: Equatable {
    case working
    /// Still working, and the user can leave.
    case takingLong
    /// Another attempt follows by itself, and the page goes on if that works.
    case failed(WitlySetupFailure)
    
    var isFailed: Bool {
        if case .failed = self {
            true
        } else {
            false
        }
    }
}

enum WitlyOnboardingAccountSetupViewAction {
    case tryAgain
    case logOut
}
