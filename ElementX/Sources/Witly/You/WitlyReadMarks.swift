//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Whether others see what the user has read, and that they type, in all their chat apps and on all their devices. The server
/// keeps it and sees to it. The app sends read marks and typing notices as ever, whatever this says.
nonisolated struct WitlyReadMarks: Decodable, Equatable, Sendable {
    let reads: Bool
    let typing: Bool
    /// The apps that don't follow it yet, as the server names them.
    let waiting: [String]
    
    /// One switch stands for both, so it is off only when nothing is told.
    var isOn: Bool {
        reads || typing
    }
}

nonisolated protocol WitlyReadMarksService: Sendable {
    func readMarks() async throws -> WitlyReadMarks
    /// Sets both. It is saved also when an app doesn't follow yet.
    func setReadMarks(_ isOn: Bool) async throws -> WitlyReadMarks
}

nonisolated extension AGChatAPIClient: WitlyReadMarksService {
    func readMarks() async throws -> WitlyReadMarks {
        try await request("/account/read-marks", method: "GET")
    }
    
    func setReadMarks(_ isOn: Bool) async throws -> WitlyReadMarks {
        try await request("/account/read-marks", method: "PUT", body: ["reads": isOn, "typing": isOn])
    }
}

/// The switch "Show when I read and type".
@Observable
final class WitlyReadMarksModel {
    /// Under the switch.
    enum Line: Equatable {
        case on(withInstagram: Bool)
        case off(withInstagram: Bool)
        /// The server takes long to answer a change.
        case sending(on: Bool)
        case switching(on: Bool, [WitlyPlatform])
        case offline
        case failed
    }
    
    /// What the user has just chosen, until the server has answered.
    private var wanted: Bool?
    private var answer: WitlyReadMarks?
    /// From an earlier start of the app.
    private var lastKnown: Bool?
    private var hasBeenOff: Bool
    private(set) var isUnreachable = false
    /// The server has answered, or failed to, since the page opened or the app came to the front. What it said before may be wrong by now.
    private var hasNews = false
    private(set) var hasFailed = false
    /// The server is from before this switch.
    private(set) var isMissing = false
    
    /// An answer to the last change has taken longer than `patience`.
    private var isSlow = false
    /// The apps, as the server names them, that haven't followed since it was switched on here.
    private var switchingOn: Set<String> = []
    /// The apps that have followed since it was last off, each with the ID of its bridge then. An app that is connected anew gets another.
    private var confirmedOff: [WitlyPlatform: String] = [:]
    private var bridgeIDs: [WitlyPlatform: String] = [:]
    
    @ObservationIgnored private var connectedApps: Set<WitlyPlatform> = []
    @ObservationIgnored private var isOnPage = false
    @ObservationIgnored private var changeCount = 0
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var slowTimer: Task<Void, Never>?
    @ObservationIgnored private let service: WitlyReadMarksService
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let interval: Duration
    @ObservationIgnored private let patience: Duration
    @ObservationIgnored private let notificationCenter: NotificationCenter
    @ObservationIgnored private let lastKnownKey: String
    @ObservationIgnored private let hasBeenOffKey: String
    
    /// Nil if it was never known on this phone.
    var isOn: Bool? {
        wanted ?? answer?.isOn ?? lastKnown
    }
    
    var canChange: Bool {
        isOn != nil && !isUnreachable
    }
    
    /// - Parameters:
    ///   - defaults: where the last state is kept, nil for nowhere.
    ///   - interval: how long to wait before asking again.
    ///   - patience: how long a change may take before the line says that it is on its way.
    ///   - notificationCenter: says when the app goes to the background and comes back.
    init(userID: String, service: WitlyReadMarksService, defaults: UserDefaults? = .standard, interval: Duration = .seconds(15),
         patience: Duration = .seconds(1), notificationCenter: NotificationCenter = .default) {
        self.service = service
        self.defaults = defaults
        self.interval = interval
        self.patience = patience
        self.notificationCenter = notificationCenter
        lastKnownKey = "witly.readMarks.isOn.\(userID)"
        hasBeenOffKey = "witly.readMarks.hasBeenOff.\(userID)"
        lastKnown = defaults?.object(forKey: lastKnownKey) as? Bool
        hasBeenOff = defaults?.bool(forKey: hasBeenOffKey) ?? false
        confirmedOff = defaults.map(Self.savedConfirmedOff) ?? [:]
    }
    
    /// Whether the page has the switch: only with an app, and not before that is known, so that it doesn't come and go.
    func isShown(for apps: WitlyBoardModel.Apps, hasNoApps: Bool) -> Bool {
        !isMissing && !hasNoApps && apps != .checking
    }
    
    /// Nil while nothing is certain: until the server has answered this time, also in the first second after a change, or if it is
    /// off and the server names an app that this version doesn't know.
    func line(for apps: WitlyBoardModel.Apps) -> Line? {
        if let wanted {
            return isSlow ? .sending(on: wanted) : nil
        }
        guard hasNews else { return nil }
        if isUnreachable {
            return .offline
        }
        if hasFailed {
            return .failed
        }
        guard let answer else { return nil }
        var statuses = [WitlyPlatform: WitlyPlatformStatus]()
        if case .known(let known) = apps {
            statuses = known
        }
        // A stopped app tells nobody anything, and after a start not before it knows the choice.
        let stopped = WitlyPlatform.allCases.filter { statuses[$0] == .disconnected }.map(\.service.rawValue)
        // An app may also just not answer for a moment, and then nothing has changed there.
        let waiting = answer.waiting.filter { !stopped.contains($0) && (answer.isOn ? switchingOn.contains($0) : !isConfirmedOff($0)) }
        let named = WitlyPlatform.allCases.filter { waiting.contains($0.service.rawValue) }
        if !named.isEmpty {
            return .switching(on: answer.isOn, named)
        }
        guard waiting.isEmpty || answer.isOn else { return nil }
        let hasInstagram = statuses[.instagram].map { $0.isConnected || $0 == .interrupted } ?? false
        return answer.isOn ? .on(withInstagram: hasInstagram && hasBeenOff) : .off(withInstagram: hasInstagram)
    }
    
    /// For as long as the page shows, until the task is cancelled. It asks again and again, as the choice can change on another phone,
    /// and at once when the app comes to the front. Nothing is asked in the background.
    /// - Parameter refreshApps: asks for the apps, each time too, as one may have stopped.
    func keepCurrent(refreshApps: @escaping @MainActor () async -> Void = { }) async {
        let (moments, continuation) = AsyncStream.makeStream(of: Bool.self)
        let observers = [(UIApplication.didEnterBackgroundNotification, false), (UIApplication.willEnterForegroundNotification, true)].map { name, isInFront in
            notificationCenter.addObserver(forName: name, object: nil, queue: nil) { _ in continuation.yield(isInFront) }
        }
        defer { observers.forEach { notificationCenter.removeObserver($0) } }
        continuation.yield(true)
        
        var visit: Task<Void, Never>?
        for await isInFront in moments {
            visit?.cancel()
            startVisit(isInFront)
            visit = isInFront ? Task {
                async let apps: Void = repeatedly(refreshApps)
                await repeatedly(ask)
                await apps
            } : nil
        }
        visit?.cancel()
        startVisit(false)
    }
    
    /// The apps as the page knows them, with the IDs of their bridges. Without an ID it can't tell whether an app is still the same one.
    func takeApps(_ apps: WitlyBoardModel.Apps, bridgeIDs: [WitlyPlatform: String]) {
        let isFirst = self.bridgeIDs.isEmpty
        self.bridgeIDs = bridgeIDs
        guard case .known(let statuses) = apps else {
            connectedApps = []
            return
        }
        connectedApps = Set(statuses.filter { $1.isConnected || $1 == .interrupted }.keys)
        // Unknown is no news. Any other app has to be told again once it is back.
        let gone = statuses.filter { !connectedApps.contains($0) && ![.unknown, .checking].contains($1) }.keys
        setConfirmedOff(confirmedOff.filter { !gone.contains($0.key) })
        // Later lists wait for the next answer, as the last one may be from before an app was connected.
        if isFirst {
            confirmOff()
        }
    }
    
    /// For an app that was just connected on this phone: it has to be told again, also if its bridge is the same.
    static func forgetOff(in app: WitlyPlatform, defaults: UserDefaults) {
        defaults.removeObject(forKey: confirmedOffKey(app))
    }
    
    func set(_ isOn: Bool) {
        guard canChange, isOn != self.isOn else { return }
        changeCount += 1
        hasFailed = false
        wanted = isOn
        if isOn {
            setConfirmedOff([:])
        }
        isSlow = false
        slowTimer?.cancel()
        slowTimer = Task {
            try? await Task.sleep(for: patience)
            if !Task.isCancelled {
                isSlow = true
            }
        }
        guard sending == nil else { return }
        sending = Task {
            await send()
            sending = nil
        }
    }
    
    // MARK: - Private
    
    private func startVisit(_ isOnPage: Bool) {
        self.isOnPage = isOnPage
        hasNews = false
        guard isOnPage else { return }
        hasFailed = false
        // An app may have been connected anew since, see `forgetOff`.
        if let defaults {
            confirmedOff = Self.savedConfirmedOff(in: defaults)
        }
    }
    
    /// Until the task is cancelled, or the server turns out not to have this switch.
    private func repeatedly(_ question: @MainActor () async -> Void) async {
        repeat {
            await question()
            try? await Task.sleep(for: interval)
        } while !Task.isCancelled && !isMissing
    }
    
    private func ask() async {
        guard wanted == nil else { return }
        let count = changeCount
        do {
            let answer = try await service.readMarks()
            // From before a change it says nothing about now.
            guard !Task.isCancelled, count == changeCount else { return }
            if answer.reads != self.answer?.reads || answer.typing != self.answer?.typing {
                // "Nothing has changed" isn't true any more.
                hasFailed = false
            }
            take(answer)
        } catch {
            guard !Task.isCancelled, count == changeCount else { return }
            take(error)
        }
    }
    
    /// One after the other, as the user may change their mind meanwhile.
    private func send() async {
        while let sent = wanted {
            do {
                let answer = try await save(sent)
                take(answer)
                guard wanted == sent else { continue }
                wanted = nil
                hasFailed = answer.isOn != sent
                switchingOn = sent && answer.isOn ? Set(answer.waiting) : []
            } catch {
                wanted = nil
                take(error)
            }
        }
        slowTimer?.cancel()
    }
    
    private func save(_ isOn: Bool) async throws -> WitlyReadMarks {
        do {
            return try await service.setReadMarks(isOn)
        } catch where !Self.isMissing(error) {
            // It may be saved all the same, and then "Nothing has changed" would be wrong.
            return try await service.readMarks()
        }
    }
    
    private func take(_ answer: WitlyReadMarks) {
        self.answer = answer
        hasNews = isOnPage
        isUnreachable = false
        isMissing = false
        switchingOn.formIntersection(answer.isOn ? answer.waiting : [])
        if answer.isOn {
            setConfirmedOff([:])
        } else {
            confirmOff()
        }
        lastKnown = answer.isOn
        defaults?.set(answer.isOn, forKey: lastKnownKey)
        if !answer.reads {
            hasBeenOff = true
            defaults?.set(true, forKey: hasBeenOffKey)
        }
    }
    
    private func isConfirmedOff(_ service: String) -> Bool {
        guard let app = WitlyPlatform.allCases.first(where: { $0.service.rawValue == service }), let id = bridgeIDs[app] else { return false }
        return confirmedOff[app] == id
    }
    
    /// Needs both the answer and the apps, which come in any order.
    private func confirmOff() {
        guard hasNews, !isUnreachable, wanted != true, let answer, !answer.isOn else { return }
        let following = bridgeIDs.filter { connectedApps.contains($0.key) && !answer.waiting.contains($0.key.service.rawValue) }
        setConfirmedOff(confirmedOff.merging(following) { $1 })
    }
    
    private func setConfirmedOff(_ confirmed: [WitlyPlatform: String]) {
        guard confirmed != confirmedOff else { return }
        confirmedOff = confirmed
        for app in WitlyPlatform.allCases {
            defaults?.set(confirmed[app], forKey: Self.confirmedOffKey(app))
        }
    }
    
    private static func savedConfirmedOff(in defaults: UserDefaults) -> [WitlyPlatform: String] {
        WitlyPlatform.allCases.reduce(into: [:]) { $0[$1] = defaults.string(forKey: confirmedOffKey($1)) }
    }
    
    /// Not by user, as no two accounts share a bridge.
    private static func confirmedOffKey(_ app: WitlyPlatform) -> String {
        "witly.readMarks.confirmedOff.\(app.service.rawValue)"
    }
    
    private func take(_ error: Error) {
        hasNews = isOnPage
        isMissing = Self.isMissing(error)
        isUnreachable = !isMissing
    }
    
    private static func isMissing(_ error: Error) -> Bool {
        (error as? AGChatAPIError)?.status == 404
    }
}

extension WitlyReadMarksModel.Line {
    var text: String {
        switch self {
        case .on(let withInstagram):
            Self.joined(UntranslatedL10n.screenWitlyPrivacyReadsOn, withInstagram ? UntranslatedL10n.screenWitlyPrivacyReadsOnInstagram : nil)
        case .off(let withInstagram):
            Self.joined(UntranslatedL10n.screenWitlyPrivacyReadsOff, withInstagram ? UntranslatedL10n.screenWitlyPrivacyReadsOffInstagram : nil)
        case .sending(let isOn):
            isOn ? UntranslatedL10n.screenWitlyPrivacyReadsSendingOn : UntranslatedL10n.screenWitlyPrivacyReadsSendingOff
        case .switching(let isOn, let apps):
            isOn ? UntranslatedL10n.screenWitlyPrivacyReadsSwitchingOn(Self.names(apps)) : UntranslatedL10n.screenWitlyPrivacyReadsSwitchingOff(Self.names(apps))
        case .offline:
            UntranslatedL10n.screenWitlyPrivacyReadsOffline
        case .failed:
            UntranslatedL10n.screenWitlyPrivacyReadsFailed
        }
    }
    
    private static func joined(_ sentences: String?...) -> String {
        sentences.compactMap(\.self).joined(separator: " ")
    }
    
    private static func names(_ apps: [WitlyPlatform]) -> String {
        switch apps.count {
        case 2: UntranslatedL10n.screenWitlyInboxStoppedTwoApps(apps[0].name, apps[1].name)
        case 3: UntranslatedL10n.screenWitlyInboxStoppedThreeApps(apps[0].name, apps[1].name, apps[2].name)
        default: apps.first?.name ?? ""
        }
    }
}
