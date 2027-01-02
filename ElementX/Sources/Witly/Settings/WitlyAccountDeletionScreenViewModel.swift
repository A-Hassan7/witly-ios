//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

enum WitlyAccountDeletionStep: Equatable {
    /// Asking the server whether a deletion is already under way.
    case checking
    /// Consent copy and the start button.
    case explain
    case reauthenticate
    case confirm
    /// From sending the request until the server has finished.
    case deleting
    case deleted
    /// The in-app flow can't proceed (legacy backend, capability off, no usable method).
    case unavailable
    /// The delete request may have completed; there is deliberately no retry.
    case outcomeUnknown
    /// An accepted deletion takes unusually long, or a step failed. The session is kept; no retry.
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
    
    /// There is no way back from here, and nothing to go back to.
    var mustStay: Bool {
        step == .deleting || step == .deleted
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
    case finish
}

enum WitlyAccountDeletionScreenViewModelAction {
    case close
    /// The account is deleted and the user has read it.
    case accountDeleted
    /// A deletion was remembered on this phone, but the server knows of none.
    case notDeleting
}

typealias WitlyAccountDeletionScreenViewModelType = StateStoreViewModelV2<WitlyAccountDeletionScreenViewState, WitlyAccountDeletionScreenViewAction>

class WitlyAccountDeletionScreenViewModel: WitlyAccountDeletionScreenViewModelType {
    /// It usually takes about 20 seconds. After this the screen says to check back later.
    static let slowAfter: TimeInterval = 120
    
    private let accountService: WitlyAccountServiceProtocol
    private let deletionService: WitlyAccountDeletionServiceProtocol
    private let acceptedDeletion: WitlyAcceptedDeletion
    private let isAppleEnabled: Bool
    private let isMicrosoftEnabled: Bool
    private let now: () -> Date
    private let sleep: (Duration) async throws -> Void
    
    private var challenge: WitlyDeletionChallenge?
    private var credential: WitlyFreshCredential?
    private var task: Task<Void, Never>?
    
    /// From sending the request until the screen is gone or the request failed. The account's own server goes away meanwhile.
    let isDeletingSubject = CurrentValueSubject<Bool, Never>(false)
    
    private let actionsSubject = PassthroughSubject<WitlyAccountDeletionScreenViewModelAction, Never>()
    var actionsPublisher: AnyPublisher<WitlyAccountDeletionScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(accountService: WitlyAccountServiceProtocol,
         deletionService: WitlyAccountDeletionServiceProtocol,
         acceptedDeletion: WitlyAcceptedDeletion,
         isAppleEnabled: Bool = WitlyConfig.isAppleSignInEnabled,
         isMicrosoftEnabled: Bool = WitlyConfig.isMicrosoftSignInEnabled,
         now: @escaping () -> Date = Date.init,
         sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.accountService = accountService
        self.deletionService = deletionService
        self.acceptedDeletion = acceptedDeletion
        self.isAppleEnabled = isAppleEnabled
        self.isMicrosoftEnabled = isMicrosoftEnabled
        self.now = now
        self.sleep = sleep
        super.init(initialViewState: .init())
    }
    
    override func process(viewAction: WitlyAccountDeletionScreenViewAction) {
        switch viewAction {
        case .begin, .restart:
            guard !state.isWorking, !state.mustStay else { return }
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
        case .finish:
            guard state.step == .deleted else { return }
            actionsSubject.send(.accountDeleted)
        }
    }
    
    /// The screen opens.
    func start() {
        // Said at once, before anybody is asked.
        state.step = acceptedDeletion.date == nil ? .checking : .deleting
        run { await self.open() }
    }
    
    /// The screen is gone.
    func stop() {
        task?.cancel()
        isDeletingSubject.send(false)
    }
    
    // MARK: - Steps (internal so tests can await them)
    
    /// Goes on with a deletion that is under way, or explains what one does.
    func open() async {
        guard !Task.isCancelled else { return }
        guard acceptedDeletion.date == nil else {
            await followDeletion()
            return
        }
        
        state.step = .checking
        let progress = await deletionService.deletionProgress()
        guard !Task.isCancelled else { return }
        switch progress {
        case .running, .failed:
            await followDeletion()
        case .done, .notRequested, .unknown:
            // This phone knows of no accepted deletion, so a refusal is no proof of one.
            state.step = .explain
        }
    }
    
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
        } catch WitlyAccountDeletionError.deletionPending {
            await followDeletion()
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
        isDeletingSubject.send(true)
        defer { state.isWorking = false }
        
        do {
            try await deletionService.deleteAccount(credential: credential, challenge: challenge)
            discardSecrets()
            acceptedDeletion.remember(now())
            state.step = .deleted
        } catch WitlyAccountDeletionError.deletionPending {
            await followDeletion()
        } catch let error as WitlyAccountDeletionError {
            handleDeletionFailure(error)
        } catch {
            // Includes cancellation: the request may already have been sent.
            handleDeletionFailure(.outcomeUnknown)
        }
    }
    
    // MARK: - Private
    
    /// Asks how far an accepted deletion is, until it is done or the screen is gone. The request itself is never sent again.
    /// Remembered on the phone until the sign-out, so that it goes on after the app was closed.
    private func followDeletion() async {
        discardSecrets()
        state.failure = nil
        state.step = .deleting
        isDeletingSubject.send(true)
        
        let start = min(acceptedDeletion.date ?? now(), now())
        acceptedDeletion.remember(start)
        while !Task.isCancelled {
            let progress = await deletionService.deletionProgress()
            guard !Task.isCancelled else { return }
            
            if progress == .done {
                state.step = .deleted
                return
            }
            if progress == .notRequested {
                acceptedDeletion.forget()
                isDeletingSubject.send(false)
                state.step = .explain
                actionsSubject.send(.notDeleting)
                return
            }
            if progress == .failed || now().timeIntervalSince(start) >= Self.slowAfter {
                state.step = .deletionPending
            }
            try? await sleep(state.step == .deletionPending ? .seconds(15) : .seconds(3))
        }
    }
    
    private func run(_ operation: @escaping () async -> Void) {
        task = Task { await operation() }
    }
    
    private func close() {
        // A request in flight can't be abandoned safely; the screen stays until it resolves.
        guard !state.mustStay else { return }
        task?.cancel()
        discardSecrets()
        actionsSubject.send(.close)
    }
    
    private func handleDeletionFailure(_ error: WitlyAccountDeletionError) {
        isDeletingSubject.send(false)
        switch error {
        case .outcomeUnknown:
            fail(error, step: .outcomeUnknown)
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
        case .unavailable, .reauthUnavailable, .homeserverOutdated: .unavailable
        default: .explain
        }
    }
}

// MARK: - Coordinator

struct WitlyAccountDeletionScreenCoordinatorParameters {
    let accountService: WitlyAccountServiceProtocol
    let deletionService: WitlyAccountDeletionServiceProtocol
    let acceptedDeletion: WitlyAcceptedDeletion
    var hasCloseButton = false
}

enum WitlyAccountDeletionScreenCoordinatorAction {
    case close
    case accountDeleted
    /// A deletion was remembered on this phone, but the server knows of none.
    case notDeleting
    /// Whether an account deletion is under way on this screen.
    case isDeleting(Bool)
}

final class WitlyAccountDeletionScreenCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyAccountDeletionScreenViewModel
    private let hasCloseButton: Bool
    private var cancellables = Set<AnyCancellable>()
    
    private let actionsSubject = PassthroughSubject<WitlyAccountDeletionScreenCoordinatorAction, Never>()
    var actionsPublisher: AnyPublisher<WitlyAccountDeletionScreenCoordinatorAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(parameters: WitlyAccountDeletionScreenCoordinatorParameters) {
        viewModel = WitlyAccountDeletionScreenViewModel(accountService: parameters.accountService,
                                                        deletionService: parameters.deletionService,
                                                        acceptedDeletion: parameters.acceptedDeletion)
        hasCloseButton = parameters.hasCloseButton
    }
    
    convenience init(session: WitlySession, acceptedDeletion: WitlyAcceptedDeletion, windowManager: WindowManagerProtocol, hasCloseButton: Bool = false) {
        let deletionService = WitlyAccountDeletionService(session: session) { provider in
            await SupabaseOAuthPresenter(presentationAnchor: windowManager.mainWindow, prefersEphemeralSession: true).signIn(with: provider)
        }
        self.init(parameters: .init(accountService: WitlyAccountService(session: session),
                                    deletionService: deletionService,
                                    acceptedDeletion: acceptedDeletion,
                                    hasCloseButton: hasCloseButton))
    }
    
    func start() {
        viewModel.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .close: self?.actionsSubject.send(.close)
                case .accountDeleted: self?.actionsSubject.send(.accountDeleted)
                case .notDeleting: self?.actionsSubject.send(.notDeleting)
                }
            }
            .store(in: &cancellables)
        
        viewModel.isDeletingSubject.dropFirst().removeDuplicates()
            .sink { [weak self] in self?.actionsSubject.send(.isDeleting($0)) }
            .store(in: &cancellables)
        
        viewModel.start()
    }
    
    func stop() {
        viewModel.stop()
    }
    
    func toPresentable() -> AnyView {
        WitlyRedesign.showsBoard
            ? AnyView(WitlyDeleteAccountScreen(context: viewModel.context, hasCloseButton: hasCloseButton))
            : AnyView(WitlyAccountDeletionScreen(context: viewModel.context, hasCloseButton: hasCloseButton))
    }
}
