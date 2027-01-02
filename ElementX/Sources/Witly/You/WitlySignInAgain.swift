//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// A new sign-in to Witly where the old one is gone or refused, while the chats stay as they are. Only the account of this phone counts.
final class WitlySignInAgain {
    struct Actions {
        /// The Matrix ID of the account that somebody has signed in to. Nil if the server can't say.
        var userID: (SupabaseSession) async throws -> String?
        var install: (SupabaseSession) async -> Void
    }
    
    private let userID: String
    private let actions: Actions
    
    /// - Parameter userID: The Matrix ID of the chats on this phone, which stays there without a sign-in to Witly.
    init(userID: String, actions: Actions) {
        self.userID = userID
        self.actions = actions
    }
    
    /// - Returns: What to say if it can't take the place of the old one. Nothing has changed then.
    func accept(_ session: SupabaseSession) async -> WitlyOnboardingAuthRefusal? {
        do {
            guard let signedIn = try await actions.userID(session) else { return .problem(UntranslatedL10n.screenWitlyAccountDeletionErrorNetwork) }
            guard signedIn == userID else { return .words(.otherAccount()) }
        } catch let error as AGChatAPIError where error.status == 404 { // It has no chats at all.
            return .words(.otherAccount())
        } catch {
            WitlyLog.warning("Nobody could say whose sign-in it is")
            return .problem(UntranslatedL10n.screenWitlyAccountDeletionErrorNetwork)
        }
        await actions.install(session)
        return nil
    }
}

extension WitlySignInAgain {
    convenience init(userID: String, session: WitlySession, urlSession: URLSession = .witly) {
        self.init(userID: userID, actions: .init(userID: { try await Self.userID(of: $0, urlSession: urlSession) },
                                                 install: { await session.establish(from: $0) }))
    }
    
    /// Asked with the new sign-in itself, which isn't the one of the app yet.
    private static func userID(of session: SupabaseSession, urlSession: URLSession) async throws -> String? {
        guard let url = URL(string: WitlyConfig.apiBase + "/provision/status") else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await urlSession.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else { throw AGChatAPIError(status: status, detail: "") }
        return try JSONDecoder().decode(ProvisionStatusResponse.self, from: data).matrixUserId
    }
}

extension WitlyOnboardingAuthWords {
    static func signInAgain(isPhone: Bool = UIDevice.current.isPhone) -> Self {
        .init(title: UntranslatedL10n.screenWitlySignInAgainTitle,
              message: isPhone ? UntranslatedL10n.screenWitlySignInAgainMessageIphone : UntranslatedL10n.screenWitlySignInAgainMessageIpad)
    }
    
    /// Before the server signs out another device.
    static func signInAgain(toSignOut request: WitlyDeviceSignOut, isPhone: Bool = UIDevice.current.isPhone) -> Self {
        let message = switch request {
        case .one(let device):
            if isPhone {
                UntranslatedL10n.screenWitlyDevicesSignInAgainMessageIphone(device.name ?? UntranslatedL10n.screenWitlyDevicesThatDevice)
            } else {
                UntranslatedL10n.screenWitlyDevicesSignInAgainMessageIpad(device.name ?? UntranslatedL10n.screenWitlyDevicesThatDevice)
            }
        case .allOthers:
            isPhone ? UntranslatedL10n.screenWitlyDevicesSignInAgainOthersIphone : UntranslatedL10n.screenWitlyDevicesSignInAgainOthersIpad
        }
        return .init(title: UntranslatedL10n.screenWitlyDevicesSignInAgainTitle, message: message)
    }
    
    static func otherAccount(isPhone: Bool = UIDevice.current.isPhone) -> Self {
        .init(title: UntranslatedL10n.screenWitlySignInAgainOtherTitle,
              message: isPhone ? UntranslatedL10n.screenWitlySignInAgainOtherMessageIphone : UntranslatedL10n.screenWitlySignInAgainOtherMessageIpad)
    }
}

/// The page for signing in, as at the start of Witly, with "Not now".
final class WitlySignInAgainCoordinator: CoordinatorProtocol {
    private let viewModel: WitlyOnboardingAuthViewModel
    private let onEnd: (_ isSignedIn: Bool) -> Void
    private var cancellables = Set<AnyCancellable>()
    
    init(signIn: WitlySignInAgain, words: WitlyOnboardingAuthWords = .signInAgain(), presentationAnchor: UIWindow, onEnd: @escaping (_ isSignedIn: Bool) -> Void) {
        viewModel = WitlyOnboardingAuthViewModel(presentationAnchor: presentationAnchor, intent: .signIn, words: words) { await signIn.accept($0) }
        self.onEnd = onEnd
    }
    
    func start() {
        viewModel.actionsPublisher
            .sink { [weak self] action in
                switch action {
                case .authenticated: self?.onEnd(true)
                }
            }
            .store(in: &cancellables)
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyOnboardingAuthScreen(context: viewModel.context) { [weak self] in self?.onEnd(false) })
    }
}

extension NavigationStackCoordinator {
    /// Shows a page for signing in to Witly again over this one, and says whether somebody did.
    func witlySignInAgain(on makePage: (_ onEnd: @escaping (Bool) -> Void) -> CoordinatorProtocol) async -> Bool {
        let (answers, continuation) = AsyncStream.makeStream(of: Bool.self)
        let pages = NavigationStackCoordinator()
        pages.setRootCoordinator(makePage { continuation.yield($0) })
        setFullScreenCoverCoordinator(pages) { continuation.finish() }
        var iterator = answers.makeAsyncIterator()
        let isSignedIn = await iterator.next() ?? false
        setFullScreenCoverCoordinator(nil)
        return isSignedIn
    }
}
