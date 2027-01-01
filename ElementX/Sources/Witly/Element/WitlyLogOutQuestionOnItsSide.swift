//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The questions before a log-out on an iPhone on its side, and what the page says after them. In Element's page the buttons stay in place
/// over what scrolls, and there they cover the whole question. Here nothing does: the icon is left out, the buttons are side by side, and
/// all of it scrolls where large text needs more than the screen has.
struct WitlyLogOutQuestionOnItsSide: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let context: SecureBackupLogoutConfirmationScreenViewModel.Context
    /// That of all of it, for the sheet of "Remove this device from your account?". With a close button it is a page.
    @Binding var height: CGFloat
    
    private var mode: SecureBackupLogoutConfirmationScreenViewMode {
        context.viewState.mode
    }
    
    var body: some View {
        if mode.showsCloseButton {
            // Lower than on the upright page: scrolled to its end with the largest text on an iPhone SE, "Log out" is right below the X.
            page.witlyFadesWhereCut(height: 24, alsoAtTop: true)
        } else {
            page
                .witlyFadesWhereCut(height: 40)
                .witlyScrollsBelowGrabber(on: .compound.bgCanvasDefault)
        }
    }
    
    private var page: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 8) {
                    Text(context.viewState.title)
                        .font(.compound.headingMDBold)
                        .foregroundStyle(.compound.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(context.viewState.subtitle)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                if mode.isInitial {
                    AccountInfoCardView(userProfile: context.viewState.userProfile, mediaProvider: context.mediaProvider)
                }
                progress
                buttons
                    .modifier(WitlyLogOutQuestionRest(context: context))
                    .disabled(context.viewState.witlyIsCheckingBackup)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + WitlyGrabberStrip.height }
        }
    }
    
    @ViewBuilder
    private var progress: some View {
        if case .waitingToStart(let hasStalled) = mode {
            ProgressView()
                .accessibilityLabel(L10n.commonLoading)
            if hasStalled {
                Text(L10n.commonPleaseCheckInternetConnection)
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textPrimary)
            }
        } else if case .backupOngoing(let progress) = mode {
            ProgressView(value: progress)
                .accessibilityLabel(L10n.commonLoading)
        }
    }
    
    @ViewBuilder
    private var buttons: some View {
        switch mode {
        case _ where context.viewState.witlySaysNewCode != nil:
            WitlyNewCodeButtons(context: context, isInRow: !dynamicTypeSize.isAccessibilitySize)
        case .confirmationOnly:
            arranged(remove, cancel)
        case .saveRecoveryKey:
            arranged(logOut, checkCode, newCode)
        case .noRecovery where context.viewState.witlyLosesAccount:
            WitlyNoBackupButtons(context: context, isInRow: !dynamicTypeSize.isAccessibilitySize)
        case .noRecovery:
            arranged(getCode, logOutAnyway)
        case .waitingToStart, .backupOngoing:
            if !context.viewState.witlyWaitsForNewBackup {
                logOut.accessibilityValue(L10n.commonLoading)
            }
        case .offline, .witlySlowBackup:
            WitlyLogOutOfflineButtons(context: context, isInRow: !dynamicTypeSize.isAccessibilitySize)
        case .witlyNoBackup:
            WitlyNoBackupButtons(context: context, isInRow: !dynamicTypeSize.isAccessibilitySize)
        }
    }
    
    /// Below each other in the order of the upright page. In a row the main one is the last.
    @ViewBuilder
    private func arranged(_ main: some View, _ second: some View, _ third: some View = EmptyView()) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 16) {
                main
                second
                third
            }
        } else {
            HStack(spacing: 12) {
                third
                second
                main
            }
        }
    }
    
    private var remove: some View {
        WitlySteadyButton(L10n.actionRemove, role: .destructive) { context.send(viewAction: .logout) }
            .buttonStyle(.compound(.primary))
            .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
    }
    
    private var cancel: some View {
        WitlySteadyButton(L10n.actionCancel) { context.send(viewAction: .cancel) }
            .buttonStyle(.compound(.tertiary))
    }
    
    private var logOut: some View {
        WitlyLogOutButton(isBusy: context.viewState.witlyIsCheckingBackup) { context.send(viewAction: .logout) }
    }
    
    @ViewBuilder
    private var checkCode: some View {
        if context.viewState.witlyOffersCodeCheck {
            WitlySteadyButton(L10n.screenSignoutSaveRecoveryKeyActionCheck) { context.send(viewAction: .checkRecoveryKey) }
                .buttonStyle(.compound(.secondary))
        }
    }
    
    @ViewBuilder
    private var newCode: some View {
        if context.viewState.witlyOffersNewCode {
            WitlySteadyButton(L10n.screenSignoutSaveRecoveryKeyActionGenerate) { context.send(viewAction: .generateRecoveryKey) }
                .buttonStyle(.compound(.tertiary))
        }
    }
    
    private var getCode: some View {
        WitlySteadyButton { context.send(viewAction: .generateRecoveryKey) } label: {
            Label(L10n.bannerSetUpRecoverySubmit, icon: \.key)
        }
        .buttonStyle(.compound(.primary))
    }
    
    private var logOutAnyway: some View {
        WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutAnyway, role: .destructive) { context.send(viewAction: .logout) }
            .buttonStyle(.compound(.tertiary))
            .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
    }
}

/// "Log out" on the page of the only device. While it is busy it looks as `WitlyMainButton` does then, and is as high as before.
struct WitlyLogOutButton: View {
    var isBusy = false
    let action: () -> Void
    
    private let title = UntranslatedL10n.screenWitlyAccountLogoutTitle
    
    var body: some View {
        WitlySteadyButton(title, role: .destructive, action: action)
            .buttonStyle(.compound(.primary))
            .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
            .disabled(isBusy)
            .overlay {
                // Over the button, not a colour of it: the press that made it busy still fades in there, and mixed with the grey that was blue.
                if isBusy {
                    WitlyMainButtonWords(title: title, isBusy: true)
                        .font(.compound.bodyLGSemibold)
                        .minimumScaleFactor(0.5)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(WitlyTokens.onInactive)
                        .tint(WitlyTokens.onInactive)
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            // Or a thin line of the button shows around it.
                            Capsule().fill(WitlyTokens.inactive).padding(-0.5)
                        }
                        .transition(.identity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// Tells VoiceOver that the page is busy, once it begins to wait for the backup.
struct WitlyLogOutSaysBusy: ViewModifier {
    let context: SecureBackupLogoutConfirmationScreenViewModel.Context
    
    private var isBusy: Bool {
        context.viewState.witlyIsCheckingBackup || context.viewState.mode.witlyIsWaiting
    }
    
    func body(content: Content) -> some View {
        content.onChange(of: isBusy) { _, isBusy in
            guard isBusy else { return }
            AccessibilityNotification.Announcement(L10n.commonLoading).post()
        }
    }
}

/// A question, or the progress of the backup, can take the place of another page by itself, as when the connection is back. Then the buttons take
/// no tap for a moment, as that was meant for what stood there. The same goes for a page that opens with "Log out anyway": it can take seconds
/// to come, and somebody who taps again meanwhile would log out at once.
struct WitlyLogOutQuestionRest: ViewModifier {
    @Environment(\.witlyFinger) private var finger
    @Environment(\.witlyTapRestTime) private var restTime
    @Environment(\.scenePhase) private var scenePhase
    
    let context: SecureBackupLogoutConfirmationScreenViewModel.Context
    
    @State private var rest: WitlyTapRest
    
    init(context: SecureBackupLogoutConfirmationScreenViewModel.Context) {
        self.context = context
        let rest = WitlyTapRest()
        // The buttons can take a tap before `onAppear`.
        if Self.logsOutAtOnce(context) {
            rest.began()
        }
        self.rest = rest
    }
    
    private var returns: Int {
        context.viewState.witlyQuestionReturns
    }
    
    private var logsOutAtOnce: Bool {
        Self.logsOutAtOnce(context)
    }
    
    private var rests: Bool {
        (returns > 0 || logsOutAtOnce) && (context.viewState.mode.isInitial || context.viewState.mode.witlyIsWaiting)
    }
    
    /// Which return is on the screen, with nothing over it.
    private var seenReturn: Int? {
        rests && scenePhase == .active && context.viewState.bindings.alertInfo == nil ? returns : nil
    }
    
    func body(content: Content) -> some View {
        Group {
            if returns > 0 || logsOutAtOnce, finger == nil {
                // As in `WitlyLogOutOfflineButtons`.
                content.witlySteadyButtons()
            } else {
                content
            }
        }
        .environment(\.witlyTapRest, rests ? rest : nil)
        .onAppear {
            if logsOutAtOnce {
                rest.began()
            }
        }
        .onChange(of: returns) { rest.began() }
        .task(id: seenReturn) {
            guard seenReturn != nil else { return }
            // Until they are drawn.
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            // Shorter where "Log out" looks at the backup first. Without a code, or without a backup, the page has "Log out anyway".
            rest.shown(for: logsOutAtOnce ? restTime : restTime * 0.7)
        }
    }
    
    /// Nothing else asks there.
    private static func logsOutAtOnce(_ context: SecureBackupLogoutConfirmationScreenViewModel.Context) -> Bool {
        [.noRecovery, .witlyNoBackup].contains(context.viewState.mode) || context.viewState.witlySaysNewCode != nil
    }
}

/// The buttons of the page that says that no backup runs on this phone, or that a log-out costs the whole account.
struct WitlyNoBackupButtons: View {
    let context: SecureBackupLogoutConfirmationScreenViewModel.Context
    /// As on an iPhone on its side, with the main one last.
    var isInRow = false
    
    var body: some View {
        if isInRow {
            HStack(spacing: 12) {
                logOutAnyway
                newCode
                stay
            }
        } else {
            VStack(spacing: 16) {
                stay
                newCode
                logOutAnyway
            }
        }
    }
    
    private var stay: some View {
        WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutOfflineStay) { context.send(viewAction: .cancel) }
            .buttonStyle(.compound(.primary))
    }
    
    @ViewBuilder
    private var newCode: some View {
        if context.viewState.witlyOffersNewCode {
            // A new one only where there can be one already.
            WitlySteadyButton(context.viewState.witlyLosesAccount ? L10n.bannerSetUpRecoverySubmit : L10n.screenSignoutSaveRecoveryKeyActionGenerate) {
                context.send(viewAction: .generateRecoveryKey)
            }
            .buttonStyle(.compound(.secondary))
        }
    }
    
    private var logOutAnyway: some View {
        WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutAnyway, role: .destructive) { context.send(viewAction: .logout) }
            .buttonStyle(.compound(.tertiary))
            .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
    }
}

/// The buttons of the page that says that the user hasn't seen the new recovery code. The code itself only where it surely counts.
struct WitlyNewCodeButtons: View {
    let context: SecureBackupLogoutConfirmationScreenViewModel.Context
    /// As on an iPhone on its side, with the main one last.
    var isInRow = false
    
    var body: some View {
        if isInRow {
            HStack(spacing: 12) {
                cancel
                logOutAnyway
                showCode
            }
        } else {
            VStack(spacing: 16) {
                showCode
                logOutAnyway
                cancel
            }
        }
    }
    
    @ViewBuilder
    private var showCode: some View {
        if context.viewState.witlySaysNewCode?.isUnseen == true {
            WitlySteadyButton(UntranslatedL10n.screenWitlySecurityShowCode) { context.send(viewAction: .witlyShowCode) }
                .buttonStyle(.compound(.primary))
        }
    }
    
    private var logOutAnyway: some View {
        WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutAnyway, role: .destructive) { context.send(viewAction: .logout) }
            .buttonStyle(.compound(.secondary))
            .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
    }
    
    private var cancel: some View {
        WitlySteadyButton(L10n.actionCancel) { context.send(viewAction: .cancel) }
            .buttonStyle(.compound(.tertiary))
    }
}

/// The buttons of the page while Witly can't connect, or while nothing of the backup gets through. "Log out anyway" comes up where "Log out" was, so it takes no tap for a second.
struct WitlyLogOutOfflineButtons: View {
    @Environment(\.witlyFinger) private var finger
    @Environment(\.witlyTapRestTime) private var restTime
    @Environment(\.scenePhase) private var scenePhase
    
    let context: SecureBackupLogoutConfirmationScreenViewModel.Context
    /// As on an iPhone on its side, with the main one last.
    var isInRow = false
    
    @State private var rest = WitlyTapRest()
    
    /// The second counts from when nothing lies over them.
    private var isSeen: Bool {
        scenePhase == .active && context.viewState.bindings.alertInfo == nil
    }
    
    var body: some View {
        Group {
            if finger == nil {
                // Where they stay in place nothing else watches the finger, and the rest needs that.
                buttons.witlySteadyButtons()
            } else {
                buttons
            }
        }
        .onAppear { rest.began() }
        .task(id: isSeen) {
            guard isSeen else { return }
            // Until they are drawn.
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            rest.shown(for: restTime)
        }
    }
    
    @ViewBuilder
    private var buttons: some View {
        if isInRow {
            HStack(spacing: 12) {
                logOutAnyway
                stay
            }
        } else {
            VStack(spacing: 16) {
                stay
                logOutAnyway
            }
        }
    }
    
    private var stay: some View {
        WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutOfflineStay) { context.send(viewAction: .cancel) }
            .buttonStyle(.compound(.primary))
    }
    
    private var logOutAnyway: some View {
        WitlySteadyButton(UntranslatedL10n.screenWitlyLogoutAnyway, role: .destructive) { context.send(viewAction: .logout) }
            .buttonStyle(.compound(.tertiary))
            .accessibilityIdentifier(A11yIdentifiers.secureBackupLogoutConfirmationScreen.logout)
            .environment(\.witlyTapRest, rest)
    }
}
