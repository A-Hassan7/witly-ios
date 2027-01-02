//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UniformTypeIdentifiers

/// The connect step of onboarding: picker (WhatsApp, Instagram and, where enabled, Slack) → preparing →
/// WhatsApp phone entry → pairing code, or Instagram username/password → optional verification →
/// connected. Mirrors the web fork's `ConnectDialog`. Every page has the frame of `WitlyWayInPage`, also when it was opened from
/// Connected apps.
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
    
    /// Without the arrow: below it is the form that made the account, which would only refuse to make it again.
    private var picker: some View {
        WitlyWayInPage(mark: .mascot(.rest, size: 72), title: UntranslatedL10n.screenWitlyInboxConnectFirst,
                       message: UntranslatedL10n.screenWitlyConnectPickerMessage) {
            WitlyBoardGroup {
                platformRow(.whatsapp, subtitle: UntranslatedL10n.screenWitlyConnectPickerWhatsapp, identifier: "witlyConnectWhatsAppRow") {
                    context.send(viewAction: .choose(.whatsapp))
                }
                platformRow(.instagram, subtitle: UntranslatedL10n.screenWitlyConnectPickerInstagram, identifier: "witlyConnectInstagramRow") {
                    context.send(viewAction: .choose(.instagram))
                }
                if context.viewState.isSlackOffered {
                    platformRow(.slack, subtitle: UntranslatedL10n.screenWitlyConnectPickerSlack, identifier: "witlyConnectSlackRow") {
                        context.send(viewAction: .choose(.slack))
                    }
                }
            }
        } buttons: {
            WitlyTextButton(title: UntranslatedL10n.screenWitlyConnectPickerSkip) {
                context.send(viewAction: .skip)
            }
        }
        .navigationBarBackButtonHidden()
    }
    
    private func platformRow(_ platform: WitlyPlatform, subtitle: String, identifier: String,
                             action: @escaping () -> Void) -> some View {
        WitlyBoardRow(icon: .app(platform.identity), title: platform.name, note: subtitle, value: UntranslatedL10n.screenWitlyConnectPickerButton, needsYou: true, leads: false,
                      action: action)
            .accessibilityLabel(UntranslatedL10n.screenWitlyConnectPickerButtonLabel(platform.name))
            .accessibilityValue(subtitle)
            .accessibilityIdentifier(identifier)
    }
    
    // MARK: - Preparing
    
    /// I2-3: while WhatsApp is being prepared, use the wait to show how connecting will work.
    /// Stays on this same screen once ready (in case the user hasn't finished reading it yet) —
    /// the moving line goes, a Continue button comes and the words say so.
    @ViewBuilder
    private var preparing: some View {
        if let errorMessage = context.viewState.errorMessage {
            WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlyConnectFailedTitle, message: errorMessage, isProblem: true,
                           messageIdentifier: "witlyConnectErrorMessage") {
                EmptyView()
            } buttons: {
                WitlyMainButton(title: L10n.actionTryAgain) {
                    context.send(viewAction: .retryPrepare)
                }
                .accessibilityIdentifier("witlyConnectRetryButton")
            }
        } else {
            let isWhatsApp = context.viewState.platform == .whatsapp
            let isReady = context.viewState.phase == .ready
            let name = context.viewState.platform.name
            WitlyWayInPage(mark: mark, title: isReady ? UntranslatedL10n.screenWitlyConnectReadyTitle(name) : UntranslatedL10n.screenWitlyPreparingTitle(name),
                           message: preparingMessage) {
                if isWhatsApp {
                    WitlyWayInSteps(title: UntranslatedL10n.screenWitlyConnectStepsTitle,
                                    steps: [UntranslatedL10n.screenWitlyConnectStepNumber,
                                            UntranslatedL10n.screenWitlyConnectStepAlert,
                                            UntranslatedL10n.screenWitlyConnectStepCode])
                }
                if !isReady {
                    WitlyIndeterminateBar(color: WitlyAccent.coral.fill, track: WitlyTokens.edge, height: 4)
                        .frame(width: 216)
                }
            } buttons: {
                if isReady {
                    WitlyMainButton(title: L10n.actionContinue) {
                        context.send(viewAction: .confirmReady)
                    }
                }
            }
        }
    }
    
    private var preparingMessage: String {
        if context.viewState.phase == .ready {
            UntranslatedL10n.screenWitlyConnectReadyMessage
        } else if context.viewState.platform == .whatsapp {
            UntranslatedL10n.screenWitlyConnectStepsMessage
        } else {
            UntranslatedL10n.screenWitlyPreparingMessage
        }
    }
    
    // MARK: - Parts of several pages
    
    /// The logo of the app that is being connected.
    private var mark: WitlyWayInMark {
        .app(context.viewState.platform.settingsPlatform.identity)
    }
    
    /// Why the last try didn't work, above the buttons of a form. Nothing at all without an error.
    @ViewBuilder
    private func problem(identifier: String) -> some View {
        if let errorMessage = context.viewState.errorMessage {
            Text(errorMessage)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.danger)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(identifier)
        }
    }
    
    /// The button that ends the login, under the main one.
    private var startOverButton: some View {
        WitlyTextButton(title: L10n.actionStartOver) {
            context.send(viewAction: .startOver)
        }
    }
    
    // MARK: - Phone entry
    
    private var phoneEntry: some View {
        WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlyConnectNumberTitle,
                       message: UntranslatedL10n.screenWitlyConnectNumberMessage) {
            WitlyPhoneNumberField(value: $context.phoneNumber)
        } buttons: {
            problem(identifier: "")
            WitlyMainButton(title: context.viewState.isLoading ? UntranslatedL10n.screenWitlyConnectBusy : UntranslatedL10n.screenWitlyConnectNumberSend, isBusy: context.viewState.isLoading) {
                context.send(viewAction: .submitPhone)
            }
            .disabled(context.viewState.isLoading)
        }
    }
    
    // MARK: - Pairing
    
    @ViewBuilder
    private var pairing: some View {
        if let errorMessage = context.viewState.errorMessage {
            // There is no code any more, so nothing asks for one.
            WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlyConnectFailedTitle, message: errorMessage, isProblem: true,
                           messageIdentifier: "witlyWhatsAppErrorMessage") {
                EmptyView()
            } buttons: {
                WitlyMainButton(title: L10n.actionStartOver) {
                    context.send(viewAction: .startOver)
                }
            }
        } else {
            WitlyWhatsAppCodePage(code: context.viewState.pairingCode) {
                context.send(viewAction: .startOver)
            }
        }
    }
    
    // MARK: - Instagram
    
    private var instagramLogin: some View {
        // The buttons scroll at every size, so that the page moves to the field that is in use and to the buttons.
        WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlyConnectInstagramTitle,
                       message: UntranslatedL10n.screenWitlyConnectInstagramMessage,
                       buttonsPlace: .scroll) {
            VStack(spacing: WitlyWayIn.isOnTightScreen ? 9 : 14) {
                WitlyWayInField(title: UntranslatedL10n.screenWitlyConnectInstagramUsername) {
                    TextField(UntranslatedL10n.screenWitlyConnectInstagramUsername, text: $context.instagramUsername)
                        .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlyInstagramUsernameField"))
                        // With the largest text the page puts the field at the upper edge, and this keeps it a little below.
                        .padding(.top, 12)
                        .witlyDialogField()
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .onSubmit { isInstagramPasswordFocused = true }
                        // That space is part of the one below the name of the field.
                        .padding(.top, -12)
                }
                WitlyWayInField(title: UntranslatedL10n.screenWitlyConnectInstagramPassword) {
                    SecureField(UntranslatedL10n.screenWitlyConnectInstagramPassword, text: $context.instagramPassword)
                        .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlyInstagramPasswordField"))
                        .focused($isInstagramPasswordFocused)
                        .witlyDialogField()
                        .textContentType(.password)
                        .submitLabel(.go)
                        .onSubmit { context.send(viewAction: .submitInstagramCredentials) }
                }
            }
        } buttons: {
            problem(identifier: "witlyInstagramErrorMessage")
            WitlyMainButton(title: UntranslatedL10n.screenWitlyInstagramLogIn, isBusy: context.viewState.isLoading) {
                context.send(viewAction: .submitInstagramCredentials)
            }
            .disabled(context.viewState.isLoading)
            .accessibilityIdentifier("witlyInstagramLoginButton")
            WitlyTextButton(title: UntranslatedL10n.screenWitlyInstagramSkip) {
                context.send(viewAction: .skip)
            }
        }
    }
    
    private func instagramVerification(_ prompt: WitlyLoginPrompt) -> some View {
        WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlyConnectInstagramVerifyTitle,
                       message: prompt.instructions ?? UntranslatedL10n.screenWitlyConnectInstagramVerifyMessage) {
            VStack(spacing: WitlyWayIn.isOnTightScreen ? 9 : 14) {
                ForEach(prompt.fields, id: \.id) { field in
                    WitlyWayInField(title: field.label) {
                        verificationField(field)
                    }
                }
            }
        } buttons: {
            problem(identifier: "witlyInstagramErrorMessage")
            WitlyMainButton(title: L10n.actionContinue, isBusy: context.viewState.isLoading) {
                context.send(viewAction: .submitInstagramVerification)
            }
            .disabled(context.viewState.isLoading)
            .accessibilityIdentifier("witlyInstagramVerifyButton")
            startOverButton
        }
    }
    
    @ViewBuilder
    private func verificationField(_ field: WitlyLoginPromptField) -> some View {
        let values = $context.verificationValues
        let value = Binding(get: { values.wrappedValue[field.id] ?? "" },
                            set: { values.wrappedValue[field.id] = $0 })
        let style = WitlyWayInFieldStyle(accessibilityIdentifier: "witlyInstagramVerificationField")
        switch field.kind {
        case .password:
            SecureField(field.label, text: value)
                .textFieldStyle(style)
                .witlyDialogField()
                .textContentType(.password)
        case .code:
            TextField(field.label, text: value)
                .textFieldStyle(style)
                .witlyDialogField()
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
        case .username, .text:
            TextField(field.label, text: value)
                .textFieldStyle(style)
                .witlyDialogField()
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
    
    private func instagramWaiting(_ wait: WitlyLoginWait) -> some View {
        WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlyConnectInstagramApproveTitle,
                       message: wait.instructions ?? UntranslatedL10n.screenWitlyConnectInstagramApproveMessage) {
            if let code = wait.displayCode {
                WitlyConnectCode(code: code)
            }
            WitlyConnectWaiting(text: UntranslatedL10n.screenWitlyConnectInstagramApproveWaiting)
        } buttons: {
            startOverButton
        }
    }
    
    private func instagramWebChallenge(_ challenge: WitlyWebChallenge) -> some View {
        WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlyConnectInstagramCheckTitle, message: challenge.kind.explanation) {
            EmptyView()
        } buttons: {
            problem(identifier: "witlyInstagramErrorMessage")
            WitlyMainButton(title: context.viewState.isLoading ? UntranslatedL10n.screenWitlyConnectBusy : UntranslatedL10n.screenWitlyConnectInstagramCheckAgain, isBusy: context.viewState.isLoading) {
                context.send(viewAction: .reopenWebChallenge)
            }
            .disabled(context.viewState.isLoading)
            .accessibilityIdentifier("witlyInstagramOpenChallengeButton")
            startOverButton
        }
    }
    
    // MARK: - Slack
    
    private var slackEmail: some View {
        slackStep(title: UntranslatedL10n.screenWitlySlackEmailTitle,
                  message: UntranslatedL10n.screenWitlySlackEmailMessage,
                  buttonTitle: UntranslatedL10n.screenWitlySlackEmailSubmit,
                  buttonAction: .submitSlackEmail,
                  identifier: "witlySlackEmail",
                  showsStartOver: false) {
            WitlyWayInField(title: UntranslatedL10n.screenWitlySlackEmailPlaceholder) {
                TextField(UntranslatedL10n.screenWitlySlackEmailPlaceholder, text: $context.slackEmail)
                    .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlySlackEmailField"))
                    .witlyDialogField()
                    .witlySlackKeyboard(.email)
                    .submitLabel(.go)
                    .onSubmit { context.send(viewAction: .submitSlackEmail) }
            }
        }
    }
    
    private var slackEmailCode: some View {
        slackStep(title: UntranslatedL10n.screenWitlySlackCodeTitle,
                  message: UntranslatedL10n.screenWitlySlackCodeMessage,
                  buttonTitle: L10n.actionContinue,
                  buttonAction: .submitSlackEmailCode,
                  identifier: "witlySlackCode",
                  showsStartOver: true) {
            WitlyWayInField(title: UntranslatedL10n.screenWitlySlackCodePlaceholder) {
                TextField(UntranslatedL10n.screenWitlySlackCodePlaceholder, text: $context.slackEmailCode)
                    .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlySlackCodeField"))
                    .witlyDialogField()
                    .witlySlackKeyboard(.asciiCode)
                    .submitLabel(.go)
                    .onSubmit { context.send(viewAction: .submitSlackEmailCode) }
            }
        }
    }
    
    private var slackMFA: some View {
        slackStep(title: UntranslatedL10n.screenWitlySlackMfaTitle,
                  message: UntranslatedL10n.screenWitlySlackMfaMessage,
                  buttonTitle: L10n.actionContinue,
                  buttonAction: .submitSlackMFA,
                  identifier: "witlySlackMFA",
                  showsStartOver: true) {
            WitlyWayInField(title: UntranslatedL10n.screenWitlySlackMfaPlaceholder) {
                TextField(UntranslatedL10n.screenWitlySlackMfaPlaceholder, text: $context.slackMFACode)
                    .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlySlackMFAField"))
                    .witlyDialogField()
                    .witlySlackKeyboard(.numberPad)
            }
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
    /// and sent back by value. There can be many, so they scroll with the page.
    private func slackWorkspace(_ options: [String]) -> some View {
        WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlySlackWorkspaceTitle,
                       message: UntranslatedL10n.screenWitlySlackWorkspaceMessage, buttonsPlace: .scroll) {
            EmptyView()
        } buttons: {
            problem(identifier: "witlySlackWorkspaceError")
            if context.viewState.isLoading {
                ProgressView()
            }
            ForEach(options, id: \.self) { option in
                WitlySteadyButton {
                    context.send(viewAction: .chooseSlackWorkspace(option))
                } label: {
                    Text(verbatim: option)
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
                .buttonStyle(WitlyConnectChoiceStyle())
                .disabled(context.viewState.isLoading)
                .accessibilityIdentifier("witlySlackWorkspaceOption")
            }
            slackStartOverButton(identifier: "witlySlackWorkspace")
        }
    }
    
    private func slackNotice(title: String, message: String, identifier: String) -> some View {
        WitlyWayInPage(mark: mark, title: title, message: message, messageIdentifier: identifier) {
            problem(identifier: "")
        } buttons: {
            WitlyTextButton(title: L10n.actionDone) {
                context.send(viewAction: .skip)
            }
        }
    }
    
    private var slackStartOverRequired: some View {
        WitlyWayInPage(mark: mark, title: UntranslatedL10n.screenWitlySlackEmailTitle, message: context.viewState.errorMessage, isProblem: true,
                       messageIdentifier: "witlySlackStartOverReason") {
            EmptyView()
        } buttons: {
            WitlyMainButton(title: UntranslatedL10n.screenWitlySlackStartOver) {
                context.send(viewAction: .requestSlackStartOver)
            }
            .disabled(context.viewState.isLoading)
            .accessibilityIdentifier("witlySlackStartOverButton")
        }
    }
    
    private func slackStep(title: String, message: String, buttonTitle: String, buttonAction: WitlyOnboardingConnectViewAction,
                           identifier: String, showsStartOver: Bool,
                           @ViewBuilder field: () -> some View) -> some View {
        let fieldContent = field()
        return WitlyWayInPage(mark: mark, title: title, message: message) {
            fieldContent
        } buttons: {
            problem(identifier: "\(identifier)Error")
            WitlyMainButton(title: buttonTitle, isBusy: context.viewState.isLoading) {
                context.send(viewAction: buttonAction)
            }
            .disabled(context.viewState.isLoading || context.viewState.isSlackCoolingDown)
            .accessibilityIdentifier("\(identifier)Button")
            if showsStartOver {
                slackStartOverButton(identifier: identifier)
            }
        }
    }
    
    /// It asks first.
    private func slackStartOverButton(identifier: String) -> some View {
        WitlyTextButton(title: UntranslatedL10n.screenWitlySlackStartOver) {
            context.send(viewAction: .requestSlackStartOver)
        }
        .disabled(context.viewState.isLoading)
        .accessibilityIdentifier("\(identifier)StartOverButton")
    }
    
    // MARK: - Connected
    
    private var connected: some View {
        WitlyWayInCoralPage(mascot: .read, title: UntranslatedL10n.screenWitlyConnectConnectedTitle(context.viewState.platform.name),
                            message: UntranslatedL10n.screenWitlySyncingConnectedMessage) {
            WitlyWayInImportCard(platform: context.viewState.platform.settingsPlatform.identity,
                                 text: UntranslatedL10n.screenWitlyPlatformsDescriptionConnectedImporting)
        } buttons: {
            WitlyWayInCoralButton(title: UntranslatedL10n.screenWitlyConnectConnectedFinish) {
                context.send(viewAction: .finish)
            }
        }
        .navigationBarBackButtonHidden(context.viewState.isFirstApp)
    }
}

/// What to do in WhatsApp, and the code for it. A tap on the code copies it, and so does the main button.
private struct WitlyWhatsAppCodePage: View {
    /// Nil until the bridge has sent it.
    let code: String?
    let onStartOver: () -> Void
    
    @State private var lastCopiedAt: Date?
    
    var body: some View {
        WitlyWayInPage(mark: .app(.whatsapp), title: UntranslatedL10n.screenWitlyConnectCodeTitle) {
            WitlyWayInSteps(steps: [UntranslatedL10n.screenWitlyConnectCodeStepAlert, UntranslatedL10n.screenWitlyConnectCodeStepEnter])
            if let code {
                WitlySteadyButton {
                    copy(code)
                } label: {
                    WitlyConnectCode(code: code)
                }
                .buttonStyle(WitlyBoardPressedStyle())
                .accessibilityLabel(UntranslatedL10n.screenWitlyConnectCodeCopyLabel)
                .accessibilityValue(code)
                .accessibilityIdentifier("witlyCopyWhatsAppPairingCode")
                WitlyConnectWaiting(text: UntranslatedL10n.screenWitlyConnectCodeWaiting)
            } else {
                ProgressView()
            }
            Text(UntranslatedL10n.screenWitlyConnectCodeNoAlert)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        } buttons: {
            if let code {
                WitlyMainButton(title: lastCopiedAt == nil ? UntranslatedL10n.screenWitlyConnectCopyCode : UntranslatedL10n.screenWitlyConnectCopied,
                                icon: lastCopiedAt == nil ? "doc.on.doc" : "checkmark") {
                    copy(code)
                }
            }
            WitlyTextButton(title: L10n.actionStartOver, action: onStartOver)
        }
        // Another code hasn't been copied yet.
        .onChange(of: code) { lastCopiedAt = nil }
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
    
    private func copy(_ code: String) {
        // Temporary and local only: this code is used to link a WhatsApp account.
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: code]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        lastCopiedAt = Date()
        AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyConnectCodeCopiedAnnouncement).post()
    }
}

/// A code to enter in the other app. It always stays on one line.
private struct WitlyConnectCode: View {
    let code: String
    
    var body: some View {
        Text(verbatim: code)
            .font(.system(.largeTitle, design: .monospaced).bold())
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(WitlyAccent.coral.text)
            .padding(.horizontal, 12)
            .padding(.vertical, WitlyWayIn.isOnTightScreen ? 10 : 18)
            .frame(maxWidth: .infinity)
            .background(WitlyAccent.coral.tint, in: .rect(cornerRadius: WitlyTokens.Radius.group))
            .contentShape(.rect)
    }
}

/// While Witly waits for what the user does elsewhere: a small wheel and the words, in the same grey. VoiceOver reads only the words.
private struct WitlyConnectWaiting: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let text: String
    
    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            ProgressView()
                .controlSize(.small)
                .tint(WitlyTokens.muted)
                .accessibilityHidden(true)
            Text(text)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One of several things to choose from at the lower edge, such as a workspace of Slack.
private struct WitlyConnectChoiceStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: WitlyTokens.Radius.textBox)
        configuration.label
            .font(WitlyTokens.Fonts.bodyStrong)
            .foregroundStyle(isEnabled ? WitlyTokens.ink : WitlyTokens.muted)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 53)
            .background(WitlyTokens.soft, in: shape)
            .contentShape(shape)
            .witlyPressed(configuration.isPressed, opacity: 0.6)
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
