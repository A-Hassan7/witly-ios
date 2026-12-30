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
    /// What looks like a new Witly AI device, but wasn't named by our server in any try. Not asked about again until the next
    /// start.
    private var givenUp: [String: String]?
    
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
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled, await self?.runIfWanted() == true { }
        }
    }
    
    /// - Returns: Whether there was something to do.
    private func runIfWanted() async -> Bool {
        guard isWanted else {
            task = nil
            return false
        }
        let isAskWanted = isAskWanted || !hasAnswer
        (isWanted, self.isAskWanted) = (false, false)
        
        // The device first, so that it can read the messages which go out now.
        if await update(isAskWanted: isAskWanted) {
            retriesDone = 0
            retryTask = nil
        } else {
            scheduleRetry()
        }
        await retryMessages()
        return true
    }
    
    /// - Returns: Whether nothing is left to do.
    private func update(isAskWanted: Bool) async -> Bool {
        if !isAskWanted {
            guard let unknown = await unknownAIDevices(), !unknown.isEmpty, unknown != givenUp else { return true }
        }
        
        let device: WitlyAIDevice?
        do {
            device = try await actions.askServer()
        } catch {
            // Never the error itself: it can hold an address or an answer.
            let status = (error as? AGChatAPIError)?.status
            WitlyLog.warning("Couldn't ask for the Witly AI device (\(status.map(String.init) ?? "no answer")), keeping the one there is")
            return false
        }
        hasAnswer = true
        
        do {
            let isSettled = try await apply(device)
            // Its keys may be there before our server has confirmed them.
            guard isSettled, let unknown = await unknownAIDevices(), !unknown.isEmpty else { return isSettled }
            if retriesDone >= retryDelays.count {
                givenUp = unknown
            }
            return false
        } catch {
            WitlyLog.error("Failed accepting the Witly AI device: \(error)")
            return false
        }
    }
    
    /// - Returns: Whether the phone now accepts just what our server named.
    private func apply(_ device: WitlyAIDevice?) async throws -> Bool {
        if store.record != .init(device: device) {
            // Starts over, also from what earlier versions of the app accepted.
            let count = try await actions.clearAccepted()
            store.save(nil)
            WitlyLog.info("Took back \(count) accepted devices")
        }
        guard let device else { return true }
        
        // Also when it is the saved one: this is what says that the key still fits.
        let acceptance = try await actions.accept(device)
        WitlyLog.info("Witly AI device \(device.deviceID): \(acceptance)")
        guard acceptance == .accepted else {
            _ = try await actions.clearAccepted()
            store.save(nil)
            return false
        }
        store.save(device)
        return true
    }
    
    /// Devices that look like Witly's and aren't exactly the saved one. Nil when the homeserver doesn't say.
    private func unknownAIDevices() async -> [String: String]? {
        let accepted = store.record?.device
        return await actions.ownDevices()?.filter { deviceID, key in
            WitlyOwnDevices.isWitlyAIDevice(deviceID) && WitlyAIDevice(deviceID: deviceID, ed25519Key: key) != accepted
        }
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
