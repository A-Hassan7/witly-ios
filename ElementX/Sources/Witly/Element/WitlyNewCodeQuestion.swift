//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What is asked before a new recovery code is made. The one before it stops working at that tap, and there is no way back.
nonisolated enum WitlyNewCodeQuestion {
    case replacesCode
    /// Nobody can tell whether there is a code that works.
    case mayReplaceCode
    
    /// Nil when there is no code that works, so nothing is lost: none was made yet, or the server has lost the backup.
    /// - Parameters:
    ///   - isCodeCertain: whether somebody is known to have the code that there is.
    ///   - isMadeWhenIncomplete: otherwise an incomplete recovery leads to the field for the code from before.
    @MainActor
    init?(_ controller: SecureBackupControllerProtocol, isCodeCertain: Bool, isMadeWhenIncomplete: Bool = false) {
        guard controller.witlyIsBackupLost != true else { return nil }
        switch controller.recoveryState.value {
        case .disabled:
            return nil
        case .incomplete where !isMadeWhenIncomplete:
            return nil
        case .enabled where isCodeCertain && controller.witlyIsBackupLost == false:
            self = .replacesCode
        case .enabled, .incomplete, .unknown, .settingUp:
            self = .mayReplaceCode
        }
    }
    
    /// - Parameter isChange: as the button of Element's page says it.
    @MainActor
    func alert<ID: Hashable>(id: ID, isChange: Bool, make: @escaping () -> Void) -> AlertInfo<ID> {
        .init(id: id,
              title: isChange ? UntranslatedL10n.screenWitlyNewCodeQuestionChangeTitle : UntranslatedL10n.screenWitlyNewCodeQuestionTitle,
              message: self == .replacesCode ? UntranslatedL10n.screenWitlyNewCodeQuestionMessage : UntranslatedL10n.screenWitlyNewCodeQuestionMaybeMessage,
              primaryButton: .init(title: isChange ? L10n.screenChatBackupRecoveryActionChange : UntranslatedL10n.screenWitlySecurityNewCode, action: make),
              secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil))
    }
}
