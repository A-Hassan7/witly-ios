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
    
    /// Whether the user can't get their messages back after a logout. Also `true` while that isn't known. Other devices don't
    /// count: one that was never confirmed holds no messages.
    private var losesMessages: Bool {
        guard let backup = clientProxy?.secureBackupController else { return true }
        return backup.recoveryState.value != .enabled || !Self.isBackupWorking(clientProxy)
    }
    
    /// The SDK can report a backup that is gone, after a repair of the identity that was cut off.
    static func isBackupWorking(_ clientProxy: ClientProxyProtocol?, letGo: WitlyBackupLetGo = .shared) -> Bool {
        guard let clientProxy, clientProxy.secureBackupController.keyBackupState.value == .enabled else { return false }
        return !letGo.isBackupUncertain(userID: clientProxy.userID, deviceID: clientProxy.deviceID ?? "")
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
        return await clientProxy.secureBackupController.witlyNewCodeStartsBackup(asksServer: false)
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
        let logOutUnlessChanged: () -> Void = {
            Task {
                // Shorter, as nothing shows that it looks.
                let newRisk = await self.risk(timeout: min(self.backupTimeout, .seconds(1)))
                guard newRisk != .none, newRisk != risk else { return logOut() }
                await self.ask(id: id, about: newRisk, isAfterAlert: true, show: show, logOut: logOut)
            }
        }
        let warning = await warning(id: id, about: risk, isAfterAlert: isAfterAlert, isLogOut: true, logOut: logOutUnlessChanged)
        guard !Task.isCancelled else { return }
        show(warning ?? .witlyLogOut(id: id, unsent: nil, logOut: logOutUnlessChanged))
    }
    
    private enum Risk {
        case none, unfinishedBackup, lostMessages
    }
    
    private func risk(timeout: Duration) async -> Risk {
        await Self.waitWhileBackupChanges(clientProxy, timeout: min(timeout, .seconds(5)), clock: clock)
        return await settledRisk(timeout: timeout)
    }
    
    private func settledRisk(timeout: Duration) async -> Risk {
        if await Self.isBackupUnfinished(clientProxy, timeout: timeout) {
            .unfinishedBackup
        } else {
            losesMessages ? .lostMessages : .none
        }
    }
    
    /// - Parameter isLogOut: Whether the user has tapped "Log out", and not "Forgot PIN?".
    private func warning<ID: Hashable>(id: ID, about risk: Risk, isAfterAlert: Bool, isLogOut: Bool = false, logOut: @escaping () -> Void) async -> AlertInfo<ID>? {
        let unsent = await Self.unsentMessages(clientProxy)
        let title, message: String
        var isAnyway = false
        if risk == .unfinishedBackup { // Also while nobody knows about the recovery, as the other warning says that a code brings the chats back.
            if clientProxy?.homeserverReachabilityPublisher.value != .reachable {
                title = L10n.screenSignoutKeyBackupOfflineTitle
                message = L10n.screenSignoutKeyBackupOfflineSubtitle
            } else if isLogOut {
                title = UntranslatedL10n.screenWitlyLogoutOfflineTitle
                message = UntranslatedL10n.screenWitlyLogoutUnfinishedMessage
                isAnyway = true
            } else {
                title = L10n.screenSignoutKeyBackupOngoingTitle
                message = L10n.screenSignoutKeyBackupOngoingSubtitle
            }
        } else if risk == .lostMessages {
            title = L10n.screenSignoutRecoveryDisabledTitle
            let recoveryState = await Self.recoveryState(clientProxy)
            // Without a code the message doesn't depend on the other devices.
            let isOnlyDevice = recoveryState == .disabled ? false : await isOnlyDevice()
            message = Self.message(clientProxy, isOnlyDevice: isOnlyDevice, recoveryState: recoveryState)
        } else if unsent == nil {
            return nil
        } else {
            title = UntranslatedL10n.screenWitlyLogoutConfirmTitle
            message = ""
        }
        
        if isAfterAlert { // Otherwise SwiftUI dismisses it together with the alert that asked.
            try? await Task.sleep(for: .milliseconds(500))
        }
        return .witlyLogOut(id: id, title: title, warning: message, unsent: unsent, isAnyway: isAnyway, logOut: logOut)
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
    /// The question before a logout. Messages that were never sent stand below the warning, or in place of the usual words.
    /// - Parameter unsent: From `WitlyLogoutCheck.unsentMessages(_:)`.
    /// - Parameter isAnyway: Whether the button says "Log out anyway" also without unsent messages.
    /// - Parameter instead: A button above "Log out" for what helps instead. Cancel is always there.
    static func witlyLogOut(id: T,
                            title: String = UntranslatedL10n.screenWitlyLogoutConfirmTitle,
                            warning: String = "",
                            unsent: String?,
                            isAnyway: Bool = false,
                            instead: AlertButton? = nil,
                            logOut: @escaping () -> Void) -> Self {
        let sentences = [warning, unsent ?? ""].filter { !$0.isEmpty }
        return .init(id: id,
                     title: title,
                     message: sentences.isEmpty ? UntranslatedL10n.screenWitlyLogoutConfirmMessage : sentences.joined(separator: "\n\n"),
                     primaryButton: .init(title: unsent == nil && !isAnyway ? UntranslatedL10n.screenWitlyAccountLogoutTitle : UntranslatedL10n.screenWitlyLogoutAnyway,
                                          role: .destructive, action: logOut),
                     secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil),
                     verticalButtons: instead.map { [$0] })
    }
}
