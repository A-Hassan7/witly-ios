//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Start fresh, one step on each page, as Delete account. `WitlyStartFreshModel` says which one shows.
struct WitlyStartFreshScreen: View {
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var model: WitlyStartFreshModel
    
    var body: some View {
        ZStack {
            Group {
                switch model.page {
                case .wasThisYou: wasThisYou
                case .takeBack: takeBack
                case .whatChanges: whatChanges
                case .passcode: passcode
                case .check: check
                case .confirm: confirm
                case .running: running
                case .failed: failed
                case .unfinished: unfinished
                case .done: done
                case .startedElsewhere: startedElsewhere
                case .cannotFinish: end(UntranslatedL10n.screenWitlyStartFreshCannotFinishTitle, UntranslatedL10n.screenWitlyStartFreshCannotFinishMessage)
                case .beingDeleted: end(UntranslatedL10n.screenWitlyStartFreshBeingDeletedTitle, UntranslatedL10n.screenWitlyStartFreshBeingDeletedMessage)
                }
            }
            .id(model.page)
            .transition(WitlyStepPageTransition(direction: model.direction, isMirrored: layoutDirection == .rightToLeft))
        }
        .gesture(WitlyBackSwipe(isEnabled: model.canGoBack, isMirrored: layoutDirection == .rightToLeft) { model.goBack() })
        .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper)
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .navigationTitle([.wasThisYou, .takeBack].contains(model.page) ? "" : UntranslatedL10n.screenWitlyStartFreshTitle)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar { toolbar }
        .interactiveDismissDisabled()
        .onChange(of: model.problem) { _, problem in
            guard let problem else { return }
            announce([problem == .noConnection ? UntranslatedL10n.screenWitlyInboxNoSignal : nil, message(of: problem)])
        }
        .onChange(of: model.hasNoSignal) { _, hasNoSignal in
            guard model.page == .running else { return }
            announce(hasNoSignal ? [UntranslatedL10n.screenWitlyStartFreshWaitingTitle, UntranslatedL10n.screenWitlyStartFreshWaitingMessage]
                : [UntranslatedL10n.screenWitlyStartFreshRunningTitle])
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in model.lookForPasscode() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in model.appWasLeft() }
        .alert(item: $model.alertInfo)
    }
    
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.canGoBack {
            ToolbarItem(placement: .navigation) {
                Button { model.goBack() } label: { WitlyPageBackIcon() }
                    .accessibilityLabel(L10n.actionBack)
            }
        } else if model.page == .whatChanges {
            ToolbarItem(placement: .cancellationAction) {
                ToolbarButton(role: .close) { model.close() }
            }
        } else if model.page == .unfinished {
            ToolbarItem(placement: .primaryAction) {
                Button(UntranslatedL10n.screenWitlyAccountLogoutTitle) { model.askLogOut() }
                    .disabled(model.isStarting || model.signIn.isWorking)
            }
        }
    }
    
    // MARK: - The pages
    
    /// It comes up by itself, maybe under a tap that was for something else.
    private var wasThisYou: some View {
        WitlyStepPage(title: UntranslatedL10n.screenWitlyWasThisYouTitle) {
            if let freshStart = model.freshStart {
                Text(freshStart.question)
            }
        } buttons: {
            // The same weight for both: a hurried tap must not land on the one that stands out.
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                WitlyQuietButton(title: UntranslatedL10n.screenWitlyWasThisYouYes, answerHeight: 52) { model.answer(itWasMe: true) }
                    .witlyWaitsUnderFirstTap()
                WitlyQuietButton(title: UntranslatedL10n.screenWitlyWasThisYouNo, answerHeight: 52) { model.answer(itWasMe: false) }
                    .witlyWaitsUnderFirstTap()
            }
        }
        .task { await model.loadAdvice() }
    }
    
    private var takeBack: some View {
        WitlyStepPage(title: UntranslatedL10n.screenWitlyTakeBackTitle) {
            Text(Self.wayToTakeBack(advice: model.advice, isOtherSignedOut: model.isOtherSignedOut))
        } buttons: {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyStartFreshTitle) { model.takeBack() }
            WitlyTextButton(title: L10n.actionNotNow) { model.close() }
        } onEscape: {
            model.close()
        }
        .task { await model.loadAdvice() }
    }
    
    private var whatChanges: some View {
        WitlyStepPage(title: UntranslatedL10n.screenWitlyStartFreshWhatChangesHeader) {
            header(UntranslatedL10n.screenWitlyStartFreshGoesHeader)
            WitlyStepPoint(text: UntranslatedL10n.screenWitlyStartFreshGoesMessages)
            WitlyStepPoint(text: UntranslatedL10n.screenWitlyStartFreshGoesCode)
            WitlyStepPoint(text: model.freshStart?.goes(withOthers: model.signsMoreOut) ?? UntranslatedL10n.screenWitlyStartFreshGoesDevices)
            header(UntranslatedL10n.screenWitlyStartFreshStaysHeader)
            WitlyStepPoint(text: UntranslatedL10n.screenWitlyStartFreshStaysAccount)
            WitlyStepPoint(text: UntranslatedL10n.screenWitlyStartFreshStaysKnown)
            if let apps = Self.staying(model.apps ?? []) {
                WitlyStepPoint(text: apps)
            }
            if model.isWithoutBackup {
                Text(UntranslatedL10n.screenWitlyStartFreshBackupOn)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.top, 10)
            }
        } buttons: {
            WitlyMainButton(title: L10n.actionContinue) { model.goOn() }
            cancel
        } onEscape: {
            model.close()
        }
        .task { await model.loadApps() }
        .task { await model.loadBackup() }
        .task { await model.loadDevices() }
    }
    
    private var passcode: some View {
        WitlyStepPage(title: UntranslatedL10n.screenWitlyStartFreshPasscodeHeader) {
            let message = UIDevice.current.userInterfaceIdiom == .pad ? UntranslatedL10n.screenWitlyStartFreshPasscodeMessageIpad : UntranslatedL10n.screenWitlyStartFreshPasscodeMessage
            Text(model.hasChangedSomething ? message : "\(message) \(UntranslatedL10n.screenWitlyStartFreshNothingChangedYet)")
        } buttons: {
            WitlyMainButton(title: L10n.actionTryAgain) { model.lookForPasscode() }
            WitlyTextButton(title: L10n.actionCancel) {
                if model.canClose {
                    model.close()
                } else {
                    model.goBack()
                }
            }
        } onEscape: {
            model.goBack()
        }
    }
    
    private var check: some View {
        WitlyStepPage(step: UntranslatedL10n.screenWitlyAccountDeletionStepOne, title: UntranslatedL10n.screenWitlyAccountDeletionVerifyHeader) {
            Text(model.hasChangedSomething ? UntranslatedL10n.screenWitlyStartFreshUnfinishedMessage : UntranslatedL10n.screenWitlyStartFreshCheckMessage)
            signInFields
            problem
        } buttons: {
            if model.offersDevices {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyDevicesTitle) { model.openDevices() }
            } else if model.problem != .notYet {
                signInButton(first: UntranslatedL10n.screenWitlyAccountDeletionVerifyButton)
            }
            cancel
        } onEscape: {
            model.goBack()
        }
    }
    
    private var confirm: some View {
        WitlyStepPage(step: UntranslatedL10n.screenWitlyAccountDeletionStepTwo, title: UntranslatedL10n.screenWitlyStartFreshConfirmHeader) {
            Text(UntranslatedL10n.screenWitlyStartFreshConfirmMessage)
            problem
        } buttons: {
            // precheck:ignore steady-buttons: `WitlyStepPage` has `.witlySteadyButtons()` around all of its buttons
            WitlySteadyButton(UntranslatedL10n.screenWitlyStartFreshTitle, role: .destructive) { model.confirm() }
                .buttonStyle(WitlyMainButtonStyle(isDestructive: true))
                .witlyWaitsUnderFirstTap()
                .disabled(model.isStarting)
                .accessibilityIdentifier(WitlyStartFreshA11yIdentifiers.start)
            cancel
                .disabled(model.isStarting)
        } onEscape: {
            model.goBack()
        }
    }
    
    private var running: some View {
        WitlyStepPage(mascot: model.hasNoSignal ? .off : .think,
                      title: model.hasNoSignal ? UntranslatedL10n.screenWitlyStartFreshWaitingTitle : UntranslatedL10n.screenWitlyStartFreshRunningTitle) {
            Text(model.hasNoSignal ? UntranslatedL10n.screenWitlyStartFreshWaitingMessage : UntranslatedL10n.screenWitlyStartFreshRunningMessage)
        } buttons: {
            EmptyView()
        }
    }
    
    private var failed: some View {
        WitlyStepPage(title: UntranslatedL10n.screenWitlyStartFreshFailedTitle) {
            Text(failedMessage)
        } buttons: {
            WitlyMainButton(title: L10n.actionTryAgain) { model.tryAgain() }
                .disabled(model.isStarting)
            cancel
                .disabled(model.isStarting)
        } onEscape: {
            model.close()
        }
    }
    
    private var unfinished: some View {
        WitlyStepPage(title: UntranslatedL10n.screenWitlyStartFreshUnfinishedTitle) {
            Text(UntranslatedL10n.screenWitlyStartFreshUnfinishedMessage)
            signInFields
            problem
        } buttons: {
            signInButton(first: L10n.actionFinish)
        }
    }
    
    private var done: some View {
        WitlyStepPage(mascot: .idea, title: UntranslatedL10n.screenWitlyStartFreshDoneTitle) {
            Text(model.isCodeHidden ? UntranslatedL10n.screenWitlyStartFreshDoneMessageHidden : UntranslatedL10n.screenWitlyStartFreshDoneMessage)
            if let code = model.code, !model.isCodeHidden {
                Text(code.rawValue)
                    .font(WitlyTokens.Fonts.body.monospaced().weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(WitlyTokens.Space.screenEdge)
                    // The picture that iOS takes of an app that is left never has it.
                    .opacity(scenePhase == .active ? 1 : 0)
                    .privacySensitive()
                    .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
                    .padding(.top, 18)
                    .accessibilityIdentifier(WitlyStartFreshA11yIdentifiers.code)
                WitlyTextButton(title: model.isCopied ? L10n.commonCopiedToClipboard : L10n.actionCopy) {
                    model.copyCode()
                    announce([L10n.commonCopiedToClipboard])
                }
            } else {
                WitlyTextButton(title: UntranslatedL10n.screenWitlySecurityShowCode) { model.showCode() }
                    .disabled(model.signIn.isWorking)
                    .padding(.top, 18)
            }
        } buttons: {
            if model.isCodeSeen {
                WitlyMainButton(title: UntranslatedL10n.screenWitlySecurityCodeKept) { model.finish(isCodeKept: true) }
            }
            WitlyTextButton(title: UntranslatedL10n.screenWitlyStartFreshLater) { model.finish(isCodeKept: false) }
        }
    }
    
    private var startedElsewhere: some View {
        WitlyStepPage(title: UntranslatedL10n.screenWitlyStartFreshElsewhereTitle) {
            Text(UntranslatedL10n.screenWitlyStartFreshElsewhereMessage)
        } buttons: {
            WitlyMainButton(title: L10n.actionContinue) { model.goOn() }
        }
    }
    
    /// Nothing but the log-out is left.
    private func end(_ title: String, _ message: String) -> some View {
        WitlyStepPage(title: title) {
            Text(message)
        } buttons: {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyAccountLogoutTitle) { model.logOut() }
        }
    }
    
    // MARK: - Parts
    
    private var cancel: some View {
        WitlyTextButton(title: L10n.actionCancel) { model.close() }
    }
    
    private func header(_ title: String) -> some View {
        Text(title)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.muted)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 16)
            .padding(.bottom, 2)
    }
    
    @ViewBuilder
    private var signInFields: some View {
        if !model.isSignedIn {
            WitlySignInMethods(signIn: model.signIn, secret: $model.secret) { model.select($0) }
        }
    }
    
    /// The first button asks the server. Then the ones of the sign-in take its place.
    @ViewBuilder
    private func signInButton(first title: String) -> some View {
        if model.signIn.methods.isEmpty || model.isSignedIn {
            WitlyMainButton(title: title) { model.begin() }
                .disabled(model.signIn.isWorking || model.isStarting)
        } else {
            WitlySignInButton(signIn: model.signIn, hasSecret: !model.secret.isEmpty) { model.sendCode() } onSignIn: { model.submitSignIn() }
        }
    }
    
    @ViewBuilder
    private var problem: some View {
        if let problem = model.problem {
            WitlyStepProblem(message: message(of: problem), hasNoSignal: problem == .noConnection)
        }
    }
    
    private func message(of problem: WitlyStartFreshModel.Problem) -> String {
        switch problem {
        case .noConnection: model.hasChangedSomething ? UntranslatedL10n.screenWitlyLockedAccountNoAnswer : UntranslatedL10n.screenWitlyAccountDeletionErrorNetwork
        case .notSignedIn: UntranslatedL10n.screenWitlyAccountDeletionErrorReauthFailed
        case .later: UntranslatedL10n.screenWitlyStartFreshNotNow
        case .notYet: Self.notYet(offersDevices: model.offersDevices)
        case .notConfirmed: model.hasChangedSomething ? UntranslatedL10n.screenWitlyStartFreshNotConfirmedFinishing : UntranslatedL10n.screenWitlyStartFreshNotConfirmed
        }
    }
    
    private var failedMessage: String {
        switch model.failure {
        case .nothingChanged: UntranslatedL10n.screenWitlyStartFreshFailedMessage
        case .othersStillSignedIn: UntranslatedL10n.screenWitlyTakeBackUnconfirmed
        case .onlySignedOut: model.freshStart?.shownName.map { UntranslatedL10n.screenWitlyTakeBackNotBegun($0) } ?? UntranslatedL10n.screenWitlyTakeBackNotBegunUnnamed
        }
    }
    
    /// The last sentence goes once the other device is signed out.
    static func wayToTakeBack(advice: String, isOtherSignedOut: Bool) -> String {
        var sentences = [UntranslatedL10n.screenWitlyTakeBackMessage, advice, UntranslatedL10n.screenWitlyTakeBackThen]
        if !isOtherSignedOut {
            sentences.append(UntranslatedL10n.screenWitlyTakeBackSignsOut)
        }
        return sentences.joined(separator: " ")
    }
    
    static func notYet(offersDevices: Bool) -> String {
        offersDevices ? UntranslatedL10n.screenWitlyTakeBackNotYet : UntranslatedL10n.screenWitlyStartFreshNotYet
    }
    
    /// Nil without an app, as nothing of it is there to stay.
    static func staying(_ apps: [WitlyPlatform]) -> String? {
        switch apps.count {
        case 0: nil
        case 1: UntranslatedL10n.screenWitlyStartFreshStaysApp(apps[0].name)
        case 2: UntranslatedL10n.screenWitlyStartFreshStaysApps(UntranslatedL10n.screenWitlyInboxStoppedTwoApps(apps[0].name, apps[1].name))
        default: UntranslatedL10n.screenWitlyStartFreshStaysApps(UntranslatedL10n.screenWitlyInboxStoppedThreeApps(apps[0].name, apps[1].name, apps[2].name))
        }
    }
    
    /// Each on a line of its own, for a pause between them. Said even while VoiceOver moves to another heading.
    private func announce(_ texts: [String?]) {
        var text = AttributedString(texts.compactMap(\.self).joined(separator: "\n"))
        text.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(text).post()
    }
}

extension WitlyFreshStart {
    /// In quotation marks, so that it can't be read as a part of the sentence. It stays short and on one line.
    /// Nil without a name: the sentences for that have no quotation marks.
    var shownName: String? {
        let words = (deviceName ?? "").filter { !"“”„‟\"«»".contains($0) }.split(whereSeparator: \.isWhitespace)
        let name = WitlyDeviceName.trimmed(words.joined(separator: " "))
        return name.isEmpty ? nil : "“\(name)”"
    }
    
    var question: String {
        guard let shownName else { return UntranslatedL10n.screenWitlyWasThisYouMessageUnnamed(shownDate()) }
        return UntranslatedL10n.screenWitlyWasThisYouMessage(shownName, shownDate())
    }
    
    /// Day and time, with the year if it is another one.
    func shownDate(now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).day().month(.wide).hour().minute()
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) {
            style = style.year()
        }
        return date.formatted(style)
    }
    
    /// What goes when the account is taken back from it.
    func goes(withOthers: Bool) -> String {
        guard let shownName else {
            return withOthers ? UntranslatedL10n.screenWitlyTakeBackGoesAllUnnamed : UntranslatedL10n.screenWitlyTakeBackGoesOneUnnamed
        }
        return withOthers ? UntranslatedL10n.screenWitlyTakeBackGoesAll(shownName) : UntranslatedL10n.screenWitlyTakeBackGoesOne(shownName)
    }
}

enum WitlyStartFreshA11yIdentifiers {
    static let start = "witly-start-fresh-start"
    static let code = "witly-start-fresh-code"
    static let itWasntMe = "witly-start-fresh-it-wasnt-me"
}
