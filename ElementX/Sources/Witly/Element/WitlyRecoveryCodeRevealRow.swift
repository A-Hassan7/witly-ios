//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import LocalAuthentication
import SFSafeSymbols
import SwiftUI

/// A deliberate, device-authenticated reveal. This does not sync, generate, rotate or log a code.
struct WitlyRecoveryCodeRevealRow: View {
    let client: ClientProxyProtocol
    /// In the look of the redesign. When the code shows, for how long and after which question is the same.
    let isRedesigned: Bool
    @State private var reveal: WitlyRecoveryCodeReveal
    @Environment(\.scenePhase) private var scenePhase
    @State private var revealedCode: WitlyRecoveryCode?
    @State private var revealFailed = false
    @State private var authInProgress = false
    @State private var request: Task<Void, Never>?
    @State private var expiry: Task<Void, Never>?
    
    init(client: ClientProxyProtocol, isRedesigned: Bool = false) {
        self.client = client
        self.isRedesigned = isRedesigned
        reveal = WitlyRecoveryCodeReveal(client: client, savedCode: WitlySavedRecoveryCode(clientProxy: client))
    }
    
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
        if isRedesigned {
            redesignedContent
        } else {
            todaysContent
        }
    }
    
    @ViewBuilder
    private var todaysContent: some View {
        if reveal.isOffered {
            Button("Show Witly recovery code") {
                request?.cancel()
                request = Task { await authenticateAndReveal() }
            }
            .disabled(authInProgress)
            .accessibilityIdentifier("witlyShowRecoveryCode")
            .task { await reveal.refresh() }
            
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
    
    @ViewBuilder
    private var redesignedContent: some View {
        if reveal.isOffered {
            VStack(spacing: 0) {
                WitlyBoardRow(icon: .system(Self.questionSymbol), title: UntranslatedL10n.screenWitlySecurityShowCode, leads: false) {
                    request?.cancel()
                    request = Task { await authenticateAndReveal() }
                }
                .disabled(authInProgress)
                .accessibilityIdentifier("witlyShowRecoveryCode")
                .task { await reveal.refresh() }
                
                if scenePhase == .active, let revealedCode {
                    WitlyShownRecoveryCode(code: revealedCode) { hideCode() }
                }
                if revealFailed {
                    WitlyBoardFoot(text: "Witly couldn’t verify this recovery code. Check your connection and try again.")
                        .padding(.bottom, WitlyTokens.Space.insideRowVertical)
                }
            }
        }
    }
    
    /// What the phone will ask with. Without Face ID or Touch ID that is the passcode.
    private static let questionSymbol: SFSymbol = {
        let context = LAContext()
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) ? context.biometryType.systemSymbol : .lock
    }()
    
    private func authenticateAndReveal() async {
        guard !authInProgress else { return }
        hideCode()
        revealFailed = false
        authInProgress = true
        defer { authInProgress = false }
        do {
            // Fail closed on an offline request, an outdated code, or a changed session.
            guard try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Show your Witly recovery code"),
                  !Task.isCancelled, scenePhase == .active,
                  let code = await reveal.codeToShow(),
                  !Task.isCancelled, scenePhase == .active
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
