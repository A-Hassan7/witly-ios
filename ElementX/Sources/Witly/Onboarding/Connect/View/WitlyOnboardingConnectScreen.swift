//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI
import UniformTypeIdentifiers

/// The connect step of onboarding: picker (WhatsApp, Instagram and, where enabled, Slack) → preparing →
/// WhatsApp phone entry → pairing code, or Instagram username/password → optional verification →
/// connected. Mirrors the web fork's `ConnectDialog`.
struct WitlyOnboardingConnectScreen: View {
    @Bindable var context: WitlyOnboardingConnectViewModel.Context
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var isInstagramPasswordFocused: Bool
    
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
            case .instagramWebChallenge(let challenge):
                instagramWebChallenge(challenge)
            case .slackEmail:
                slackEmail
            case .slackEmailCode:
                slackEmailCode
            case .slackWorkspace(let options):
                slackWorkspace(options)
            case .slackMFA:
                slackMFA
            case .slackCaptcha:
                slackCaptcha
            case .slackBrowserRequired:
                slackNotice(title: UntranslatedL10n.screenWitlySlackBrowserRequiredTitle,
                            message: UntranslatedL10n.screenWitlySlackBrowserRequiredMessage,
                            identifier: "witlySlackBrowserRequired")
            case .slackUnavailable:
                slackNotice(title: UntranslatedL10n.screenWitlySlackUnavailableTitle,
                            message: UntranslatedL10n.screenWitlySlackUnavailableMessage,
                            identifier: "witlySlackUnavailable")
            case .slackStartOverRequired:
                slackStartOverRequired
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
        .sheet(isPresented: $context.isShowingSlackCaptcha) {
            if case .slackCaptcha(let challenge) = context.viewState.phase, let presentationID = context.viewState.slackCaptchaPresentationID {
                WitlySlackCaptchaSheet(siteKey: challenge.siteKey,
                                       onFinished: { context.send(viewAction: .finishSlackCaptcha(presentationID: presentationID, token: $0)) },
                                       onCancel: { context.send(viewAction: .cancelSlackCaptcha) })
            }
        }
        .witlyDiagnosticsAlert(prompt: context.viewState.diagnosticsPrompt,
                               share: { context.send(viewAction: .shareDiagnostics) },
                               dismiss: { context.send(viewAction: .dismissDiagnostics) })
        .alert(UntranslatedL10n.screenWitlySlackStartOverConfirmTitle, isPresented: $context.isConfirmingSlackStartOver) {
            Button(UntranslatedL10n.screenWitlySlackStartOver) {
                context.send(viewAction: .confirmSlackStartOver)
            }
            Button(L10n.actionCancel, role: .cancel) { }
        } message: {
            Text(UntranslatedL10n.screenWitlySlackStartOverConfirmMessage)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if context.viewState.platform == .slack, newPhase != .active {
                context.send(viewAction: .slackSceneInactive)
            }
            switch newPhase {
            case .background: context.send(viewAction: .enteredBackground)
            case .active: context.send(viewAction: .becameActive)
            default: break
            }
        }
        .onDisappear {
            context.send(viewAction: .dismissDiagnostics)
            context.send(viewAction: .slackSceneInvalidated)
        }
    }
    
    // MARK: - Picker
    
    private var picker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(UntranslatedL10n.screenWitlyInboxConnectFirst)
                    .font(.compound.headingXLBold)
                    .foregroundColor(.compound.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Your chats will appear in Witly. You can add more later.")
                    .font(.compound.bodyLG)
                    .foregroundColor(.compound.textSecondary)
                
                VStack(spacing: 0) {
                    platformRow(.whatsapp, subtitle: "Link with a code", identifier: "witlyConnectWhatsAppRow") {
                        context.send(viewAction: .connectWhatsApp)
                    }
                    pickerDivider
                    platformRow(.instagram, subtitle: "Log in with your account", identifier: "witlyConnectInstagramRow") {
                        context.send(viewAction: .connectInstagram)
                    }
                    if context.viewState.isSlackOffered {
                        pickerDivider
                        platformRow(.slack, subtitle: "Sign in to your workspace", identifier: "witlyConnectSlackRow") {
                            context.send(viewAction: .connectSlack)
                        }
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(Color.compound.borderDisabled)
                }
                .padding(.top, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 48)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                context.send(viewAction: .skip)
            } label: {
                Text("Skip for now")
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.compound(.textLink))
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .witlyIsFoot()
            // The list scrolls behind it at large text sizes.
            .background(Color.compound.bgCanvasDefault)
        }
    }
    
    private var pickerDivider: some View {
        Divider()
            .padding(.leading, 62)
    }
    
    private func platformRow(_ platform: WitlyPlatform, subtitle: String, identifier: String,
                             action: @escaping () -> Void) -> some View {
        WitlyAppRowLayout {
            Image(platform.markAssetName)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                Text(platform.name)
                    .font(.compound.bodyLGSemibold)
                    .foregroundColor(.compound.textPrimary)
                Text(subtitle)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
            }
            .accessibilityElement(children: .combine)
        } trailing: {
            Button("Connect", action: action)
                .buttonStyle(WitlyPillButtonStyle())
                .accessibilityLabel("Connect \(platform.name)")
                .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
    }
    
    // MARK: - Preparing
    
    /// I2-3: while WhatsApp is being prepared, use the wait to show how connecting will work —
    /// a looping instructional placeholder (final content/video TBD) plus a lightweight step list.
    /// Stays on this same screen once ready (in case the user hasn't finished reading it yet) —
    /// only the bottom content changes, from an indeterminate bar to a Continue button.
    private var preparing: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                Image(context.viewState.platform.settingsPlatform.markAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
                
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
                    WitlySteadyButton(L10n.actionRetry) {
                        context.send(viewAction: .retryPrepare)
                    }
                    .buttonStyle(.compound(.primary))
                    .accessibilityIdentifier("witlyConnectRetryButton")
                } else if context.viewState.platform != .whatsapp {
                    Text(UntranslatedL10n.screenWitlyPreparingTitle(context.viewState.platform.name))
                        .font(.compound.headingMDBold)
                        .foregroundColor(.compound.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(UntranslatedL10n.screenWitlyPreparingMessage)
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textSecondary)
                        .multilineTextAlignment(.center)
                    WitlyIndeterminateBar()
                        .frame(width: 200)
                } else {
                    Text(UntranslatedL10n.screenWitlyPreparingTitle(context.viewState.platform.name))
                        .font(.compound.headingMDBold)
                        .foregroundColor(.compound.textPrimary)
                        .multilineTextAlignment(.center)
                    Text("We’re preparing your connection. Here’s what you’ll do next.")
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textSecondary)
                        .multilineTextAlignment(.center)
                    
                    whatsAppStepsSummary
                    
                    if context.viewState.phase == .preparing {
                        WitlyIndeterminateBar()
                            .frame(width: 200)
                    }
                }
            }
            .padding(.horizontal, 16)
            .witlySteadyButtons()
        } bottomContent: {
            if context.viewState.phase == .ready {
                WitlySteadyButton(L10n.actionContinue) {
                    context.send(viewAction: .confirmReady)
                }
                .buttonStyle(.compound(.primary))
            }
        }
    }
    
    private var whatsAppStepsSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How connecting WhatsApp works")
                .font(.compound.bodyXSSemibold)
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
                    .witlyDialogField()
            }
            .padding(.horizontal, 16)
            .witlySteadyButtons()
        } bottomContent: {
            VStack(spacing: 12) {
                if let errorMessage = context.viewState.errorMessage {
                    Text(errorMessage)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                }
                WitlySteadyButton(context.viewState.isLoading ? "Just a sec…" : "Send me a code") {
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
                // After an error there is no code any more, so nothing asks for one.
                Text(context.viewState.errorMessage == nil ? "Check your phone for a WhatsApp alert" : UntranslatedL10n.screenWitlyConnectFailedTitle)
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                if context.viewState.errorMessage == nil {
                    Text(UntranslatedL10n.screenWitlyConnectWhatsappCodeMessage)
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textSecondary)
                        .multilineTextAlignment(.center)
                }
                
                if let errorMessage = context.viewState.errorMessage {
                    Text(errorMessage)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("witlyWhatsAppErrorMessage")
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
            .witlySteadyButtons()
        } bottomContent: {
            WitlySteadyButton(L10n.actionStartOver) {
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
    
    /// Nothing at all without an error: an empty stack would still get the space around it.
    @ViewBuilder
    private var instagramErrorBlock: some View {
        if let errorMessage = context.viewState.errorMessage {
            Text(errorMessage)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textCriticalPrimary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("witlyInstagramErrorMessage")
        }
    }
    
    private var instagramLogin: some View {
        // They scroll at every size, so that the page moves to the field that is in use and to the buttons.
        FullscreenDialog(witlyButtons: .scroll) {
            VStack(spacing: 16) {
                instagramMark(size: 44)
                Text("Log in to Instagram")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Use your Instagram username and password. Your password goes to Instagram through Witly’s server and isn’t saved. Our server stays signed in until you remove Instagram from Witly.")
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                
                VStack(spacing: 12) {
                    TextField("Username or email", text: $context.instagramUsername)
                        .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                                  accessibilityIdentifier: "witlyInstagramUsernameField"))
                        // With the largest text the page puts the field at the upper edge, and this keeps it a little below.
                        .padding(.top, 12)
                        .witlyDialogField()
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .onSubmit { isInstagramPasswordFocused = true }
                    SecureField("Password", text: $context.instagramPassword)
                        .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                                  accessibilityIdentifier: "witlyInstagramPasswordField"))
                        .focused($isInstagramPasswordFocused)
                        .witlyDialogField()
                        .textContentType(.password)
                        .submitLabel(.go)
                        .onSubmit { context.send(viewAction: .submitInstagramCredentials) }
                }
                // The space above the first field is part of the 16.
                .padding(.top, -12)
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            VStack(spacing: 12) {
                instagramErrorBlock
                if context.viewState.isLoading {
                    ProgressView()
                }
                WitlySteadyButton(UntranslatedL10n.screenWitlyInstagramLogIn) {
                    context.send(viewAction: .submitInstagramCredentials)
                }
                .buttonStyle(.compound(.primary))
                .disabled(context.viewState.isLoading)
                .accessibilityIdentifier("witlyInstagramLoginButton")
                WitlySteadyButton(UntranslatedL10n.screenWitlyInstagramSkip) {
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
                WitlySteadyButton(L10n.actionContinue) {
                    context.send(viewAction: .submitInstagramVerification)
                }
                .buttonStyle(.compound(.primary))
                .disabled(context.viewState.isLoading)
                .accessibilityIdentifier("witlyInstagramVerifyButton")
                WitlySteadyButton(L10n.actionStartOver) {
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
                .witlyDialogField()
                .textContentType(.password)
        case .code:
            TextField(field.label, text: value)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlyInstagramVerificationField"))
                .witlyDialogField()
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
        case .username, .text:
            TextField(field.label, text: value)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlyInstagramVerificationField"))
                .witlyDialogField()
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
            WitlySteadyButton(L10n.actionStartOver) {
                context.send(viewAction: .startOver)
            }
            .buttonStyle(.compound(.tertiary))
        }
    }
    
    private func instagramWebChallenge(_ challenge: WitlyWebChallenge) -> some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                instagramMark(size: 44)
                Text("Finish the check on Instagram")
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(challenge.kind.explanation)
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
                WitlySteadyButton(context.viewState.isLoading ? "Just a sec…" : "Open the check again") {
                    context.send(viewAction: .reopenWebChallenge)
                }
                .buttonStyle(.compound(.primary))
                .disabled(context.viewState.isLoading)
                .accessibilityIdentifier("witlyInstagramOpenChallengeButton")
                WitlySteadyButton(L10n.actionStartOver) {
                    context.send(viewAction: .startOver)
                }
                .buttonStyle(.compound(.tertiary))
            }
        }
    }
    
    // MARK: - Slack
    
    private func slackMark(size: CGFloat) -> some View {
        Image("WitlySlackMark")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
    
    private var slackEmail: some View {
        slackStep(title: UntranslatedL10n.screenWitlySlackEmailTitle,
                  message: UntranslatedL10n.screenWitlySlackEmailMessage,
                  buttonTitle: UntranslatedL10n.screenWitlySlackEmailSubmit,
                  buttonAction: .submitSlackEmail,
                  identifier: "witlySlackEmail",
                  showsStartOver: false) {
            TextField(UntranslatedL10n.screenWitlySlackEmailPlaceholder, text: $context.slackEmail)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlySlackEmailField"))
                .witlyDialogField()
                .witlySlackKeyboard(.email)
                .submitLabel(.go)
                .onSubmit { context.send(viewAction: .submitSlackEmail) }
        }
    }
    
    private var slackEmailCode: some View {
        slackStep(title: UntranslatedL10n.screenWitlySlackCodeTitle,
                  message: UntranslatedL10n.screenWitlySlackCodeMessage,
                  buttonTitle: L10n.actionContinue,
                  buttonAction: .submitSlackEmailCode,
                  identifier: "witlySlackCode",
                  showsStartOver: true) {
            TextField(UntranslatedL10n.screenWitlySlackCodePlaceholder, text: $context.slackEmailCode)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlySlackCodeField"))
                .witlyDialogField()
                .witlySlackKeyboard(.asciiCode)
                .multilineTextAlignment(.center)
                .submitLabel(.go)
                .onSubmit { context.send(viewAction: .submitSlackEmailCode) }
        }
    }
    
    private var slackMFA: some View {
        slackStep(title: UntranslatedL10n.screenWitlySlackMfaTitle,
                  message: UntranslatedL10n.screenWitlySlackMfaMessage,
                  buttonTitle: L10n.actionContinue,
                  buttonAction: .submitSlackMFA,
                  identifier: "witlySlackMFA",
                  showsStartOver: true) {
            TextField(UntranslatedL10n.screenWitlySlackMfaPlaceholder, text: $context.slackMFACode)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlySlackMFAField"))
                .witlyDialogField()
                .witlySlackKeyboard(.numberPad)
                .multilineTextAlignment(.center)
        }
    }
    
    /// The user starts the Slack human check themselves; nothing loads or is sent before this tap.
    private var slackCaptcha: some View {
        slackStep(title: UntranslatedL10n.screenWitlySlackCaptchaTitle,
                  message: UntranslatedL10n.screenWitlySlackCaptchaMessage,
                  buttonTitle: UntranslatedL10n.screenWitlySlackCaptchaButton,
                  buttonAction: .openSlackCaptcha,
                  identifier: "witlySlackCaptcha",
                  showsStartOver: true) {
            EmptyView()
        }
    }
    
    /// Options are the server's own strings: shown verbatim (no markdown or link detection), line-limited,
    /// and sent back by value.
    private func slackWorkspace(_ options: [String]) -> some View {
        slackStep(title: UntranslatedL10n.screenWitlySlackWorkspaceTitle,
                  message: UntranslatedL10n.screenWitlySlackWorkspaceMessage,
                  buttonTitle: nil,
                  buttonAction: nil,
                  identifier: "witlySlackWorkspace",
                  showsStartOver: true) {
            VStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    WitlySteadyButton {
                        context.send(viewAction: .chooseSlackWorkspace(option))
                    } label: {
                        Text(verbatim: option)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.compound(.secondary))
                    .disabled(context.viewState.isLoading)
                    .accessibilityIdentifier("witlySlackWorkspaceOption")
                }
            }
        }
    }
    
    private func slackNotice(title: String, message: String, identifier: String) -> some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                slackMark(size: 44)
                Text(title)
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(identifier)
                Text(message)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                if let errorMessage = context.viewState.errorMessage {
                    Text(errorMessage)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            WitlySteadyButton(L10n.actionDone) {
                context.send(viewAction: .skip)
            }
            .buttonStyle(.compound(.tertiary))
        }
    }
    
    private var slackStartOverRequired: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                slackMark(size: 44)
                Text(UntranslatedL10n.screenWitlySlackEmailTitle)
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                if let errorMessage = context.viewState.errorMessage {
                    Text(errorMessage)
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("witlySlackStartOverReason")
                }
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            WitlySteadyButton(UntranslatedL10n.screenWitlySlackStartOver) {
                context.send(viewAction: .requestSlackStartOver)
            }
            .buttonStyle(.compound(.primary))
            .disabled(context.viewState.isLoading)
            .accessibilityIdentifier("witlySlackStartOverButton")
        }
    }
    
    private func slackStep(title: String, message: String, buttonTitle: String?, buttonAction: WitlyOnboardingConnectViewAction?,
                           identifier: String, showsStartOver: Bool,
                           @ViewBuilder field: () -> some View) -> some View {
        let fieldContent = field()
        return FullscreenDialog {
            VStack(spacing: 16) {
                slackMark(size: 44)
                Text(title)
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                fieldContent
            }
            .padding(.horizontal, 16)
            .witlySteadyButtons()
        } bottomContent: {
            VStack(spacing: 12) {
                if let errorMessage = context.viewState.errorMessage {
                    Text(errorMessage)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("\(identifier)Error")
                }
                if context.viewState.isLoading {
                    ProgressView()
                }
                if let buttonTitle, let buttonAction {
                    WitlySteadyButton(buttonTitle) {
                        context.send(viewAction: buttonAction)
                    }
                    .buttonStyle(.compound(.primary))
                    .disabled(context.viewState.isLoading || context.viewState.isSlackCoolingDown)
                    .accessibilityIdentifier("\(identifier)Button")
                }
                if showsStartOver {
                    WitlySteadyButton(UntranslatedL10n.screenWitlySlackStartOver) {
                        context.send(viewAction: .requestSlackStartOver)
                    }
                    .buttonStyle(.compound(.tertiary))
                    .disabled(context.viewState.isLoading)
                    .accessibilityIdentifier("\(identifier)StartOverButton")
                }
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
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                    Text(UntranslatedL10n.screenWitlyPlatformsDescriptionConnectedImporting)
                        .font(.compound.bodyLGSemibold)
                        .foregroundColor(.compound.textPrimary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)
                Text(UntranslatedL10n.screenWitlySyncingConnectedMessage)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            WitlySteadyButton("Take me to my chats") {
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
        WitlySteadyButton {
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

/// Applies the keyboard behaviour the model asks for a Slack step.
private struct WitlySlackKeyboardStyle: ViewModifier {
    let keyboard: WitlySlackKeyboard
    
    func body(content: Content) -> some View {
        switch keyboard {
        case .email:
            content.keyboardType(.emailAddress).textContentType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        case .asciiCode:
            content.keyboardType(.asciiCapable).textContentType(.oneTimeCode)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        case .numberPad:
            content.keyboardType(.numberPad).textContentType(.oneTimeCode)
        }
    }
}

private extension View {
    func witlySlackKeyboard(_ keyboard: WitlySlackKeyboard) -> some View {
        modifier(WitlySlackKeyboardStyle(keyboard: keyboard))
    }
}

struct WitlyOnboardingConnectScreen_Previews: PreviewProvider, TestablePreview {
    static let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession())
    static let slackEmailViewModel = slackViewModel(.slackEmail)
    static let slackCodeViewModel = slackViewModel(.slackEmailCode, error: UntranslatedL10n.screenWitlySlackErrorCodeRejected)
    static let slackWorkspaceViewModel = slackViewModel(.slackWorkspace(["Acme", "Globex"]))
    static let slackMFAViewModel = slackViewModel(.slackMFA)
    static let slackCaptchaViewModel = slackViewModel(.slackCaptcha(WitlySlackCaptchaChallenge(siteKey: "preview-site-key-0000000000", loginID: "preview-login")))
    static let slackCaptchaRejectedViewModel = slackViewModel(.slackCaptcha(WitlySlackCaptchaChallenge(siteKey: "preview-site-key-0000000000", loginID: "preview-login")),
                                                              error: UntranslatedL10n.screenWitlySlackErrorCaptchaRejected)
    static let slackBrowserViewModel = slackViewModel(.slackBrowserRequired)
    static let slackUnavailableViewModel = slackViewModel(.slackUnavailable)
    static let slackStartOverViewModel = slackViewModel(.slackStartOverRequired, error: UntranslatedL10n.screenWitlySlackErrorExpired)
    
    static var previews: some View {
        WitlyOnboardingConnectScreen(context: viewModel.context)
        WitlyOnboardingConnectScreen(context: slackEmailViewModel.context)
            .previewDisplayName("Slack email")
        WitlyOnboardingConnectScreen(context: slackCodeViewModel.context)
            .previewDisplayName("Slack email code")
        WitlyOnboardingConnectScreen(context: slackWorkspaceViewModel.context)
            .previewDisplayName("Slack workspace")
        WitlyOnboardingConnectScreen(context: slackMFAViewModel.context)
            .previewDisplayName("Slack two-step verification")
        WitlyOnboardingConnectScreen(context: slackCaptchaViewModel.context)
            .previewDisplayName("Slack human check")
        WitlyOnboardingConnectScreen(context: slackCaptchaRejectedViewModel.context)
            .previewDisplayName("Slack human check rejected")
        WitlyOnboardingConnectScreen(context: slackBrowserViewModel.context)
            .previewDisplayName("Slack browser step unsupported")
        WitlyOnboardingConnectScreen(context: slackUnavailableViewModel.context)
            .previewDisplayName("Slack unavailable")
        WitlyOnboardingConnectScreen(context: slackStartOverViewModel.context)
            .previewDisplayName("Slack start over required")
    }
    
    private static func slackViewModel(_ phase: WitlyOnboardingConnectPhase, error: String? = nil) -> WitlyOnboardingConnectViewModel {
        let viewModel = WitlyOnboardingConnectViewModel(witlySession: WitlySession(), isSlackLoginEnabled: false)
        viewModel.state.platform = .slack
        viewModel.state.phase = phase
        viewModel.state.errorMessage = error
        return viewModel
    }
}
