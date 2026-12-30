//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Delete account. The steps, the words and what each button sends are those of `WitlyAccountDeletionScreen`.
struct WitlyDeleteAccountScreen: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var context: WitlyAccountDeletionScreenViewModelType.Context
    
    private var step: WitlyAccountDeletionStep {
        context.viewState.step
    }
    
    var body: some View {
        WitlyPage(title: L10n.actionDeleteAccount) {
            switch step {
            case .checking:
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .accessibilityLabel(L10n.commonLoading)
            case .explain, .reauthenticate, .confirm:
                warning
                firstStep
                secondStep
                failure
                WitlyBoardQuietButton(title: L10n.actionCancel) { context.send(viewAction: .close) }
            case .deleting:
                WitlyPageHero(title: UntranslatedL10n.screenWitlyAccountDeletionDeleting, message: UntranslatedL10n.screenWitlyAccountDeletionDeletingMessage) {
                    ProgressView().controlSize(.large)
                }
            case .deleted:
                WitlyPageHero(title: UntranslatedL10n.screenWitlyAccountDeletionDeletedTitle) {
                    WitlyMascotView(.rest, size: 88)
                } action: {
                    WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionDeletedButton) { context.send(viewAction: .finish) }
                }
            case .unavailable:
                failure
                close
            case .outcomeUnknown:
                WitlyPageHero(title: UntranslatedL10n.screenWitlyAccountDeletionOutcomeUnknownTitle,
                              message: UntranslatedL10n.screenWitlyAccountDeletionOutcomeUnknownMessage) { WitlyPageHeroIcon(icon: \.info) }
                failure
                close
            case .deletionPending:
                WitlyPageHero(title: UntranslatedL10n.screenWitlyAccountDeletionPendingTitle,
                              message: UntranslatedL10n.screenWitlyAccountDeletionPendingMessage) { WitlyPageHeroIcon(icon: \.time) }
                failure
                close
            }
        }
        .navigationBarBackButtonHidden(context.viewState.mustStay)
        .interactiveDismissDisabled(context.viewState.mustStay)
    }
    
    private var close: some View {
        WitlyBoardQuietButton(title: L10n.actionClose) { context.send(viewAction: .close) }
    }
    
    @ViewBuilder
    private var failure: some View {
        if let message = context.viewState.failure?.message {
            Text(message)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.danger)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
        }
    }
    
    // MARK: - What goes
    
    private var warning: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningTitle)
                .font(WitlyTokens.Fonts.message)
                .accessibilityAddTraits(.isHeader)
            ForEach([UntranslatedL10n.screenWitlyAccountDeletionWarningChats,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningApps,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningKnows,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningCreations,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningCredits,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningAccounts], id: \.self) { point in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "•").accessibilityHidden(true)
                    Text(point)
                }
            }
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningNote)
                .foregroundStyle(WitlyTokens.muted)
        }
        .font(WitlyTokens.Fonts.body)
        .foregroundStyle(WitlyTokens.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }
    
    // MARK: - Step 1
    
    private var firstStep: some View {
        card(UntranslatedL10n.screenWitlyAccountDeletionStepOne, title: UntranslatedL10n.screenWitlyAccountDeletionVerifyHeader,
             message: UntranslatedL10n.screenWitlyAccountDeletionVerifyMessage) {
            switch step {
            case .explain:
                WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionVerifyButton) { context.send(viewAction: .begin) }
                    .disabled(context.viewState.isWorking)
            case .reauthenticate:
                methods
            default:
                Label(UntranslatedL10n.screenWitlyAccountDeletionVerifyButton, icon: \.checkCircleSolid)
                    .font(WitlyTokens.Fonts.bodyStrong)
                    .foregroundStyle(WitlyTokens.muted)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
        }
    }
    
    @ViewBuilder
    private var methods: some View {
        if context.viewState.methods.count > 1 {
            ForEach(context.viewState.methods, id: \.self) { method in
                WitlyChoiceRow(title: method.title, isSelected: context.viewState.selectedMethod == method) {
                    context.send(viewAction: .selectMethod(method))
                }
            }
        }
        if let method = context.viewState.selectedMethod {
            input(for: method)
        }
    }
    
    @ViewBuilder
    private func input(for method: WitlyReauthMethod) -> some View {
        if case .apple = method {
            appleButton(method.title)
        } else if method.isOAuth {
            WitlyMainButton(title: method.title) { context.send(viewAction: .submitReauthentication) }
                .disabled(context.viewState.isWorking)
        } else if case .password = method {
            SecureField(UntranslatedL10n.screenWitlyAccountDeletionPassword, text: $context.secret)
                .modifier(FieldLook())
            verifyButton
        } else if context.viewState.isCodeSent {
            TextField(UntranslatedL10n.screenWitlyAccountDeletionCode, text: $context.secret)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .modifier(FieldLook())
            verifyButton
        } else {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionSendCode) { context.send(viewAction: .sendCode) }
                .disabled(context.viewState.isWorking)
        }
    }
    
    private var verifyButton: some View {
        WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionVerify) { context.send(viewAction: .submitReauthentication) }
            .disabled(context.secret.isEmpty || context.viewState.isWorking)
    }
    
    /// Apple's own look: black on light, white on dark.
    private func appleButton(_ title: String) -> some View {
        Button { context.send(viewAction: .submitReauthentication) } label: {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(colorScheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(colorScheme == .dark ? Color.white : .black, in: .capsule)
        }
        .buttonStyle(.plain)
        .opacity(context.viewState.isWorking ? 0.5 : 1)
        .disabled(context.viewState.isWorking)
    }
    
    // MARK: - Step 2
    
    private var secondStep: some View {
        card(UntranslatedL10n.screenWitlyAccountDeletionStepTwo, title: UntranslatedL10n.screenWitlyAccountDeletionConfirmHeader,
             message: UntranslatedL10n.screenWitlyAccountDeletionConfirmMessage) {
            TextField(UntranslatedL10n.screenWitlyAccountDeletionConfirmPlaceholder, text: $context.confirmation)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .modifier(FieldLook())
                .disabled(step != .confirm)
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.confirmationField)
            Button(UntranslatedL10n.screenWitlyAccountDeletionDeleteButton, role: .destructive) {
                context.send(viewAction: .submitDeletion)
            }
            .buttonStyle(WitlyMainButtonStyle(isDestructive: true))
            .disabled(!context.viewState.canSubmitDeletion)
            .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.deleteButton)
        }
    }
    
    // MARK: - Parts
    
    private func card(_ step: String, title: String, message: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            WitlyBoardHeading(title: step)
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(WitlyTokens.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(WitlyTokens.Space.insideRowHorizontal)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
        }
    }
    
    private struct FieldLook: ViewModifier {
        func body(content: Content) -> some View {
            content
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.ink)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                // On a group, where the colour of fields would hardly show.
                .background(WitlyTokens.input, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
        }
    }
}
