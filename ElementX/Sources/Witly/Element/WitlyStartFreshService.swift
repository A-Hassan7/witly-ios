//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The one-time pass for a new identity, which goes where Matrix wants the account's password. Only ever in memory.
nonisolated struct WitlyResetPass: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    /// The server's answer to one that is used, expired or not for this phone. Nothing has changed then.
    static let refusedCode = "UK.AGCHAT.RESET_PASS_REFUSED"
    
    let password: String
    let expiresAt: Date
    
    var description: String {
        "WitlyResetPass(redacted)"
    }
    
    var debugDescription: String {
        description
    }
}

/// What `WitlyStartFresh` needs from Witly's server. The contract is "Reset the identity" in AGChat's `docs/mobile-integration.md`.
final class WitlyStartFreshService {
    /// The challenge and the new sign-in are those of deleting an account, with a challenge of its own.
    let signIn: WitlyAccountDeletionService
    private let urlSession: URLSession
    private let retryDelay: Duration
    
    init(session: WitlySession, urlSession: URLSession = .witly, retryDelay: Duration = .seconds(2),
         oauthSignIn: @escaping WitlyAccountDeletionService.OAuthSignIn) {
        signIn = WitlyAccountDeletionService(session: session, urlSession: urlSession, challengePath: "/account/identity-reset/challenge", keepsSession: true,
                                             oauthSignIn: oauthSignIn, isEnabled: { true })
        self.urlSession = urlSession
        self.retryDelay = retryDelay
    }
    
    /// Nothing of the account has changed after any failure. Without an answer it is asked again with the same challenge.
    func requestPass(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge, deviceID: String) async -> Result<WitlyResetPass, WitlyStartFresh.Reason> {
        var request = URLRequest(url: URL(string: WitlyConfig.apiBase + "/account/identity-reset")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(credential.accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["challenge_id": challenge.challengeID, "device_id": deviceID])
        
        for attempt in 1...3 {
            if attempt > 1, await (try? Task.sleep(for: retryDelay)) == nil { break }
            guard let (data, response) = try? await urlSession.data(for: request), let status = (response as? HTTPURLResponse)?.statusCode else { continue }
            let answer = Self.pass(status: status, data: data)
            if answer.isConnectionFailure { continue }
            return answer
        }
        return .failure(.connection)
    }
    
    /// Counted from `now`, as the phone's clock can be wrong.
    static func pass(status: Int, data: Data, now: Date = .now) -> Result<WitlyResetPass, WitlyStartFresh.Reason> {
        if status == 200 {
            guard let body = try? JSONDecoder().decode(PassBody.self, from: data), !body.password.isEmpty else { return .failure(.startOver) }
            return .success(.init(password: body.password, expiresAt: now.addingTimeInterval(body.seconds)))
        }
        return switch WitlyAccountDeletionResponses.errorCode(in: data) {
        case "fresh_auth_required": .failure(.signInAgain)
        case "challenge_required", "challenge_invalid", "invalid_session_claims": .failure(.startOver)
        case "homeserver_unavailable", "reauth_unavailable": .failure(.connection)
        case "homeserver_not_ready", "reset_unavailable", "reset_unsupported": .failure(.later)
        case "deletion_pending": .failure(.beingDeleted)
        case "device_unknown": .failure(.unavailable)
        // What isn't known here never leads to "Log out".
        default: .failure(status >= 500 || status == 429 ? .connection : status == 401 ? .startOver : .later)
        }
    }
    
    private nonisolated struct PassBody: Decodable {
        let password: String
        let seconds: Double
        
        enum CodingKeys: String, CodingKey {
            case password = "one_time_password"
            case seconds = "ttl_seconds"
        }
    }
}

private extension Result<WitlyResetPass, WitlyStartFresh.Reason> {
    var isConnectionFailure: Bool {
        if case .failure(.connection) = self {
            true
        } else {
            false
        }
    }
}

extension WitlyStartFresh {
    /// Nil for a session that can't do it, as in tests.
    convenience init?(clientProxy: ClientProxyProtocol, service: WitlyStartFreshService, otherDevices: WitlyOtherDevices, onDone: @escaping (Date?) -> Void) {
        guard let recovery = (clientProxy as? ClientProxy)?.witlyFirstDeviceRecovery,
              let controller = clientProxy.secureBackupController as? SecureBackupController,
              let savedCode = WitlySavedRecoveryCode(clientProxy: clientProxy) else { return nil }
        var actions = Actions(savedCode: savedCode, signOutOthers: { await otherDevices.signOut(with: $0) },
                              requestPass: { await service.requestPass(credential: $0, challenge: $1, deviceID: recovery.deviceID) })
        actions.onDone = onDone
        self.init(recovery: recovery, controller: controller,
                  actions: actions)
    }
}

extension WitlyStartFresh.Actions {
    /// Looks for the codes on this phone in `savedCode`.
    init(savedCode: WitlySavedRecoveryCode, signOutOthers: @escaping (WitlyFreshCredential) async -> WitlyStartFresh.Reason?,
         requestPass: @escaping (WitlyFreshCredential, WitlyDeletionChallenge) async -> Result<WitlyResetPass, WitlyStartFresh.Reason>) {
        self.init(signOutOthers: signOutOthers, requestPass: requestPass, workingCode: {
            guard case .works(let code) = await savedCode.current() else { return nil }
            return code
        }, codeOnPhone: { await savedCode.copyToConfirm() })
    }
}
