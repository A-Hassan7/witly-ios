//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// A new recovery code, in a sheet as in the app. It has more in it than any other page with its buttons at the lower edge.
/// With `WITLY_CODE=offline` the first try has no connection, with `lost` it ends before the answer, and with `unclear` that was so before the page
/// was opened. Each has a code from before, and the second try works. With `found` the answer comes by itself after five seconds.
final class WitlyMadeUpNewRecoveryCodeScreen: WitlyMadeUpScreen {
    private let viewModel: SecureBackupRecoveryKeyScreenViewModel = {
        let firstTry: SecureBackupControllerError? = switch ProcessInfo.witlySetting("WITLY_CODE") {
        case "offline": .witlyNotConnected
        case "lost", "found": .witlyAnswerLost
        case "unclear": .witlyStillChecking
        default: nil
        }
        let code = "EsTM njec uHYA yHmh dQdW Nj4o bNRU 9jMN XGMc KUNM UFr5 R8GY"
        let controller = SecureBackupControllerMock(.init(recoveryState: firstTry == nil ? .disabled : .enabled))
        controller.generateRecoveryKeyReturnValue = code
        if let firstTry {
            controller.activateRecoveryKeyClosure = { [weak controller] in
                controller?.activateRecoveryKeyCallsCount == 1 ? .failure(firstTry) : .success(())
            }
            controller.witlyUnclearCode = .replacesOld
        }
        if ProcessInfo.witlySetting("WITLY_CODE") == "found" {
            let recovery = CurrentValueSubject<SecureBackupRecoveryState, Never>(.enabled)
            controller.recoveryState = recovery.asCurrentValuePublisher()
            Task {
                try? await Task.sleep(for: .seconds(5))
                (controller.witlyUnclearCode, controller.witlyTakenCode) = (nil, code)
                recovery.send(.enabled)
            }
        }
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

private extension ProcessInfo {
    /// What happens to a typed code: `WITLY_CODE=wrong`, `unclear`, `closed` (right, but not for the backup), `old` (it was replaced), or anything else for no connection.
    static var witlyTypedCodeError: SecureBackupControllerError {
        switch witlySetting("WITLY_CODE") {
        case "wrong": .failedConfirmingRecoveryKey
        case "unclear": .witlyCodeUnclear
        case "closed": .witlyBackupStaysClosed
        case "old": .witlyCodeReplaced
        default: .witlyNotConnected
        }
    }
}

/// The check of a typed recovery code, without a connection, so nobody can say anything about the code. `WITLY_CODE` as above.
final class WitlyMadeUpCheckRecoveryCodeScreen: WitlyMadeUpScreen {
    private let viewModel: SecureBackupRecoveryKeyScreenViewModel = {
        let controller = SecureBackupControllerMock(.init())
        controller.checkRecoveryKeyReturnValue = .failure(ProcessInfo.witlyTypedCodeError)
        return .init(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(), isModallyPresented: true, isCheckingKey: true)
    }()
    
    override static var name: String {
        "checkRecoveryCode"
    }
    
    override var view: AnyView {
        WitlyMadeUp.page(SecureBackupRecoveryKeyScreen(context: viewModel.context), keeping: viewModel)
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

/// A code of the user's that this phone doesn't have, to be typed in. It never works, with `WITLY_CODE` as above.
final class WitlyMadeUpEnterRecoveryCodeScreen: WitlyMadeUpScreen {
    private let viewModel: SecureBackupRecoveryKeyScreenViewModel = {
        let controller = SecureBackupControllerMock(.init(recoveryState: .incomplete))
        let error = ProcessInfo.witlyTypedCodeError
        controller.confirmRecoveryKeyClosure = { _ in .failure(error) }
        return .init(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(), isModallyPresented: true)
    }()
    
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

/// The emojis of another device, to be compared. "They match" confirms a made-up one. With `WITLY_EMOJIS=failed` the check has failed, with
/// `asked` on the device that was asked for it, and with `person` it was about another person. "Try again" brings new emojis.
/// With `noAnswer` the page has waited in vain for another device, with `noAnswerPerson` for a person, and "Ask again" brings the emojis.
/// With any setting, also an empty one, the page that isn't in a sheet in the app has its back button.
final class WitlyMadeUpCompareEmojisScreen: WitlyMadeUpScreen {
    private let viewModel = WitlyMadeUpCompareEmojisScreen.makeViewModel()
    
    override class var name: String {
        "compareEmojis"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [viewModel] _ in
            if case .deviceInitiator = viewModel.context.viewState.flow, ProcessInfo.witlySetting("WITLY_EMOJIS") != nil {
                WitlyMadeUpPushed { SessionVerificationScreen(context: viewModel.context) }
            } else {
                ElementNavigationStack {
                    SessionVerificationScreen(context: viewModel.context)
                }
            }
        })
    }
    
    // Not in a closure as the property's default: that can't await the mock's `@concurrent` methods.
    private static func makeViewModel() -> SessionVerificationScreenViewModel {
        let setting = ProcessInfo.witlySetting("WITLY_EMOJIS")
        let flow: SessionVerificationScreenFlow = switch setting {
        case "asked": .deviceResponder(requestDetails: .init(senderProfile: .mockAlice,
                                                             flowID: "made-up",
                                                             deviceID: "MADEUP",
                                                             deviceDisplayName: "Witly iOS",
                                                             firstSeenDate: .now))
        case "person", "noAnswerPerson": .userInitiator(userID: UserProfile.mockBob.id)
        default: .deviceInitiator
        }
        let controller = SessionVerificationControllerProxyMock.configureMock()
        controller.requestUserVerificationClosure = { [weak controller] _ in
            await controller?.requestDeviceVerification() ?? .failure(.failedRequestingVerification)
        }
        let clientProxy = ClientProxyMock(.init())
        clientProxy.profileForReturnValue = .success(.mockBob)
        let verificationState: SessionVerificationScreenStateMachine.State = switch setting {
        case "failed", "asked", "person": .cancelled
        case "noAnswer", "noAnswerPerson": .requestingVerification
        default: .showingChallenge(emojis: SessionVerificationControllerProxyMock.emojis)
        }
        let viewModel = SessionVerificationScreenViewModel(sessionVerificationControllerProxy: controller,
                                                           flow: flow,
                                                           userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                           verificationState: verificationState)
        if verificationState == .requestingVerification {
            viewModel.state.witlyOffersToAskAgain = true
            controller.cancelVerificationClosure = { [weak controller] in
                controller?.actions.send(.cancelled) // At once, as from the SDK. Otherwise it could come after the next answer.
                return .success(())
            }
        }
        return viewModel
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

/// The page that asks for the PIN, a full page as in the app. With `WITLY_LOG_OUT=codeUnclear` or `codeUnseen` "Forgot PIN?" speaks of a new
/// recovery code (`WitlyMadeUp.newCodeToLogOutWith`).
class WitlyMadeUpEnterPINScreen: WitlyMadeUpScreen {
    private lazy var viewModel: AppLockScreenViewModel = {
        let appLockService = AppLockServiceMock.mock()
        appLockService.witlyLogoutCheck.clientProxy = clientProxy
        return AppLockScreenViewModel(appLockService: appLockService, mode: mode)
    }()
    
    /// The check doesn't hold it.
    private let clientProxy: ClientProxyMock? = WitlyMadeUp.newCodeToLogOutWith.map {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.secureBackupController = $0
        return clientProxy
    }
    
    var mode: AppLockScreenMode {
        .appUnlock
    }
    
    override class var name: String {
        "enterPIN"
    }
    
    override var view: AnyView {
        // Without them a tap on "Forgot PIN?" does nothing. In the app the coordinator and the session keep them.
        WitlyMadeUp.page(AppLockScreen(context: viewModel.context), keeping: (viewModel, clientProxy))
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
