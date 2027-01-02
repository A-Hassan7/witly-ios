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
    /// The server doesn't answer, and the set-up goes on by itself once it does. The user can leave as soon as it takes long.
    case paused(isTakingLong: Bool)
    /// Another attempt follows by itself, and the page goes on if that works. Not for an account that is being deleted.
    case failed(WitlySetupFailure)
}

enum WitlyOnboardingAccountSetupViewAction {
    case tryAgain
    case logOut
}
