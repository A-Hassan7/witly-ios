//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Signs out every device but this one, before an account is taken back. The new sign-in takes the place of the old one on the way, as that one
/// ends too. The order is that of "Take your account back" in AGChat's `docs/mobile-integration.md`.
final class WitlyOtherDevices {
    struct Actions {
        /// From here on the app uses this sign-in.
        var install: (SupabaseSession) async -> Void
        /// Gets the chat login once more with the secret of this phone, so that the server knows whose sign-in it is.
        /// - Returns: The ID of the device that it is for.
        var logIn: () async throws -> String
        var signOutOthers: () async throws -> Void
        /// The server has confirmed it, and the chat login was asked for once more.
        var onSignedOut: () -> Void = { }
        var retryDelay = Duration.seconds(3)
    }
    
    /// This phone has no secret, so the server can't know it.
    nonisolated struct MissingSecret: Error { }
    
    static let tries = 5
    
    private let deviceID: String
    private let actions: Actions
    /// Installed only once, as the app may have renewed it since.
    private var installedToken: String?
    
    init(deviceID: String, actions: Actions) {
        self.deviceID = deviceID
        self.actions = actions
    }
    
    /// - Returns: Nil only once the server has confirmed it.
    func signOut(with credential: WitlyFreshCredential) async -> WitlyStartFresh.Reason? {
        guard let session = credential.session else { return .othersStillSignedIn }
        if installedToken != credential.accessToken {
            await actions.install(session)
            installedToken = credential.accessToken
        }
        
        var isLoggedIn = false
        for attempt in 1...Self.tries {
            if attempt > 1, await (try? Task.sleep(for: actions.retryDelay)) == nil { break }
            do {
                if !isLoggedIn {
                    // Another device's login would sign this phone out.
                    guard try await actions.logIn() == deviceID else { return .othersStillSignedIn }
                    isLoggedIn = true
                }
                try await actions.signOutOthers()
                WitlyLog.info("All other devices are signed out")
                // Another device can have ended the login from before until now. If this fails, `WitlyChatLogin` asks again.
                _ = try? await actions.logIn()
                actions.onSignedOut()
                return nil
            } catch {
                WitlyLog.warning("The other devices aren't signed out yet, try \(attempt)")
                switch Refusal(error) {
                case .thisDeviceUnknown: isLoggedIn = false
                case .temporary: break
                case .final(let reason): return reason
                }
            }
        }
        return .othersStillSignedIn
    }
    
    /// What an error means for the next try.
    nonisolated enum Refusal: Equatable {
        /// It takes the chat login again.
        case thisDeviceUnknown
        case temporary
        case final(WitlyStartFresh.Reason)
        
        init(_ error: Error) {
            if let error = error as? SupabaseAuthError {
                self = [400, 401].contains(error.status) ? .final(.signInRefused) : .temporary
                return
            }
            guard let error = error as? AGChatAPIError else {
                self = error is URLError ? .temporary : .final(.othersStillSignedIn)
                return
            }
            self = switch (error.status, error.code) {
            case (403, "sign_in_required"), (403, "device_signed_out"), (401, _): .final(.signInRefused)
            case (403, _) where error.isAccountBeingDeleted: .final(.beingDeleted)
            case (409, "caller_device_unknown"): .thisDeviceUnknown
            case (500..., _), (408, _), (429, _), (-1, _): .temporary
            default: .final(.othersStillSignedIn)
            }
        }
    }
}

extension WitlyOtherDevices {
    convenience init(deviceID: String, session: WitlySession, apiClient: AGChatAPIClient, chatLogin: WitlyChatLogin) {
        self.init(deviceID: deviceID, actions: .init(install: { await session.establish(from: $0) }, logIn: { try await chatLogin.renew() },
                                                     signOutOthers: { try await apiClient.signOutOtherDevices() },
                                                     onSignedOut: { chatLogin.othersSignedOut() }))
    }
}
