//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

struct SettingsScreenCoordinatorParameters {
    let userSession: UserSessionProtocol
    let appSettings: AppSettings
    let isBugReportServiceEnabled: Bool
    let isInSecondaryWindow: Bool
    let userIndicatorController: UserIndicatorControllerProtocol
}

enum SettingsScreenCoordinatorAction {
    case dismiss
    case logout
    case secureBackup
    case userDetails
    case userStatusEmojiPicker(EmojiPickerScreenContinuation)
    case analytics
    case appLock
    case bugReport
    case about
    case blockedUsers
    case linkNewDevice
    case manageAccount(url: URL)
    case notifications
    case developerOptions
    case witlyPlatforms(opening: WitlyConnectedAppsStep? = nil) // WITLY SEAM
    case witlyKnows // WITLY SEAM (knows)
    case witlyPrivacySecurity // WITLY SEAM
    case witlyAppearance // WITLY SEAM (appearance)
    case witlyAccountManagement // WITLY SEAM (account)
    case witlyDevices // WITLY SEAM (devices)
    case deactivateAccount
}

final class SettingsScreenCoordinator: CoordinatorProtocol {
    private var viewModel: SettingsScreenViewModelProtocol
    
    private let actionsSubject: PassthroughSubject<SettingsScreenCoordinatorAction, Never> = .init()
    var actions: AnyPublisher<SettingsScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Setup
    
    init(parameters: SettingsScreenCoordinatorParameters) {
        viewModel = SettingsScreenViewModel(userSession: parameters.userSession,
                                            appSettings: parameters.appSettings,
                                            isBugReportServiceEnabled: parameters.isBugReportServiceEnabled,
                                            isInSecondaryWindow: parameters.isInSecondaryWindow,
                                            userIndicatorController: parameters.userIndicatorController)
        
        viewModel.actions
            .sink { [weak self] action in
                guard let self else { return }
                
                switch action {
                case .close:
                    actionsSubject.send(.dismiss)
                case .userDetails:
                    actionsSubject.send(.userDetails)
                case .userStatusEmojiPicker(let continuation):
                    actionsSubject.send(.userStatusEmojiPicker(continuation))
                case .linkNewDevice:
                    actionsSubject.send(.linkNewDevice)
                case .manageAccount(let url):
                    actionsSubject.send(.manageAccount(url: url))
                case .analytics:
                    actionsSubject.send(.analytics)
                case .appLock:
                    actionsSubject.send(.appLock)
                case .reportBug:
                    actionsSubject.send(.bugReport)
                case .about:
                    actionsSubject.send(.about)
                case .blockedUsers:
                    actionsSubject.send(.blockedUsers)
                case .secureBackup:
                    actionsSubject.send(.secureBackup)
                case .notifications:
                    actionsSubject.send(.notifications)
                case .developerOptions:
                    actionsSubject.send(.developerOptions)
                case .witlyPlatforms:
                    actionsSubject.send(.witlyPlatforms())
                case .witlyKnows:
                    actionsSubject.send(.witlyKnows)
                case .witlyPrivacySecurity:
                    actionsSubject.send(.witlyPrivacySecurity)
                case .witlyAppearance:
                    actionsSubject.send(.witlyAppearance)
                case .witlyAccountManagement:
                    actionsSubject.send(.witlyAccountManagement)
                case .witlyDevices:
                    actionsSubject.send(.witlyDevices)
                case .logout:
                    actionsSubject.send(.logout)
                case .deactivateAccount:
                    actionsSubject.send(.deactivateAccount)
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Public
    
    func toPresentable() -> AnyView {
        AnyView(SettingsScreen(context: viewModel.context))
    }
}
