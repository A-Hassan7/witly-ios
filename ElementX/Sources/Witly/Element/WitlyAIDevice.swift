//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import MatrixRustSDK
import UIKit

/// The user's "Witly AI" device: the only one of their devices that gets the keys of new messages without being confirmed.
/// Which one it is comes from our server (`GET /devices/witly-ai`), always as ID and key together.
nonisolated struct WitlyAIDevice: Codable, Hashable {
    let deviceID: String
    /// Unpadded base64, as in the homeserver's list of devices.
    let ed25519Key: String
    
    enum CodingKeys: String, CodingKey {
        case deviceID = "device_id"
        case ed25519Key = "ed25519_key"
    }
    
    struct Response: Decodable {
        let device: WitlyAIDevice?
        
        private enum CodingKeys: CodingKey {
            case device
        }
        
        /// Only a `null` means that there is no device. An answer without the field is not one.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            device = try container.decodeNil(forKey: .device) ? nil : container.decode(WitlyAIDevice.self, forKey: .device)
        }
    }
}

/// The Witly AI device that this phone accepted.
struct WitlyAIDeviceStore {
    struct Record: Codable, Equatable {
        /// Nil when none is accepted.
        let device: WitlyAIDevice?
    }
    
    private static let key = "witly.aiDevice"
    
    /// The Matrix ID.
    let userID: String
    var defaults: UserDefaults = .standard
    
    /// Nil until this version of the app has once taken back what earlier ones accepted.
    var record: Record? {
        records[userID]
    }
    
    func save(_ device: WitlyAIDevice?) {
        write(records.merging([userID: Record(device: device)]) { $1 })
    }
    
    func forget() {
        guard record != nil else { return }
        write(records.filter { $0.key != userID })
    }
    
    /// By Matrix ID.
    private var records: [String: Record] {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Record].self, from: $0) } ?? [:]
    }
    
    private func write(_ records: [String: Record]) {
        defaults.set(try? JSONEncoder().encode(records), forKey: Self.key)
    }
}

/// Keeps the Witly AI device accepted and lets no message wait because of the user's own devices, for as long as the
/// session lives. All other unconfirmed devices of the user are left out by the SDK (`ClientFactory`).
@MainActor
final class WitlyAIDeviceKeeper {
    struct Actions {
        /// Our server's answer.
        var askServer: () async throws -> WitlyAIDevice?
        /// The key of each of the user's devices by device ID, or nil when the homeserver doesn't say.
        var ownDevices: () async -> [String: String]?
        var accept: (WitlyAIDevice) async throws -> OwnDeviceAcceptance
        var clearAccepted: () async throws -> UInt32
        var retryMessages: () async throws -> UInt32
    }
    
    /// How old a message may be, in seconds, to be sent by itself after it waited because of the user's own devices. An older one
    /// stays "not sent" until the user sends it again: they may have written it elsewhere meanwhile.
    static let maxAgeToSendAgain: TimeInterval = 60 * 60
    
    private enum Outcome {
        /// Nothing is left to do.
        case settled
        /// Something is missing, so it asks again after the next wait.
        case unsettled
        /// There was no reason to ask. A wait that is under way goes on.
        case unchanged
    }
    
    private let actions: Actions
    private let store: WitlyAIDeviceStore
    private let retryDelays: [Duration]
    
    private var cancellables = Set<AnyCancellable>()
    @CancellableTask private var task: Task<Void, Never>?
    @CancellableTask private var retryTask: Task<Void, Never>?
    private var isWanted = false
    private var isAskWanted = false
    private var retriesDone = 0
    /// Our server has answered since the session started.
    private var hasAnswer = false
    /// What looked like a new Witly AI device after an answer that didn't settle it. As long as it is the same, only the waits
    /// lead to another question: accepting a device can make the SDK read the user's devices again, which leads back here.
    private var unsettled: [String: String]?
    
    /// - Parameters:
    ///   - verificationState: The SDK also sends it, unchanged, when it has read the user's list of devices again, which it
    ///     does whenever that changes. So this is how a new device shows, and it must not go through `removeDuplicates`.
    init(actions: Actions,
         store: WitlyAIDeviceStore,
         verificationState: AnyPublisher<SessionVerificationState, Never>,
         reachability: CurrentValuePublisher<HomeserverReachability, Never>,
         notificationCenter: NotificationCenter = .default,
         retryDelays: [Duration] = [.seconds(5), .seconds(30), .seconds(120)]) {
        self.actions = actions
        self.store = store
        self.retryDelays = retryDelays
        
        let becameActive = notificationCenter.publisher(for: UIApplication.didBecomeActiveNotification).map { _ in () }
        verificationState
            .combineLatest(reachability.removeDuplicates(), becameActive.prepend(()))
            .filter { $0.1 == .reachable }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.check() }
            .store(in: &cancellables)
        run()
    }
    
    convenience init?(userSession: UserSessionProtocol) {
        guard let clientProxy = userSession.clientProxy as? ClientProxy else { return nil }
        self.init(actions: clientProxy.witlyAIDeviceActions(apiClient: AGChatAPIClient(session: WitlySession())),
                  store: WitlyAIDeviceStore(userID: clientProxy.userID),
                  verificationState: userSession.sessionSecurityStatePublisher.map(\.verificationState).eraseToAnyPublisher(),
                  reachability: clientProxy.homeserverReachabilityPublisher)
    }
    
    // MARK: - Private
    
    private func check(asking: Bool = false) {
        isWanted = true
        isAskWanted = isAskWanted || asking
        run()
    }
    
    private func run() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled, await self?.runIfWanted() == true { }
        }
    }
    
    /// - Returns: Whether there was something to do.
    private func runIfWanted() async -> Bool {
        // Doesn't wait for a network or our server.
        let isCleared = await takeBackEarlierAcceptances()
        guard isWanted else {
            task = nil
            return false
        }
        let isAskWanted = isAskWanted || !hasAnswer
        (isWanted, self.isAskWanted) = (false, false)
        
        guard isCleared else {
            scheduleRetry()
            return true
        }
        
        // The device first, so that it can read the messages which go out now.
        switch await update(isAskWanted: isAskWanted) {
        case .settled:
            startWaitsOver()
            unsettled = nil
        case .unsettled:
            scheduleRetry()
        case .unchanged:
            break
        }
        await retryMessages()
        return true
    }
    
    /// Once after the update to this version, whatever our server says later.
    /// - Returns: Whether nothing is accepted that this version didn't accept.
    private func takeBackEarlierAcceptances() async -> Bool {
        guard store.record == nil else { return true }
        do {
            try await clearAccepted()
            return true
        } catch {
            WitlyLog.error("Failed taking back accepted devices: \(error)")
            return false
        }
    }
    
    private func update(isAskWanted: Bool) async -> Outcome {
        var unknown: [String: String]?
        if !isAskWanted {
            unknown = await unknownAIDevices()
            guard let unknown, !unknown.isEmpty, unknown != unsettled else { return .unchanged }
            startWaitsOver()
        }
        
        let device: WitlyAIDevice?
        do {
            device = try await actions.askServer()
        } catch {
            // Never the error itself: it can hold an address or an answer.
            let status = (error as? AGChatAPIError)?.status
            WitlyLog.warning("Couldn't ask for the Witly AI device (\(status.map(String.init) ?? "no answer")), keeping the one there is")
            return .unsettled
        }
        hasAnswer = true
        
        var isSettled = false
        do {
            isSettled = try await apply(device)
        } catch {
            WitlyLog.error("Failed accepting the Witly AI device: \(error)")
        }
        // Its keys may be there before our server has confirmed them.
        unknown = await unknownAIDevices() ?? unknown
        if isSettled, unknown?.isEmpty != false {
            return .settled
        }
        unsettled = unknown ?? unsettled
        return .unsettled
    }
    
    /// - Returns: Whether the phone now accepts just what our server named.
    private func apply(_ device: WitlyAIDevice?) async throws -> Bool {
        if store.record != .init(device: device) {
            try await clearAccepted()
        }
        guard let device else { return true }
        // Our server says which one it is, but never makes another device of the user an exception.
        guard WitlyOwnDevices.isWitlyAIDevice(device.deviceID) else {
            WitlyLog.error("What our server named isn't a Witly AI device")
            return false
        }
        
        // Also when it is the saved one: this is what says that the key still fits.
        let acceptance = try await actions.accept(device)
        WitlyLog.info("Witly AI device \(device.deviceID): \(acceptance)")
        guard acceptance == .accepted else {
            try await clearAccepted()
            return false
        }
        store.save(device)
        return true
    }
    
    private func clearAccepted() async throws {
        let count = try await actions.clearAccepted()
        store.save(nil)
        WitlyLog.info("Took back \(count) accepted devices")
    }
    
    /// Devices that look like Witly's and aren't exactly the saved one. Nil when the homeserver doesn't say.
    private func unknownAIDevices() async -> [String: String]? {
        let accepted = store.record?.device
        return await actions.ownDevices()?.filter { deviceID, key in
            WitlyOwnDevices.isWitlyAIDevice(deviceID) && WitlyAIDevice(deviceID: deviceID, ed25519Key: key) != accepted
        }
    }
    
    private func startWaitsOver() {
        retriesDone = 0
        retryTask = nil
    }
    
    private func scheduleRetry() {
        guard retryTask == nil, retriesDone < retryDelays.count else { return }
        let delay = retryDelays[retriesDone]
        retriesDone += 1
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            retryTask = nil
            check(asking: true)
        }
    }
    
    private func retryMessages() async {
        do {
            let count = try await actions.retryMessages()
            if count > 0 {
                WitlyLog.info("Sending \(count) messages again that waited because of the user's own devices")
            }
        } catch {
            WitlyLog.error("Failed sending waiting messages again: \(error)")
        }
    }
}
