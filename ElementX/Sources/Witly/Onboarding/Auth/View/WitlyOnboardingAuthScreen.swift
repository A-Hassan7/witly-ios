//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The auth step of Witly onboarding: Google, Apple, Microsoft, email + password or phone sign-in
/// against Supabase. The chooser (`WitlyOnboardingAuthMode.chooser`) shows three equal-weight,
/// native-styled provider rows (Google/Apple/Microsoft) followed by "Email & password" and "Mobile
/// number" entries that only open their dedicated forms once tapped — nothing is submitted from the
/// chooser itself. Passkey is only shown at all once `WitlyConfig.isPasskeySignInEnabled` is true
/// (see `WitlyUnsupportedAuthProvider.passkey`); Apple/Microsoft are always shown, but render an
/// honest, accessible "not available yet" status instead of initiating a sign-in while their
/// respective capability flag is off — tapping either explains exactly why rather than silently
/// doing nothing or falling back to another provider.
struct WitlyOnboardingAuthScreen: View {
    @Bindable var context: WitlyOnboardingAuthViewModel.Context
    
    var body: some View {
        Group {
            if context.viewState.mode == .chooser {
                chooserDialog
            } else {
                formDialog
            }
        }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .disabled(context.viewState.isLoading)
        .interactiveDismissDisabled()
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
    
    private var formDialog: some View {
        FullscreenDialog {
            header(alignment: .center)
        } bottomContent: {
            VStack(spacing: 16) {
                errorLabel
                content
                loadingIndicator
                
                Button(L10n.actionBack) {
                    context.send(viewAction: .goBack)
                }
                .buttonStyle(.compound(.tertiary, size: .small))
                .accessibilityIdentifier("witlyAuthBackButton")
            }
        }
    }
    
    @ViewBuilder
    private var errorLabel: some View {
        if let errorMessage = context.viewState.errorMessage {
            Text(errorMessage)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textCriticalPrimary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("witlyAuthErrorMessage")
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
            // A disabled provider never fakes a tap action: it shows an honest "Not available yet"
            // status and routes to the capability-gated explanation instead of signing in.
            VStack(spacing: 8) {
                WitlyAuthChoiceCard(title: "Continue with Google", icon: .google, layout: .provider,
                                    accessibilityHint: "Signs in with your Google account") {
                    context.send(viewAction: .continueWithGoogle)
                }
                .accessibilityIdentifier("witlyGoogleProviderRow")
                
                WitlyAuthChoiceCard(title: "Continue with Apple", icon: .apple, layout: .provider,
                                    unavailableStatus: context.viewState.capabilities.isAppleSignInEnabled ? nil : "Not available yet",
                                    accessibilityHint: "Signs in with your Apple account") {
                    context.send(viewAction: .continueWithApple)
                }
                .accessibilityIdentifier("witlyAppleProviderRow")
                
                WitlyAuthChoiceCard(title: "Continue with Microsoft", icon: .microsoft, layout: .provider,
                                    unavailableStatus: context.viewState.capabilities.isMicrosoftSignInEnabled ? nil : "Not available yet",
                                    accessibilityHint: "Signs in with your Microsoft account") {
                    context.send(viewAction: .continueWithMicrosoft)
                }
                .accessibilityIdentifier("witlyMicrosoftProviderRow")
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
                
                // Only ever shown once the local build/runtime config says a passkey ceremony is
                // genuinely available — see `WitlyUnsupportedAuthProvider.passkey`. Even then,
                // tapping it still routes to the gated explanation screen rather than performing any
                // ceremony: no partial/faked passkey flow exists in this handrolled Auth REST client.
                if context.viewState.capabilities.isPasskeySignInEnabled {
                    WitlyAuthChoiceCard(title: "Passkey", icon: .system("person.badge.key"), layout: .entry,
                                        accessibilityHint: "Explains passkey availability") {
                        context.send(viewAction: .tappedUnsupportedProvider(.passkey))
                    }
                    .accessibilityIdentifier("witlyPasskeyRow")
                }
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
                TextField("you@example.com", text: $context.emailAddress)
                    .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default, accessibilityIdentifier: "witlyEmailField"))
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Password")
                    .font(.compound.bodySMSemibold)
                    .foregroundColor(.compound.textPrimary)
                SecureField("At least 8 characters", text: $context.password)
                    .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default, accessibilityIdentifier: "witlyPasswordField"))
            }
            
            Button(emailPasswordSubmitTitle) {
                context.send(viewAction: .submitEmailPassword)
            }
            .buttonStyle(.compound(.primary))
            .accessibilityIdentifier("witlySubmitEmailPasswordButton")
            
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
        }
    }
    
    // MARK: - Mobile number
    
    private var mobileNumberContent: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Phone")
                    .font(.compound.bodySMSemibold)
                    .foregroundColor(.compound.textPrimary)
                TextField("+1 555 555 5555", text: $context.phoneNumber)
                    .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default, accessibilityIdentifier: "witlyPhoneField"))
                    .keyboardType(.phonePad)
            }
            
            Button(L10n.actionContinue) {
                context.send(viewAction: .sendPhoneCode)
            }
            .buttonStyle(.compound(.primary))
        }
    }
    
    // MARK: - OTP code entry (email or phone)
    
    private func codeContent(destination: String, sendAction: WitlyOnboardingAuthViewAction, verifyAction: WitlyOnboardingAuthViewAction) -> some View {
        VStack(spacing: 16) {
            Text("We sent a code to \(destination)")
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textSecondary)
                .multilineTextAlignment(.center)
            
            TextField("Enter code", text: $context.code)
                .textFieldStyle(.compound(labelText: nil, footerText: nil, state: .default, accessibilityIdentifier: "witlyCodeField"))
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
