//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import LocalAuthentication
import SFSafeSymbols
import SwiftUI
import UniformTypeIdentifiers

/// "Show my code" in the question before a log-out opens the page Recovery code and shows the code there at once.
@MainActor
final class WitlyCodeShowing {
    /// Only once. If Face ID is cancelled, the button of the page is there as usual.
    private(set) var isAsked: Bool
    /// "I've saved it" was tapped, whether the code showed at once or with the button.
    let onKept: () -> Void
    
    init(isAsked: Bool, onKept: @escaping () -> Void) {
        self.isAsked = isAsked
        self.onKept = onKept
    }
    
    func take() -> Bool {
        defer { isAsked = false }
        return isAsked
    }
    
    /// The normal page can come much later then, and nobody expects Face ID any more. The code waits for its button.
    func pageCanNotCheck(_ canNotCheck: Bool) {
        if canNotCheck {
            isAsked = false
        }
    }
}

/// A deliberate, device-authenticated reveal. This does not sync, generate, rotate or log a code.
struct WitlyRecoveryCodeRevealRow: View {
    /// When the code shows, for how long and after which question is the same in each.
    enum Look {
        case today
        /// A row in a group of the redesign.
        case row
        /// The button of the redesign's page, until the user has kept the code.
        case page
    }
    
    let client: ClientProxyProtocol
    let look: Look
    private let reminder: WitlyCodeReminder?
    private let showing: WitlyCodeShowing?
    /// For the page, which leaves a code where it is while it asks the server.
    @Binding private var isShown: Bool
    /// The server hasn't answered yet, so nobody says that they have saved the code.
    private let isWaiting: Bool
    @State private var reveal: WitlyRecoveryCodeReveal
    @Environment(\.scenePhase) private var scenePhase
    @State private var revealedCode: WitlyRecoveryCode?
    @State private var revealFailed = false
    @State private var authInProgress = false
    @State private var request: Task<Void, Never>?
    @State private var expiry: Task<Void, Never>?
    /// The code was there to be written down, which takes longer than it shows. So "I've saved it" stays after it is hidden.
    @State private var wasShown = false
    @State private var isCopied = false
    @State private var rowsOnScreen = 0
    @State private var keeping = WitlyCodeReminder.Status()
    
    #if DEBUG
    /// An invented code, shown instead of the phone's own and without Face ID, for made-up data. The phone's own is never read then.
    static var madeUpCode: WitlyRecoveryCode?
    #endif
    
    /// What iOS says while it asks.
    static let reason = "Show your Witly recovery code"
    
    /// - Parameter reminder: nil for the one of `client`.
    init(client: ClientProxyProtocol, look: Look = .today, reminder: WitlyCodeReminder? = nil, showing: WitlyCodeShowing? = nil,
         isShown: Binding<Bool> = .constant(false), isWaiting: Bool = false) {
        self.client = client
        self.look = look
        self.showing = showing
        _isShown = isShown
        self.isWaiting = isWaiting
        self.reminder = reminder ?? client.witlyCodeReminder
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
            // In today's list these count for each of its rows, and with large text the first ones are gone before the last one is in sight.
            .onAppear { rowsOnScreen += 1 }
            .onDisappear {
                rowsOnScreen -= 1
                guard rowsOnScreen <= 0 else { return }
                request?.cancel()
                request = nil
                hideCode()
            }
            .onReceive(reminder.statuses) { keeping = $0 }
            .task(id: isOffered && scenePhase == .active) { await showAtOnceIfAsked() }
    }
    
    private var isOffered: Bool {
        #if DEBUG
        if Self.madeUpCode != nil {
            return true
        }
        #endif
        return reveal.isOffered
    }
    
    @ViewBuilder
    private var content: some View {
        switch look {
        case .today: todaysContent
        case .row: redesignedContent
        case .page: pageContent
        }
    }
    
    @ViewBuilder
    private var todaysContent: some View {
        if isOffered {
            if keeping.isKept == false {
                VStack(alignment: .leading, spacing: 8) {
                    Text(keeping.pageTitle)
                        .font(.compound.bodyLGSemibold)
                        .foregroundStyle(.compound.textPrimary)
                    Text(keeping.pageMessage)
                        .font(.compound.bodySM)
                        .foregroundStyle(.compound.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            
            Button(keeping.isKept == false ? UntranslatedL10n.screenWitlySecurityShowCode : "Show Witly recovery code") { show() }
                .disabled(authInProgress)
                .accessibilityIdentifier("witlyShowRecoveryCode")
                .task { await reveal.refresh() }
            
            if scenePhase == .active, let revealedCode {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Write this code down and keep it somewhere safe. Anyone with it could recover your encrypted chats.")
                    Text(revealedCode.rawValue)
                        .font(.system(.body, design: .monospaced))
                        .privacySensitive()
                }
                .privacySensitive()
                // Each in a row of its own, as a row with several buttons does all of them at once.
                Button(isCopied ? L10n.commonCopiedToClipboard : L10n.actionCopy) { copyCode(revealedCode) }
                    .accessibilityIdentifier("witlyCopyRecoveryCode")
                Button(UntranslatedL10n.screenWitlySecurityHideRecoveryCode) { hideCode() }
            }
            
            if wasShown, keeping.isKept == false {
                Button(UntranslatedL10n.screenWitlySecurityCodeKept) { keepCode() }
                    .disabled(isWaiting)
                    .accessibilityIdentifier("witlyKeptRecoveryCode")
            }
            
            if revealFailed {
                Text("Witly couldn’t verify this recovery code. Check your connection and try again.")
                    .font(.footnote)
            }
        }
    }
    
    @ViewBuilder
    private var redesignedContent: some View {
        if isOffered {
            VStack(spacing: 0) {
                WitlyBoardRow(icon: .system(Self.questionSymbol), title: UntranslatedL10n.screenWitlySecurityShowCode, leads: false) { show() }
                    .disabled(authInProgress)
                    .accessibilityIdentifier("witlyShowRecoveryCode")
                    .task { await reveal.refresh() }
                
                if scenePhase == .active, let revealedCode {
                    WitlyShownRecoveryCode(code: revealedCode, isCopied: isCopied) { copyCode(revealedCode) } onHide: { hideCode() }
                }
                if revealFailed {
                    WitlyBoardFoot(text: "Witly couldn’t verify this recovery code. Check your connection and try again.")
                        .padding(.bottom, WitlyTokens.Space.insideRowVertical)
                }
            }
        }
    }
    
    @ViewBuilder
    private var pageContent: some View {
        if isOffered {
            VStack(spacing: WitlyTokens.Space.insideRowVertical) {
                if scenePhase == .active, let revealedCode {
                    WitlyShownRecoveryCode(code: revealedCode, isCopied: isCopied, isWaiting: isWaiting) {
                        copyCode(revealedCode)
                    } onKept: {
                        keepCode()
                    } onHide: {
                        hideCode()
                    }
                } else {
                    WitlyMainButton(title: UntranslatedL10n.screenWitlySecurityShowCode) { show() }
                        .disabled(authInProgress)
                        .accessibilityIdentifier("witlyShowRecoveryCode")
                    if wasShown {
                        WitlyTextButton(title: UntranslatedL10n.screenWitlySecurityCodeKept) { keepCode() }
                            .disabled(isWaiting)
                            .accessibilityIdentifier("witlyKeptRecoveryCode")
                    }
                }
                if revealFailed {
                    WitlyBoardFoot(text: "Witly couldn’t verify this recovery code. Check your connection and try again.")
                }
            }
            .task { await reveal.refresh() }
        }
    }
    
    /// What the phone will ask with. Without Face ID or Touch ID that is the passcode.
    private static let questionSymbol: SFSymbol = {
        let context = LAContext()
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) ? context.biometryType.systemSymbol : .lock
    }()
    
    private func showAtOnceIfAsked() async {
        guard showing?.isAsked == true, isOffered, scenePhase == .active else { return }
        // The page is still coming in. If this row makes room for another one meanwhile, that one goes on.
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled, showing?.take() == true else { return }
        show()
    }
    
    private func show() {
        guard !isWaiting || revealedCode == nil else { return } // It is there, and hidden it couldn't come back before the answer.
        _ = showing?.take() // After a tap it doesn't show by itself as well.
        request?.cancel()
        request = Task { await authenticateAndReveal() }
    }
    
    /// Somewhere else than on this phone, as far as the app can know.
    private func keepCode() {
        hideCode()
        wasShown = false
        Task { [reminder] in await reminder?.codeWasKept() }
        showing?.onKept()
    }
    
    /// This doesn't count as kept, as the copy is gone after two minutes.
    private func copyCode(_ code: WitlyRecoveryCode) {
        WitlyRecoveryCodeClipboard.copy(code)
        isCopied = true
        AccessibilityNotification.Announcement(L10n.commonCopiedToClipboard).post()
    }
    
    private func authenticateAndReveal() async {
        guard !authInProgress else { return }
        hideCode()
        revealFailed = false
        authInProgress = true
        defer { authInProgress = false }
        do {
            #if DEBUG
            if let code = Self.madeUpCode {
                return showCode(code)
            }
            #endif
            // Fail closed on an offline request, an outdated code, or a changed session.
            guard try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: Self.reason),
                  !Task.isCancelled, scenePhase == .active,
                  let code = await reveal.codeToShow(),
                  !Task.isCancelled, scenePhase == .active
            else {
                if !Task.isCancelled {
                    revealFailed = true
                }
                return
            }
            showCode(code)
        } catch {
            if !Task.isCancelled, !Self.isCancelled(error) {
                revealFailed = true
            }
        }
    }
    
    /// Then nothing is wrong with the code, and the page stays as it was.
    static func isCancelled(_ error: Error) -> Bool {
        guard let code = (error as? LAError)?.code else { return false }
        return [LAError.Code.userCancel, .appCancel, .systemCancel].contains(code)
    }
    
    private func showCode(_ code: WitlyRecoveryCode) {
        revealedCode = code
        isShown = true
        wasShown = true
        expiry = Task {
            try? await Task.sleep(for: .seconds(30))
            if !Task.isCancelled {
                hideCode()
            }
        }
    }
    
    private func hideCode() {
        expiry?.cancel()
        expiry = nil
        revealedCode = nil
        if isShown {
            isShown = false
        }
        isCopied = false
    }
}

enum WitlyRecoveryCodeClipboard {
    static let lifetime: TimeInterval = 120
    
    /// Only on this device, and not for long: whoever has the code can read the old messages.
    static func copy(_ code: WitlyRecoveryCode, to pasteboard: UIPasteboard = .general, now: Date = .now) {
        pasteboard.setItems([[UTType.utf8PlainText.identifier: code.rawValue]], options: options(now: now))
    }
    
    static func options(now: Date) -> [UIPasteboard.OptionsKey: Any] {
        [.localOnly: true, .expirationDate: now.addingTimeInterval(lifetime)]
    }
}
