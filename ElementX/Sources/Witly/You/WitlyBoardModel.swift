//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What the Board says about each setting, and what needs the user. Whatever couldn't be found out isn't claimed.
@Observable
final class WitlyBoardModel {
    enum Need: Hashable, Identifiable {
        case reconnect(WitlyPlatform)
        case finishSetup(WitlyPlatform)
        /// There is no recovery code yet, or the user hasn't kept it yet.
        case saveCode
        /// There is one, but this phone doesn't have it.
        case enterCode
        /// Witly made one, but could not make sure that it is saved.
        case checkCode
        /// The server has lost the backup, and a new code starts it again.
        case newCode
        /// The same, and the code from before does that, or there never was one.
        case startBackup
        /// Nobody has seen it yet, and the one from before no longer works.
        case saveUnseenCode
        
        var id: Self {
            self
        }
    }
    
    enum Apps: Equatable {
        case checking
        case unavailable
        case known([WitlyPlatform: WitlyPlatformStatus])
    }
    
    enum Notifications {
        case on
        case off
        /// The iPhone doesn't let Witly show any.
        case blocked
    }
    
    private enum RecoveryCode: Equatable {
        case unknown
        case saved
        case missing
        case notOnThisPhone
        case notConfirmed
        case backupLost(WitlyLostBackup)
    }
    
    private(set) var profile: UserProfile
    /// What the server said last.
    private var answeredApps = Apps.checking
    private var neverLinkedApps: Set<WitlyPlatform> = []
    /// Of the apps in the last answer. An app that is removed and connected anew gets another.
    private(set) var bridgeIDs: [WitlyPlatform: String] = [:]
    private var appsWithChats: Set<WitlyPlatformIdentity> = []
    private(set) var notifications = Notifications.on
    private(set) var mutedCount = 0
    /// Nil until the server has said who is blocked.
    private(set) var blockedCount: Int?
    private(set) var lockName = ""
    private var hasLock = false
    private var recoveryCode = RecoveryCode.unknown
    /// Matrix also calls recovery set up where this phone has no code that works, and then nothing may say that it is saved.
    private var savedCopy = WitlySavedRecoveryCode.Copy.unknown
    /// Whether the user has the code somewhere else too.
    private var codeReminder = WitlyCodeReminder.Status.kept
    private(set) var deviceCount: Int?
    
    @ObservationIgnored let mediaProvider: MediaProviderProtocol?
    @ObservationIgnored private let clientProxy: ClientProxyProtocol
    @ObservationIgnored private let userSettings: UserSettings
    @ObservationIgnored private let appLockService: AppLockServiceProtocol
    @ObservationIgnored private let notificationCenter: UserNotificationCenterProtocol
    @ObservationIgnored private let platformsService: WitlyPlatformsService
    @ObservationIgnored private let sharedCredits: WitlyCredits
    @ObservationIgnored private let devicesService: WitlyDevicesService
    @ObservationIgnored private let appsInterval: Duration
    @ObservationIgnored private let recentConnections: WitlyRecentConnections
    @ObservationIgnored private let recoverySaveCheck: WitlyRecoverySaveCheck
    @ObservationIgnored private let checkSavedCopy: () async -> WitlySavedRecoveryCode.Copy
    @ObservationIgnored private let securityState: CurrentValuePublisher<SessionSecurityState, Never>
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    init(userSession: UserSessionProtocol, appLockService: AppLockServiceProtocol,
         notificationCenter: UserNotificationCenterProtocol, platformsService: WitlyPlatformsService,
         credits: WitlyCredits, devicesService: WitlyDevicesService, appsInterval: Duration = .seconds(10),
         recentConnections: WitlyRecentConnections = .shared, recoverySaveCheck: WitlyRecoverySaveCheck,
         codeReminder: WitlyCodeReminder? = nil,
         checkSavedCopy: @escaping () async -> WitlySavedRecoveryCode.Copy) {
        clientProxy = userSession.clientProxy
        mediaProvider = userSession.mediaProvider
        profile = userSession.clientProxy.userProfilePublisher.value
        userSettings = userSession.userSettings
        self.appLockService = appLockService
        self.notificationCenter = notificationCenter
        self.platformsService = platformsService
        sharedCredits = credits
        self.devicesService = devicesService
        self.appsInterval = appsInterval
        self.recentConnections = recentConnections
        self.recoverySaveCheck = recoverySaveCheck
        self.checkSavedCopy = checkSavedCopy
        securityState = userSession.sessionSecurityStatePublisher
        // Before the code can show as saved.
        self.codeReminder = codeReminder?.status.value ?? .kept
        updateFromPhone()
        
        clientProxy.userProfilePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.profile = $0 }
            .store(in: &cancellables)
        securityState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateRecoveryCode($0) }
            .store(in: &cancellables)
        clientProxy.secureBackupController.keyBackupState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                updateRecoveryCode(securityState.value)
            }
            .store(in: &cancellables)
        codeReminder.statuses
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.codeReminder = $0 }
            .store(in: &cancellables)
        clientProxy.witlyAppsWithChats
            .sink { [weak self] in self?.appsWithChats = $0 }
            .store(in: &cancellables)
        clientProxy.ignoredUsersPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.blockedCount = $0?.count }
            .store(in: &cancellables)
    }
    
    // MARK: - What needs the user
    
    /// The recovery code first, then apps that stopped, then those that never finished. The backend doesn't say how long an
    /// app has been stopped, so several of them are in the order that apps always have.
    var needs: [Need] {
        let code: [Need] = switch recoveryCode {
        case .missing: [.saveCode]
        case .notOnThisPhone: [.enterCode]
        // It leads to the recovery page, where the key can be changed. The inbox offers no way there, so that nobody replaces a
        // key without meaning to. The Board may: the page is in the settings anyway, Witly's own try is over, and entering or
        // changing the key there is all that the user can do about it. That key is then saved, which ends the doubt.
        case .notConfirmed: [.checkCode]
        case .backupLost(let lostBackup): [lostBackup == .unsure ? .newCode : .startBackup]
        // Not for a code that this phone can't show.
        case .saved: codeReminder.showsRow && savedCopy != .missing ? [codeReminder.endsOldCode ? .saveUnseenCode : .saveCode] : []
        case .unknown: []
        }
        return code + platforms(.disconnected).map(Need.reconnect) + platforms(.needsAttention).map(Need.finishSetup)
    }
    
    // MARK: - The tiles
    
    /// Which of them stopped is decided in the same place as for Chats, Connected apps and Flirting.
    var apps: Apps {
        guard case .known(let statuses) = answeredApps else { return answeredApps }
        return .known(WitlyAppsReport.statuses(statuses, appsWithChats: appsWithChats, neverLinked: neverLinkedApps,
                                               recentConnections: recentConnections))
    }
    
    /// The apps that are certainly set up, however they are doing.
    var shownApps: [WitlyPlatform] {
        guard case .known(let statuses) = apps else { return [] }
        return WitlyPlatform.allCases.filter { platform in
            statuses[platform].map { ![.notConfigured, .readyToLink, .checking, .unknown].contains($0) } ?? false
        }
    }
    
    /// Certain for every app. One that is only being set up or removed isn't connected either, and one that stopped is set up.
    var hasNoApps: Bool {
        guard case .known(let statuses) = apps else { return false }
        return statuses.values.allSatisfy { [.notConfigured, .readyToLink, .settingUp, .removing].contains($0) }
    }
    
    var appsText: String {
        switch apps {
        case .checking:
            UntranslatedL10n.screenWitlyPlatformsDescriptionChecking
        case .unavailable:
            UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown
        case .known(let statuses):
            if let stopped = platforms(.disconnected).first {
                UntranslatedL10n.screenWitlySettingsAppStopped(stopped.name)
            } else if !platforms(.needsAttention).isEmpty {
                UntranslatedL10n.screenWitlySettingsAppSetupNeeded
            } else if statuses.values.contains(.unknown) {
                UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown
            } else if hasNoApps {
                UntranslatedL10n.screenWitlySettingsAppsNone
            } else if !statuses.values.contains(where: \.isConnected) {
                UntranslatedL10n.screenWitlySettingsAppsReconnecting
            } else {
                UntranslatedL10n.screenWitlySettingsAppsConnected(statuses.values.count(where: \.isConnected))
            }
        }
    }
    
    var notificationsText: String {
        let state = switch notifications {
        case .on: UntranslatedL10n.screenWitlySettingsOn
        case .off: UntranslatedL10n.screenWitlySettingsOff
        case .blocked: UntranslatedL10n.screenWitlySettingsBlocked
        }
        return Self.joined(state, mutedCount > 0 ? UntranslatedL10n.screenWitlySettingsMutedCount(mutedCount) : nil)
    }
    
    /// Whether there is a lock, and what is certain about the recovery code. A code in doubt takes the place of both.
    var privacyText: String {
        let code: String? = switch recoveryCode {
        case .saved: savedCopy == .works && codeReminder.isKept == true ? UntranslatedL10n.screenWitlySecurityCodeSaved : nil
        case .missing, .notOnThisPhone, .backupLost: UntranslatedL10n.screenWitlySettingsCodeNeeded
        case .unknown, .notConfirmed: nil
        }
        guard recoveryCode != .notConfirmed else { return UntranslatedL10n.screenWitlySettingsCodeNotConfirmed }
        return Self.joined(hasLock ? UntranslatedL10n.screenWitlySettingsLockOn : UntranslatedL10n.screenWitlySettingsLockOff, code)
    }
    
    /// Between the two things a tile says.
    static let separator = " · "
    
    static func joined(_ parts: String?...) -> String {
        joined(parts.compactMap(\.self))
    }
    
    static func joined(_ parts: some Sequence<String>) -> String {
        parts.joined(separator: separator)
    }
    
    /// The user's name, "Account" and their devices. Whatever isn't known is left out, so the first is never an ID.
    var accountTexts: [String] {
        let name = profile.displayName.flatMap { $0.isBlank ? nil : $0 }
        return [name, WitlySetting.account.title, devicesText].compactMap(\.self)
    }
    
    // MARK: - The rows
    
    /// The same as everywhere in the app.
    var credits: WitlyCreditsState {
        sharedCredits.state
    }
    
    var creditsText: String? {
        credits.remainingPercentage.map { UntranslatedL10n.screenWitlyAccountCreditsPercentRemaining($0) }
    }
    
    /// Under the title, when a number alone wouldn't say it.
    var creditsNote: String? {
        switch credits {
        case .unavailable: UntranslatedL10n.screenWitlyAccountCreditsUnavailable
        case .noAllocation: UntranslatedL10n.screenWitlyAccountCreditsNoAllocation
        case .available where credits.isExhausted: UntranslatedL10n.screenWitlyAccountCreditsExhausted
        case .available, .loading: nil
        }
    }
    
    var devicesText: String? {
        deviceCount.map { $0 == 1 ? UntranslatedL10n.screenWitlySettingsOneDevice : UntranslatedL10n.screenWitlySettingsDeviceCount($0) }
    }
    
    // MARK: - Privacy and lock
    
    var recoveryCodeText: String? {
        switch recoveryCode {
        case .saved:
            switch savedCopy {
            case .missing: UntranslatedL10n.screenWitlySettingsRecoveryNotHere
            case .works, .unknown:
                switch codeReminder.isKept {
                case true: savedCopy == .works ? UntranslatedL10n.screenWitlySettingsCodeSaved : nil
                case false: UntranslatedL10n.screenWitlySettingsCodeNotSavedYet
                default: nil
                }
            }
        case .missing: UntranslatedL10n.screenWitlySettingsCodeNotSaved
        case .notOnThisPhone: UntranslatedL10n.screenWitlySettingsCodeNeeded
        case .notConfirmed: UntranslatedL10n.screenWitlySettingsRecoveryNotConfirmed
        case .backupLost(let lostBackup): lostBackup == .unsure ? UntranslatedL10n.screenWitlySettingsNewCodeNeeded : UntranslatedL10n.screenWitlySettingsCodeNeeded
        case .unknown: nil
        }
    }
    
    var blockedText: String? {
        blockedCount.map { $0 == 0 ? UntranslatedL10n.screenWitlySettingsNone : String($0) }
    }
    
    // MARK: - Loading
    
    /// For as long as the Board shows. While an app's state isn't known, as without a connection, it asks for the apps again,
    /// until the task is cancelled.
    func keepCurrent() async {
        await refresh()
        while !Task.isCancelled {
            try? await Task.sleep(for: appsInterval)
            if !Task.isCancelled, isAnAppUnknown {
                await refreshApps()
            }
        }
    }
    
    /// Every time the Board appears, as the user may just have changed something. What it said before stays until the answer comes.
    func refresh() async {
        updateFromPhone()
        notifications = await notificationState()
        
        async let bridges = try? platformsService.bridgeList()
        async let devices = try? devicesService.devices()
        async let creditsLoaded: Void = sharedCredits.loadIfNeeded()
        async let copyChecked: Void = refreshSavedCopy()
        let (list, count, _) = await (bridges, devices?.count, creditsLoaded)
        // The user opened a page meanwhile. That says nothing about the server, and this runs again when they are back.
        guard !Task.isCancelled else { return }
        answeredApps = list.map { .known(statuses(in: $0)) } ?? .unavailable
        neverLinkedApps = list?.neverLinkedPlatforms() ?? []
        bridgeIDs = list?.bridgeIDs() ?? [:]
        deviceCount = count
        await copyChecked
    }
    
    /// Without an answer the last one stays.
    func refreshApps() async {
        let list = try? await platformsService.bridgeList()
        guard !Task.isCancelled else { return }
        guard let list else {
            if answeredApps == .checking {
                answeredApps = .unavailable
            }
            return
        }
        answeredApps = .known(statuses(in: list))
        neverLinkedApps = list.neverLinkedPlatforms()
        bridgeIDs = list.bridgeIDs()
    }
    
    func refreshSavedCopy() async {
        let copy = await checkSavedCopy()
        guard !Task.isCancelled else { return }
        savedCopy = copy
    }
    
    /// The page about them opened.
    func refreshCredits() async {
        await sharedCredits.refresh()
    }
    
    /// After one was signed out.
    func refreshDevices() async {
        guard let devices = try? await devicesService.devices(), !Task.isCancelled else { return }
        deviceCount = devices.count
    }
    
    /// Shows that it is asking again.
    func retryCredits() async {
        await sharedCredits.retry()
    }
    
    /// What needs no answer from anywhere.
    func updateFromPhone() {
        hasLock = appLockService.isEnabled
        lockName = if !hasLock {
            UntranslatedL10n.screenWitlySettingsOff
        } else if appLockService.biometricUnlockEnabled, appLockService.biometryType != .none {
            appLockService.biometryType.localizedString
        } else {
            UntranslatedL10n.screenWitlySettingsPin
        }
        updateRecoveryCode(securityState.value)
        // Witly's technical chats are muted by Witly itself.
        mutedCount = clientProxy.staticRoomSummaryProvider.roomListPublisher.value.count { $0.isMuted && $0.isWitlyCustomerVisible }
    }
    
    // MARK: - Private
    
    private func notificationState() async -> Notifications {
        guard userSettings.account.enableNotifications else { return .off }
        return switch await notificationCenter.authorizationStatus() {
        case .denied: .blocked
        case .notDetermined: .off
        default: .on
        }
    }
    
    private var isAnAppUnknown: Bool {
        guard case .known(let statuses) = apps else { return true }
        return statuses.values.contains(.unknown)
    }
    
    private func platforms(_ status: WitlyPlatformStatus) -> [WitlyPlatform] {
        guard case .known(let statuses) = apps else { return [] }
        return WitlyPlatform.allCases.filter { statuses[$0] == status }
    }
    
    /// One that was just connected counts as such, though the backend may not know yet.
    private func statuses(in list: WitlyBridgeList) -> [WitlyPlatform: WitlyPlatformStatus] {
        var statuses = list.statuses()
        for (platform, status) in statuses {
            statuses[platform] = recentConnections.apply(to: status, of: platform)
        }
        return statuses
    }
    
    private func updateRecoveryCode(_ security: SessionSecurityState) {
        // The check goes first, as in the inbox: Matrix may call it set up though nobody has the code.
        recoveryCode = switch (recoverySaveCheck.state, security.verificationState, security.recoveryState) {
        case (.notConfirmed, _, _): .notConfirmed
        case (.backupLost, _, _): .backupLost(recoverySaveCheck.lostBackup ?? .unsure)
        // Nothing is said about a code that the user doesn't want.
        case (.settingUp, _, _), (.switchedOff, _, _): .unknown
        // Without a backup it opens nothing.
        case (.settled, _, .enabled): clientProxy.secureBackupController.keyBackupState.value == .unknown ? .unknown : .saved
        case (.settled, .verified, .disabled): .missing
        case (.settled, .verified, .incomplete): .notOnThisPhone
        case (.settled, _, _): .unknown
        }
    }
}
