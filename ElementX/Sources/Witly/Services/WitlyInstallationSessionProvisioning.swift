//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The Matrix credentials for *this specific installation*, produced by
/// `POST /provision/installation-sessions`. Unlike `WitlyMatrixCredentials` (the legacy, shared
/// `admin_access_token`/device-ID identity every installation of a user used to receive — see
/// `WitlyCryptoIdentityStore`), `deviceID` here is always the backend's own freshly-issued value —
/// there is no `WITLY_IOS`/whoami fallback, because the response always carries it directly.
nonisolated struct WitlyInstallationMatrixCredentials: Sendable {
    let userID: String
    let accessToken: String
    let homeserverURL: String
    let deviceID: String
    /// Additive, backend-attested claim: `true` only when the backend's `POST
    /// /provision/installation-sessions` atomically authorized *this* installation as the single
    /// one eligible to bootstrap the account's P1 recovery code (see `InstallationSessionResponse`,
    /// `app/services/installation_enrollment.py` on the backend, and
    /// `WitlyRecoveryCodeEligibilityGate`). `false` for every other, later installation of the same
    /// account, and `false` (never a decode failure) if the backend response simply omits the
    /// field. **Not a device-trust or verification signal of any kind** — see the eligibility gate
    /// for how this must be combined with local/SDK state before ever being acted on.
    let isFirstInstall: Bool
}

nonisolated enum WitlyInstallationSessionError: Error, Sendable {
    /// No Supabase account is signed in yet — there is nothing to scope an installation secret to.
    case missingSupabaseAccount
    case requestFailed
}

/// Issues this installation's own per-device Matrix session — the P0 replacement for onboarding
/// ever restoring Element's Matrix session from the legacy shared-identity provisioning response
/// (`WitlyProvisioning`/`WitlyMatrixCredentials`).
///
/// There is no fallback to the shared identity: if issuance fails, the caller must surface a
/// normal, retryable onboarding failure (see `WitlyOnboardingFlowCoordinator`) rather than silently
/// restoring the shared/legacy credentials instead. Since there are no existing installations to
/// preserve, this has no migration/decision step — it is simply the only way a fresh Witly install
/// ever obtains a Matrix session.
@MainActor
struct WitlyInstallationSessionProvisioning {
    private let api: AGChatAPIClient
    private let credentialStore: WitlyInstallationCredentialStore
    
    init(api: AGChatAPIClient, credentialStore: WitlyInstallationCredentialStore = WitlyInstallationCredentialStore()) {
        self.api = api
        self.credentialStore = credentialStore
    }
    
    /// Issues (or re-issues) this installation's per-device Matrix session for `supabaseUserID`,
    /// proving installation identity with this device's own persisted `WitlyInstallationSecret` —
    /// generated once and reused thereafter, never logged, never sent anywhere but this request body.
    func provisionInstallationSession(supabaseUserID: String) async throws -> WitlyInstallationMatrixCredentials {
        let secret = try credentialStore.secret(forSupabaseUserID: supabaseUserID)
        
        do {
            let response = try await api.createInstallationSession(installationSecret: secret)
            WitlyLog.info("Installation session issued; deviceID=\(response.matrixDeviceId)")
            return WitlyInstallationMatrixCredentials(userID: response.matrixUserId,
                                                      accessToken: response.matrixAccessToken,
                                                      homeserverURL: response.homeserverUrl,
                                                      deviceID: response.matrixDeviceId,
                                                      isFirstInstall: response.isFirstInstall)
        } catch is AGChatAPIError {
            // Never logs/surfaces the server-supplied `detail` — it could describe internal
            // backend state this client has no business reporting onward.
            WitlyLog.error("Failed issuing installation session")
            throw WitlyInstallationSessionError.requestFailed
        }
    }
}
