//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The homeserver has no message backup any more, and nobody switched it off. What the page Recovery code says then, and what it offers first.
nonisolated enum WitlyLostBackup: Equatable {
    /// The code from before starts the backup again, so entering it comes first. A new one would end it.
    case hasCode
    /// The app can't tell whether anybody has a code that works.
    case unsure
    /// There never was one.
    case noCode
    
    nonisolated enum Button {
        case enterCode, newCode
    }
    
    /// Nil while there is a backup, while it is switched off, and without a clear answer.
    /// - Parameters:
    ///   - isCodeCertain: whether somebody is known to have the code that there is.
    ///   - isGoneFromServer: whether the homeserver has just said that it has none. Without a code `witlyIsBackupLost` says nothing about that.
    @MainActor
    init?(_ controller: SecureBackupControllerProtocol, isCodeCertain: Bool, isGoneFromServer: Bool = false) {
        if controller.witlyIsBackupLost == true {
            self = isCodeCertain && controller.witlyUnclearCode == nil ? .hasCode : .unsure
        } else if isGoneFromServer, controller.recoveryState.value == .disabled, controller.keyBackupState.value == .unknown,
                  controller.witlyIsBackupSwitchedOff == false, (controller as? SecureBackupController)?.witlyIsOnFirstTry != true {
            self = .noCode
        } else {
            return nil
        }
    }
    
    @MainActor
    var title: String {
        UntranslatedL10n.screenWitlyLogoutNoBackupTitle
    }
    
    @MainActor
    var message: String {
        self == .hasCode ? UntranslatedL10n.screenWitlySecurityLostBackupMessage : UntranslatedL10n.screenWitlySecurityLostBackupNoCodeMessage
    }
    
    /// The main one first.
    var buttons: [Button] {
        switch self {
        case .hasCode: [.enterCode, .newCode]
        case .unsure: [.newCode, .enterCode]
        case .noCode: [.newCode]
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
