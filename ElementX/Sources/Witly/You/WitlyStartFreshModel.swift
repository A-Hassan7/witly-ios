//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The pages of "Start fresh": which one shows, the new sign-in, and what each answer of `WitlyStartFresh` leads to. Nothing is changed before
/// the last tap, and from there on nothing leads away until it is done, certainly unchanged, or has to be finished with a new sign-in.
@Observable
final class WitlyStartFreshModel {
    nonisolated enum Page: Int {
        case whatChanges, passcode, check, confirm, running, failed, unfinished, done
        /// Instead of a start: another device has done it.
        case startedElsewhere
        /// An interrupted one that only goes on with a new sign-in to the app, or not at all.
        case cannotFinish, beingDeleted
        /// Another device has started fresh: whether that was the user, and what to do if not.
        case wasThisYou, takeBack
    }
    
    /// What the page says about a start that failed.
    nonisolated enum Failure {
        case nothingChanged
        /// The others may still be signed in, and nothing has begun.
        case othersStillSignedIn
        /// They are signed out, but nothing has begun.
        case onlySignedOut
    }
    
    /// Why something didn't work, on the page where it is tried again.
    nonisolated enum Problem {
        case noConnection
        case notSignedIn
        /// Face ID or the passcode wasn't right, or the phone couldn't look.
        case notConfirmed
        /// The server can't finish it right now.
        case later
        /// The server can't do it for this account before an update, and nothing has changed. Trying again doesn't help.
        case notYet
    }
    
    nonisolated enum End: Equatable {
        /// Cancelled, or nothing is left to do here.
        case closed
        case done(isCodeKept: Bool)
        case loggedOut
        /// The old messages can be opened after all, and nothing was changed.
        case wayBack
        /// Another device started fresh, and nothing was changed here.
        case startedElsewhere
        /// Another device changed the account, so what can confirm this phone has to be looked for again. Nothing was changed here.
        case changed
        case itWasMe
        /// It wasn't the user, and the account isn't taken back yet.
        case putOff
        /// It wasn't the user, but they have started fresh since, or the account can't be taken back yet. What is left is to look at the devices.
        case devices
    }
    
    struct Actions {
        /// The connected apps, in their usual order. Nil when nobody can tell.
        var loadApps: () async -> [WitlyPlatform]?
        /// Whether the account has another device than this one and the given one. Nil when nobody can tell.
        var hasMoreDevices: (_ deviceID: String) async -> Bool? = { _ in nil }
        /// Whether the phone and the homeserver can be reached.
        var isReachable: () -> Bool = { true }
        /// Before the code shows once more.
        var isOwner: () async -> Bool
        /// Shows the question before a log-out.
        var askLogOut: (_ show: @escaping (AlertInfo<String>) -> Void, _ logOut: @escaping () -> Void) async -> Void
        var copyCode: (WitlyRecoveryCode) -> Void = { WitlyRecoveryCodeClipboard.copy($0) }
        var isAppleEnabled = WitlyConfig.isAppleSignInEnabled
        var isMicrosoftEnabled = WitlyConfig.isMicrosoftSignInEnabled
        var now: () -> Date = Date.init
        var sleep: (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    }
    
    /// Without an answer for this long the page says so.
    static let silenceLimit: TimeInterval = 15
    /// How often it asks for the new code by itself while there is a connection. Together some minutes.
    static let codeTries = 10
    
    private(set) var page: Page
    /// Whether the last change of pages led back.
    let direction = WitlyStepPageTransition.Direction()
    private(set) var signIn = WitlySignInChoice()
    private(set) var problem: Problem?
    private(set) var apps: [WitlyPlatform]?
    /// Starting fresh also turns the backup on then. False while nobody knows.
    private(set) var isWithoutBackup = false
    private(set) var hasNoSignal = false
    private(set) var failure = Failure.nothingChanged
    /// The fresh start of another device that the pages are about.
    private(set) var freshStart: WitlyFreshStart?
    /// The others of the account are signed out with it. True while nobody knows.
    private(set) var signsMoreOut = true
    /// What to do before taking the account back. It depends on how the user signs in.
    private(set) var advice = UntranslatedL10n.screenWitlyTakeBackFirstAll
    /// Nil before the end, and after it.
    private(set) var code: WitlyRecoveryCode?
    /// Somebody else can have the phone after the app was left.
    private(set) var isCodeHidden = false
    /// Only then somebody can have saved it.
    private(set) var isCodeSeen = false
    private(set) var isCopied = false
    /// From the last tap until an answer. Nothing may close the pages.
    private(set) var isStarting = false
    /// The page said "Nothing has changed" since the last sign-in.
    private var hasFailed = false
    /// "Try again" leads back to the page that offers the code or the other device then.
    private var isAccountChanged = false
    var secret = ""
    var alertInfo: AlertInfo<String>?
    
    /// Shows the page for signing in to Witly again, and says whether somebody did. The chats stay as they are.
    @ObservationIgnored var signInAgain: () async -> Bool = { false }
    /// Whether Your devices can show after these pages.
    @ObservationIgnored var canOpenDevices: () -> Bool = { false }
    
    private let startFresh: WitlyStartingFresh
    private let accountService: WitlyAccountServiceProtocol
    private let signInService: WitlyAccountDeletionServiceProtocol
    private let actions: Actions
    private let onEnd: (End) -> Void
    @ObservationIgnored private var wasThisYou: WitlyWasThisYou?
    /// "Take your account back" was opened from the question.
    private var cameFromQuestion = false
    @ObservationIgnored private var challenge: WitlyDeletionChallenge?
    private var credential: WitlyFreshCredential?
    /// Looks at the account as the pages open.
    @ObservationIgnored private let opening: Task<Bool, Never>
    /// What a page does before the start. Leaving the page stops it.
    @ObservationIgnored private(set) var task: Task<Void, Never>?
    /// The start itself. Nothing stops it.
    @ObservationIgnored private(set) var run: Task<Void, Never>?
    @ObservationIgnored private var isWaiting = false
    @ObservationIgnored private var silentSince: Date?
    @ObservationIgnored private var hasEnded = false
    
    /// Begins with what changes, or with the page that finishes an interrupted one.
    init(startFresh: WitlyStartingFresh, accountService: WitlyAccountServiceProtocol, signInService: WitlyAccountDeletionServiceProtocol,
         actions: Actions, onEnd: @escaping (End) -> Void) {
        self.startFresh = startFresh
        self.accountService = accountService
        self.signInService = signInService
        self.actions = actions
        self.onEnd = onEnd
        startFresh.pagesOpened()
        opening = Task { await startFresh.rememberAccount() }
        page = startFresh.state == nil ? .whatChanges : .unfinished
    }
    
    var isFinishing: Bool {
        startFresh.state != nil
    }
    
    /// Something has changed already, so no sentence may say that nothing has.
    var hasChangedSomething: Bool {
        isFinishing || startFresh.hasSignedOthersOut
    }
    
    /// An earlier try got that far. A new one does it again, as somebody can have signed in since.
    var isOtherSignedOut: Bool {
        guard let freshStart else { return false }
        return wasThisYou?.isSignedOut(freshStart) == true
    }
    
    var canClose: Bool {
        !isStarting && !isFinishing && [.takeBack, .whatChanges, .passcode, .check, .confirm, .failed].contains(page)
    }
    
    var canGoBack: Bool {
        !isStarting && ([.passcode, .check, .confirm].contains(page) || page == .takeBack && cameFromQuestion)
    }
    
    /// Then the sign-in itself doesn't show any more.
    var isSignedIn: Bool {
        credential != nil
    }
    
    /// What is left to do for somebody whose account can't be taken back yet.
    var offersDevices: Bool {
        problem == .notYet && freshStart != nil && canOpenDevices()
    }
    
    // MARK: - From page to page
    
    /// The pages are about the fresh start of another device. They begin with the question, or with "Take your account back", unless an
    /// interrupted start has to be finished first.
    func ask(about freshStart: WitlyFreshStart, isTakingBack: Bool = false, with wasThisYou: WitlyWasThisYou) {
        (self.freshStart, self.wasThisYou) = (freshStart, wasThisYou)
        guard !isFinishing else { return }
        page = isTakingBack ? .takeBack : .wasThisYou
    }
    
    func loadApps() async {
        guard apps == nil else { return }
        apps = await actions.loadApps()
    }
    
    func loadBackup() async {
        isWithoutBackup = await startFresh.isWithoutBackup()
    }
    
    func loadAdvice() async {
        guard let identity = try? await accountService.identity() else { return }
        advice = Self.advice(for: identity)
    }
    
    func loadDevices() async {
        guard let freshStart, let hasMore = await actions.hasMoreDevices(freshStart.deviceID) else { return }
        signsMoreOut = hasMore
    }
    
    func answer(itWasMe: Bool) {
        guard page == .wasThisYou, let freshStart else { return }
        guard itWasMe else {
            guard wasThisYou?.isReplaced(freshStart) != true else {
                wasThisYou?.answer(freshStart)
                return end(.devices)
            }
            cameFromQuestion = true
            return show(.takeBack)
        }
        wasThisYou?.itWasMe(freshStart)
        end(.itWasMe)
    }
    
    func takeBack() {
        guard page == .takeBack else { return }
        show(.whatChanges)
    }
    
    /// Before the start the pages are for nothing then. Also while Face ID is asked, and nothing begins after it. Whoever takes their account back
    /// goes on, as that is for a confirmed phone too.
    func phoneWasConfirmed() {
        guard !hasEnded, freshStart == nil, startFresh.stop() else { return }
        end(.wayBack)
    }
    
    /// Nobody signs in again for nothing, so the passcode is looked for first.
    func goOn() {
        guard page != .startedElsewhere else { return end(.startedElsewhere) }
        guard page == .whatChanges else { return }
        show(startFresh.hasPasscode ? .check : .passcode)
    }
    
    func goBack() {
        guard canGoBack else { return }
        switch page {
        case .takeBack: show(.wasThisYou, isBack: true)
        case .passcode where isFinishing: show(.unfinished, isBack: true)
        case .passcode, .check:
            forgetSignIn()
            show(.whatChanges, isBack: true)
        default:
            forgetSignIn()
            show(.check, isBack: true)
        }
    }
    
    func close() {
        guard canClose else { return }
        if let freshStart {
            wasThisYou?.putOff(freshStart)
            return end(.putOff)
        }
        end(isAccountChanged ? .changed : .closed)
    }
    
    /// The account isn't taken back by that, so the question stays in Chats.
    func openDevices() {
        guard offersDevices, let freshStart else { return }
        wasThisYou?.putOff(freshStart)
        end(.devices)
    }
    
    /// "Try again" on the page about the passcode, and the way back from the Settings app.
    func lookForPasscode() {
        guard page == .passcode, startFresh.hasPasscode else { return }
        if !isSignInFresh {
            forgetSignIn()
        }
        show(isFinishing ? .unfinished : isSignInFresh ? .confirm : .check)
    }
    
    // MARK: - The new sign-in
    
    /// "Sign in", or "Finish" on the page of an interrupted start.
    func begin() {
        guard !isStarting, page == .check || page == .unfinished else { return }
        if page == .unfinished {
            guard startFresh.hasPasscode else { return show(.passcode) }
            guard !isSignInFresh else { return start() }
        }
        perform {
            do {
                try await self.prepareSignIn()
            } catch {
                guard Self.needsSignIn(error) else { throw error }
                guard await self.signInAgain() else { throw WitlyAccountDeletionError.reauthCancelled }
                try Task.checkCancellation()
                try await self.prepareSignIn()
            }
        }
    }
    
    func select(_ method: WitlyReauthMethod) {
        guard !signIn.isWorking else { return }
        signIn.selectedMethod = method
        signIn.isCodeSent = false
        secret = ""
        problem = nil
    }
    
    func sendCode() {
        guard let method = signIn.selectedMethod, method.isCode, isChallengeLive() else { return }
        perform {
            try await self.signInService.startReauthentication(method)
            try Task.checkCancellation()
            self.signIn.isCodeSent = true
        }
    }
    
    func submitSignIn() {
        guard let method = signIn.selectedMethod, method.isOAuth || !secret.isEmpty, isChallengeLive() else { return }
        perform(otherwise: .notSignedIn) {
            let secret = self.secret
            self.secret = ""
            let credential = try await self.signInService.completeReauthentication(method, secret: secret)
            try Task.checkCancellation()
            self.credential = credential
            if self.page == .unfinished {
                self.start()
            } else {
                self.show(.confirm)
            }
        }
    }
    
    // MARK: - The start
    
    /// The red button. iOS asks for Face ID or the passcode next.
    func confirm() {
        guard page == .confirm, !isStarting else { return }
        startIfReady()
    }
    
    func tryAgain() {
        guard page == .failed, !isStarting else { return }
        guard !isAccountChanged else { return end(.changed) }
        startIfReady()
    }
    
    /// Once a second while it runs.
    func lookAtConnection() {
        guard isWaiting || !actions.isReachable() else {
            (silentSince, hasNoSignal) = (nil, false)
            return
        }
        let since = silentSince ?? actions.now()
        silentSince = since
        hasNoSignal = actions.now().timeIntervalSince(since) >= Self.silenceLimit
    }
    
    // MARK: - The end
    
    func copyCode() {
        guard let code, !isCodeHidden else { return }
        actions.copyCode(code)
        isCopied = true
    }
    
    /// Also while it still runs, as the code would be there when somebody comes back.
    func appWasLeft() {
        guard page == .running || page == .done else { return }
        isCodeHidden = true
        isCopied = false
    }
    
    func showCode() {
        guard page == .done, isCodeHidden else { return }
        perform {
            if await self.actions.isOwner() {
                self.isCodeHidden = false
                self.isCodeSeen = true
            }
        }
    }
    
    func finish(isCodeKept: Bool) {
        guard page == .done, isCodeSeen || !isCodeKept else { return }
        code = nil
        end(.done(isCodeKept: isCodeKept))
    }
    
    func askLogOut() {
        guard page == .unfinished, !isStarting else { return }
        perform {
            await self.actions.askLogOut({ [weak self] in self?.alertInfo = $0 }, { [weak self] in
                // It looks once more first, and "Finish" can have been tapped meanwhile.
                guard let self, !isStarting else { return }
                end(.loggedOut)
            })
        }
    }
    
    /// Where nothing else is left to do. It doesn't ask first: that would be about a recovery code, and there is none now.
    func logOut() {
        guard page == .cannotFinish || page == .beingDeleted else { return }
        end(.loggedOut)
    }
    
    // MARK: - Private
    
    private func show(_ page: Page, isBack: Bool = false, problem: Problem? = nil) {
        self.problem = problem
        guard page != self.page else { return }
        direction.isBack = isBack
        WitlyTokens.Motion.play(.snappy(duration: 0.35)) { self.page = page }
    }
    
    private func end(_ end: End) {
        guard !hasEnded else { return }
        hasEnded = true
        forgetSignIn()
        onEnd(end)
    }
    
    private func perform(otherwise otherProblem: Problem = .noConnection, _ work: @escaping () async throws -> Void) {
        guard !signIn.isWorking else { return }
        signIn.isWorking = true
        problem = nil
        task = Task {
            var failure: Problem?
            do {
                try await work()
            } catch WitlyAccountDeletionError.reauthCancelled {
                // The person's choice.
            } catch WitlyAccountDeletionError.homeserverOutdated {
                failure = hasChangedSomething ? .later : .notYet
            } catch let error as WitlyAccountDeletionError {
                failure = [.networkUnavailable, .challengeUnavailable].contains(error) ? .noConnection : .notSignedIn
            } catch {
                failure = otherProblem
            }
            guard !Task.isCancelled else { return }
            signIn.isWorking = false
            if let failure {
                problem = failure
            }
        }
    }
    
    private func prepareSignIn() async throws {
        // The sign-in that the app has now can't get a new one, if another device was quicker.
        let keepsChallenge = failure == .othersStillSignedIn && challenge.map { actions.now() < $0.expiresAt } == true
        forgetSignIn(stopsTask: false, keepsChallenge: keepsChallenge)
        if page == .unfinished {
            // Another phone can have finished or overtaken it since.
            let reason = await startFresh.lookAgain()
            try Task.checkCancellation()
            guard startFresh.state != nil else { return end(.closed) }
            if let reason {
                problem = reason == .connection ? .noConnection : .notConfirmed
                return
            }
        }
        // Without it nothing could tell later whether another device has changed something, and nothing would begin. Taking the account back
        // replaces that in any case.
        if freshStart == nil, await !opening.value, await !startFresh.rememberAccount() {
            try Task.checkCancellation()
            throw WitlyAccountDeletionError.networkUnavailable
        }
        try Task.checkCancellation()
        let methods = try await WitlyReauthMethod.methods(for: accountService.identity(), isAppleEnabled: actions.isAppleEnabled,
                                                          isMicrosoftEnabled: actions.isMicrosoftEnabled)
        guard !methods.isEmpty else { throw WitlyAccountDeletionError.reauthUnavailable }
        if !keepsChallenge {
            let challenge = try await signInService.requestChallenge()
            try Task.checkCancellation()
            self.challenge = challenge
        }
        signIn.methods = methods
        signIn.selectedMethod = methods.count == 1 ? methods[0] : nil
    }
    
    /// The app has no sign-in to Witly any more, or the server refuses it.
    private static func needsSignIn(_ error: any Error) -> Bool {
        if let error = error as? SupabaseAuthError {
            return [400, 401, 403].contains(error.status)
        }
        return error as? WitlyAccountDeletionError == .notSignedIn
    }
    
    private func forgetSignIn(stopsTask: Bool = true, keepsChallenge: Bool = false) {
        if stopsTask {
            task?.cancel()
            task = nil
        }
        if !keepsChallenge {
            challenge = nil
        }
        credential = nil
        hasFailed = false
        secret = ""
        signIn = .init(isWorking: !stopsTask && signIn.isWorking)
    }
    
    /// An old one starts over in the same place, without a word.
    private func isChallengeLive() -> Bool {
        guard let challenge, actions.now() < challenge.expiresAt else {
            forgetSignIn()
            return false
        }
        return true
    }
    
    private var isSignInFresh: Bool {
        guard let challenge, let credential else { return false }
        let now = actions.now()
        return now < challenge.expiresAt && now.timeIntervalSince(credential.obtainedAt) <= TimeInterval(challenge.maxAuthAgeSeconds)
    }
    
    private func startIfReady() {
        guard startFresh.hasPasscode else { return show(.passcode) }
        guard isSignInFresh else {
            forgetSignIn(keepsChallenge: failure == .othersStillSignedIn)
            return show(.check, isBack: true)
        }
        start()
    }
    
    private func start() {
        guard run == nil, let challenge, let credential else { return }
        isStarting = true
        problem = nil
        if let freshStart {
            wasThisYou?.beginTakingBack(freshStart)
        }
        startFresh.onWaiting = { [weak self] in self?.isWaiting = $0 }
        run = Task {
            let watch = Task {
                while !Task.isCancelled {
                    lookAtConnection()
                    await actions.sleep(.seconds(1))
                }
            }
            var outcome = await startFresh.run(credential: credential, challenge: challenge, isTakingBack: freshStart != nil) { [weak self] in
                self?.isCodeHidden = false
                self?.show(.running)
            }
            // Only the new code is missing, which takes no new sign-in.
            var tries = 0
            while startFresh.state == .accepted, tries < Self.codeTries, [.unfinished(.connection), .unfinished(.busy)].contains(outcome) {
                show(.running)
                isWaiting = true
                await actions.sleep(.seconds(3))
                outcome = await startFresh.goOn()
                tries += actions.isReachable() ? 1 : 0
            }
            watch.cancel()
            startFresh.onWaiting = nil
            (isWaiting, silentSince, hasNoSignal) = (false, nil, false)
            (isStarting, run) = (false, nil)
            follow(outcome)
        }
    }
    
    private func fail(_ failure: Failure) {
        self.failure = failure
        show(.failed)
    }
    
    private func follow(_ outcome: WitlyStartFresh.Outcome) {
        guard !hasEnded else { return }
        if case .nothingChanged = outcome {
            wasThisYou?.stopTakingBack(isSignedOut: startFresh.hasSignedOthersOut)
        }
        switch outcome {
        case .done(let code):
            self.code = code
            isCodeSeen = !isCodeHidden
            forgetSignIn()
            show(.done)
        case .nothingChanged(.noPasscode), .unfinished(.noPasscode):
            show(.passcode)
        case .nothingChanged(.notConfirmed):
            show(.confirm, isBack: page == .failed, problem: .notConfirmed)
        case .nothingChanged(.unclear):
            show(.confirm, isBack: true, problem: actions.isReachable() ? .notConfirmed : .noConnection)
        case .nothingChanged(.wayBack):
            end(.wayBack)
        case .nothingChanged(.startedElsewhere):
            forgetSignIn()
            show(.startedElsewhere)
        case .nothingChanged(.changed):
            forgetSignIn()
            isAccountChanged = true
            fail(.nothingChanged)
        case .nothingChanged(.othersStillSignedIn):
            fail(.othersStillSignedIn)
        case .nothingChanged(.signInRefused):
            forgetSignIn(keepsChallenge: true)
            fail(.othersStillSignedIn)
        case .nothingChanged(let reason):
            let hadFailed = hasFailed
            if reason == .signInAgain || reason == .startOver {
                forgetSignIn()
                // The first try can have used the sign-in up without an answer. "Try again" goes on then instead of failing once more.
                guard !hadFailed else { return show(.check, isBack: true) }
            } else {
                hasFailed = true
            }
            fail(startFresh.hasSignedOthersOut ? .onlySignedOut : .nothingChanged)
        case .unfinished where startFresh.state == nil:
            // Another phone did it. What this one needs now is the app's usual way.
            end(.closed)
        case .unfinished(.notConfirmed):
            show(.unfinished, problem: .notConfirmed)
        case .unfinished(.later):
            show(.unfinished, problem: .later)
        case .unfinished(.beingDeleted):
            forgetSignIn()
            show(.beingDeleted)
        case .unfinished(.unavailable), .unfinished(.signedOut):
            forgetSignIn()
            show(.cannotFinish)
        case .unfinished:
            forgetSignIn()
            show(.unfinished)
        }
    }
}

extension WitlyStartFreshModel {
    /// What makes sure that nobody else can sign in again. Anything that isn't clear gets the one for all ways.
    static func advice(for identity: WitlyAccountIdentity) -> String {
        guard !identity.hasSeveralProviders else { return UntranslatedL10n.screenWitlyTakeBackFirstAll }
        return switch identity.provider {
        case .email: UntranslatedL10n.screenWitlyTakeBackFirstPassword
        case .google: UntranslatedL10n.screenWitlyTakeBackFirstGoogle
        case .apple: UntranslatedL10n.screenWitlyTakeBackFirstApple
        case .phone: UntranslatedL10n.screenWitlyTakeBackFirstPhone
        case .other, nil: UntranslatedL10n.screenWitlyTakeBackFirstAll
        }
    }
}

#if DEBUG
extension WitlyStartFreshModel {
    /// For made-up data: stands on a page without the way there.
    func stand(on page: Page, problem: Problem? = nil, hasNoSignal: Bool = false, code: WitlyRecoveryCode? = nil) {
        self.page = page
        self.problem = problem
        self.hasNoSignal = hasNoSignal
        self.code = code
        isCodeSeen = code != nil
    }
    
    /// The same, after another device changed the account.
    func standAfterChange() {
        follow(.nothingChanged(.changed))
    }
}
#endif
