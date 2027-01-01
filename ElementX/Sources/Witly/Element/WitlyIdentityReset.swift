//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

/// WITLY SEAM (identity-reset): Element's reset of the identity can't be finished in Witly, so nothing offers it for now.
/// The one exception is `WitlyMissingIdentity.needsReset`.
/// Witly's own replaces this: delete the type, and the compiler shows every place that closed a way in.
nonisolated enum WitlyIdentityReset {
    static let isOffered = false
    
    /// Asked right before the reset starts, as it can't be finished if the account has an identity by then: the homeserver
    /// asks for a password first. `false` too when the homeserver doesn't say.
    @MainActor
    static func mayStart(for clientProxy: ClientProxyProtocol) async -> Bool {
        if isOffered {
            return true
        }
        return await (clientProxy as? ClientProxy)?.witlyFirstDeviceRecovery?.missingIdentity.isIdentityMissing() ?? false
    }
    
    /// Element's page says that nothing is lost when the account has no encrypted chats. Here the reset is only offered
    /// because a message backup or recovery would go, so the page always says what is lost.
    @MainActor
    static func mode(hasConfirmationOptions: Bool, hasEncryptedRooms: @MainActor () async -> Bool) async -> EncryptionResetScreenMode {
        await .init(hasConfirmationOptions: hasConfirmationOptions) {
            guard isOffered else { return true }
            return await hasEncryptedRooms()
        }
    }
}

/// What the page "Confirm your digital identity" found and did by itself.
nonisolated enum WitlyMissingIdentity {
    /// The account has an identity, or that isn't clear, or making one or finishing the sign-up failed for now.
    case notMissing
    /// It has one. Finishing this phone's sign-up was tried just now, and can never work (`WitlyFirstDeviceRecovery.canNeverFinish()`).
    case cannotFinish
    /// It has the one that this phone made, and now the device is signed (`WitlyFirstDeviceRecovery.finishSignUp()`).
    /// The SDK reports it as confirmed soon after.
    case signedDevice
    /// The SDK reports the device as confirmed soon after.
    case replaced
    /// There is none, but a message backup or recovery would go that this phone can't open. Only the user can decide that.
    /// The page never gets here with recovery set up: it offers the recovery key and doesn't look.
    /// Element's reset works here, as the homeserver only asks for a password when it has an identity.
    case needsReset
}

/// Whether there is anything that could confirm this device: a recovery code, or another confirmed device.
nonisolated enum WitlyIdentityWayIn {
    /// The homeserver clearly says that there is neither.
    case nothing
    /// Neither, but this phone made the identity or has a sign-up or repair to finish. That may work at the next try, or never.
    case onlyThisPhone
    case possible
    case noAnswer
    
    /// The SDK's own answers come from the phone once it knows the identity, so they can be old.
    @MainActor
    static func look(for clientProxy: ClientProxyProtocol) async -> WitlyIdentityWayIn {
        guard let recovery = (clientProxy as? ClientProxy)?.witlyFirstDeviceRecovery else { return .possible }
        let look = ExpiringTaskRunner { await recovery.wayIn() }
        return await (try? look.run(timeout: .seconds(10))) ?? .noAnswer
    }
}

@MainActor
extension WitlyMissingIdentity {
    /// Never at the same time as the recovery set-up, which starts as soon as the device is confirmed. It would wait 10 seconds
    /// if it found this running, so this looks first, as an identity is only rarely missing.
    static func replace(for clientProxy: ClientProxyProtocol) async -> WitlyMissingIdentity {
        guard let clientProxy = clientProxy as? ClientProxy, let recovery = clientProxy.witlyFirstDeviceRecovery,
              let controller = clientProxy.secureBackupController as? SecureBackupController else { return .notMissing }
        return await replace(with: recovery, controller: controller)
    }
    
    /// Not private, for the tests.
    static func replace(with recovery: WitlyFirstDeviceRecovery, controller: SecureBackupController) async -> WitlyMissingIdentity {
        let isMissing = await recovery.missingIdentity.isIdentityMissing()
        guard isMissing || recovery.isUnfinished else { return .notMissing }
        var outcome = WitlyMissingIdentity.notMissing
        var wasTried = false // Not while another set-up is running.
        // An identity alone makes no code, so nothing changes about what is said of the code. Finishing the sign-up does.
        _ = await controller.witlySetUpRecovery(isFirstTry: !isMissing && !recovery.isPending) {
            wasTried = true
            if isMissing {
                outcome = await recovery.missingIdentity.run()
            } else if await recovery.finishSignUp() {
                outcome = .signedDevice
            }
            return outcome != .notMissing
        }
        if outcome == .notMissing, wasTried, !isMissing, await recovery.canNeverFinish() {
            return .cannotFinish
        }
        return outcome
    }
}
