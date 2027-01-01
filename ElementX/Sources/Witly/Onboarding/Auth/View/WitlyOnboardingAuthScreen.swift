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
        .backgroundStyle(.compound.bgCanvasDefault)
        .disabled(context.viewState.isLoading)
        .interactiveDismissDisabled()
        .navigationBarBackButtonHidden(!isChooser)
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
    
    // The chooser is one scrollable column (in FullscreenDialog's main content, so there's no
    // pinned bottom gap) with 20pt gutters and a left-aligned header.
    private var chooserDialog: some View {
        FullscreenDialog(topPadding: UIConstants.titleTopPaddingToNavigationBar, horizontalPadding: 20) {
            VStack(alignment: .leading, spacing: 24) {
                WitlyOnboardingBrandLabel()
                header(alignment: .leading)
                errorLabel
                content
                loadingIndicator
            }
        } bottomContent: {
            EmptyView()
        }
    }
    
    // Header and form sit together as one block, vertically centered (scrolls if it overflows).
    private var formDialog: some View {
        GeometryReader { geometry in
            WitlyFormScrollView(dismissesKeyboard: .immediately) {
                VStack(spacing: 24) {
                    header(alignment: .center)
                        .allowsHitTesting(false)
                    VStack(spacing: 16) {
                        errorLabel
                        content
                        loadingIndicator
                    }
                }
                .readableFrame()
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                // The keyboards for a number and a code have no key that puts them away. Behind the form, as around it the tap would also
                // take the keyboard from the field that was just tapped. The texts let taps through to it.
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { focus = nil }
                        .accessibilityHidden(true)
                }
            }
            // A form that fits takes no drag with `.basedOnSize`, so it couldn't put the keyboard away either.
            .scrollBounceBehavior(focus == nil ? .basedOnSize : .always) // swiftlint:disable:this witly_sheet_bounce
        }
    }
    
    @ViewBuilder
    private var errorLabel: some View {
        if let errorMessage = context.viewState.errorMessage {
            Text(errorMessage)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textCriticalPrimary)
                .multilineTextAlignment(.center)
                .allowsHitTesting(false)
                .accessibilityIdentifier("witlyAuthErrorMessage")
        }
        if context.viewState.canSignInInstead {
            Button(UntranslatedL10n.screenWitlySignUpSignInInstead) {
                context.send(viewAction: .signInInstead)
            }
            .buttonStyle(.compound(.secondary, size: .medium))
            .accessibilityIdentifier("witlySignInInsteadButton")
        }
    }
    
    @ViewBuilder
    private var loadingIndicator: some View {
        if context.viewState.isLoading {
            ProgressView()
                .accessibilityIdentifier("witlyAuthLoadingIndicator")
        }
    }
    
    private func header(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 8) {
            if alignment == .center {
                BigIcon(icon: \.userProfileSolid)
                    .padding(.bottom, 8)
            }
            Text(headerTitle)
                .font(.compound.headingMDBold)
                .foregroundColor(.compound.textPrimary)
                .multilineTextAlignment(alignment == .center ? .center : .leading)
                .accessibilityAddTraits(.isHeader)
            Text(headerSubtitle)
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textSecondary)
                .multilineTextAlignment(alignment == .center ? .center : .leading)
        }
        .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
        .padding(.horizontal, alignment == .center ? 16 : 0)
    }
    
    private var headerTitle: String {
        switch context.viewState.intent {
        case .signUp: "Create your account"
        case .signIn: "Welcome back"
        }
    }
    
    private var headerSubtitle: String {
        switch context.viewState.intent {
        case .signUp: "Your account keeps your chats and settings in sync."
        case .signIn: "Sign in to pick up where you left off."
        }
    }
    
    @ViewBuilder
    private var content: some View {
        switch context.viewState.mode {
        case .chooser:
            chooserContent
        case .emailPassword:
            emailPasswordContent
        case .emailPasswordConfirmationSent(let email):
            confirmationSentContent(email: email)
        case .emailCode(let email):
            codeContent(destination: email, sendAction: .sendEmailCode, verifyAction: .verifyEmailCode)
        case .mobileNumber:
            mobileNumberContent
        case .phoneCode(let phone):
            codeContent(destination: phone, sendAction: .sendPhoneCode, verifyAction: .verifyPhoneCode)
        case .unsupportedProvider(let provider):
            unsupportedProviderContent(provider: provider)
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
                    .font(.compound.bodySM)
                    .foregroundColor(.compound.textSecondary)
                chooserSeparatorLine
            }
            .accessibilityHidden(true)
            
            VStack(spacing: 8) {
                WitlyAuthChoiceCard(title: "Email & password", icon: .system("envelope"), layout: .entry,
                                    accessibilityHint: "Opens the email and password form") {
                    context.send(viewAction: .showEmailPassword)
                }
                .accessibilityIdentifier("witlyEmailPasswordRow")
                
                WitlyAuthChoiceCard(title: "Mobile number", icon: .system("phone"), layout: .entry,
                                    accessibilityHint: "Opens the mobile number form") {
                    context.send(viewAction: .showMobileNumber)
                }
                .accessibilityIdentifier("witlyMobileNumberRow")
            }
        }
    }
    
    private var chooserSeparatorLine: some View {
        Rectangle()
            .fill(Color.compound.borderInteractiveSecondary)
            .frame(height: 1)
    }
    
    // MARK: - Email + password
    
    private var emailPasswordContent: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Email")
                    .font(.compound.bodySMSemibold)
                    .foregroundColor(.compound.textPrimary)
                    .allowsHitTesting(false)
                TextField("you@example.com", text: $context.emailAddress)
                    .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                              accessibilityIdentifier: "witlyEmailField"))
                    .focused($focus, equals: .email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            
            WitlyFormLastField(text: context.password, isFocused: focus == .password, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(UntranslatedL10n.screenWitlySignUpPasswordTitle)
                        .font(.compound.bodySMSemibold)
                        .foregroundColor(.compound.textPrimary)
                        .allowsHitTesting(false)
                    SecureField(UntranslatedL10n.screenWitlySignUpPasswordHint, text: $context.password)
                        .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                                  accessibilityIdentifier: "witlyPasswordField"))
                        .focused($focus, equals: .password)
                    if let passwordError = context.viewState.passwordError {
                        Text(passwordError)
                            .font(.compound.bodySM)
                            .foregroundColor(.compound.textCriticalPrimary)
                            .allowsHitTesting(false)
                            .accessibilityIdentifier("witlyPasswordErrorMessage")
                    }
                }
            } button: {
                Button(emailPasswordSubmitTitle) {
                    context.send(viewAction: .submitEmailPassword)
                }
                .buttonStyle(.compound(.primary))
                .accessibilityIdentifier("witlySubmitEmailPasswordButton")
            }
            .onChange(of: context.viewState.passwordError) { _, error in
                // Once the form takes taps again.
                guard error != nil else { return }
                Task { focus = .password }
            }
            
            Button("Use a code instead") {
                context.send(viewAction: .useEmailCodeInstead)
            }
            .buttonStyle(.compound(.tertiary, size: .small))
        }
    }
    
    private var emailPasswordSubmitTitle: String {
        switch context.viewState.intent {
        case .signUp: "Create account"
        case .signIn: "Sign in"
        }
    }
    
    private func confirmationSentContent(email: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "envelope.badge")
                .font(.system(size: 32))
                .foregroundStyle(.compound.iconAccentTertiary)
            Text("Check your email")
                .font(.compound.bodyLGSemibold)
                .foregroundColor(.compound.textPrimary)
            Text("We sent a confirmation link to \(email). Follow it to finish creating your account, then come back here and sign in.")
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textSecondary)
                .multilineTextAlignment(.center)
            
            // Always, and the same for everybody: for an email that has an account no mail comes, and the page mustn't tell.
            Text(UntranslatedL10n.screenWitlySignUpNoEmail)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textSecondary)
                .multilineTextAlignment(.center)
            Button(UntranslatedL10n.screenWitlySignUpSignInInstead) {
                context.send(viewAction: .signInInstead)
            }
            .buttonStyle(.compound(.tertiary, size: .small))
            .accessibilityIdentifier("witlySignInInsteadButton")
        }
    }
    
    // MARK: - Mobile number
    
    private var mobileNumberContent: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Phone")
                    .font(.compound.bodySMSemibold)
                    .foregroundColor(.compound.textPrimary)
                    .allowsHitTesting(false)
                TextField("+1 555 555 5555", text: $context.phoneNumber)
                    .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                              accessibilityIdentifier: "witlyPhoneField"))
                    .focused($focus, equals: .phone)
                    .keyboardType(.phonePad)
            }
            
            Button(L10n.actionContinue) {
                context.send(viewAction: .sendPhoneCode)
            }
            .buttonStyle(.compound(.primary))
        }
    }
    
    // MARK: - OTP code entry (email or phone)
    
    private func codeContent(destination: String, sendAction: WitlyOnboardingAuthViewAction,
                             verifyAction: WitlyOnboardingAuthViewAction) -> some View {
        VStack(spacing: 16) {
            Text("We sent a code to \(destination)")
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textSecondary)
                .multilineTextAlignment(.center)
                .allowsHitTesting(false)
            
            TextField("Enter code", text: $context.code)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default,
                                          accessibilityIdentifier: "witlyCodeField"))
                .focused($focus, equals: .code)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
            
            Button(L10n.actionContinue) {
                context.send(viewAction: verifyAction)
            }
            .buttonStyle(.compound(.primary))
            
            Button("Resend code") {
                context.send(viewAction: sendAction)
            }
            .buttonStyle(.compound(.tertiary, size: .small))
        }
    }
    
    // MARK: - Unsupported provider explanation
    
    private func unsupportedProviderContent(provider: WitlyUnsupportedAuthProvider) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 32))
                .foregroundStyle(.compound.iconSecondary)
            Text("\(provider.title) isn't available yet")
                .font(.compound.bodyLGSemibold)
                .foregroundColor(.compound.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(provider.unavailableReason)
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textSecondary)
                .multilineTextAlignment(.center)
        }
        .accessibilityIdentifier("witlyUnsupportedProviderContent")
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
