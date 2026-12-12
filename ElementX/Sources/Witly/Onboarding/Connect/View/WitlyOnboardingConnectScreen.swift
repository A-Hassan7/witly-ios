//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI
import UniformTypeIdentifiers

/// The connect step of onboarding: picker (WhatsApp and Instagram, others "coming soon") → preparing →
/// WhatsApp phone entry → pairing code, or Instagram username/password → optional verification →
/// connected. Mirrors the web fork's `ConnectDialog`.
struct WitlyOnboardingConnectScreen: View {
    @Bindable var context: WitlyOnboardingConnectViewModel.Context
    
    var body: some View {
        Group {
            switch context.viewState.phase {
            case .picker:
                picker
            case .preparing, .ready:
                preparing
            case .phone:
                phoneEntry
            case .pairing:
                pairing
            case .instagramLogin:
                instagramLogin
            case .instagramVerification(let prompt):
                instagramVerification(prompt)
            case .instagramWaiting(let wait):
                instagramWaiting(wait)
            case .instagramWebChallenge:
                instagramWebChallenge
            case .connected:
                connected
            }
        }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .interactiveDismissDisabled()
        .sheet(isPresented: $context.isShowingWebChallenge) {
            if case .instagramWebChallenge(let challenge) = context.viewState.phase {
                WitlyInstagramChallengeSheet(challenge: challenge,
                                             onFinished: { context.send(viewAction: .finishWebChallenge(cookies: $0)) },
                                             onCancel: { context.send(viewAction: .cancelWebChallenge) })
            }
        }
        .witlyDiagnosticsAlert(prompt: context.viewState.diagnosticsPrompt,
                               share: { context.send(viewAction: .shareDiagnostics) },
                               dismiss: { context.send(viewAction: .dismissDiagnostics) })
        .onDisappear { context.send(viewAction: .dismissDiagnostics) }
    }
    
    // MARK: - Picker
    
    private var picker: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                BigIcon(icon: \.chatSolid)
                Text("Connect your chats")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Bring your conversations into Witly. Pick where you chat and we'll link it up.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                
                VStack(spacing: 10) {
                    platformRow(name: "WhatsApp", subtitle: "Link with your phone number", enabled: true) {
                        Text("🟢").font(.title2)
                    } action: {
                        context.send(viewAction: .connectWhatsApp)
                    }
                    .accessibilityIdentifier("witlyConnectWhatsAppRow")
                    platformRow(name: "Instagram", subtitle: "Log in with your username", enabled: true) {
                        instagramMark(size: 28)
                    } action: {
                        context.send(viewAction: .connectInstagram)
                    }
                    .accessibilityIdentifier("witlyConnectInstagramRow")
                    platformRow(name: "Messenger", subtitle: "Coming soon", enabled: false) {
                        Text("💬").font(.title2)
                    } action: { }
                    platformRow(name: "Discord", subtitle: "Coming soon", enabled: false) {
                        Text("🎮").font(.title2)
                    } action: { }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            Button("Skip for now") {
                context.send(viewAction: .skip)
            }
            .buttonStyle(.compound(.tertiary))
        }
    }
    
    private func platformRow(name: String, subtitle: String, enabled: Bool,
                             @ViewBuilder icon: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                icon()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.compound.bodyLGSemibold)
                        .foregroundColor(.compound.textPrimary)
                    Text(subtitle)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textSecondary)
                }
                Spacer()
                if enabled {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(.compound.iconAccentTertiary)
                } else {
                    Text("Soon")
                        .font(.compound.bodyXSSemibold)
                        .foregroundColor(.compound.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.compound.bgSubtleSecondaryLevel0)
                        .clipShape(Capsule())
                }
            }
            .padding(14)
            .background(Color.compound.bgCanvasDefault)
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Color.compound.borderInteractiveSecondary)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .opacity(enabled ? 1 : 0.6)
        }
        .disabled(!enabled)
        .buttonStyle(.plain)
    }
    
    // MARK: - Preparing
    
    /// I2-3: while WhatsApp is being prepared, use the wait to show how connecting will work —
    /// a looping instructional placeholder (final content/video TBD) plus a lightweight step list.
    /// Stays on this same screen once ready (in case the user hasn't finished reading it yet) —
    /// only the bottom content changes, from an indeterminate bar to a Continue button.
    private var preparing: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                if context.viewState.platform == .instagram {
                    instagramMark(size: 44)
                } else {
                    Text("🟢").font(.system(size: 40))
                }
                
                if let errorMessage = context.viewState.errorMessage {
                    Text("That didn't work")
                        .font(.compound.headingMDBold)
                        .foregroundColor(.compound.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(errorMessage)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("witlyConnectErrorMessage")
                    Button(L10n.actionRetry) {
                        context.send(viewAction: .retryPrepare)
                    }
                    .buttonStyle(.compound(.primary))
                    .accessibilityIdentifier("witlyConnectRetryButton")
                } else if context.viewState.platform == .instagram {
                    Text("Getting Instagram ready…")
                        .font(.compound.headingMDBold)
                        .foregroundColor(.compound.textPrimary)
                        .multilineTextAlignment(.center)
                    Text("This only takes a moment.")
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textSecondary)
                        .multilineTextAlignment(.center)
                    WitlyIndeterminateBar()
                        .frame(width: 200)
                } else {
                    Text("Getting WhatsApp ready…")
                        .font(.compound.headingMDBold)
                        .foregroundColor(.compound.textPrimary)
                        .multilineTextAlignment(.center)
                    Text("We're preparing your connection. Here's what you'll do next.")
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textSecondary)
                        .multilineTextAlignment(.center)
                    
                    whatsAppTutorialPlaceholder
                    whatsAppStepsSummary
                    
                    if context.viewState.phase == .preparing {
                        WitlyIndeterminateBar()
                            .frame(width: 200)
                    }
                }
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            if context.viewState.phase == .ready {
                Button(L10n.actionContinue) {
                    context.send(viewAction: .confirmReady)
                }
                .buttonStyle(.compound(.primary))
            }
        }
    }
    
    private var whatsAppTutorialPlaceholder: some View {
        VStack(spacing: 6) {
            Text("How connecting WhatsApp works")
                .font(.compound.bodyXSSemibold)
                .foregroundColor(.compound.textSecondary)
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.compound.bgSubtleSecondaryLevel0)
                .frame(height: 140)
                .overlay {
                    VStack(spacing: 6) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(.compound.iconAccentTertiary)
                        Text("Tutorial preview")
                            .font(.compound.bodyXS)
                            .foregroundColor(.compound.textSecondary)
                    }
                }
        }
    }
    
    private var whatsAppStepsSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("1. Open WhatsApp")
            Text("2. Go to Linked Devices")
            Text("3. Enter the code we give you")
        }
        .font(.compound.bodySM)
        .foregroundColor(.compound.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    // MARK: - Phone entry
    
    private var phoneEntry: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                BigIcon(icon: \.chatSolid)
                Text("What's your WhatsApp number?")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Enter the number linked to your WhatsApp account. You'll get a code to confirm it's you.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                
                WitlyPhoneNumberField(value: $context.phoneNumber)
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            VStack(spacing: 12) {
                if let errorMessage = context.viewState.errorMessage {
                    Text(errorMessage)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                }
                Button(context.viewState.isLoading ? "Just a sec…" : "Send me a code") {
                    context.send(viewAction: .submitPhone)
                }
                .buttonStyle(.compound(.primary))
                .disabled(context.viewState.isLoading)
            }
        }
    }
    
    // MARK: - Pairing
    
    private var pairing: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                BigIcon(icon: \.chatSolid)
                Text("Check your phone for a WhatsApp alert")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Open WhatsApp → Linked devices → Link a device, then enter this code.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                
                if let errorMessage = context.viewState.errorMessage {
                    Text(errorMessage)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                } else if let code = context.viewState.pairingCode {
                    WitlyWhatsAppPairingCodeButton(code: code)
                        .id(code)
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Waiting for your phone…")
                            .font(.compound.bodySM)
                            .foregroundColor(.compound.textSecondary)
                    }
                } else {
                    ProgressView()
                }
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            Button(L10n.actionStartOver) {
                context.send(viewAction: .startOver)
            }
            .buttonStyle(.compound(.tertiary))
        }
    }
    
    // MARK: - Instagram
    
    private func instagramMark(size: CGFloat) -> some View {
        Image("WitlyInstagramMark")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
    
    private var instagramErrorBlock: some View {
        VStack(spacing: 8) {
            if let errorMessage = context.viewState.errorMessage {
                Text(errorMessage)
                    .font(.compound.bodySM)
                    .foregroundColor(.compound.textCriticalPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("witlyInstagramErrorMessage")
            }
            if context.viewState.offersOpenInstagram {
                // Fixed, trusted destination: only Instagram itself can complete these checks.
                Link("Open Instagram", destination: URL(string: "https://www.instagram.com/")!)
                    .font(.compound.bodyMDSemibold)
                    .accessibilityIdentifier("witlyInstagramOpenLink")
            }
        }
    }
    
    private var instagramLogin: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                instagramMark(size: 44)
                Text("Log in to Instagram")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Use the same username and password you use on Instagram. Your password is sent securely to Instagram and isn't saved on this device.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                
                VStack(spacing: 12) {
                    TextField("Username or email", text: $context.instagramUsername)
                        .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                                  accessibilityIdentifier: "witlyInstagramUsernameField"))
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                    SecureField("Password", text: $context.instagramPassword)
                        .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                                  accessibilityIdentifier: "witlyInstagramPasswordField"))
                        .textContentType(.password)
                        .submitLabel(.go)
                        .onSubmit { context.send(viewAction: .submitInstagramCredentials) }
                }
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            VStack(spacing: 12) {
                instagramErrorBlock
                if context.viewState.isLoading {
                    ProgressView()
                }
                Button("Log in") {
                    context.send(viewAction: .submitInstagramCredentials)
                }
                .buttonStyle(.compound(.primary))
                .disabled(context.viewState.isLoading)
                .accessibilityIdentifier("witlyInstagramLoginButton")
                Button("Skip for now") {
                    context.send(viewAction: .skip)
                }
                .buttonStyle(.compound(.tertiary))
            }
        }
    }
    
    private func instagramVerification(_ prompt: WitlyLoginPrompt) -> some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                instagramMark(size: 44)
                Text("Verify it's you")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(prompt.instructions
                    ?? "Instagram needs one more thing to finish logging you in.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                
                VStack(spacing: 12) {
                    ForEach(prompt.fields, id: \.id) { field in
                        verificationField(field)
                    }
                }
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            VStack(spacing: 12) {
                instagramErrorBlock
                if context.viewState.isLoading {
                    ProgressView()
                }
                Button(L10n.actionContinue) {
                    context.send(viewAction: .submitInstagramVerification)
                }
                .buttonStyle(.compound(.primary))
                .disabled(context.viewState.isLoading)
                .accessibilityIdentifier("witlyInstagramVerifyButton")
                Button(L10n.actionStartOver) {
                    context.send(viewAction: .startOver)
                }
                .buttonStyle(.compound(.tertiary))
            }
        }
    }
    
    @ViewBuilder
    private func verificationField(_ field: WitlyLoginPromptField) -> some View {
        let values = $context.verificationValues
        let value = Binding(get: { values.wrappedValue[field.id] ?? "" },
                            set: { values.wrappedValue[field.id] = $0 })
        switch field.kind {
        case .password:
            SecureField(field.label, text: value)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlyInstagramVerificationField"))
                .textContentType(.password)
        case .code:
            TextField(field.label, text: value)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlyInstagramVerificationField"))
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
        case .username, .text:
            TextField(field.label, text: value)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlyInstagramVerificationField"))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
    
    private func instagramWaiting(_ wait: WitlyLoginWait) -> some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                instagramMark(size: 44)
                Text("Approve the login on Instagram")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(wait.instructions
                    ?? "Open Instagram on your phone and approve this login attempt.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                if let code = wait.displayCode {
                    Text(code)
                        .font(.system(.largeTitle, design: .monospaced).bold())
                        .foregroundColor(.compound.textActionAccent)
                }
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Waiting for you…")
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textSecondary)
                }
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            Button(L10n.actionStartOver) {
                context.send(viewAction: .startOver)
            }
            .buttonStyle(.compound(.tertiary))
        }
    }
    
    private var instagramWebChallenge: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                instagramMark(size: 44)
                Text("Finish the check on Instagram")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Instagram needs to confirm it's you. We'll open Instagram in a secure window: sign in there if asked and complete the check. Witly never sees your password, and only receives the session needed to link your chats.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            VStack(spacing: 12) {
                instagramErrorBlock
                if context.viewState.isLoading {
                    ProgressView()
                }
                Button(context.viewState.isLoading ? "Just a sec…" : "Open Instagram") {
                    context.send(viewAction: .reopenWebChallenge)
                }
                .buttonStyle(.compound(.primary))
                .disabled(context.viewState.isLoading)
                .accessibilityIdentifier("witlyInstagramOpenChallengeButton")
                Button(L10n.actionStartOver) {
                    context.send(viewAction: .startOver)
                }
                .buttonStyle(.compound(.tertiary))
            }
        }
    }
    
    // MARK: - Connected
    
    private var connected: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                BigIcon(icon: \.checkCircleSolid, style: .successSolid)
                Text("\(context.viewState.platform.name) is connected!")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Your chats are on their way in. It can take a moment for everything to show up.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            Button("Take me to my chats") {
                context.send(viewAction: .finish)
            }
            .buttonStyle(.compound(.primary))
        }
    }
}

private struct WitlyWhatsAppPairingCodeButton: View {
    let code: String
    
    @State private var lastCopiedAt: Date?
    
    var body: some View {
        Button {
            // Temporary and local only: this code is used to link a WhatsApp account.
            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: code]],
                                          options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
            lastCopiedAt = Date()
            AccessibilityNotification.Announcement("Pairing code copied").post()
        } label: {
            VStack(spacing: 4) {
                Text(code)
                    .font(.system(.largeTitle, design: .monospaced).bold())
                    .foregroundColor(.compound.textActionAccent)
                    .multilineTextAlignment(.center)
                Label(lastCopiedAt == nil ? "Tap to copy" : "Copied",
                      systemImage: lastCopiedAt == nil ? "doc.on.doc" : "checkmark")
                    .font(.compound.bodySM)
                    .foregroundColor(.compound.textSecondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copy WhatsApp pairing code")
        .accessibilityValue(code)
        .accessibilityIdentifier("witlyCopyWhatsAppPairingCode")
        .task(id: lastCopiedAt) {
            guard lastCopiedAt != nil else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                lastCopiedAt = nil
            } catch is CancellationError {
                // A newer tap or moving away cancels the old confirmation.
            } catch { }
        }
    }
}

struct WitlyOnboardingConnectScreen_Previews: PreviewProvider, TestablePreview {
    static let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession())
    
    static var previews: some View {
        WitlyOnboardingConnectScreen(context: viewModel.context)
    }
}
