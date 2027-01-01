//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// The check of `UserSessionFlowCoordinator.runLogoutFlow()` for the places that log out without it: "Forgot PIN?" on a locked
/// app, and "Log out" on "Confirm your digital identity" and on the page of the reset.
///
/// The app lock is there before any session is, so it carries this and the session is added later.
@MainActor
final class WitlyLogoutCheck {
    weak var clientProxy: ClientProxyProtocol?
    private let backupTimeout: Duration
    private let clock: any Clock<Duration>
    
    init(clientProxy: ClientProxyProtocol? = nil, backupTimeout: Duration = .seconds(10), clock: any Clock<Duration> = ContinuousClock()) {
        self.clientProxy = clientProxy
        self.backupTimeout = backupTimeout
        self.clock = clock
    }
    
    /// The SDK can report a backup that is gone, after a repair of the identity that was cut off.
    static func isBackupWorking(_ clientProxy: ClientProxyProtocol?, letGo: WitlyBackupLetGo = .shared) -> Bool {
        guard let clientProxy, clientProxy.secureBackupController.keyBackupState.value == .enabled else { return false }
        return !letGo.isBackupUncertain(userID: clientProxy.userID, deviceID: clientProxy.deviceID ?? "")
    }
    
    /// Whether the backup that this phone uses is really there, by asking the server, as the SDK also reports one that is gone. `false` when none
    /// runs here. Nil when nobody can tell, and then nothing may say that all is in order.
    static func isBackupOnServer(_ clientProxy: ClientProxyProtocol?, timeout: Duration = .seconds(3)) async -> Bool? {
        guard let clientProxy else { return nil }
        let state = clientProxy.secureBackupController.keyBackupState
        guard state.value != .unknown else { return false }
        guard isBackupWorking(clientProxy), clientProxy.homeserverReachabilityPublisher.value == .reachable else { return nil }
        let ask = ExpiringTaskRunner { @MainActor [weak clientProxy] in
            await clientProxy?.secureBackupController.witlyIsBackupOnServer()
        }
        let answer = try? await ask.run(timeout: timeout)
        return state.value == .unknown ? false : answer
    }
    
    /// The state of the recovery. Without a connection the SDK can't say, and after a start without one it may not look again for long. Then
    /// what the last sync left on the phone counts, if it says that there is no code.
    static func recoveryState(_ clientProxy: ClientProxyProtocol?) async -> SecureBackupRecoveryState {
        guard let backup = clientProxy?.secureBackupController else { return .unknown }
        guard backup.recoveryState.value == .unknown, await backup.witlyHasCodeOnPhone() == false else { return backup.recoveryState.value }
        // It can have become known meanwhile.
        return backup.recoveryState.value == .unknown ? .disabled : backup.recoveryState.value
    }
    
    /// While the backup is being switched on or off nobody can say what a log-out loses, so this waits until that is over, but not for long.
    static func waitWhileBackupChanges(_ clientProxy: ClientProxyProtocol?, timeout: Duration = .seconds(5), clock: any Clock<Duration> = ContinuousClock()) async {
        let changing: [SecureBackupKeyBackupState] = [.enabling, .disabling]
        guard let state = clientProxy?.secureBackupController.keyBackupState, changing.contains(state.value) else { return }
        
        let (wait, waitIsOver) = AsyncStream<Void>.makeStream()
        let cancellable = state.filter { !changing.contains($0) }.sink { _ in waitIsOver.finish() }
        let timer = Task {
            try? await clock.sleep(for: timeout)
            waitIsOver.finish()
        }
        for await _ in wait { }
        cancellable.cancel()
        timer.cancel()
    }
    
    /// Whether no backup runs on this phone, but a new recovery code starts one. Only then the page before a log-out says so and offers a code.
    /// Without an answer of the homeserver what the phone knows counts.
    static func newCodeStartsBackup(_ clientProxy: ClientProxyProtocol?) async -> Bool {
        guard let clientProxy, clientProxy.secureBackupController.keyBackupState.value == .unknown else { return false }
        if clientProxy.homeserverReachabilityPublisher.value == .reachable {
            let ask = ExpiringTaskRunner { @MainActor [weak clientProxy] in
                await clientProxy?.secureBackupController.witlyNewCodeStartsBackup(asksServer: true)
            }
            if let answer = try? await ask.run(timeout: .seconds(3)) {
                return answer
            }
        }
        return await clientProxy.secureBackupController.witlyNewCodeStartsBackup(asksServer: false) == true
    }
    
    /// Whether the backup runs but hasn't got everything yet, also when that isn't clear in time. Only the page of the only device logs out then,
    /// as it waits for the backup, or says that it isn't finished. `false` without a recovery code or a working backup: there the question says
    /// that the messages are lost, and nothing can be waited for.
    static func isBackupUnfinished(_ clientProxy: ClientProxyProtocol?, timeout: Duration = .seconds(1)) async -> Bool {
        guard isBackupWorking(clientProxy), await recoveryState(clientProxy) != .disabled, await !isBackedUp(clientProxy, timeout: timeout) else { return false }
        return isBackupWorking(clientProxy) // Asked again, as the last upload can show that the backup is gone.
    }
    
    /// What a user loses who logs out without a working recovery. "This is your only device" is only said when that is known.
    /// - Parameter recoveryState: From `recoveryState(_:)`. Without it the SDK's own counts.
    static func message(_ clientProxy: ClientProxyProtocol?, isOnlyDevice: Bool, recoveryState: SecureBackupRecoveryState? = nil) -> String {
        let isGuess = clientProxy.map { WitlyOwnDevices.isGuess(userID: $0.userID, deviceID: $0.deviceID ?? "") } ?? true
        return if (recoveryState ?? clientProxy?.secureBackupController.recoveryState.value) == .disabled {
            UntranslatedL10n.screenWitlyLogOutNoCode
        } else if isOnlyDevice, !isGuess {
            L10n.screenSignoutKeyBackupDisabledSubtitle
        } else {
            L10n.screenSignoutOtherVerifiedDeviceDialogContent
        }
    }
    
    /// `false` while that isn't known, such as offline.
    private func isOnlyDevice() async -> Bool {
        let check = ExpiringTaskRunner { @MainActor [weak self] in
            await self?.clientProxy?.isOnlyDeviceLeft()
        }
        guard case .success(true)? = try? await check.run(timeout: min(backupTimeout, .seconds(3))) else { return false }
        return true
    }
    
    /// Whether the keys of the newest messages are on the server. With none left to send that is known at once, also offline.
    private static func isBackedUp(_ clientProxy: ClientProxyProtocol?, timeout: Duration) async -> Bool {
        let wait = ExpiringTaskRunner { @MainActor [weak clientProxy] in
            await clientProxy?.secureBackupController.waitForKeyBackupUpload(uploadStateSubject: .init(.waiting))
        }
        guard case .success? = try? await wait.run(timeout: timeout) else { return false }
        return true
    }
    
    /// The sentence about messages that were never sent, for the question before a logout. `nil` when there are none.
    /// It has no number when nobody knows whether there are any.
    static func unsentMessages(_ clientProxy: ClientProxyProtocol?) async -> String? {
        guard let clientProxy else { return nil }
        guard let count = await clientProxy.witlyUnsentMessageCount() else { return UntranslatedL10n.screenWitlyLogoutMaybeUnsent }
        return count > 0 ? UntranslatedL10n.screenWitlyLogoutUnsent(count) : nil
    }
    
    /// A new recovery code that the user hasn't seen, or of which nobody knows whether it counts.
    enum NewCode: Equatable {
        case unclear(WitlyUnclearCode)
        case unseen(WitlyUnclearCode)
        
        /// Only then there is a code to show.
        var isUnseen: Bool {
            if case .unseen = self { true } else { false }
        }
        
        var sentence: String {
            switch self {
            case .unclear(.replacesOld): UntranslatedL10n.screenWitlyLogoutCodeUnclear
            case .unclear(.first): UntranslatedL10n.screenWitlyLogoutCodeUnclearFirst
            case .unseen(.replacesOld): UntranslatedL10n.screenWitlyLogoutCodeUnseen
            case .unseen(.first): UntranslatedL10n.screenWitlyLogoutCodeUnseenFirst
            }
        }
    }
    
    /// Asks the server once which code counts, if nobody knows. It comes before every other look, as the answer can change what they say.
    static func settleNewCode(_ clientProxy: ClientProxyProtocol?, timeout: Duration = .seconds(3)) async {
        guard clientProxy?.secureBackupController.witlyUnclearCode != nil else { return }
        let ask = ExpiringTaskRunner { @MainActor [weak clientProxy] in
            await clientProxy?.secureBackupController.witlyCompareNewCode()
        }
        _ = try? await ask.run(timeout: timeout)
    }
    
    /// What is known after `settleNewCode`. Nil when there is nothing to say, as once the user has saved the code.
    /// - Parameter reminder: Only for tests. Otherwise the client's own.
    static func newCode(_ clientProxy: ClientProxyProtocol?, reminder: WitlyCodeReminder? = nil) -> NewCode? {
        guard let clientProxy else { return nil }
        let reminder = reminder ?? clientProxy.witlyCodeReminder
        if let unclear = clientProxy.secureBackupController.witlyUnclearCode {
            return .unclear(unclear)
        }
        if let unseen = clientProxy.secureBackupController.witlyUnseenCode, reminder?.isCodeKept != true {
            return .unseen(unseen)
        }
        // From before the last start. The phone remembers it also while nobody can say whether the code is in use, as without a connection.
        guard clientProxy.secureBackupController.recoveryState.value != .disabled else { return nil }
        return reminder?.unseenCode.map { .unseen($0) }
    }
    
    /// What to show before the logout, with the words of the usual warnings. `nil` when no messages would be lost.
    /// It has no Settings button, as Settings can't be opened from there.
    func warning<ID: Hashable>(id: ID, isAfterAlert: Bool = true, logOut: @escaping () -> Void) async -> AlertInfo<ID>? {
        await warning(id: id, about: risk(timeout: backupTimeout), isAfterAlert: isAfterAlert, logOut: logOut)
    }
    
    /// Always asks, with the warning if there is one. "Log out" looks at the backup once more, as the question can have stood there for long, and
    /// asks again if it has to warn of something that the question didn't say.
    func ask<ID: Hashable>(id: ID, show: @escaping (AlertInfo<ID>) -> Void, logOut: @escaping () -> Void) async {
        await ask(id: id, about: risk(timeout: backupTimeout), isAfterAlert: false, show: show, logOut: logOut)
    }
    
    private func ask<ID: Hashable>(id: ID, about risk: Risk, isAfterAlert: Bool, show: @escaping (AlertInfo<ID>) -> Void, logOut: @escaping () -> Void) async {
        let newCode = Self.newCode(clientProxy)
        let logOutUnlessChanged: () -> Void = {
            Task {
                // Shorter, as nothing shows that it looks.
                let newRisk = await self.risk(timeout: min(self.backupTimeout, .seconds(1)))
                let isNewCode = Self.newCode(self.clientProxy).map { $0 != newCode } ?? false
                guard isNewCode || newRisk != .none && newRisk != risk else { return logOut() }
                await self.ask(id: id, about: newRisk, isAfterAlert: true, show: show, logOut: logOut)
            }
        }
        let warning = await warning(id: id, about: risk, isAfterAlert: isAfterAlert, isLogOut: true, logOut: logOutUnlessChanged)
        guard !Task.isCancelled else { return }
        show(warning ?? .witlyLogOut(id: id, unsent: nil, logOut: logOutUnlessChanged))
    }
    
    /// What a log-out can lose.
    enum Risk {
        case none
        case unfinishedBackup
        case noBackup
        /// Nobody can tell whether the backup is there.
        case unknownBackup
        /// There is a backup, but no recovery that is in order.
        case noRecovery
        
        /// - Parameter isBackupOnServer: From `isBackupOnServer(_:timeout:)`.
        /// - Parameter recoveryState: From `recoveryState(_:)`.
        init(isBackupOnServer: Bool?, recoveryState: SecureBackupRecoveryState) {
            self = switch isBackupOnServer {
            case false?: .noBackup
            // Without a code the messages are lost in any case, and the text about that says so.
            case nil where recoveryState != .disabled: .unknownBackup
            default: recoveryState == .enabled ? .none : .noRecovery
            }
        }
    }
    
    /// Whether the page before a log-out can say that nobody gets back in, for the only device without a code. Only when that is sure. And with a
    /// connection only where the page can offer a code, as its text speaks of one.
    static func saysLostAccount(_ clientProxy: ClientProxyProtocol, risk: Risk, isOffline: Bool) -> Bool {
        guard !WitlyOwnDevices.isGuess(userID: clientProxy.userID, deviceID: clientProxy.deviceID ?? "") else { return false }
        return isOffline || risk == .noRecovery && clientProxy.secureBackupController.recoveryState.value == .disabled
    }
    
    /// What the question before a log-out says about a risk.
    struct Words {
        let title: String
        let message: String
        var isAnyway = false
        
        static let noBackup = Words(title: UntranslatedL10n.screenWitlyLogoutNoBackupTitle,
                                    message: UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage, isAnyway: true)
        static let unknownBackup = Words(title: UntranslatedL10n.screenWitlyLogoutConfirmTitle,
                                         message: UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage, isAnyway: true)
    }
    
    private func risk(timeout: Duration) async -> Risk {
        await Self.settleNewCode(clientProxy, timeout: min(timeout, .seconds(3)))
        await Self.waitWhileBackupChanges(clientProxy, timeout: min(timeout, .seconds(5)), clock: clock)
        // Before the look at what is left to back up: without a backup there is nothing to wait for.
        let isOnServer = await Self.isBackupOnServer(clientProxy, timeout: min(timeout, .seconds(3)))
        guard await !Self.isBackupUnfinished(clientProxy, timeout: timeout) else { return .unfinishedBackup }
        // The last upload can show that the backup is gone.
        let isStillThere = Self.isBackupWorking(clientProxy) ? isOnServer : await Self.isBackupOnServer(clientProxy)
        return await Risk(isBackupOnServer: isStillThere, recoveryState: Self.recoveryState(clientProxy))
    }
    
    /// - Parameter isLogOut: Whether the user has tapped "Log out", and not "Forgot PIN?".
    private func warning<ID: Hashable>(id: ID, about risk: Risk, isAfterAlert: Bool, isLogOut: Bool = false, logOut: @escaping () -> Void) async -> AlertInfo<ID>? {
        let unsent = await Self.unsentMessages(clientProxy)
        let words = await words(about: risk, isLogOut: isLogOut)
        let newCode = Self.newCode(clientProxy)
        guard words != nil || newCode != nil || unsent != nil else { return nil }
        if isAfterAlert { // Otherwise SwiftUI dismisses it together with the alert that asked.
            try? await Task.sleep(for: .milliseconds(500))
        }
        return .witlyLogOut(id: id, words: words, newCode: newCode, signsInHere: true, unsent: unsent, logOut: logOut)
    }
    
    private func words(about risk: Risk, isLogOut: Bool) async -> Words? {
        switch risk {
        case .none: return nil
        case .noBackup: return .noBackup
        case .unknownBackup: return .unknownBackup
        case .unfinishedBackup: // Also while nobody knows about the recovery, as the other warning says that a code brings the chats back.
            return if clientProxy?.homeserverReachabilityPublisher.value != .reachable {
                .init(title: L10n.screenSignoutKeyBackupOfflineTitle, message: L10n.screenSignoutKeyBackupOfflineSubtitle)
            } else if isLogOut {
                .init(title: UntranslatedL10n.screenWitlyLogoutOfflineTitle, message: UntranslatedL10n.screenWitlyLogoutUnfinishedMessage, isAnyway: true)
            } else {
                .init(title: L10n.screenSignoutKeyBackupOngoingTitle, message: L10n.screenSignoutKeyBackupOngoingSubtitle)
            }
        case .noRecovery:
            let recoveryState = await Self.recoveryState(clientProxy)
            // Without a code the message doesn't depend on the other devices.
            let isOnlyDevice = recoveryState == .disabled ? false : await isOnlyDevice()
            return .init(title: L10n.screenSignoutRecoveryDisabledTitle,
                         message: Self.message(clientProxy, isOnlyDevice: isOnlyDevice, recoveryState: recoveryState))
        }
    }
}

/// What the user has sent and the SDK hasn't put in a send queue yet, in all chats of a session.
///
/// Usually that takes no time. But the SDK holds a chat's queue while it deletes a message that was removed during its sending.
/// When the connection hangs then, the next message waits outside of the queue, and nothing in the queue tells of it.
///
/// `TimelineProxy` counts what it hands to the SDK. What takes longer to get there is announced at the tap on send.
@MainActor
final class WitlySendsInProgress {
    private(set) var count = 0
    /// Tells whether one has reached its queue since the last look.
    private(set) var finishedCount = 0
    
    @TaskLocal private static var announcement: Announcement?
    
    nonisolated init() { }
    
    /// Media that is still being prepared, or several things that go out one after the other.
    @MainActor
    final class Announcement {
        private let sends: WitlySendsInProgress
        private var remaining: Int
        
        fileprivate init(sends: WitlySendsInProgress, count: Int) {
            self.sends = sends
            remaining = count
        }
        
        /// What `TimelineProxy` gets during this is one of those announced, and not one more.
        func send<T>(_ operation: () async -> T) async -> T {
            defer { end() }
            return await WitlySendsInProgress.$announcement.withValue(self) { await operation() }
        }
        
        /// These won't be sent. The user knows, or gets an error.
        func skip(_ count: Int) {
            let skipped = min(count, remaining)
            remaining -= skipped
            sends.count -= skipped
        }
        
        func end() {
            skip(remaining)
        }
        
        fileprivate func handOver(to sends: WitlySendsInProgress) -> Bool {
            guard sends === self.sends, remaining > 0 else { return false }
            remaining -= 1
            return true
        }
    }
    
    /// Counts them from now on, until each is in its queue or the announcement ends.
    func announce(_ count: Int) -> Announcement {
        self.count += count
        return Announcement(sends: self, count: count)
    }
    
    func start() {
        guard Self.announcement?.handOver(to: self) != true else { return }
        count += 1
    }
    
    func finish() {
        count -= 1
        finishedCount += 1
    }
}

/// What happens between a tap on Log out and the question, which can take seconds. It runs once at a time, so a second tap
/// doesn't ask twice.
@MainActor
final class WitlyLogoutRun {
    private let isRunningSubject = CurrentValueSubject<Bool, Never>(false)
    
    /// For the row that shows it.
    var isRunning: CurrentValuePublisher<Bool, Never> {
        isRunningSubject.asCurrentValuePublisher()
    }
    
    func start(_ check: @escaping @MainActor () async throws -> Void) {
        guard !isRunningSubject.value else { return }
        isRunningSubject.send(true)
        Task {
            try? await check()
            isRunningSubject.send(false)
        }
    }
}

extension AlertInfo {
    /// The question before a logout. What is said of a new code, and messages that were never sent, stand below the warning, or in place of the
    /// usual words.
    /// - Parameter words: The warning. Without it the title is "Log out of Witly?".
    /// - Parameter newCode: From `WitlyLogoutCheck.newCode(_:)`. The title is always "Log out of Witly?" then, and the one of the warning is text.
    /// - Parameter signsInHere: Where the code can't be shown. It stays on this phone, and the next sign-in here tries it (`WitlySignOutCleanup`).
    /// - Parameter unsent: From `WitlyLogoutCheck.unsentMessages(_:)`. The button says "Log out anyway" then.
    /// - Parameter instead: A button above "Log out" for what helps instead. Cancel is always there.
    /// - Parameter showCode: Opens the new code, if there is one to see. Its button comes in place of `instead`.
    static func witlyLogOut(id: T,
                            words: WitlyLogoutCheck.Words? = nil,
                            newCode: WitlyLogoutCheck.NewCode? = nil,
                            signsInHere: Bool = false,
                            unsent: String?,
                            instead: AlertButton? = nil,
                            showCode: (() -> Void)? = nil,
                            cancel: (() -> Void)? = nil,
                            logOut: @escaping () -> Void) -> Self {
        let usualTitle = UntranslatedL10n.screenWitlyLogoutConfirmTitle
        let warning = words.map { newCode == nil || $0.title == usualTitle ? $0.message : "\($0.title)\n\($0.message)" }
        let codeSentence = newCode.map { signsInHere ? "\($0.sentence) \(UntranslatedL10n.screenWitlyLogoutSignInHere)" : $0.sentence }
        let sentences = [warning, codeSentence, unsent].compactMap(\.self)
        let isAnyway = unsent != nil || newCode != nil || words?.isAnyway == true
        let showButton: AlertButton? = if newCode?.isUnseen == true, let showCode {
            .init(title: UntranslatedL10n.screenWitlySecurityShowCode, witlyIsMain: true, action: showCode)
        } else {
            nil
        }
        return .init(id: id,
                     title: newCode == nil ? words?.title ?? usualTitle : usualTitle,
                     message: sentences.isEmpty ? UntranslatedL10n.screenWitlyLogoutConfirmMessage : sentences.joined(separator: "\n\n"),
                     primaryButton: .init(title: isAnyway ? UntranslatedL10n.screenWitlyLogoutAnyway : UntranslatedL10n.screenWitlyAccountLogoutTitle,
                                          role: .destructive, action: logOut),
                     secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: cancel),
                     verticalButtons: (showButton ?? instead).map { [$0] })
    }
}
