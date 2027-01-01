//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// A new recovery code, in a sheet as in the app. It has more in it than any other page with its buttons at the lower edge.
final class WitlyMadeUpNewRecoveryCodeScreen: WitlyMadeUpScreen {
    private let viewModel: SecureBackupRecoveryKeyScreenViewModel = {
        let controller = SecureBackupControllerMock(.init(recoveryState: .disabled))
        controller.generateRecoveryKeyReturnValue = "EsTM njec uHYA yHmh dQdW Nj4o bNRU 9jMN XGMc KUNM UFr5 R8GY"
        return .init(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(), isModallyPresented: true)
    }()
    
    override class var name: String {
        "newRecoveryCode"
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) { [viewModel] in
            ElementNavigationStack {
                SecureBackupRecoveryKeyScreen(context: viewModel.context)
            }
        })
    }
}

/// Before the backup of the keys is deleted. The red button asks once more, and "Cancel" closes it.
final class WitlyMadeUpDeleteBackupScreen: WitlyMadeUpScreen {
    private let viewModel = SecureBackupKeyBackupScreenViewModel(secureBackupController: SecureBackupControllerMock(.init()),
                                                                 userIndicatorController: UserIndicatorControllerMock())
    
    override class var name: String {
        "deleteBackup"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [viewModel] close in
            ElementNavigationStack {
                SecureBackupKeyBackupScreen(context: viewModel.context)
            }
            .onReceive(viewModel.actions) { _ in close() }
        })
    }
}

/// The reset of the encryption. "Continue" asks once more, and nothing is reset.
final class WitlyMadeUpEncryptionResetScreen: WitlyMadeUpScreen {
    private let viewModel = EncryptionResetScreenViewModel(clientProxy: ClientProxyMock(.init()), mode: .hasConfirmationOptions,
                                                           userIndicatorController: UserIndicatorControllerMock())
    
    override class var name: String {
        "encryptionReset"
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) { [viewModel] in
            ElementNavigationStack {
                EncryptionResetScreen(context: viewModel.context)
            }
        })
    }
}

/// A code of the user's that this phone doesn't have, to be typed in.
final class WitlyMadeUpEnterRecoveryCodeScreen: WitlyMadeUpScreen {
    private let viewModel = SecureBackupRecoveryKeyScreenViewModel(secureBackupController: SecureBackupControllerMock(.init(recoveryState: .incomplete)),
                                                                   userIndicatorController: UserIndicatorControllerMock(), isModallyPresented: true)
    
    override class var name: String {
        "enterRecoveryCode"
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) { [viewModel] in
            ElementNavigationStack {
                SecureBackupRecoveryKeyScreen(context: viewModel.context)
            }
        })
    }
}

/// The emojis of another device, to be compared. "They match" confirms a made-up one.
final class WitlyMadeUpCompareEmojisScreen: WitlyMadeUpScreen {
    private let viewModel = SessionVerificationScreenViewModel(sessionVerificationControllerProxy: SessionVerificationControllerProxyMock.configureMock(),
                                                               flow: .deviceInitiator,
                                                               userSession: UserSessionMock(.init()),
                                                               verificationState: .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis))
    
    override class var name: String {
        "compareEmojis"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [viewModel] _ in
            ElementNavigationStack {
                SessionVerificationScreen(context: viewModel.context)
            }
        })
    }
}

/// The password for the reset of the encryption. It opens with the keyboard. "Reset identity" only closes it.
final class WitlyMadeUpEncryptionResetPasswordScreen: WitlyMadeUpScreen {
    private let viewModel = EncryptionResetPasswordScreenViewModel(passwordPublisher: .init())
    
    override class var name: String {
        "encryptionResetPassword"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [viewModel] close in
            ElementNavigationStack {
                EncryptionResetPasswordScreen(context: viewModel.context)
            }
            .onReceive(viewModel.actionsPublisher) { _ in close() }
        })
    }
}

/// The page that asks for the PIN, a full page as in the app.
class WitlyMadeUpEnterPINScreen: WitlyMadeUpScreen {
    private lazy var viewModel = AppLockScreenViewModel(appLockService: AppLockServiceMock.mock(), mode: mode)
    
    var mode: AppLockScreenMode {
        .appUnlock
    }
    
    override class var name: String {
        "enterPIN"
    }
    
    override var view: AnyView {
        AnyView(ElementNavigationStack { [viewModel] in
            AppLockScreen(context: viewModel.context)
        })
    }
}

/// The same before What Witly knows, with an X at the top.
final class WitlyMadeUpEnterPINToKnowScreen: WitlyMadeUpEnterPINScreen {
    override class var name: String {
        "enterPINToKnow"
    }
    
    override var mode: AppLockScreenMode {
        .verifyDeviceOwner
    }
}
#endif
