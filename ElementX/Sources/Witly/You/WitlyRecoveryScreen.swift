//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What the page of the recovery code says about it, and what its button does. Nil while Matrix doesn't know how recovery is, and
/// while Witly tries for the first time to set it up: there is nothing to say yet, and a key that the user makes would compete with it.
struct WitlyRecoverySummary: Equatable {
    /// Nil while nobody can tell whether the code on this phone works.
    let title: String?
    let message: String
    /// What the button says that opens the page where a code is made or entered.
    var action: String?
    /// The rows that show the code and replace it.
    var hasCode = false
    /// Not a code that doesn't work any more.
    var canShowCode = false
    /// The user hasn't said yet that they have the code somewhere else too, so the page is about that.
    var asksToKeep = false
    
    /// - Parameters:
    ///   - saveState: whether the code that Witly made is certainly saved. If not, nothing here says that it is.
    ///   - savedCopy: Matrix also calls recovery set up where this phone has no code that works.
    ///   - keeping: whether the user has the code somewhere else too.
    ///   - unclearCode: a new one was sent and the answer got lost, so nobody writes down one that may have stopped working.
    init?(state: SecureBackupRecoveryState, saveState: WitlyRecoverySaveCheck.State, savedCopy: WitlySavedRecoveryCode.Copy,
          keeping: WitlyCodeReminder.Status = .kept, unclearCode: WitlyUnclearCode? = nil) {
        guard saveState != .settingUp else { return nil }
        let isNotConfirmed = saveState == .notConfirmed
        // The text under "Code not confirmed" names only what the button of the same state can do.
        switch state {
        case .enabled:
            hasCode = true
            canShowCode = savedCopy != .missing && unclearCode == nil
            if let unclearCode {
                title = UntranslatedL10n.screenWitlyNewCodeUnclearTitle
                message = unclearCode.stillCheckingMessage
            } else if isNotConfirmed {
                title = UntranslatedL10n.screenWitlySettingsCodeNotConfirmed
                message = UntranslatedL10n.screenWitlySecurityNotConfirmedChange
            } else if savedCopy == .works, keeping.isKept == false {
                asksToKeep = true
                title = keeping.pageTitle
                message = keeping.pageMessage
            } else {
                title = switch savedCopy {
                case .works where keeping.isKept == nil: nil
                case .works: UntranslatedL10n.screenWitlySecurityCodeSaved
                case .missing: UntranslatedL10n.screenWitlySecurityCodeNotHere
                case .unknown: nil
                }
                message = savedCopy == .missing ? UntranslatedL10n.screenWitlySecurityCodeNotHereMessage : UntranslatedL10n.screenWitlySecurityMessage
            }
        case .disabled where unclearCode != nil:
            title = UntranslatedL10n.screenWitlyNewCodeUnclearTitle
            message = unclearCode?.stillCheckingMessage ?? ""
            action = L10n.actionTryAgain
        case .disabled:
            title = isNotConfirmed ? UntranslatedL10n.screenWitlySettingsCodeNotConfirmed : UntranslatedL10n.screenWitlySecuritySaveCode
            message = isNotConfirmed ? UntranslatedL10n.screenWitlySecurityNotConfirmedChange : UntranslatedL10n.screenWitlySecurityMessage
            action = isNotConfirmed ? UntranslatedL10n.screenWitlySecurityNewCode : UntranslatedL10n.screenWitlySecurityGetCode
        case .incomplete:
            title = isNotConfirmed ? UntranslatedL10n.screenWitlySettingsCodeNotConfirmed : UntranslatedL10n.screenWitlySettingsNeedsEnterCode
            message = isNotConfirmed ? UntranslatedL10n.screenWitlySecurityNotConfirmedEnter : UntranslatedL10n.screenWitlySettingsNeedsEnterCodeNote
            action = UntranslatedL10n.screenWitlySecurityHaveCode
        case .unknown where unclearCode != nil:
            // After a start without a connection. A code can't be made then, so there is no button.
            title = UntranslatedL10n.screenWitlyNewCodeUnclearTitle
            message = unclearCode?.stillCheckingMessage ?? ""
        case .unknown, .settingUp:
            return nil
        }
    }
}

@MainActor
extension WitlyUnclearCode {
    /// Under "We’re still checking your new code".
    var stillCheckingMessage: String {
        switch self {
        case .replacesOld: UntranslatedL10n.screenWitlyNewCodeUnclearMessage
        case .first: UntranslatedL10n.screenWitlyNewCodeUnclearFirstMessage
        }
    }
}

extension WitlyCodeReminder.Status {
    /// On the page Recovery code, until the user has kept the code. The same on today's.
    var pageTitle: String {
        endsOldCode ? UntranslatedL10n.screenWitlySecurityUnseenCode : UntranslatedL10n.screenWitlySecurityKeepCode
    }
    
    var pageMessage: String {
        endsOldCode ? UntranslatedL10n.screenWitlySecurityUnseenCodeMessage : UntranslatedL10n.screenWitlySecurityKeepCodeMessage
    }
}

/// Recovery code. What it offers in each state is what `SecureBackupScreen` offers, through the same view model.
struct WitlyRecoveryScreen: View {
    @Bindable var context: SecureBackupScreenViewModel.Context
    let clientProxy: ClientProxyProtocol
    var recoveryStorage: WitlyRecoveryStoragePendingIndicating = WitlyRecoveryStoragePendingIndicatorStore()
    var checkSavedCopy: (ClientProxyProtocol) async -> WitlySavedRecoveryCode.Copy = { await WitlySavedRecoveryCode.copy(for: $0) }
    /// Nil for the one of `clientProxy`.
    var codeReminder: WitlyCodeReminder?
    /// From "Show my code" in the question before a log-out.
    var showing: WitlyCodeShowing?
    
    @State private var saveState = WitlyRecoverySaveCheck.State.settled
    @State private var savedCopy = WitlySavedRecoveryCode.Copy.unknown
    @State private var keeping = WitlyCodeReminder.Status()
    /// The last ones. While a code shows, one that says nothing waits here, as the code would move or go with it.
    @State private var latestCopy = WitlySavedRecoveryCode.Copy.unknown
    @State private var latestKeeping = WitlyCodeReminder.Status()
    /// The server has said that the code which was on screen doesn't work any more. That shows also before it has said anything about the backup.
    @State private var isShownCodeOutdated = false
    /// How often `SecureBackupController` has said how recovery is, which it also does once a new code is saved. Each time the
    /// code may be another one.
    @State private var recoveryNews = 0
    
    private var state: SecureBackupRecoveryState {
        context.viewState.recoveryState
    }
    
    var body: some View {
        WitlyPage(title: WitlySetting.recovery.title) {
            if let lostBackup, !isStillChecking {
                hero(lostBackup, title: lostBackup.title, message: lostBackup.message)
            } else if let lostBackup, let unclearCode = context.viewState.witlyUnclearCode, state == .incomplete || lostBackup == .unused {
                hero(lostBackup, title: UntranslatedL10n.screenWitlyNewCodeUnclearTitle, message: unclearCode.stillCheckingMessage)
            } else if context.viewState.witlyCanNotCheckBackup, !keepsRecovery {
                unchecked()
            } else if context.viewState.witlyIsProvingBackup, !keepsRecovery {
                looking
            } else if [.incomplete, .unknown].contains(state) || context.viewState.keyBackupState != .unknown || isStillChecking {
                recovery // There is no code without a backup.
            } else if context.viewState.witlyOffersBothCodes {
                // Nobody can tell why no backup runs, so nothing says that the code is saved.
                if context.viewState.witlyIsLookingForBackup {
                    looking
                }
                WitlyBoardGroup {
                    newCode
                    enterCode
                }
            }
            if context.viewState.witlyShowsBackupSwitch {
                backup
            } else if context.viewState.witlyKeepsShownCode {
                backup.witlyKeepsPlace() // If the page got shorter, a code at its end would move.
            }
        }
        .onAppear { checkSaveState() }
        .task {
            for await state in clientProxy.secureBackupController.recoveryState.values {
                checkSaveState()
                if state != .settingUp {
                    recoveryNews += 1
                }
            }
        }
        .task(id: recoveryNews) {
            let isShown = context.witlyIsCodeShown
            let copy = await checkSavedCopy(clientProxy)
            guard !Task.isCancelled else { return }
            latestCopy = copy
            isShownCodeOutdated = (isShown || isShownCodeOutdated) && copy == .missing
            if !context.witlyIsCodeShown || copy == .missing {
                savedCopy = copy
            }
        }
        .onReceive(reminder.statuses) {
            latestKeeping = $0
            if !context.witlyIsCodeShown {
                keeping = $0
            }
        }
        .onChange(of: context.witlyIsCodeShown) { _, isShown in
            guard !isShown else { return }
            (savedCopy, keeping) = (latestCopy, latestKeeping)
        }
        .onChange(of: context.viewState.witlyCanNotCheckBackup, initial: true) { _, canNotCheck in
            showing?.pageCanNotCheck(canNotCheck)
        }
        .alert(item: $context.alertInfo)
    }
    
    private var reminder: WitlyCodeReminder? {
        codeReminder ?? clientProxy.witlyCodeReminder
    }
    
    private var lostBackup: WitlyLostBackup? {
        context.viewState.witlyLostBackup
    }
    
    private var isStillChecking: Bool {
        context.viewState.witlyIsStillChecking
    }
    
    private var keepsRecovery: Bool {
        context.viewState.witlyKeepsShownCode || (isShownCodeOutdated && context.viewState.witlyIsBackupUnproven)
    }
    
    // MARK: - The code
    
    @ViewBuilder
    private var recovery: some View {
        if let summary = WitlyRecoverySummary(state: state, saveState: saveState, savedCopy: savedCopy, keeping: keeping,
                                              unclearCode: context.viewState.witlyUnclearCode) {
            hero(summary)
            if summary.hasCode {
                WitlyBoardGroup {
                    if summary.canShowCode, !summary.asksToKeep {
                        WitlyRecoveryCodeRevealRow(client: clientProxy, look: .row, reminder: reminder, isShown: $context.witlyIsCodeShown,
                                                   isWaiting: context.viewState.witlyIsBackupUnproven)
                    }
                    newCode
                }
            }
        } else {
            looking
        }
    }
    
    private func unchecked(hasSeal: Bool = true) -> some View {
        WitlyPageHero(title: UntranslatedL10n.screenWitlySecurityBackupUncheckedTitle, message: UntranslatedL10n.screenWitlySecurityBackupUncheckedMessage) {
            if hasSeal {
                WitlyRecoverySeal()
            }
        } action: {
            WitlyMainButton(title: L10n.actionTryAgain, isBusy: context.viewState.witlyIsTryingAgain) { context.send(viewAction: .witlyCheckBackup) }
                .disabled(context.viewState.witlyIsTryingAgain)
                .accessibilityIdentifier("witlyCheckBackup")
        }
    }
    
    private var looking: some View {
        ProgressView()
            .frame(maxWidth: .infinity, minHeight: 120)
            .accessibilityLabel(L10n.commonLoading)
    }
    
    private var newCode: some View {
        WitlyBoardRow(icon: .compound(\.restart), title: UntranslatedL10n.screenWitlySecurityNewCode, leads: false) {
            context.send(viewAction: .recoveryKey)
        }
        .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
    }
    
    private var enterCode: some View {
        let button = WitlyLostBackup.Button.enterCode
        return WitlyBoardRow(icon: .compound(button.icon), title: button.title, leads: false) {
            context.send(viewAction: button.viewAction)
        }
        .accessibilityIdentifier(button.accessibilityIdentifier)
    }
    
    private func hero(_ summary: WitlyRecoverySummary) -> some View {
        // The code stands apart from what is said above it, as it stays when that changes.
        VStack(spacing: 0) {
            claims(summary)
            Group {
                if let action = summary.action {
                    WitlyMainButton(title: action) { context.send(viewAction: .recoveryKey) }
                        .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.recoveryKey)
                } else if summary.asksToKeep {
                    WitlyRecoveryCodeRevealRow(client: clientProxy, look: .page, reminder: reminder, showing: showing, isShown: $context.witlyIsCodeShown,
                                               isWaiting: context.viewState.witlyIsBackupUnproven)
                }
            }
            .padding(.top, 2)
            .padding([.horizontal, .bottom], 14)
        }
    }
    
    /// While a code shows there is room for each of the three, so that it doesn't move.
    private func claims(_ summary: WitlyRecoverySummary) -> some View {
        let isAsking = context.viewState.witlyKeepsShownCode
        let canNotCheck = context.viewState.witlyCanNotCheckBackup
        let isCopyUnclear = context.witlyIsCodeShown && latestCopy == .unknown && !summary.asksToKeep
        return ZStack {
            WitlyPageHero(title: summary.title ?? UntranslatedL10n.screenWitlySecurityCodeSaved, message: summary.message,
                          hidesTitle: summary.title == nil || isCopyUnclear) {
                WitlyRecoverySeal()
            } action: {
                EmptyView()
            }
            .witlyKeepsPlace(when: isAsking)
            if context.witlyIsCodeShown {
                unchecked(hasSeal: false)
                    .witlyKeepsPlace(when: !(isAsking && canNotCheck))
                if isAsking, !canNotCheck {
                    looking
                }
            }
        }
    }
    
    private func hero(_ lostBackup: WitlyLostBackup, title: String, message: String) -> some View {
        WitlyPageHero(title: title, message: message, note: context.viewState.witlyFindCodeNote) {
            WitlyRecoverySeal()
        } action: {
            VStack(spacing: WitlyTokens.Space.insideRowVertical) {
                ForEach(lostBackup.buttons, id: \.self) { button in
                    if button == lostBackup.buttons.first {
                        WitlyMainButton(title: button.title) { context.send(viewAction: button.viewAction) }
                            .accessibilityIdentifier(button.accessibilityIdentifier)
                    } else {
                        WitlyTextButton(title: button.title) { context.send(viewAction: button.viewAction) }
                            .accessibilityIdentifier(button.accessibilityIdentifier)
                    }
                }
            }
        }
    }
    
    private func checkSaveState() {
        saveState = WitlyRecoverySaveCheck(clientProxy: clientProxy, storage: recoveryStorage).state
    }
    
    // MARK: - The backup
    
    private var backup: some View {
        WitlyBoardGroup(title: UntranslatedL10n.screenWitlySecurityBackup, foot: UntranslatedL10n.screenWitlySecurityBackupFoot) {
            WitlyToggleRow(icon: .system(.checkmarkShield), title: UntranslatedL10n.screenWitlySecurityBackupToggle, isOn: $context.keyStorageEnabled)
                .onChange(of: context.keyStorageEnabled) { _, newValue in
                    context.send(viewAction: .keyStorageToggled(newValue))
                }
                .accessibilityIdentifier(A11yIdentifiers.secureBackupScreen.keyStorage)
        }
    }
}

/// The buttons of a lost backup on today's page of Element.
struct WitlyLostBackupButtons: View {
    let lostBackup: WitlyLostBackup
    let onTap: (WitlyLostBackup.Button) -> Void
    
    var body: some View {
        Section {
            ForEach(lostBackup.buttons, id: \.self) { button in
                ListRow(label: .action(title: button.title, icon: button.icon), kind: .button { onTap(button) })
                    .accessibilityIdentifier(button.accessibilityIdentifier)
            }
        }
    }
}

/// What there is to say about the code on today's page.
struct WitlyRecoveryNote: View {
    let title: String
    let message: String
    /// Smaller, under the message.
    var note: String?
    
    var body: some View {
        Section {
            ListRow(kind: .custom {
                WitlyRecoveryNoteText(title: title, message: message, note: note)
                    .padding(.horizontal, ListRowPadding.horizontal)
                    .padding(.vertical, ListRowPadding.vertical)
            })
        }
    }
}

struct WitlyRecoveryNoteText: View {
    let title: String
    let message: String
    var note: String?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.compound.bodyLGSemibold)
                .foregroundStyle(.compound.textPrimary)
            Text(message)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
            if let note {
                Text(note)
                    .font(.compound.bodyXS)
                    .foregroundStyle(.compound.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WitlyRecoverySeal: View {
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        CompoundIcon(\.key, size: .custom(48), relativeTo: WitlyTokens.Fonts.message)
            .foregroundStyle(accent.text)
            .padding(20)
            .background(accent.tint, in: .circle)
            .accessibilityHidden(true)
    }
}

/// The code itself, under the row that shows it. `WitlyRecoveryCodeRevealRow` says when, and hides it.
struct WitlyShownRecoveryCode: View {
    let code: WitlyRecoveryCode
    var isCopied = false
    /// The server hasn't answered yet.
    var isWaiting = false
    let onCopy: () -> Void
    /// Until the user has said so.
    var onKept: (() -> Void)?
    let onHide: () -> Void
    
    var body: some View {
        VStack(spacing: WitlyTokens.Space.insideRowVertical) {
            Text(UntranslatedL10n.screenWitlySecurityCodeMessage)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
            Text(code.rawValue)
                .font(WitlyTokens.Fonts.body.monospaced().weight(.semibold))
                .foregroundStyle(WitlyTokens.ink)
                .frame(maxWidth: .infinity)
                .padding(WitlyTokens.Space.screenEdge)
                .background(WitlyTokens.paper, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
            WitlyTextButton(title: isCopied ? L10n.commonCopiedToClipboard : L10n.actionCopy, action: onCopy)
                .accessibilityIdentifier("witlyCopyRecoveryCode")
            if let onKept {
                WitlyMainButton(title: UntranslatedL10n.screenWitlySecurityCodeKept, action: onKept)
                    .disabled(isWaiting)
                    .accessibilityIdentifier("witlyKeptRecoveryCode")
                WitlyTextButton(title: UntranslatedL10n.screenWitlySecurityHideCode, action: onHide)
            } else {
                WitlyMainButton(title: UntranslatedL10n.screenWitlySecurityHideCode, action: onHide)
            }
            Text(UntranslatedL10n.screenWitlySecurityHideCodeFoot)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
        .padding(.bottom, WitlyTokens.Space.insideRowHorizontal)
        .privacySensitive()
    }
}
