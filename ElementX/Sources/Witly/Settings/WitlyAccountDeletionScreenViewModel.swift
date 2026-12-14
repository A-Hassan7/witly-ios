//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

enum WitlyAccountDeletionStep: Equatable {
    /// Consent copy and the start button.
    case explain
    case reauthenticate
    case confirm
    case deleting
    /// The in-app flow can't proceed (legacy backend, capability off, no usable method).
    case unavailable
    /// The delete request may have completed; there is deliberately no retry.
    case outcomeUnknown
    /// The server accepted the request but hasn't completed it. The session is kept; no retry.
    case deletionPending
}

struct WitlyAccountDeletionScreenViewState: BindableState {
    static let confirmationPhrase = "DELETE"
    
    var step = WitlyAccountDeletionStep.explain
    var methods: [WitlyReauthMethod] = []
    var selectedMethod: WitlyReauthMethod?
    var isCodeSent = false
    var isWorking = false
    var failure: WitlyAccountDeletionError?
    var bindings = WitlyAccountDeletionScreenViewStateBindings()
    
    /// Case-sensitive exact match, no trimming.
    var isConfirmationValid: Bool {
        bindings.confirmation == Self.confirmationPhrase
    }
    
    var canSubmitDeletion: Bool {
        step == .confirm && isConfirmationValid && !isWorking
    }
}

struct WitlyAccountDeletionScreenViewStateBindings {
    var secret = ""
    var confirmation = ""
}

enum WitlyAccountDeletionScreenViewAction {
    case begin
    case selectMethod(WitlyReauthMethod)
    case sendCode
    case submitReauthentication
    case submitDeletion
    case restart
    case close
}

enum WitlyAccountDeletionScreenViewModelAction {
    case close
    /// Only emitted after a confirmed 204.
    case accountDeleted
}

typealias WitlyAccountDeletionScreenViewModelType = StateStoreViewModelV2<WitlyAccountDeletionScreenViewState, WitlyAccountDeletionScreenViewAction>

class WitlyAccountDeletionScreenViewModel: WitlyAccountDeletionScreenViewModelType {
    private let accountService: WitlyAccountServiceProtocol
    private let deletionService: WitlyAccountDeletionServiceProtocol
    private let isAppleEnabled: Bool
    private let isMicrosoftEnabled: Bool
    private let now: () -> Date
    
    private var challenge: WitlyDeletionChallenge?
    private var credential: WitlyFreshCredential?
    private var task: Task<Void, Never>?
    
    private let actionsSubject = PassthroughSubject<WitlyAccountDeletionScreenViewModelAction, Never>()
    var actionsPublisher: AnyPublisher<WitlyAccountDeletionScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(accountService: WitlyAccountServiceProtocol,
         deletionService: WitlyAccountDeletionServiceProtocol,
         isAppleEnabled: Bool = WitlyConfig.isAppleSignInEnabled,
         isMicrosoftEnabled: Bool = WitlyConfig.isMicrosoftSignInEnabled,
         now: @escaping () -> Date = Date.init) {
        self.accountService = accountService
        self.deletionService = deletionService
        self.isAppleEnabled = isAppleEnabled
        self.isMicrosoftEnabled = isMicrosoftEnabled
        self.now = now
        super.init(initialViewState: .init())
    }
    
    override func process(viewAction: WitlyAccountDeletionScreenViewAction) {
        switch viewAction {
        case .begin, .restart:
            guard !state.isWorking, state.step != .deleting else { return }
            run { await self.begin() }
        case .selectMethod(let method):
            guard !state.isWorking else { return }
            state.selectedMethod = method
            state.isCodeSent = false
            state.bindings.secret = ""
            state.failure = nil
        case .sendCode:
            guard !state.isWorking else { return }
            run { await self.sendCode() }
        case .submitReauthentication:
            guard !state.isWorking else { return }
            run { await self.submitReauthentication() }
        case .submitDeletion:
            guard state.canSubmitDeletion else { return }
            run { await self.submitDeletion() }
        case .close:
            close()
        }
    }
    
    // MARK: - Steps (internal so tests can await them)
    
    func begin() async {
        discardSecrets()
        state.isWorking = true
        state.failure = nil
        defer { state.isWorking = false }
        
        do {
            let identity = try await accountService.identity()
            let methods = WitlyReauthMethod.methods(for: identity,
                                                    isAppleEnabled: isAppleEnabled,
                                                    isMicrosoftEnabled: isMicrosoftEnabled)
            guard !methods.isEmpty else {
                fail(.reauthUnavailable, step: .unavailable)
                return
            }
            
            let newChallenge = try await deletionService.requestChallenge()
            try Task.checkCancellation()
            
            challenge = newChallenge
            state.methods = methods
            state.selectedMethod = methods.count == 1 ? methods[0] : nil
            state.step = .reauthenticate
        } catch is CancellationError {
            state.step = .explain
        } catch let error as WitlyAccountDeletionError {
            fail(error, step: Self.stepAfterChallengeFailure(error))
        } catch {
            fail(.networkUnavailable, step: .explain)
        }
    }
    
    func sendCode() async {
        guard let method = state.selectedMethod, method.isCode, challengeIsLive() else { return }
        state.isWorking = true
        state.failure = nil
        defer { state.isWorking = false }
        
        do {
            try await deletionService.startReauthentication(method)
            state.isCodeSent = true
        } catch let error as WitlyAccountDeletionError {
            state.failure = error
        } catch {
            state.failure = .networkUnavailable
        }
    }
    
    func submitReauthentication() async {
        guard let method = state.selectedMethod, challengeIsLive() else { return }
        let secret = state.bindings.secret
        if !method.isOAuth, secret.isEmpty {
            return
        }
        
        state.isWorking = true
        state.failure = nil
        defer {
            state.isWorking = false
            state.bindings.secret = ""
        }
        
        do {
            let fresh = try await deletionService.completeReauthentication(method, secret: secret)
            try Task.checkCancellation()
            credential = fresh
            state.step = .confirm
        } catch is CancellationError {
            return
        } catch let error as WitlyAccountDeletionError {
            // A cancelled provider sheet is the user's choice, not an error to report.
            state.failure = error == .reauthCancelled ? nil : error
        } catch {
            state.failure = .reauthFailed
        }
    }
    
    func submitDeletion() async {
        guard state.canSubmitDeletion, let challenge, let credential else { return }
        
        guard now() < challenge.expiresAt else {
            fail(.challengeExpired, step: .explain)
            return
        }
        guard now().timeIntervalSince(credential.obtainedAt) <= TimeInterval(challenge.maxAuthAgeSeconds) else {
            self.credential = nil
            state.bindings.confirmation = ""
            state.failure = .freshAuthRequired
            state.step = .reauthenticate
            return
        }
        
        state.step = .deleting
        state.isWorking = true
        state.failure = nil
        defer { state.isWorking = false }
        
        do {
            try await deletionService.deleteAccount(credential: credential, challenge: challenge)
            discardSecrets()
            actionsSubject.send(.accountDeleted)
        } catch let error as WitlyAccountDeletionError {
            handleDeletionFailure(error)
        } catch {
            // Includes cancellation: the request may already have been sent.
            handleDeletionFailure(.outcomeUnknown)
        }
    }
    
    // MARK: - Private
    
    private func run(_ operation: @escaping () async -> Void) {
        task = Task { await operation() }
    }
    
    private func close() {
        // A request in flight can't be abandoned safely; the screen stays until it resolves.
        guard state.step != .deleting else { return }
        task?.cancel()
        discardSecrets()
        actionsSubject.send(.close)
    }
    
    private func handleDeletionFailure(_ error: WitlyAccountDeletionError) {
        switch error {
        case .outcomeUnknown:
            fail(error, step: .outcomeUnknown)
        case .deletionPending:
            fail(error, step: .deletionPending)
        case .freshAuthRequired, .invalidSessionClaims:
            credential = nil
            state.bindings.confirmation = ""
            state.failure = error
            state.step = .reauthenticate
        case .unavailable, .reauthUnavailable:
            fail(error, step: .unavailable)
        default:
            // Challenge errors and rejections: the challenge is single-use, so start over.
            fail(error, step: .explain)
        }
    }
    
    private func challengeIsLive() -> Bool {
        guard let challenge, now() < challenge.expiresAt else {
            fail(.challengeExpired, step: .explain)
            return false
        }
        return true
    }
    
    private func fail(_ error: WitlyAccountDeletionError, step: WitlyAccountDeletionStep) {
        discardSecrets()
        state.failure = error
        state.step = step
    }
    
    private func discardSecrets() {
        challenge = nil
        credential = nil
        state.bindings = .init()
    }
    
    private static func stepAfterChallengeFailure(_ error: WitlyAccountDeletionError) -> WitlyAccountDeletionStep {
        switch error {
        case .unavailable, .reauthUnavailable: .unavailable
        case .deletionPending: .deletionPending
        default: .explain
        }
    }
}

// MARK: - Coordinator

struct WitlyAccountDeletionScreenCoordinatorParameters {
    let accountService: WitlyAccountServiceProtocol
    let deletionService: WitlyAccountDeletionServiceProtocol
}

enum WitlyAccountDeletionScreenCoordinatorAction {
    case close
    case accountDeleted
}

final class WitlyAccountDeletionScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyAccountDeletionScreenViewModel
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject = PassthroughSubject<WitlyAccountDeletionScreenCoordinatorAction, Never>()
    var actionsPublisher: AnyPublisher<WitlyAccountDeletionScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: WitlyAccountDeletionScreenCoordinatorParameters) {
        viewModel = WitlyAccountDeletionScreenViewModel(accountService: parameters.accountService,
                                                        deletionService: parameters.deletionService)
    }
    
    func start() {
        viewModel.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .close: self?.actionsSubject.send(.close)
                case .accountDeleted: self?.actionsSubject.send(.accountDeleted)
                }
            }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyAccountDeletionScreen(context: viewModel.context))
    }
}
