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
    private(set) var hasFailed = false
    /// The server is from before this switch.
    private(set) var isMissing = false
    
    @ObservationIgnored private var changeCount = 0
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private let service: WitlyReadMarksService
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let interval: Duration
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
    init(userID: String, service: WitlyReadMarksService, defaults: UserDefaults? = .standard, interval: Duration = .seconds(15)) {
        self.service = service
        self.defaults = defaults
        self.interval = interval
        lastKnownKey = "witly.readMarks.isOn.\(userID)"
        hasBeenOffKey = "witly.readMarks.hasBeenOff.\(userID)"
        lastKnown = defaults?.object(forKey: lastKnownKey) as? Bool
        hasBeenOff = defaults?.bool(forKey: hasBeenOffKey) ?? false
    }
    
    /// Whether the page has the switch: only with an app, and not before that is known, so that it doesn't come and go.
    func isShown(for apps: WitlyBoardModel.Apps, hasNoApps: Bool) -> Bool {
        !isMissing && !hasNoApps && apps != .checking
    }
    
    /// Nil while nothing is certain: until the server has answered, or if it names an app that this version doesn't know.
    func line(for apps: WitlyBoardModel.Apps) -> Line? {
        if isUnreachable {
            return .offline
        }
        if hasFailed {
            return .failed
        }
        guard wanted == nil, let answer else { return nil }
        var statuses = [WitlyPlatform: WitlyPlatformStatus]()
        if case .known(let known) = apps {
            statuses = known
        }
        // A stopped app tells nobody anything, and after a start not before it knows the choice.
        let stopped = WitlyPlatform.allCases.filter { statuses[$0] == .disconnected }.map(\.service.rawValue)
        let waiting = answer.waiting.filter { !stopped.contains($0) }
        guard waiting.isEmpty else {
            let named = WitlyPlatform.allCases.filter { waiting.contains($0.service.rawValue) }
            return named.isEmpty ? nil : .switching(on: answer.isOn, named)
        }
        let hasInstagram = statuses[.instagram].map { $0.isConnected || $0 == .interrupted } ?? false
        return answer.isOn ? .on(withInstagram: hasInstagram && hasBeenOff) : .off(withInstagram: hasInstagram)
    }
    
    /// For as long as the page shows. It asks again while an app doesn't follow yet or there was no answer, until the task is cancelled.
    func keepCurrent() async {
        hasFailed = false
        await ask()
        while !Task.isCancelled {
            try? await Task.sleep(for: interval)
            if !Task.isCancelled, !isMissing, isUnreachable || answer?.waiting.isEmpty == false {
                await ask()
            }
        }
    }
    
    func set(_ isOn: Bool) {
        guard canChange, isOn != self.isOn else { return }
        changeCount += 1
        hasFailed = false
        wanted = isOn
        guard sending == nil else { return }
        sending = Task {
            await send()
            sending = nil
        }
    }
    
    // MARK: - Private
    
    private func ask() async {
        guard wanted == nil else { return }
        let count = changeCount
        do {
            let answer = try await service.readMarks()
            // From before a change it says nothing about now.
            guard !Task.isCancelled, count == changeCount else { return }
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
            } catch {
                wanted = nil
                take(error)
            }
        }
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
        isUnreachable = false
        isMissing = false
        lastKnown = answer.isOn
        defaults?.set(answer.isOn, forKey: lastKnownKey)
        if !answer.reads {
            hasBeenOff = true
            defaults?.set(true, forKey: hasBeenOffKey)
        }
    }
    
    private func take(_ error: Error) {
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
