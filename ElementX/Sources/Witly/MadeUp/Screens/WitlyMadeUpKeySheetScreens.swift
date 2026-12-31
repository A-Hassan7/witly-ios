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
#endif
