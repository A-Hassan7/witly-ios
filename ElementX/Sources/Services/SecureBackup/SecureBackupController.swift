//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Foundation
import MatrixRustSDK
import Synchronization

class SecureBackupController: SecureBackupControllerProtocol {
    private let encryption: Encryption
    private let witlyKeepCode: ((String) async -> Void)? // WITLY SEAM (kept-code)
    private let witlyBackupIsCertain: (() -> Void)? // WITLY SEAM (own-devices)
    private let witlyBackupChoice: WitlyBackupChoice? // WITLY SEAM (backup-off)
    // WITLY SEAM (new-code)
    private let witlyStageCode: ((String) async -> Bool)?
    private let witlyStagedCodes: (() -> [String]?)?
    private let witlyCheckCode: ((String) async -> WitlyRecoveryCodeCheck.Result)?
    private let witlyIsReplaced: ((String) async -> Bool)?
    private let witlyReportCode: ((_ unseen: WitlyUnclearCode?) async -> Void)?
    
    private let recoveryStateSubject = CurrentValueSubject<SecureBackupRecoveryState, Never>(.unknown)
    private let keyBackupStateSubject = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.unknown)
    
    // periphery:ignore - retaining purpose
    private var backupStateListenerTaskHandle: TaskHandle?
    // periphery:ignore - required for instance retention in the rust codebase
    private var recoveryStateListenerTaskHandle: TaskHandle?
    
    /// A generated recovery key that is only handed to the SDK when it gets activated.
    private var pendingRecoveryKey: SecretStorageKey?
    /// WITLY SEAM (new-code)
    private(set) var witlyTakenCode: String?
    private(set) var witlyUnseenCode: WitlyUnclearCode?
    private var witlySettling: Task<WitlySettled, Never>?
    
    /// Used to dedupe remote backup state requests
    @CancellableTask private var remoteBackupStateTask: Task<Void, Error>?
    
    var recoveryState: CurrentValuePublisher<SecureBackupRecoveryState, Never> {
        recoveryStateSubject.asCurrentValuePublisher()
    }
    
    var keyBackupState: CurrentValuePublisher<SecureBackupKeyBackupState, Never> {
        keyBackupStateSubject.asCurrentValuePublisher()
    }
    
    init(encryption: Encryption, witlyKeepCode: ((String) async -> Void)? = nil, witlyBackupIsCertain: (() -> Void)? = nil,
         witlyBackupChoice: WitlyBackupChoice? = nil, witlyStageCode: ((String) async -> Bool)? = nil,
         witlyStagedCodes: (() -> [String]?)? = nil, witlyCheckCode: ((String) async -> WitlyRecoveryCodeCheck.Result)? = nil,
         witlyIsReplaced: ((String) async -> Bool)? = nil, witlyReportCode: ((_ unseen: WitlyUnclearCode?) async -> Void)? = nil) {
        self.encryption = encryption
        self.witlyKeepCode = witlyKeepCode
        self.witlyBackupIsCertain = witlyBackupIsCertain
        self.witlyBackupChoice = witlyBackupChoice
        self.witlyStageCode = witlyStageCode
        self.witlyStagedCodes = witlyStagedCodes
        self.witlyCheckCode = witlyCheckCode
        self.witlyIsReplaced = witlyIsReplaced
        self.witlyReportCode = witlyReportCode
        witlyIsBackupSwitchedOff = witlyBackupChoice == nil ? nil : true
        
        backupStateListenerTaskHandle = encryption.backupStateListener(listener: SDKListener.onMainActor { [weak self] state in
            guard let self else { return }
            
            switch state {
            case .unknown:
                keyBackupStateSubject.send(.unknown)
            case .creating:
                keyBackupStateSubject.send(.enabling)
            case .enabling:
                keyBackupStateSubject.send(.enabling)
            case .resuming:
                keyBackupStateSubject.send(.enabled)
            case .enabled:
                keyBackupStateSubject.send(.enabled)
            case .downloading:
                keyBackupStateSubject.send(.enabled)
            case .disabling:
                keyBackupStateSubject.send(.disabling)
            }
            
            MXLog.info("Key backup state changed to: \(state), setting local state to \(keyBackupStateSubject.value)")
            
            witlyCheckResumedBackup(state) // WITLY SEAM (backup-off): before the next line, as it ends an earlier look.
            if case .unknown = state {
                updateBackupStateFromRemote()
            }
        })
        
        recoveryStateListenerTaskHandle = encryption.recoveryStateListener(listener: SDKListener.onMainActor { [weak self] state in
            guard let self else { return }
            
            switch state {
            case .unknown:
                recoveryStateSubject.send(.unknown)
            case .enabled:
                recoveryStateSubject.send(.enabled)
            case .disabled:
                recoveryStateSubject.send(.disabled)
                witlyAskForChoice() // WITLY SEAM (backup-off)
            case .incomplete:
                recoveryStateSubject.send(.incomplete)
            }
            witlyCheckKeys(state) // WITLY SEAM (log-out question)
            
            MXLog.info("Recovery state changed to: \(state), setting local state to \(recoveryStateSubject.value)")
        })
    }
    
    /// Confirms this device with a code that Witly saved for the account. Unlike `confirmRecoveryKey` it never replaces a
    /// key backup: nobody asked for that when a saved code is tried by itself.
    func confirmDevice(withWitlyCode code: WitlyRecoveryCode) async -> Bool {
        do {
            try await encryption.recover(recoveryKey: code.rawValue)
            witlyOpenedRecovery()
            return true
        } catch {
            // Do not expose the key or SDK error.
            return false
        }
    }
    
    /// WITLY SEAM (own-devices): opening recovery gives the SDK the key of the backup that the homeserver has.
    private func witlyOpenedRecovery() {
        witlyBackupChoice?.setHadEveryKey(true)
        if encryption.backupState() == .enabled {
            witlyBackupIsCertain?()
        }
    }
    
    /// WITLY SEAM (backup-off): the SDK reports a backup as enabled that the user has switched off, see `WitlyBackupChoice`.
    private var witlyIsBackupLeftOver = false
    private var witlyLastBackupState = BackupState.unknown
    private var witlyBackupChanges = 0
    /// Switched off here, and no other backup has shown up since.
    private var witlyIsGoneByChoice = false
    
    /// A backup that is made or opened passes through other states first. One that comes out of nothing is only remembered.
    private func witlyCheckResumedBackup(_ state: BackupState) {
        let isResumed = state == .enabled && [.unknown, .resuming].contains(witlyLastBackupState)
        if state == .enabled, [.creating, .enabling].contains(witlyLastBackupState) {
            witlyChoose(isOff: false)
        }
        witlyLastBackupState = state
        witlyBackupChanges += 1
        witlyIsBackupLeftOver = false
        if ![.unknown, .disabling].contains(state) {
            witlyIsGoneByChoice = false
        }
        if state != .unknown {
            witlyServerHasBackup(nil)
        }
        remoteBackupStateTask = nil // Its answer would be about the state before.
        guard state != .enabled || !witlyHoldBackupWithoutCode(), isResumed, let witlyBackupChoice else { return }
        
        remoteBackupStateTask = Task { [weak self] in
            // The phone knows it at once, also offline. The homeserver has the last word.
            for ask in [witlyBackupChoice.isOffOnPhone, witlyBackupChoice.isOffOnServer] {
                guard let isOff = await ask() else { continue }
                guard let self, !Task.isCancelled else { return }
                guard isOff != witlyIsBackupLeftOver else { continue }
                MXLog.info("The resumed key backup is switched off for the account: \(isOff)")
                witlyIsBackupLeftOver = isOff
                keyBackupStateSubject.send(isOff ? .unknown : .enabled)
            }
            // It can also be gone without anybody having switched it off.
            guard let self, !Task.isCancelled, !witlyIsBackupLeftOver else { return }
            _ = await witlyIsBackupOnServer()
        }
    }
    
    /// WITLY SEAM (log-out question)
    func witlyIsBackupOnServer() async -> Bool? {
        let changes = witlyBackupChanges
        // An answer about the backup before says nothing about the one that there is now.
        guard let exists = try? await encryption.backupExistsOnServer(), changes == witlyBackupChanges else { return nil }
        let isOnServer = exists && !witlyIsBackupWithoutCode
        if !isOnServer, keyBackupStateSubject.value == .enabled {
            MXLog.warning("The key backup is gone from the homeserver")
            witlyIsBackupLeftOver = true
            keyBackupStateSubject.send(.unknown)
        }
        witlyServerHasBackup(isOnServer)
        return isOnServer
    }
    
    /// WITLY SEAM (lost-backup): a new code starts a backup first, and then the connection can break off. Nothing that anybody has saved opens that
    /// backup, so it counts as lost until a code does. Messages go into it meanwhile.
    private var witlyIsBackupWithoutCode: Bool {
        !witlyIsMakingCode && witlyBackupChoice?.isWithoutCode() == true
    }
    
    /// Until then a new backup is one that is being started.
    private var witlyIsMakingCode = false
    
    private func witlyHoldBackupWithoutCode() -> Bool {
        guard witlyIsBackupWithoutCode else { return false }
        MXLog.warning("No recovery code opens the key backup yet")
        witlyIsBackupLeftOver = true
        keyBackupStateSubject.send(.unknown)
        witlyServerHasBackup(false)
        return true
    }
    
    /// A code that somebody has opens it now.
    private func witlyBackupHasCode() {
        guard witlyBackupChoice?.isWithoutCode() == true else { return }
        witlyBackupChoice?.setIsWithoutCode(false)
        guard encryption.backupState() == .enabled else { return }
        witlyIsBackupLeftOver = false
        keyBackupStateSubject.send(.enabled)
        witlyServerHasBackup(true)
    }
    
    var witlyIsAnswerOld: Bool? // WITLY SEAM (lost-backup)
    
    /// WITLY SEAM (log-out question): what the homeserver said about the backup that there is now.
    private(set) var witlyHasBackupOnServer: Bool? {
        didSet {
            guard oldValue != witlyHasBackupOnServer else { return }
            if witlyHasBackupOnServer == true {
                witlyIsGoneByChoice = false
            }
            switch recoveryStateSubject.value {
            case .disabled where oldValue == false || witlyHasBackupOnServer == false:
                // It can have been switched off on another device since. After switching it off here, that it is gone is no news.
                if witlyHasBackupOnServer == false, !witlyIsGoneByChoice {
                    witlyAskForChoice()
                }
                recoveryStateSubject.send(.disabled) // Whoever says that it is missing looks again.
            case .enabled where keyBackupStateSubject.value == .unknown:
                recoveryStateSubject.send(.enabled) // So does the page that couldn't say anything.
            default:
                break
            }
        }
    }
    
    /// WITLY SEAM (lost-backup): the app was opened without a connection, or the server didn't answer then. Until it has, the pages go by what the
    /// phone knew. Once it is there nobody asks again here. A lost one can come back from another phone.
    func witlyConnectionIsBack() {
        witlyLookForNewCode() // WITLY SEAM (new-code)
        witlyFinishBackup() // WITLY SEAM (kept-code)
        if recoveryStateSubject.value == .disabled, witlyHasBackupOnServer == false, !witlyKnowsChoiceFromServer {
            witlyAskForChoice()
        }
        guard witlyIsBackupMissing != false, [.enabled, .unknown].contains(keyBackupStateSubject.value),
              !witlyIsBackupLeftOver || witlyHasBackupOnServer == false else { return } // Switched off, which is all there is to know.
        Task { [weak self] in
            _ = await self?.witlyIsBackupOnServer()
        }
    }
    
    /// Nobody switched it off either. Nil without a clear answer.
    private var witlyIsBackupMissing: Bool?
    @CancellableTask private var witlyMissingTask: Task<Void, Never>?
    
    var witlyIsBackupLost: Bool? {
        guard keyBackupStateSubject.value == .unknown else { return false }
        guard let witlyBackupChoice, let witlyIsBackupMissing else { return nil }
        return witlyIsBackupMissing && witlyHasEveryKey && !witlyIsSettingUp && !witlyBackupChoice.isRepairUnfinished()
    }
    
    /// Whether a new code opens everything that the one before did. Without the key of the backup the SDK calls the recovery incomplete, also
    /// when nothing else is missing, so then it counts what it said before. Another identity since would need the code that belongs to it.
    private var witlyHasEveryKey: Bool {
        switch recoveryStateSubject.value {
        case .enabled: true
        case .incomplete: witlyBackupChoice?.hadEveryKey() == true && encryption.verificationState() == .verified
        default: false
        }
    }
    
    private func witlyCheckKeys(_ state: RecoveryState) {
        switch state {
        case .enabled: witlyBackupChoice?.setHadEveryKey(true)
        case .disabled:
            witlyBackupChoice?.setHadEveryKey(false)
            if witlyBackupChoice?.isWithoutCode() == true {
                witlyHasBackupOnServer = nil // It only counted as gone.
            }
            witlyBackupChoice?.setIsWithoutCode(false) // There is no code at all, and that is what the pages say then.
        // With a working backup it is another key that is missing.
        case .incomplete where witlyBackupChoice != nil && encryption.backupState() == .enabled: witlyBackupChoice?.setHadEveryKey(false)
        // Another device has given the account a new identity since, and its keys belong to another code.
        case .incomplete where witlyBackupChoice != nil && encryption.verificationState() == .unverified: witlyBackupChoice?.setHadEveryKey(false)
        case .incomplete, .unknown: break
        }
        witlyAskWhyMissing()
    }
    
    private func witlyServerHasBackup(_ hasBackup: Bool?) {
        if hasBackup == false, witlyHasBackupOnServer != false {
            witlySetMissing(nil) // What was known is about a backup that was still there.
        }
        witlyHasBackupOnServer = hasBackup
        if hasBackup == false {
            witlyAskWhyMissing()
        } else {
            witlyMissingTask = nil
            witlySetMissing(hasBackup.map { !$0 })
        }
    }
    
    /// It can have been switched off on another device. Without a code there is nothing to say about one.
    private func witlyAskWhyMissing() {
        guard witlyHasBackupOnServer == false, witlyIsBackupMissing == nil, let witlyBackupChoice,
              [.enabled, .incomplete].contains(recoveryStateSubject.value) else { return }
        witlyMissingTask = Task { [weak self] in
            guard let isOff = await witlyBackupChoice.isOffOnServer(), !Task.isCancelled else { return }
            self?.witlySetMissing(!isOff)
        }
    }
    
    private func witlySetMissing(_ isMissing: Bool?) {
        let wasMissing = witlyIsBackupMissing == true
        witlyIsBackupMissing = isMissing
        guard wasMissing != (isMissing == true) else { return }
        recoveryStateSubject.send(recoveryStateSubject.value) // Whoever says so looks again.
    }
    
    private(set) var witlyIsBackupSwitchedOff: Bool?
    private var witlyKnowsChoice = false
    /// WITLY SEAM (lost-backup): what the phone holds can be older than a switch on another device, so only then a missing backup is called lost.
    private(set) var witlyKnowsChoiceFromServer = false {
        didSet {
            guard oldValue != witlyKnowsChoiceFromServer, recoveryStateSubject.value == .disabled, witlyHasBackupOnServer == false else { return }
            recoveryStateSubject.send(.disabled)
        }
    }
    
    @CancellableTask private var witlyChoiceTask: Task<Void, Never>?
    
    /// Whenever there is no recovery: that is so after switching the backup off, also on another device, and for an account without a code.
    private func witlyAskForChoice() {
        guard let witlyBackupChoice else { return }
        
        witlyKnowsChoiceFromServer = false
        witlyChoiceTask = Task { [weak self] in
            // As above. What the phone holds is older than what was done here since, so it only counts at first.
            let isOffOnPhone = await witlyBackupChoice.isOffOnPhone()
            guard !Task.isCancelled else { return }
            if let isOffOnPhone, self?.witlyKnowsChoice == false {
                self?.witlySetChoice(isOffOnPhone && !witlyBackupChoice.isRepairUnfinished())
            }
            let isOffOnServer = await witlyBackupChoice.isOffOnServer()
            guard !Task.isCancelled else { return }
            if isOffOnServer != nil || self?.witlyKnowsChoice == false {
                self?.witlySetChoice(isOffOnServer.map { $0 && !witlyBackupChoice.isRepairUnfinished() })
            }
            self?.witlyKnowsChoiceFromServer = isOffOnServer != nil
        }
    }
    
    /// The user did it here, so nobody has to be asked any more.
    private func witlyChoose(isOff: Bool) {
        guard witlyBackupChoice != nil else { return }
        witlyChoiceTask = nil
        witlySetChoice(isOff)
        witlyKnowsChoiceFromServer = true
    }
    
    private func witlySetChoice(_ isOff: Bool?) {
        witlyKnowsChoice = isOff != nil
        guard isOff != witlyIsBackupSwitchedOff else { return }
        MXLog.info("The key backup is switched off by choice: \(isOff.map { "\($0)" } ?? "unknown")")
        witlyIsBackupSwitchedOff = isOff
        recoveryStateSubject.send(recoveryStateSubject.value) // Whoever offers a code looks again.
    }
    
    /// WITLY SEAM (log-out question)
    func witlyHasCodeOnPhone() async -> Bool? {
        await witlyBackupChoice?.hasCodeOnPhone()
    }
    
    /// WITLY SEAM (log-out question): `false` in two cases, as nobody can promise it there. The homeserver has a backup that this phone can't open:
    /// the SDK makes no second one. Or it has none although nobody switched it off, and nobody knows that this phone has every key: a new code
    /// would then lock away less than the old one.
    func witlyNewCodeStartsBackup(asksServer: Bool) async -> Bool? {
        guard let witlyBackupChoice, keyBackupStateSubject.value == .unknown, !witlyIsSettingUp, !witlyBackupChoice.isRepairUnfinished() else { return false }
        guard asksServer else { return await witlyBackupChoice.isOffOnPhone() == true }
        guard let isOff = await witlyBackupChoice.isOffOnServer() else { return nil }
        guard isOff || witlyHasEveryKey else { return false }
        let changes = witlyBackupChanges
        guard let exists = try? await encryption.backupExistsOnServer() else { return nil }
        let isOnServer = exists && !witlyIsBackupWithoutCode
        guard changes == witlyBackupChanges else { return !isOnServer && keyBackupStateSubject.value == .unknown }
        // With both answers it is clear whether the backup is lost, and the page before a log-out goes by that too.
        witlyHasBackupOnServer = isOnServer
        witlyMissingTask = nil
        witlySetMissing(!isOnServer && !isOff)
        return !isOnServer && keyBackupStateSubject.value == .unknown
    }
    
    /// WITLY SEAM (first-device): while Witly sets recovery up by itself, a key the user makes would compete with it.
    private var witlyIsSettingUp = false
    /// Meanwhile `WitlyRecoverySaveCheck` doesn't say yet that the code isn't confirmed.
    private(set) var witlyIsOnFirstTry = false
    
    func witlySetUpRecovery(isFirstTry: Bool, _ setUp: () async -> Bool) async -> Bool {
        guard !witlyIsSettingUp, recoveryStateSubject.value != .settingUp else { return false }
        witlyIsSettingUp = true
        witlyIsOnFirstTry = isFirstTry
        // Whoever offers to set recovery up looks again, and stops.
        recoveryStateSubject.send(recoveryStateSubject.value)
        defer {
            witlyIsSettingUp = false
            witlyIsOnFirstTry = false
            // The home screen's banner also depends on what the set-up left behind.
            recoveryStateSubject.send(WitlyFirstDeviceRecovery.map(encryption.recoveryState()))
            if recoveryStateSubject.value == .disabled {
                witlyAskForChoice() // WITLY SEAM (backup-off)
            }
        }
        return await setUp()
    }
    
    func enable() async -> Result<Void, SecureBackupControllerError> {
        MXLog.info("Enabling secure backup")
        
        do {
            try await encryption.enableBackups()
        } catch {
            MXLog.error("Failed enabling secure backup with error: \(error)")
            
            return .failure(.failedEnablingBackup)
        }
        
        return .success(())
    }
    
    func disable() async -> Result<Void, SecureBackupControllerError> {
        MXLog.info("Disabling secure backup")
        
        do {
            try await encryption.disableRecovery()
        } catch {
            MXLog.error("Failed disabling secure backup with error: \(error)")
            return .failure(.failedDisablingBackup)
        }
        
        witlyBackupChoice?.switchedOff() // WITLY SEAM (backup-off)
        witlyBackupChoice?.setIsWithoutCode(false) // WITLY SEAM (lost-backup)
        witlyBackupChoice?.setUnclearCode(nil) // WITLY SEAM (new-code)
        (witlyUnseenCode, witlyUnfinishedCode) = (nil, nil)
        witlyIsGoneByChoice = true
        witlyChoose(isOff: true)
        return .success(())
    }
    
    func generateRecoveryKey() -> String {
        MXLog.info("Generating recovery key")
        
        // WITLY SEAM (new-code): it may be the one that counts, and a new one in its place would leave nobody who knows it.
        witlyTakenCode = nil
        if witlyUnclearCode != nil, let pendingRecoveryKey {
            return pendingRecoveryKey.toBase58()
        }
        
        let key = SecretStorageKey()
        pendingRecoveryKey = key
        return key.toBase58()
    }
    
    func activateRecoveryKey() async -> Result<Void, SecureBackupControllerError> {
        guard let key = pendingRecoveryKey else {
            MXLog.error("Failed activating recovery key: none has been generated")
            return .failure(.failedActivatingRecoveryKey)
        }
        
        // WITLY SEAM (new-code)
        if witlyUnclearCode != nil {
            switch await witlySettleNewCode() {
            case .taken: return .success(())
            case .notTaken: break
            case .unclear: return .failure(.witlyStillChecking)
            }
        }
        
        switch await enableRecovery(with: key) {
        case .success:
            pendingRecoveryKey = nil
            return .success(())
        // WITLY SEAM (new-code)
        case .failure(let error) where [.witlyNotConnected, .witlyAnswerLost].contains(error):
            return .failure(error)
        case .failure:
            return .failure(.failedActivatingRecoveryKey)
        }
    }
    
    // MARK: - WITLY SEAM (new-code)
    
    var witlyUnclearCode: WitlyUnclearCode? {
        witlyBackupChoice?.unclearCode()
    }
    
    func witlyCodeWasSeen() async {
        witlyUnseenCode = nil
        await witlyReportCode?(nil)
    }
    
    func witlyCompareNewCode() async {
        guard witlyUnclearCode != nil, !witlyIsMakingCode, !witlyIsSettingUp else { return }
        _ = await witlySettleNewCode()
    }
    
    /// By itself, when the app was opened and when the connection is back.
    func witlyLookForNewCode() {
        Task { [weak self] in
            await self?.witlyCompareNewCode()
        }
    }
    
    private enum WitlySettled {
        case taken, notTaken
        /// The server still doesn't answer.
        case unclear
    }
    
    /// One at a time: the page asks when somebody taps, and the app does by itself.
    private func witlySettleNewCode() async -> WitlySettled {
        if let witlySettling {
            return await witlySettling.value
        }
        let settling = Task { await witlyAskAboutNewCode() }
        witlySettling = settling
        defer { witlySettling = nil }
        let settled = await settling.value
        if settled == .unclear {
            witlyAskAgain()
        }
        return settled
    }
    
    /// For the tests.
    var witlyAskAgainTime = Duration.seconds(5)
    @CancellableTask private var witlyAskingAgain: Task<Void, Never>?
    
    /// The app may not notice a connection that was gone only for a moment, and then nothing would say that it is back. Each time it waits longer,
    /// up to a minute. It only reads, and iOS stops it while the app isn't open.
    private func witlyAskAgain() {
        guard witlyAskingAgain == nil else { return }
        witlyAskingAgain = Task { [weak self, witlyAskAgainTime] in
            var time = witlyAskAgainTime
            while !Task.isCancelled {
                try? await Task.sleep(for: time)
                guard !Task.isCancelled, self?.witlyUnclearCode != nil else { break }
                await self?.witlyCompareNewCode()
                time = min(time * 2, max(time, .seconds(60)))
            }
            self?.witlyAskingAgain = nil
        }
    }
    
    /// The comparison only reads. After a restart the phone still has the code that was sent.
    private func witlyAskAboutNewCode() async -> WitlySettled {
        guard let unclear = witlyUnclearCode else { return .notTaken }
        let staged = witlyStagedCodes.map { $0() } ?? []
        var isCertain = staged != nil // Without them nobody knows what was sent.
        for code in Set((staged ?? []) + [pendingRecoveryKey?.toBase58()].compactMap(\.self)) {
            switch await witlyCheckCode?(code) ?? .outdated {
            case .works:
                await witlyTake(code, unclear)
                return .taken
            case .outdated:
                continue
            case .unknown, .notConnected:
                isCertain = false
            }
        }
        guard isCertain else { return .unclear }
        MXLog.info("The server hasn't taken the new recovery key")
        witlyBackupChoice?.setUnclearCode(nil)
        recoveryStateSubject.send(recoveryStateSubject.value) // What was known before counts again.
        return .notTaken
    }
    
    /// Nobody has seen it yet. That is remembered first, as the app can be closed any time.
    private func witlyTake(_ code: String, _ unclear: WitlyUnclearCode) async {
        MXLog.info("The server had taken the new recovery key")
        await witlyReportCode?(unclear)
        await witlyKeepCode?(code)
        (witlyTakenCode, witlyUnseenCode, pendingRecoveryKey, witlyUnfinishedCode) = (code, unclear, nil, nil)
        witlyBackupChoice?.setUnclearCode(nil)
        witlyBackupHasCode() // WITLY SEAM (lost-backup)
        try? await encryption.recover(recoveryKey: code) // So that the SDK knows it too. It imports what this phone has anyway.
        recoveryStateSubject.send(WitlyFirstDeviceRecovery.map(encryption.recoveryState()))
    }
    
    /// The one that somebody has typed or sees now.
    private func witlyKeepSeenCode(_ code: String) async {
        await witlyKeepCode?(code)
        witlyUnseenCode = nil
        await witlyReportCode?(nil)
        witlyBackupChoice?.setUnclearCode(nil)
        witlyBackupHasCode() // WITLY SEAM (lost-backup)
    }
    
    // MARK: -
    
    func generateRecoveryKey(withPassphrase passphrase: String?) async -> Result<String, SecureBackupControllerError> {
        let key = passphrase.map { SecretStorageKey.newFromPassphrase(passphrase: $0) } ?? SecretStorageKey()
        return await enableRecovery(with: key)
    }
    
    func confirmRecoveryKey(_ key: String) async -> Result<Void, SecureBackupControllerError> {
        MXLog.info("Confirming recovery key")
        return await witlyEnter(key) // WITLY SEAM (kept-code)
    }
    
    func checkRecoveryKey(_ key: String) async -> Result<Void, SecureBackupControllerError> {
        MXLog.info("Checking recovery key")
        return await witlyEnter(key) // WITLY SEAM (kept-code)
    }
    
    // MARK: - WITLY SEAM (kept-code)
    
    /// A typed code. In place of Element's `recoverAndFixBackup` this only reads first, and then `restoreMissingBackup` puts right what is missing.
    private func witlyEnter(_ key: String) async -> Result<Void, SecureBackupControllerError> {
        if let error = await witlyOpen(with: key) {
            MXLog.info("The recovery key didn't work: \(error)")
            return .failure(error)
        }
        await witlyKeepSeenCode(key)
        witlyOpenedRecovery()
        recoveryStateSubject.send(recoveryStateSubject.value) // The code isn't in doubt any more, and a missing backup can count as lost now.
        return .success(())
    }
    
    /// - Returns: why it didn't work.
    private func witlyOpen(with key: String) async -> SecureBackupControllerError? {
        let isOpen = await witlyRecover(with: key)
        if !isOpen {
            // The SDK also says no when the key of the backup is missing or doesn't fit. Only a code that is surely right goes on.
            let result = await witlyCheckCode?(key) ?? .outdated
            guard result == .works else { return await witlyError(result, for: key) }
        }
        
        switch await witlyRestoreBackup(with: key) {
        case .restored, .backupExists:
            guard !isOpen else { return nil }
            return await witlyRecover(with: key) ? nil : witlyWhyNot(key)
        case .keyUnknown:
            return .witlyBackupStaysClosed
        case .keyNotStored:
            return .witlyCodeUnclear
        case .backupsDisabled, nil:
            // What the code opens is open. If the backup is missing still, the pages about a lost one say so.
            return isOpen ? nil : await witlyWhyNot(key)
        }
    }
    
    private func witlyRecover(with key: String) async -> Bool {
        do {
            try await encryption.recover(recoveryKey: key)
            return true
        } catch {
            MXLog.info("Failed recovering with error: \(error)")
            return false
        }
    }
    
    /// It returns only once every key is uploaded, which can take long. So nobody waits for that, and it goes on behind the page.
    private static let witlyRestoreTimeout: Duration = .seconds(15)
    private var witlyRestoring: (key: String, task: Task<MissingBackupOutcome?, Never>)?
    /// A right code whose backup isn't in order yet, only in memory. Typing it again does the same.
    private var witlyUnfinishedCode: String?
    
    /// - Returns: nil after an error, or when it takes long.
    private func witlyRestoreBackup(with key: String) async -> MissingBackupOutcome? {
        let task = witlyRestoring.flatMap { $0.key == key ? $0.task : nil } ?? Task { await witlyRestore(with: key) }
        witlyRestoring = (key, task)
        return try? await ExpiringTaskRunner { await task.value }.run(timeout: Self.witlyRestoreTimeout)
    }
    
    private func witlyRestore(with key: String) async -> MissingBackupOutcome? {
        witlyUnfinishedCode = key
        var outcome = await witlyRestoreOnce(with: key)
        if outcome == nil || outcome == .keyNotStored {
            outcome = await witlyRestoreOnce(with: key) // The SDK doesn't repeat what it sends, as it has to look again first.
        }
        if witlyRestoring?.key == key {
            witlyRestoring = nil
        }
        guard let outcome, outcome != .keyNotStored else { return outcome }
        guard witlyUnfinishedCode == key else { return outcome } // Another code counts by now.
        witlyUnfinishedCode = nil
        if [.restored, .backupExists].contains(outcome) {
            witlyBackupHasCode()
            if encryption.backupState() == .enabled {
                witlyBackupIsCertain?()
            }
        }
        return outcome
    }
    
    private func witlyRestoreOnce(with key: String) async -> MissingBackupOutcome? {
        do {
            let outcome = try await encryption.restoreMissingBackup(recoveryKey: key)
            MXLog.info("Looked for a missing key backup: \(outcome)")
            return outcome
        } catch {
            MXLog.error("Failed looking for a missing key backup with error: \(error)")
            return nil
        }
    }
    
    /// By itself, once the connection is back.
    private func witlyFinishBackup() {
        guard let key = witlyUnfinishedCode, witlyRestoring == nil else { return }
        Task { [weak self] in
            // Another phone can have changed the code meanwhile.
            guard let result = await self?.witlyCheckCode?(key), let self, witlyUnfinishedCode == key else { return }
            switch result {
            case .works: _ = await witlyRestoreBackup(with: key)
            case .outdated: witlyUnfinishedCode = nil
            case .unknown, .notConnected: break
            }
        }
    }
    
    /// WITLY SEAM (new-code): the SDK reports a lost connection as it does a wrong key, at each of its steps. So a key is only wrong if the server's
    /// description of the right one says so.
    private func witlyWhyNot(_ key: String) async -> SecureBackupControllerError {
        await witlyError(witlyCheckCode?(key) ?? .outdated, for: key)
    }
    
    private func witlyError(_ result: WitlyRecoveryCodeCheck.Result, for key: String) async -> SecureBackupControllerError {
        switch result {
        case .outdated: await witlyIsReplaced?(key) == true ? .witlyCodeReplaced : .failedConfirmingRecoveryKey
        case .notConnected: .witlyNotConnected
        case .works, .unknown: .witlyCodeUnclear
        }
    }
    
    // MARK: -
    
    func waitForKeyBackupUpload(uploadStateSubject: CurrentValueSubject<SecureBackupSteadyState, Never>) async -> Result<Void, SecureBackupControllerError> {
        do {
            MXLog.info("Waiting for backup upload steady state")
            try await encryption.waitForBackupUploadSteadyState(progressListener: SDKListener.onMainActor { state in
                let uploadState: SecureBackupSteadyState = switch state {
                case .waiting: .waiting
                case .uploading(let backedUpCount, let totalCount): .uploading(uploadedKeyCount: Int(backedUpCount), totalKeyCount: Int(totalCount))
                case .error: .error
                case .done: .done
                }
                
                uploadStateSubject.send(uploadState)
            })
            return .success(())
        } catch let error as SteadyStateError {
            MXLog.error("Failed waiting for backup upload steady state with error: \(error)")
            
            switch error {
            case .BackupDisabled:
                // WITLY SEAM (own-devices): the last upload showed that the backup is gone, so the keys are only on this phone.
                MXLog.error("Key backup disabled.")
                return .failure(.failedUploadingForBackup)
            case .Connection, .Lagged:
                MXLog.error("Key backup upload failure: \(error)")
                return .failure(.failedUploadingForBackup)
            }
        } catch {
            MXLog.error("Unknown key backup upload failure")
            return .failure(.failedUploadingForBackup)
        }
    }
    
    // MARK: - Private
    
    private func enableRecovery(with key: SecretStorageKey) async -> Result<String, SecureBackupControllerError> {
        guard !witlyIsSettingUp else { return .failure(.failedGeneratingRecoveryKey) } // WITLY SEAM (first-device)
        let witlyHasFailed = Mutex(false) // WITLY SEAM (log-out question)
        // WITLY SEAM (new-code)
        var witlyHasSent = false
        let witlyHadCode = recoveryStateSubject.value == .enabled || witlyIsBackupLost == true // That one starts a lost backup again.
        // WITLY SEAM (lost-backup)
        witlyIsMakingCode = true
        defer { witlyIsMakingCode = false }
        
        do {
            if recoveryState.value == .disabled {
                MXLog.info("Enabling recovery")
            } else {
                MXLog.info("Resetting recovery key")
            }
            
            // WITLY SEAM (backup-off): the SDK may take a deleted backup for a working one, and the key would open nothing. It
            // forgets that one only once a new one is made. If another device's backup is there instead, this fails.
            let isBackupOnServer = witlyBackupChoice == nil ? true : try await encryption.backupExistsOnServer()
            // WITLY SEAM (new-code): first on the phone, as the app can be closed before it hears that the server has taken it. Without that it isn't sent.
            guard await witlyStageCode?(key.toBase58()) != false else { return .failure(.failedGeneratingRecoveryKey) }
            witlyBackupChoice?.setUnclearCode(witlyHadCode ? .replacesOld : .first)
            witlyHasSent = true
            if let witlyBackupChoice, !isBackupOnServer || witlyIsBackupLeftOver || witlyBackupChoice.isWithoutCode() {
                // WITLY SEAM (lost-backup): an earlier try got as far as the backup, and the SDK makes no second one.
                let isMade = isBackupOnServer && witlyBackupChoice.isWithoutCode() && encryption.backupState() == .enabled
                if !isMade {
                    try await witlyMakeBackup(witlyBackupChoice)
                }
            }
            
            let keyUploadErrored = Mutex(false)
            // Note: `enableRecovery` also handles the reset case (equivalent to `resetRecoveryKey`).
            // Despite the name, it is the correct call for both initial setup and key rotation.
            let recoveryKey = try await encryption.enableRecovery(waitForBackupsToUpload: false, key: key, progressListener: SDKListener.onMainActor { [weak self] state in
                guard let self else { return }
                
                switch state {
                case .starting, .creatingBackup, .creatingRecoveryKey, .backingUp:
                    guard !witlyHasFailed.withLock(\.self) else { return } // WITLY SEAM (log-out question): this can arrive after the error.
                    recoveryStateSubject.send(.settingUp)
                case .done:
                    recoveryStateSubject.send(.enabled)
                case .roomKeyUploadError:
                    MXLog.error("Failed enabling recovery: room key upload error")
                    keyUploadErrored.withLock { $0 = true }
                }
            })
            
            // WITLY SEAM (kept-code): from here on only this key works, also when uploading the messages' keys failed.
            witlyUnfinishedCode = nil // That one opens nothing any more.
            await witlyKeepSeenCode(recoveryKey)
            recoveryStateSubject.send(recoveryStateSubject.value) // The code isn't in doubt any more.
            
            return keyUploadErrored.withLock { $0 } ? .failure(.failedGeneratingRecoveryKey) : .success(recoveryKey)
        } catch {
            MXLog.error("Failed enabling recovery with error: \(error)")
            let witlyIsUnclear = Self.witlyIsWithoutAnswer(error) // WITLY SEAM (new-code)
            // WITLY SEAM (log-out question): back to what it really is, or it is being set up for good.
            witlyHasFailed.withLock { $0 = true }
            recoveryStateSubject.send(WitlyFirstDeviceRecovery.map(encryption.recoveryState()))
            // WITLY SEAM (lost-backup)
            witlyIsMakingCode = false
            if !witlyHoldBackupWithoutCode(), witlyIsBackupMissing == true, !witlyIsUnclear {
                _ = await witlyIsBackupOnServer() // Another phone can have made one meanwhile. The notice goes then.
            }
            
            // WITLY SEAM (new-code)
            guard !witlyIsUnclear else {
                guard witlyHasSent else { return .failure(.witlyNotConnected) }
                witlyAskAgain()
                return .failure(.witlyAnswerLost)
            }
            // The SDK asks the server once more after the key counts already, and that can be what was refused.
            guard witlyHasSent else { return .failure(.failedGeneratingRecoveryKey) }
            return switch await witlySettleNewCode() {
            case .taken: .success(key.toBase58())
            case .notTaken: .failure(.failedGeneratingRecoveryKey)
            case .unclear: .failure(.witlyAnswerLost)
            }
        }
    }
    
    /// WITLY SEAM (lost-backup): in place of a lost one. Without a code from before the pages only say that there is none.
    private func witlyMakeBackup(_ choice: WitlyBackupChoice) async throws {
        choice.setIsWithoutCode(recoveryStateSubject.value != .disabled)
        do {
            try await encryption.enableBackups()
        } catch {
            // Without an answer the server can have made it. Once it says that it has one already, that one's code opens it.
            if !Self.witlyIsWithoutAnswer(error) {
                choice.setIsWithoutCode(false)
            }
            throw error
        }
    }
    
    /// WITLY SEAM (new-code): a server that refuses has answered.
    private static func witlyIsWithoutAnswer(_ error: Error) -> Bool {
        switch error {
        case ClientError.Generic, RecoveryError.Client(.Generic), RecoveryError.SecretStorage: true
        default: false
        }
    }
    
    private func updateBackupStateFromRemote(retry: Bool = true) {
        remoteBackupStateTask = Task { [weak self] in
            guard let self else { return }
            
            do {
                MXLog.info("Checking if backup exists on the server")
                let backupExists = try await self.encryption.backupExistsOnServer()
                
                if Task.isCancelled {
                    return
                }
                
                if !backupExists {
                    keyBackupStateSubject.send(.unknown)
                }
                witlyServerHasBackup(backupExists) // WITLY SEAM (log-out question)
            } catch {
                MXLog.error("Failed retrieving remote backup state with error: \(error)")
                
                if retry {
                    updateBackupStateFromRemote(retry: false)
                }
            }
        }
    }
}
