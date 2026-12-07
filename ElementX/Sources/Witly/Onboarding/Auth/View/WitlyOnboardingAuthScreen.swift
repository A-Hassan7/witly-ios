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
        FullscreenDialog {
            header
        } bottomContent: {
            VStack(spacing: 16) {
                if let errorMessage = context.viewState.errorMessage {
                    Text(errorMessage)
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("witlyAuthErrorMessage")
                }
                
                content
                
                if context.viewState.isLoading {
                    ProgressView()
                        .accessibilityIdentifier("witlyAuthLoadingIndicator")
                }
                
                if context.viewState.mode != .chooser {
                    Button(L10n.actionBack) {
                        context.send(viewAction: .goBack)
                    }
                    .buttonStyle(.compound(.tertiary, size: .small))
                    .accessibilityIdentifier("witlyAuthBackButton")
                }
            }
        }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .disabled(context.viewState.isLoading)
        .interactiveDismissDisabled()
    }
    
    private var header: some View {
        VStack(spacing: 8) {
            BigIcon(icon: \.userProfileSolid)
                .padding(.bottom, 8)
            Text(headerTitle)
                .font(.compound.headingMDBold)
                .foregroundColor(.compound.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(headerSubtitle)
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 16)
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
        VStack(spacing: 24) {
            VStack(spacing: 12) {
                providerRow(title: "Continue with Google", systemImage: "g.circle.fill", isEnabled: true) {
                    context.send(viewAction: .continueWithGoogle)
                }
                .accessibilityIdentifier("witlyGoogleProviderRow")
                
                providerRow(title: "Continue with Apple",
                           systemImage: "apple.logo",
                           isEnabled: context.viewState.capabilities.isAppleSignInEnabled) {
                    context.send(viewAction: .continueWithApple)
                }
                .accessibilityIdentifier("witlyAppleProviderRow")
                
                providerRow(title: "Continue with Microsoft",
                           systemImage: "m.circle.fill",
                           isEnabled: context.viewState.capabilities.isMicrosoftSignInEnabled) {
                    context.send(viewAction: .continueWithMicrosoft)
                }
                .accessibilityIdentifier("witlyMicrosoftProviderRow")
            }
            
            Divider()
            
            VStack(spacing: 12) {
                chooserListRow(title: "Email & password", systemImage: "envelope") {
                    context.send(viewAction: .showEmailPassword)
                }
                .accessibilityIdentifier("witlyEmailPasswordRow")
                
                chooserListRow(title: "Mobile number", systemImage: "phone") {
                    context.send(viewAction: .showMobileNumber)
                }
                .accessibilityIdentifier("witlyMobileNumberRow")
                
                // Only ever shown once the local build/runtime config says a passkey ceremony is
                // genuinely available — see `WitlyUnsupportedAuthProvider.passkey`. Even then,
                // tapping it still routes to the gated explanation screen rather than performing any
                // ceremony: no partial/faked passkey flow exists in this handrolled Auth REST client.
                if context.viewState.capabilities.isPasskeySignInEnabled {
                    chooserListRow(title: "Passkey", systemImage: "person.badge.key") {
                        context.send(viewAction: .tappedUnsupportedProvider(.passkey))
                    }
                    .accessibilityIdentifier("witlyPasskeyRow")
                }
            }
        }
    }
    
    /// An equal-weight provider row (Google/Apple/Microsoft). Visually identical across providers —
    /// only the icon/title differ — and purely state-driven on whether it's enabled: a disabled row
    /// never fakes a tap action, it carries an honest, VoiceOver-readable "Not available yet" status
    /// and routes `onTap` to the capability-gated explanation instead of attempting to sign in.
    private func providerRow(title: String, systemImage: String, isEnabled: Bool, onTap: @escaping () -> Void) -> some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 24)
                Text(title)
                    .font(.compound.bodyLGSemibold)
                Spacer()
                if !isEnabled {
                    Text("Not available yet")
                        .font(.compound.bodySM)
                        .foregroundColor(.compound.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.compound.borderInteractivePrimary))
        }
        .buttonStyle(.plain)
        .foregroundColor(isEnabled ? .compound.textPrimary : .compound.textDisabled)
        .accessibilityElement(children: .combine)
        .accessibilityHint(isEnabled ? "" : "Not available yet")
    }
    
    /// A plain, native-styled chevron row for the two always-available dedicated forms.
    private func chooserListRow(title: String, systemImage: String, onTap: @escaping () -> Void) -> some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 24)
                Text(title)
                    .font(.compound.bodyMDSemibold)
                Spacer()
                CompoundIcon(\.chevronRight, size: .small, relativeTo: .compound.bodyMD)
                    .foregroundColor(.compound.iconSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
        .foregroundColor(.compound.textPrimary)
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
