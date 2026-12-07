//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import LocalAuthentication
import SwiftUI

/// A deliberate, device-authenticated reveal. This does not sync, generate, rotate or log a code.
struct WitlyRecoveryCodeRevealRow: View {
    let client: ClientProxyProtocol
    @Environment(\.scenePhase) private var scenePhase
    @State private var revealedCode: WitlyRecoveryCode?
    @State private var revealFailed = false
    @State private var authInProgress = false
    @State private var request: Task<Void, Never>?
    @State private var expiry: Task<Void, Never>?
    
    var body: some View {
        content
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    hideCode()
                }
            }
            .onReceive(client.verificationStatePublisher) { state in
                if state != .verified {
                    hideCode()
                }
            }
            .onReceive(client.secureBackupController.recoveryState) { state in
                if state != .enabled {
                    hideCode()
                }
            }
            .onReceive(client.secureBackupController.keyBackupState) { state in
                if state != .enabled {
                    hideCode()
                }
            }
            .onDisappear {
                request?.cancel()
                request = nil
                hideCode()
            }
    }
    
    @ViewBuilder
    private var content: some View {
        if let account, let deviceID = client.deviceID, mayReveal(account, deviceID: deviceID) {
            Button("Show Witly recovery code") {
                request?.cancel()
                request = Task { await authenticateAndReveal(account, deviceID: deviceID) }
            }
            .disabled(authInProgress)
            .accessibilityIdentifier("witlyShowRecoveryCode")
            
            if scenePhase == .active, let revealedCode {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Write this code down and keep it somewhere safe. Anyone with it could recover your encrypted chats.")
                    Text(revealedCode.rawValue)
                        .font(.system(.body, design: .monospaced))
                        .privacySensitive()
                    Button("Hide recovery code") { hideCode() }
                }
                .privacySensitive()
            }
            
            if revealFailed {
                Text("Witly couldn’t verify this recovery code. Check your connection and try again.")
                    .font(.footnote)
            }
        }
    }
    
    private var account: WitlyCanonicalAccount? {
        guard !client.userID.isEmpty, !client.homeserver.isEmpty else { return nil }
        return WitlyCanonicalAccount(userID: client.userID, homeserverURL: client.homeserver)
    }
    
    private func mayReveal(_ account: WitlyCanonicalAccount, deviceID: String) -> Bool {
        guard client.verificationStatePublisher.value == .verified,
              client.secureBackupController.recoveryState.value == .enabled,
              client.secureBackupController.keyBackupState.value == .enabled,
              !WitlyRecoveryStoragePendingIndicatorStore().isStoragePending(for: account.userID, deviceID: deviceID)
        else { return false }
        return (try? WitlyRecoveryPassphraseStagingStore().hasAttemptedMarker(for: account, deviceID: deviceID)) == true
    }
    
    private func authenticateAndReveal(_ expectedAccount: WitlyCanonicalAccount, deviceID: String) async {
        guard !authInProgress else { return }
        hideCode()
        revealFailed = false
        authInProgress = true
        defer { authInProgress = false }
        do {
            let context = LAContext()
            guard try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Show your Witly recovery code"),
                  !Task.isCancelled, scenePhase == .active,
                  account?.canonicalKey == expectedAccount.canonicalKey, client.deviceID == deviceID,
                  mayReveal(expectedAccount, deviceID: deviceID),
                  let code = try WitlyRecoveryCodeStore().loadCode(for: expectedAccount),
                  !code.rawValue.isEmpty,
                  try code.rawValue == (WitlyRecoveryPassphraseStagingStore().stagedPassphrase(for: expectedAccount, deviceID: deviceID))
            else {
                if !Task.isCancelled {
                    revealFailed = true
                }
                return
            }
            // Matching local copies are not proof the current homeserver key is unchanged.
            // Fail closed on an offline request, a stale code, or a changed session.
            guard let controller = client.secureBackupController as? SecureBackupController,
                  await controller.canOpenWitlyRecovery(with: code),
                  !Task.isCancelled, scenePhase == .active,
                  account?.canonicalKey == expectedAccount.canonicalKey, client.deviceID == deviceID,
                  mayReveal(expectedAccount, deviceID: deviceID)
            else {
                if !Task.isCancelled {
                    revealFailed = true
                }
                return
            }
            revealedCode = code
            expiry = Task {
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled {
                    hideCode()
                }
            }
        } catch {
            if !Task.isCancelled {
                revealFailed = true
            }
        }
    }
    
    private func hideCode() {
        expiry?.cancel()
        expiry = nil
        revealedCode = nil
    }
}
