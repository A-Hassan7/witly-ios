//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
import SwiftUI

/// What somebody says on "Confirm your digital identity" that they don't have, out of what the page offers there.
enum WitlyLostCode: CaseIterable {
    case code, codeAndDevice, device
    
    /// Nil where the page offers neither. It has other ways on then.
    init?(availableActions: [IdentityConfirmationScreenViewState.AvailableActions]) {
        switch (availableActions.contains(.recovery), availableActions.contains(.interactiveVerification)) {
        case (true, false): self = .code
        case (true, true): self = .codeAndDevice
        case (false, true): self = .device
        case (false, false): return nil
        }
    }
    
    /// The button that leads to the page.
    var question: String {
        switch self {
        case .code: UntranslatedL10n.screenWitlyLostCodeNoCode
        case .codeAndDevice: UntranslatedL10n.screenWitlyLostCodeNeither
        case .device: UntranslatedL10n.screenWitlyLostCodeNoDevice
        }
    }
    
    var message: String {
        switch self {
        case .code: UntranslatedL10n.screenWitlyLostCodeMessage
        case .codeAndDevice: UntranslatedL10n.screenWitlyLostCodeMessageNeither
        case .device: UntranslatedL10n.screenWitlyLostCodeMessageNoDevice
        }
    }
}

enum WitlyLostCodeA11yIdentifiers {
    static let question = "witly-lost-code-question"
    static let startFresh = "witly-lost-code-start-fresh"
    static let delete = "witly-lost-code-delete"
}

enum WitlyLostCodeScreenCoordinatorAction {
    case recoveryKey
    case otherDevice
    case startFresh
    case deleteAccount
}

/// The page after "I can’t find my code": where to look for it, and the way on without it.
final class WitlyLostCodeScreenCoordinator: CoordinatorProtocol {
    private let lost: WitlyLostCode
    private let userSession: UserSessionProtocol
    
    private let actionsSubject: PassthroughSubject<WitlyLostCodeScreenCoordinatorAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyLostCodeScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(lost: WitlyLostCode, userSession: UserSessionProtocol) {
        self.lost = lost
        self.userSession = userSession
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyLostCodeScreen(lost: lost,
                                    userProfile: userSession.clientProxy.userProfilePublisher.value,
                                    mediaProvider: userSession.mediaProvider) { [actionsSubject] in actionsSubject.send($0) })
    }
}

/// It looks like "Confirm your digital identity" for an account that is locked.
struct WitlyLostCodeScreen: View {
    let lost: WitlyLostCode
    let userProfile: UserProfile
    let mediaProvider: MediaProviderProtocol?
    let onAction: (WitlyLostCodeScreenCoordinatorAction) -> Void
    
    var body: some View {
        FullscreenDialog {
            VStack(spacing: 0) {
                TitleAndIcon(title: UntranslatedL10n.screenWitlyLockedAccountTitle,
                             subtitle: lost.message,
                             icon: \.lockSolid,
                             iconStyle: .defaultSolid)
                    .padding(.horizontal, 8)
                
                AccountInfoCardView(userProfile: userProfile, mediaProvider: mediaProvider)
                    .padding(.top, 24)
            }
        } bottomContent: {
            VStack(spacing: 16) {
                switch lost {
                case .code, .codeAndDevice:
                    Button(UntranslatedL10n.screenWitlyLostCodeEnter) { onAction(.recoveryKey) }
                        .buttonStyle(.compound(.primary))
                case .device:
                    Button(L10n.screenIdentityConfirmationUseAnotherDevice) { onAction(.otherDevice) }
                        .buttonStyle(.compound(.primary))
                }
                
                Button(UntranslatedL10n.screenWitlyStartFreshTitle) { onAction(.startFresh) }
                    .witlyButtonStyle(isOutlined: true)
                    .accessibilityIdentifier(WitlyLostCodeA11yIdentifiers.startFresh)
                
                Button(L10n.actionDeleteAccount, role: .destructive) { onAction(.deleteAccount) }
                    .buttonStyle(.compound(.tertiary))
                    .accessibilityIdentifier(WitlyLostCodeA11yIdentifiers.delete)
            }
        }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled()
    }
}

extension View {
    /// Compound's large button. The outline is darker than elsewhere, at least 3 to 1 on the page, as these buttons lead to what can't be taken back.
    @ViewBuilder
    func witlyButtonStyle(isOutlined: Bool) -> some View {
        if isOutlined {
            buttonStyle(.compound(.secondary))
                .overlay { Capsule().strokeBorder(Color.compound.borderInteractivePrimary).allowsHitTesting(false) }
        } else {
            buttonStyle(.compound(.primary))
        }
    }
}

// MARK: - Previews

struct WitlyLostCodeScreen_Previews: PreviewProvider {
    static var previews: some View {
        ForEach(WitlyLostCode.allCases, id: \.self) { lost in
            ElementNavigationStack {
                WitlyLostCodeScreen(lost: lost, userProfile: .mockDan, mediaProvider: MediaProviderMock(.init())) { _ in }
            }
            .previewDisplayName("\(lost)")
        }
    }
}
