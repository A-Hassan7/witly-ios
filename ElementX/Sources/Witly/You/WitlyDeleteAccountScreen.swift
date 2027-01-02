//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The pages before a deletion, and which of them shows. They only lead through the steps of `WitlyAccountDeletionScreenViewModel`, which
/// asks the server and decides what comes next: "Continue" and Back send nothing.
struct WitlyDeletionPages {
    nonisolated enum Page: Int, Comparable {
        case whatChanges
        case check
        case confirm
        
        static func < (first: Self, second: Self) -> Bool {
            first.rawValue < second.rawValue
        }
    }
    
    private var page = Page.whatChanges
    
    init(step: WitlyAccountDeletionStep, page: Page? = nil) {
        self.page = page ?? (step == .confirm ? .confirm : step == .reauthenticate ? .check : .whatChanges)
    }
    
    /// Never the last one before the user has proved who they are.
    func shown(at step: WitlyAccountDeletionStep) -> Page {
        step == .confirm ? page : min(page, .check)
    }
    
    /// From what changes to the check.
    mutating func goOn() {
        page = .check
    }
    
    /// One page back. From there the user has to prove again who they are.
    mutating func goBack(from shown: Page) {
        page = shown == .confirm ? .check : .whatChanges
    }
    
    /// The view model went on or started over.
    mutating func follow(_ step: WitlyAccountDeletionStep, hasFailed: Bool) {
        switch step {
        case .confirm:
            // Somebody who went back meanwhile stays there.
            if page == .check {
                page = .confirm
            }
        case .explain, .reauthenticate:
            // What went wrong shows with the check, which is where they start again.
            if page == .confirm {
                page = hasFailed || step == .reauthenticate ? .check : .whatChanges
            }
        case .checking, .deleting, .deleted, .unavailable, .outcomeUnknown, .deletionPending:
            break
        }
    }
}

/// Delete account, one step on each page. The steps, the words and what each button sends are those of `WitlyAccountDeletionScreen`.
struct WitlyDeleteAccountScreen: View {
    @Environment(\.layoutDirection) private var layoutDirection
    @Bindable var context: WitlyAccountDeletionScreenViewModelType.Context
    /// Without a page to go back to. The other steps have a button of their own.
    let hasCloseButton: Bool
    
    @State private var pages: WitlyDeletionPages
    @State private var direction = WitlyStepPageTransition.Direction()
    
    /// - Parameter page: where to start, for pictures.
    init(context: WitlyAccountDeletionScreenViewModelType.Context, hasCloseButton: Bool = false, page: WitlyDeletionPages.Page? = nil) {
        self.context = context
        self.hasCloseButton = hasCloseButton
        _pages = State(initialValue: .init(step: context.viewState.step, page: page))
    }
    
    private var step: WitlyAccountDeletionStep {
        context.viewState.step
    }
    
    /// Nil once there are no steps left to go through.
    private var page: WitlyDeletionPages.Page? {
        switch step {
        case .explain, .reauthenticate, .confirm: pages.shown(at: step)
        case .checking, .deleting, .deleted, .unavailable, .outcomeUnknown, .deletionPending: nil
        }
    }
    
    private var canGoBack: Bool {
        page.map { $0 > .whatChanges } ?? false
    }
    
    var body: some View {
        content
            .background { WitlyTokens.paper.ignoresSafeArea() }
            .navigationTitle(L10n.actionDeleteAccount)
            .navigationBarTitleDisplayMode(.inline)
            // Also stops the swipe, which would leave all pages at once.
            .navigationBarBackButtonHidden(context.viewState.mustStay || canGoBack)
            .toolbar {
                if canGoBack {
                    ToolbarItem(placement: .navigation) {
                        Button(action: goBack) { WitlyPageBackIcon() }
                            .accessibilityLabel(L10n.actionBack)
                    }
                } else if hasCloseButton, page != nil || step == .checking {
                    ToolbarItem(placement: .cancellationAction) {
                        ToolbarButton(role: .close) { context.send(viewAction: .close) }
                    }
                }
            }
            .interactiveDismissDisabled(context.viewState.mustStay)
            .onChange(of: step) {
                var next = pages
                next.follow(step, hasFailed: context.viewState.failure != nil)
                show(next)
            }
            .onChange(of: context.viewState.failure) { _, failure in
                guard page != nil, let message = failure?.message else { return }
                announce([failure == .networkUnavailable ? UntranslatedL10n.screenWitlyInboxNoSignal : nil, message])
            }
            .onChange(of: step == .deleting, initial: true) { _, isDeleting in
                guard isDeleting else { return }
                announce([UntranslatedL10n.screenWitlyAccountDeletionDeleting, UntranslatedL10n.screenWitlyAccountDeletionDeletingMessage])
            }
    }
    
    @ViewBuilder
    private var content: some View {
        if let page {
            // The swipe is around the pages, so that it is gone once the account is being deleted.
            ZStack {
                Group {
                    switch page {
                    case .whatChanges: whatChanges
                    case .check: check
                    case .confirm: confirm
                    }
                }
                .id(page)
                .transition(WitlyStepPageTransition(direction: direction, isMirrored: layoutDirection == .rightToLeft))
            }
            .gesture(WitlyBackSwipe(isEnabled: canGoBack, isMirrored: layoutDirection == .rightToLeft, action: goBack))
            // `WitlyPage`, below, has this itself.
            .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper)
        } else if step == .deleting {
            deleting
                .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper)
        } else {
            WitlyPage(title: L10n.actionDeleteAccount) { otherStep }
        }
    }
    
    @ViewBuilder
    private var otherStep: some View {
        switch step {
        case .checking:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
                .accessibilityLabel(L10n.commonLoading)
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
        case .explain, .reauthenticate, .confirm, .deleting:
            EmptyView()
        }
    }
    
    private var close: some View {
        WitlyQuietButton(title: L10n.actionClose) { context.send(viewAction: .close) }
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
    
    // MARK: - From page to page
    
    /// Nothing is deleted, and what was typed goes.
    private func goBack() {
        guard let page else { return }
        context.secret = ""
        context.confirmation = ""
        var next = pages
        next.goBack(from: page)
        show(next)
    }
    
    private func show(_ next: WitlyDeletionPages) {
        direction.isBack = next.shown(at: step) < pages.shown(at: step)
        WitlyTokens.Motion.play(.snappy(duration: 0.35)) { pages = next }
    }
    
    /// Each on a line of its own, for a pause between them. Said even while VoiceOver moves to another heading.
    private func announce(_ texts: [String?]) {
        var text = AttributedString(texts.compactMap(\.self).joined(separator: "\n"))
        text.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(text).post()
    }
    
    // MARK: - What changes
    
    private var whatChanges: some View {
        stepPage(.whatChanges, title: UntranslatedL10n.screenWitlyAccountDeletionWarningTitle) {
            ForEach([UntranslatedL10n.screenWitlyAccountDeletionWarningChats,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningApps,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningKnows,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningCreations,
                     UntranslatedL10n.screenWitlyAccountDeletionWarningCredits], id: \.self) { point in
                WitlyStepPoint(text: point)
            }
            WitlyTokens.edge
                .frame(height: 1)
                .padding(.vertical, 12)
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningAccounts)
                .fontWeight(.medium)
            Text(UntranslatedL10n.screenWitlyAccountDeletionWarningNote)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
                .padding(.top, 14)
        } button: {
            WitlyMainButton(title: L10n.actionContinue) {
                var next = pages
                next.goOn()
                show(next)
            }
        }
    }
    
    // MARK: - Step 1
    
    private var check: some View {
        stepPage(.check, step: UntranslatedL10n.screenWitlyAccountDeletionStepOne, title: UntranslatedL10n.screenWitlyAccountDeletionVerifyHeader) {
            Text(UntranslatedL10n.screenWitlyAccountDeletionVerifyMessage)
            if step == .reauthenticate {
                WitlySignInMethods(signIn: signIn, secret: $context.secret) { context.send(viewAction: .selectMethod($0)) }
            }
            if let failure = context.viewState.failure, let message = failure.message {
                WitlyStepProblem(message: message, hasNoSignal: failure == .networkUnavailable)
            }
        } button: {
            if step == .reauthenticate {
                WitlySignInButton(signIn: signIn, hasSecret: !context.secret.isEmpty) { context.send(viewAction: .sendCode) } onSignIn: {
                    context.send(viewAction: .submitReauthentication)
                }
            } else {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountDeletionVerifyButton) { context.send(viewAction: .begin) }
                    .disabled(context.viewState.isWorking)
            }
        }
    }
    
    private var signIn: WitlySignInChoice {
        .init(methods: context.viewState.methods, selectedMethod: context.viewState.selectedMethod, isCodeSent: context.viewState.isCodeSent,
              isWorking: context.viewState.isWorking)
    }
    
    // MARK: - Step 2
    
    private var confirm: some View {
        stepPage(.confirm, step: UntranslatedL10n.screenWitlyAccountDeletionStepTwo, title: UntranslatedL10n.screenWitlyAccountDeletionConfirmHeader) {
            Text(UntranslatedL10n.screenWitlyAccountDeletionConfirmMessage)
            WitlyPageField(hint: UntranslatedL10n.screenWitlyAccountDeletionConfirmPlaceholder, text: $context.confirmation, minHeight: 52)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.confirmationField)
                .padding(.top, 18)
        } button: {
            WitlySteadyButton(UntranslatedL10n.screenWitlyAccountDeletionDeleteButton, role: .destructive) {
                context.send(viewAction: .submitDeletion)
            }
            .buttonStyle(WitlyMainButtonStyle(isDestructive: true))
            .disabled(!context.viewState.canSubmitDeletion)
            .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.deleteButton)
        }
    }
    
    // MARK: - Being deleted
    
    private var deleting: some View {
        ScrollView {
            VStack(spacing: 10) {
                ProgressView()
                    .controlSize(.large)
                    .accessibilityHidden(true)
                Text(UntranslatedL10n.screenWitlyAccountDeletionDeleting)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(UntranslatedL10n.screenWitlyAccountDeletionDeletingMessage)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
            .multilineTextAlignment(.center)
            .padding(21)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
    }
    
    // MARK: - Parts
    
    /// A page with its button and "Cancel" at the bottom, above the keyboard too.
    private func stepPage(_ page: WitlyDeletionPages.Page, step: String? = nil, title: String, @ViewBuilder content: () -> some View,
                          @ViewBuilder button: () -> some View) -> some View {
        WitlyStepPage(step: step, title: title, content: content) {
            button()
            WitlyTextButton(title: L10n.actionCancel) { context.send(viewAction: .close) }
        } onEscape: {
            if page > .whatChanges {
                goBack()
            } else {
                context.send(viewAction: .close)
            }
        }
    }
}
