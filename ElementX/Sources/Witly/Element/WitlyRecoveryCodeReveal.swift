//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Decides whether Settings offers "Show Witly recovery code", and which code it shows.
///
/// Any confirmed device may show it, also after a new sign-in, as long as the phone holds a code that isn't outdated.
@MainActor @Observable
final class WitlyRecoveryCodeReveal {
    private let client: ClientProxyProtocol
    private let savedCode: WitlySavedRecoveryCode?
    private var hasCode: Bool
    private var isOutdated = false
    
    init(client: ClientProxyProtocol, savedCode: WitlySavedRecoveryCode?) {
        self.client = client
        self.savedCode = savedCode
        hasCode = savedCode?.hasCode == true
    }
    
    var isOffered: Bool {
        hasCode && !isOutdated
            && client.verificationStatePublisher.value == .verified
            && client.secureBackupController.recoveryState.value == .enabled
            && client.secureBackupController.keyBackupState.value == .enabled
    }
    
    /// Without an answer, as when offline, the row stays: showing the code asks again and then says what to do.
    func refresh() async {
        guard let savedCode else { return }
        hasCode = savedCode.hasCode
        isOutdated = await savedCode.current() == .outdated
    }
    
    /// Only after the user's Face ID or passcode. Asks the homeserver again, as the key may have been changed meanwhile.
    func codeToShow() async -> WitlyRecoveryCode? {
        guard isOffered, case .works(let code) = await savedCode?.current(), isOffered else { return nil }
        return code
    }
}
