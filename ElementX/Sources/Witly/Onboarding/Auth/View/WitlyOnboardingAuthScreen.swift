//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The auth step of Witly onboarding: Google, Apple, email + password or phone sign-in against
/// Supabase. The chooser (`WitlyOnboardingAuthMode.chooser`) shows two equal-weight, native-styled
/// provider rows (Google/Apple) followed by "Email & password" and "Mobile number" entries that only
/// open their dedicated forms once tapped — nothing is submitted from the chooser itself. Apple is
/// always shown; while unavailable it's only dimmed, and tapping it explains exactly why rather than
/// silently doing nothing or falling back to another provider. Once a form is open, the navigation
/// bar's back button returns to the chooser (not the intro) — see `goBack` in the view model.
struct WitlyOnboardingAuthScreen: View {
    private enum Field {
        case email, password, phone, code
    }
    
    @Bindable var context: WitlyOnboardingAuthViewModel.Context
    /// "Not now" stands below the ways to sign in, where the page can be left.
    var onNotNow: (() -> Void)?
    
    private static let errorID = "witlyAuthError"
    
    @FocusState private var focus: Field?
    
    private var isChooser: Bool {
        context.viewState.mode == .chooser
    }
    
    var body: some View {
        ZStack {
            if isChooser {
                chooserDialog
                    .transition(.move(edge: .leading))
            } else {
                formDialog
                    .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: isChooser)
        .clipped()
        .background()
        .backgroundStyle(WitlyTokens.paper)
        .disabled(context.viewState.isLoading)
        .interactiveDismissDisabled()
        .navigationBarBackButtonHidden(!isChooser)
        // As the chooser has it, or the bar would change on the way to a form.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isChooser {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        context.send(viewAction: .goBack)
                    } label: {
                        Image(systemName: "chevron.backward")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel(L10n.actionBack)
                    .accessibilityIdentifier("witlyAuthBackButton")
                }
            }
        }
        .witlyDiagnosticsAlert(prompt: context.viewState.diagnosticsPrompt,
                               share: { context.send(viewAction: .shareDiagnostics) },
                               dismiss: { context.send(viewAction: .dismissDiagnostics) })
        .onDisappear { context.send(viewAction: .dismissDiagnostics) }
    }
    
    /// All of it scrolls: on an iPhone on its side the cards alone are as high as the screen, and an error would be out of sight.
    private var chooserDialog: some View {
        WitlyWayInPage(mark: .mascot(.idea), title: headerTitle, message: headerSubtitle, buttonsPlace: .scroll) {
            VStack(spacing: 16) {
                errorLabel
                loadingIndicator
            }
        } buttons: {
            chooserContent
        }
    }
    
    /// With the keyboard open, every iPhone has the sizes of a small one. Otherwise the main button would be behind it.
    private var isTight: Bool {
        WitlyWayIn.isOnTightScreen || focus != nil
    }
    
    /// The fields stand under the title and the buttons at the lower edge, or right above the keyboard. All of it scrolls if it overflows,
    /// and then by itself to the field in use and the buttons, as in a `FullscreenDialog`.
    private var formDialog: some View {
        ScrollViewReader { scrollView in
            GeometryReader { geometry in
                WitlyFormScrollView(dismissesKeyboard: .immediately) {
                    form(spacer: UIConstants.spacerHeight(in: geometry))
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                        // The keyboards for a number and a code have no key that puts them away. Behind the form, as around it the tap would also
                        // take the keyboard from the field that was just tapped. The texts let taps through to it.
                        .background { putsKeyboardAway }
                        // On iOS 18 a tap beside a field, level with it, doesn't get to what is behind the form. Nothing else is at the edges.
                        .overlay {
                            HStack(spacing: 0) {
                                putsKeyboardAway.frame(width: WitlyWayIn.edge)
                                Spacer(minLength: 0)
                                putsKeyboardAway.frame(width: WitlyWayIn.edge)
                            }
                        }
                        // Behind the taps.
                        .witlyShowsDialogField(in: geometry.size.height, scrollView: scrollView)
                }
                // A form that fits takes no drag with `.basedOnSize`, so it couldn't put the keyboard away either.
                .scrollBounceBehavior(focus == nil ? .basedOnSize : .always) // swiftlint:disable:this witly_sheet_bounce
                .witlyFollowsDialogField()
            }
            .task(id: context.viewState.isUnanswered) { await showNoAnswer(in: scrollView) }
        }
        .witlyWayInLook()
    }
    
    /// The sentence is above the fields, which may have moved it off the screen.
    private func showNoAnswer(in scrollView: ScrollViewProxy) async {
        guard context.viewState.isUnanswered, let error = context.viewState.errorMessage else { return }
        AccessibilityNotification.Announcement(error).post()
        // Otherwise the form would go back to the field, and the largest text has no room above the keyboard.
        focus = nil
        withAnimation { scrollView.scrollTo(Self.errorID, anchor: .top) }
        // The form is laid out anew while the keyboard goes.
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled, focus == nil else { return }
        withAnimation { scrollView.scrollTo(Self.errorID, anchor: .top) }
    }
    
    /// - Parameter spacer: above and below it on a high screen, as in a `FullscreenDialog`.
    private func form(spacer: CGFloat) -> some View {
        VStack(spacing: 0) {
            WitlyWayInHeader(mark: .mascot(.rest), title: formTitle, message: formMessage, messageIdentifier: formMessageIdentifier,
                             hasSmallMark: isTight)
                .allowsHitTesting(false)
            VStack(spacing: 16) {
                errorLabel
                formFields
                if context.viewState.mode != .emailPassword {
                    loadingIndicator
                }
            }
            .padding(.top, isTight ? WitlyWayIn.aboveContentWhenTight : WitlyWayIn.aboveContent)
            if context.viewState.mode == .emailPassword {
                passwordFieldWithButtons(spacer: spacer)
                    .padding(.top, 16)
            } else {
                Spacer(minLength: 16)
                lowerButtons(spacer: spacer)
            }
        }
        .readableFrame()
        .padding(.horizontal, WitlyWayIn.edge)
        .padding(.top, WitlyWayIn.belowBar(isTight: isTight) + spacer)
    }
    
    private func lowerButtons(spacer: CGFloat) -> some View {
        VStack(spacing: 8) {
            formButtons
        }
        .padding(.bottom, (focus == nil ? UIConstants.actionButtonBottomPadding : 16) + spacer)
        // With the space below them, which is then between them and the keyboard.
        .witlyScrollingDialogButtons()
    }
    
    private var putsKeyboardAway: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { focus = nil }
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var errorLabel: some View {
        if let errorMessage = context.viewState.errorMessage {
            Text(errorMessage)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.danger)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
                .accessibilityIdentifier("witlyAuthErrorMessage")
                .id(Self.errorID)
        }
        if context.viewState.canSignInInstead {
            signInInsteadButton
        }
    }
    
    private var signInInsteadButton: some View {
        WitlyTextButton(title: UntranslatedL10n.screenWitlySignUpSignInInstead) {
            context.send(viewAction: .signInInstead)
        }
        .accessibilityIdentifier("witlySignInInsteadButton")
    }
    
    @ViewBuilder
    private var loadingIndicator: some View {
        if context.viewState.isLoading {
            ProgressView()
                .accessibilityIdentifier("witlyAuthLoadingIndicator")
        }
    }
    
    private var headerTitle: String {
        if let words = context.viewState.words {
            return words.title
        }
        return switch context.viewState.intent {
        case .signUp: "Create your account"
        case .signIn: "Welcome back"
        }
    }
    
    private var headerSubtitle: String {
        if let words = context.viewState.words {
            return words.message
        }
        return switch context.viewState.intent {
        case .signUp: "Your account keeps your chats and settings in sync."
        case .signIn: "Sign in to pick up where you left off."
        }
    }
    
    // MARK: - The forms
    
    private var formTitle: String {
        switch context.viewState.mode {
        case .chooser: headerTitle
        case .emailPassword: UntranslatedL10n.screenWitlySignInEmailTitle
        case .emailPasswordConfirmationSent: UntranslatedL10n.screenWitlySignUpEmailSentTitle
        case .mobileNumber: UntranslatedL10n.screenWitlySignInPhoneTitle
        case .emailCode, .phoneCode: UntranslatedL10n.screenWitlySignInCodeTitle
        case .unsupportedProvider(let provider): UntranslatedL10n.screenWitlySignInUnavailableTitle(provider.title)
        }
    }
    
    private var formMessage: String? {
        switch context.viewState.mode {
        case .chooser, .emailPassword, .mobileNumber: nil
        case .emailPasswordConfirmationSent(let email): UntranslatedL10n.screenWitlySignUpEmailSentMessage(email)
        case .emailCode(let destination), .phoneCode(let destination): UntranslatedL10n.screenWitlySignInCodeMessage(destination)
        case .unsupportedProvider(let provider): provider.unavailableReason
        }
    }
    
    private var formMessageIdentifier: String {
        switch context.viewState.mode {
        case .unsupportedProvider: "witlyUnsupportedProviderContent"
        default: ""
        }
    }
    
    @ViewBuilder
    private var formFields: some View {
        switch context.viewState.mode {
        case .emailPassword:
            emailField
        case .mobileNumber:
            mobileNumberField
        case .emailCode, .phoneCode:
            codeField
        case .emailPasswordConfirmationSent:
            // Always, and the same for everybody: for an email that has an account no mail comes, and the page mustn't tell.
            Text(UntranslatedL10n.screenWitlySignUpNoEmail)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
        case .chooser, .unsupportedProvider:
            EmptyView()
        }
    }
    
    @ViewBuilder
    private var formButtons: some View {
        switch context.viewState.mode {
        case .emailPassword:
            WitlyTextButton(title: UntranslatedL10n.screenWitlySignInCodeInstead) {
                context.send(viewAction: .useEmailCodeInstead)
            }
        case .mobileNumber:
            WitlyMainButton(title: L10n.actionContinue) {
                context.send(viewAction: .sendPhoneCode)
            }
        case .emailCode:
            codeButtons(sendAction: .sendEmailCode, verifyAction: .verifyEmailCode)
        case .phoneCode:
            codeButtons(sendAction: .sendPhoneCode, verifyAction: .verifyPhoneCode)
        case .emailPasswordConfirmationSent:
            signInInsteadButton
        case .chooser, .unsupportedProvider:
            EmptyView()
        }
    }
    
    // MARK: - Chooser (default landing content)
    
    private var chooserContent: some View {
        VStack(spacing: 16) {
            // A disabled provider never fakes a tap action: it's only dimmed, and tapping it routes
            // to the capability-gated explanation instead of signing in.
            VStack(spacing: 8) {
                WitlyAuthChoiceCard(title: "Continue with Google", icon: .google, layout: .provider,
                                    accessibilityHint: "Signs in with your Google account") {
                    context.send(viewAction: .continueWithGoogle)
                }
                .accessibilityIdentifier("witlyGoogleProviderRow")
                
                WitlyAuthChoiceCard(title: "Continue with Apple", icon: .apple, layout: .provider,
                                    isAvailable: context.viewState.capabilities.isAppleSignInEnabled,
                                    accessibilityHint: "Signs in with your Apple account") {
                    context.send(viewAction: .continueWithApple)
                }
                .accessibilityIdentifier("witlyAppleProviderRow")
            }
            
            HStack(spacing: 12) {
                chooserSeparatorLine
                Text("or")
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                chooserSeparatorLine
            }
            .accessibilityHidden(true)
            
            VStack(spacing: 8) {
                WitlyAuthChoiceCard(title: "Email & password", icon: .system("envelope"), layout: .entry,
                                    accessibilityHint: "Opens the email and password form") {
                    context.send(viewAction: .showEmailPassword)
                }
                .accessibilityIdentifier("witlyEmailPasswordRow")
                
                WitlyAuthChoiceCard(title: UntranslatedL10n.screenWitlySignInPhoneChoice, icon: .system("iphone"), layout: .entry,
                                    accessibilityHint: "Opens the mobile number form") {
                    context.send(viewAction: .showMobileNumber)
                }
                .accessibilityIdentifier("witlyMobileNumberRow")
            }
            
            if let onNotNow {
                WitlyTextButton(title: L10n.actionNotNow, action: onNotNow)
            }
        }
    }
    
    private var chooserSeparatorLine: some View {
        Rectangle()
            .fill(WitlyTokens.edge)
            .frame(height: 1)
    }
    
    // MARK: - Email + password
    
    private var emailField: some View {
        WitlyWayInField(title: UntranslatedL10n.screenWitlySignInEmailField) {
            TextField("you@example.com", text: $context.emailAddress)
                .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlyEmailField"))
                .focused($focus, equals: .email)
                .keyboardType(.emailAddress)
                .textContentType(context.viewState.intent == .signIn ? .username : .emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .witlyDialogField()
        }
    }
    
    /// Down to the buttons, so that they stay above the keyboard too, with what is wrong with the password between them. It scrolls for the
    /// password by itself, so that field has no `witlyDialogField()`.
    private func passwordFieldWithButtons(spacer: CGFloat) -> some View {
        WitlyFormLastField(text: context.password, isFocused: focus == .password, spacing: 16) {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    WitlyWayInField(title: UntranslatedL10n.screenWitlySignUpPasswordTitle) {
                        SecureField(UntranslatedL10n.screenWitlySignUpPasswordHint, text: $context.password)
                            .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlyPasswordField"))
                            .focused($focus, equals: .password)
                            // `.newPassword` brings up iOS's own sheet, whose password may not be offered again without an associated domain.
                            .textContentType(context.viewState.intent == .signIn ? .password : nil)
                    }
                    if let passwordError = context.viewState.passwordError {
                        Text(passwordError)
                            .font(WitlyTokens.Fonts.preview)
                            .foregroundStyle(WitlyTokens.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 4)
                            .allowsHitTesting(false)
                            .accessibilityIdentifier("witlyPasswordErrorMessage")
                    }
                }
                loadingIndicator
            }
        } button: {
            VStack(spacing: 0) {
                Spacer(minLength: 0) // The buttons are at the lower edge.
                WitlyMainButton(title: emailPasswordSubmitTitle) {
                    context.send(viewAction: .submitEmailPassword)
                }
                .accessibilityIdentifier("witlySubmitEmailPasswordButton")
            }
        } more: {
            lowerButtons(spacer: spacer)
                .padding(.top, 8)
        }
        .onChange(of: context.viewState.passwordError) { _, error in
            // Once the form takes taps again.
            guard error != nil else { return }
            Task { focus = .password }
        }
    }
    
    private var emailPasswordSubmitTitle: String {
        switch context.viewState.intent {
        case .signUp: "Create account"
        case .signIn: "Sign in"
        }
    }
    
    // MARK: - Mobile number
    
    private var mobileNumberField: some View {
        WitlyWayInField(title: UntranslatedL10n.screenWitlySignInPhoneField) {
            TextField(UntranslatedL10n.screenWitlySignInPhoneHint, text: $context.phoneNumber)
                .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlyPhoneField"))
                .focused($focus, equals: .phone)
                .keyboardType(.phonePad)
                .witlyDialogField()
        }
    }
    
    // MARK: - OTP code entry (email or phone)
    
    private var codeField: some View {
        TextField(UntranslatedL10n.screenWitlySignInCodeHint, text: $context.code)
            .textFieldStyle(WitlyWayInFieldStyle(accessibilityIdentifier: "witlyCodeField"))
            .focused($focus, equals: .code)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .witlyDialogField()
    }
    
    @ViewBuilder
    private func codeButtons(sendAction: WitlyOnboardingAuthViewAction, verifyAction: WitlyOnboardingAuthViewAction) -> some View {
        WitlyMainButton(title: L10n.actionContinue) {
            context.send(viewAction: verifyAction)
        }
        
        WitlyTextButton(title: UntranslatedL10n.screenWitlySignInResendCode) {
            context.send(viewAction: sendAction)
        }
    }
}

struct WitlyOnboardingAuthScreen_Previews: PreviewProvider, TestablePreview {
    static let viewModel = WitlyOnboardingAuthViewModel(witlySession: WitlySession(),
                                                        presentationAnchor: UIWindow(),
                                                        intent: .signUp)
    
    static var previews: some View {
        WitlyOnboardingAuthScreen(context: viewModel.context)
    }
}
