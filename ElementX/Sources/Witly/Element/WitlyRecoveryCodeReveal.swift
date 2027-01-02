//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// Decides whether Settings offers "Show Witly recovery code", and which code it shows.
///
/// Any confirmed device may show it, also after a new sign-in, as long as the phone holds a code that isn't outdated.
@MainActor @Observable
final class WitlyRecoveryCodeReveal {
    private let client: ClientProxyProtocol
    private let savedCode: WitlySavedRecoveryCode?
    private let needsBackup: Bool
    private var hasCode: Bool
    private var isOutdated = false
    /// Counts the checks. A view that reads it asks again after each, as the publishers in `isOffered` can't be observed.
    private var checks = 0
    @ObservationIgnored private var cancellable: AnyCancellable?
    
    /// - Parameter needsBackup: false only where the page says that it can't check the backup. The code is still compared with the server's before it shows.
    init(client: ClientProxyProtocol, savedCode: WitlySavedRecoveryCode?, needsBackup: Bool = true) {
        self.needsBackup = needsBackup
        self.client = client
        self.savedCode = savedCode
        hasCode = savedCode?.hasCode == true
        
        // Not only when the row appears: while it isn't offered there is no row, also once a new code is saved.
        cancellable = Publishers.Merge3(client.secureBackupController.recoveryState.dropFirst().map { _ in },
                                        client.secureBackupController.keyBackupState.dropFirst().map { _ in },
                                        client.verificationStatePublisher.dropFirst().map { _ in })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                Task { await self?.refresh() }
            }
    }
    
    var isOffered: Bool {
        _ = checks
        return hasCode && !isOutdated
            && client.verificationStatePublisher.value == .verified
            && client.secureBackupController.recoveryState.value == .enabled
            && isBackupRight(client.secureBackupController.keyBackupState.value)
            && client.secureBackupController.witlyUnclearCode == nil // Nobody writes down the wrong one.
    }
    
    func isBackupRight(_ state: SecureBackupKeyBackupState) -> Bool {
        state == .enabled || (!needsBackup && state == .unknown)
    }
    
    /// Without an answer, as when offline, the row stays: showing the code asks again and then says what to do.
    func refresh() async {
        guard let savedCode else { return }
        checks += 1
        let check = checks
        hasCode = savedCode.hasCode
        let isOutdated = await savedCode.current() == .outdated
        // The answer about an older code can come last.
        guard check == checks, !Task.isCancelled else { return }
        self.isOutdated = isOutdated
    }
    
    /// Only after the user's Face ID or passcode. Asks the homeserver again, as the key may have been changed meanwhile.
    func codeToShow() async -> WitlyRecoveryCode? {
        guard isOffered, case .works(let code) = await savedCode?.current(), isOffered else { return nil }
        return code
    }
}
