//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// No backup runs here, and nobody switched it off: the homeserver has lost it, or has one that this phone doesn't use. What the page Recovery code
/// says then, and what it offers first. The notices say it only of a lost one.
nonisolated enum WitlyLostBackup: Equatable {
    /// The code from before starts the backup again, so entering it comes first. A new one would end it.
    case hasCode
    /// The app can't tell whether anybody has a code that works.
    case unsure
    /// There never was one.
    case noCode
    /// The homeserver has a backup that this phone doesn't use. Only the code opens it: while there is one the SDK makes no new code.
    case unused
    
    nonisolated enum Button {
        case enterCode, newCode
    }
    
    /// Nil while there is a backup, while it is switched off, and without a clear answer.
    /// - Parameters:
    ///   - isCodeCertain: whether somebody is known to have the code that there is.
    ///   - includesUnused: for the page: also if the homeserver has a backup that this phone doesn't use, as after another phone has started it again.
    ///     The code opens it here.
    @MainActor
    init?(_ controller: SecureBackupControllerProtocol, isCodeCertain: Bool, includesUnused: Bool = false) {
        // Once the phone has noticed that the backup was gone its recovery stays incomplete. A code in doubt has words of its own there.
        let needsOnlyCode = switch controller.recoveryState.value {
        case .enabled: true
        case .incomplete: isCodeCertain && controller.witlyUnclearCode == nil
        case .disabled, .settingUp, .unknown: false
        }
        let isUnused = includesUnused && needsOnlyCode && controller.witlyHasBackupOnServer == true && controller.keyBackupState.value == .unknown
        if controller.witlyIsBackupLost == true {
            self = isCodeCertain && controller.witlyUnclearCode == nil ? .hasCode : .unsure
        } else if isUnused {
            self = .unused
            // Without a code `witlyIsBackupLost` says nothing about it.
        } else if controller.witlyHasBackupOnServer == false, controller.recoveryState.value == .disabled, controller.keyBackupState.value == .unknown,
                  controller.witlyIsBackupSwitchedOff == false, (controller as? SecureBackupController)?.witlyKnowsChoiceFromServer != false,
                  (controller as? SecureBackupController)?.witlyIsOnFirstTry != true {
            self = .noCode
        } else {
            return nil
        }
    }
    
    @MainActor
    var title: String {
        self == .unused ? UntranslatedL10n.screenWitlySecurityUnusedBackupTitle : UntranslatedL10n.screenWitlyLogoutNoBackupTitle
    }
    
    @MainActor
    var message: String {
        switch self {
        case .hasCode: UntranslatedL10n.screenWitlySecurityLostBackupMessage
        case .unsure, .noCode: UntranslatedL10n.screenWitlySecurityLostBackupNoCodeMessage
        case .unused: UntranslatedL10n.screenWitlySecurityUnusedBackupMessage
        }
    }
    
    /// The main one first.
    var buttons: [Button] {
        switch self {
        case .hasCode: [.enterCode, .newCode]
        case .unsure: [.newCode, .enterCode]
        case .noCode: [.newCode]
        case .unused: [.enterCode]
        }
    }
}

extension WitlyLostBackup.Button {
    @MainActor
    var title: String {
        switch self {
        case .enterCode: UntranslatedL10n.screenWitlySettingsNeedsEnterCode
        case .newCode: UntranslatedL10n.screenWitlySecurityNewCode
        }
    }
    
    var icon: KeyPath<CompoundIcons, Image> {
        self == .enterCode ? \.key : \.restart
    }
    
    var viewAction: SecureBackupScreenViewAction {
        switch self {
        case .enterCode: .witlyEnterCode
        case .newCode: .recoveryKey
        }
    }
    
    @MainActor
    var accessibilityIdentifier: String {
        switch self {
        case .enterCode: "witlyEnterRecoveryCode"
        case .newCode: A11yIdentifiers.secureBackupScreen.recoveryKey
        }
    }
}
