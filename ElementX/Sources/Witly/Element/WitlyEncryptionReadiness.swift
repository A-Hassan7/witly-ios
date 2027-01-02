//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

enum WitlyEncryptionReadinessError: Error, Equatable {
    /// Sync never produced a response, so the SDK hasn't confirmed its key upload with the server.
    case syncDidNotStart
    /// The restored client has no device identity keys.
    case missingIdentityKeys
}

/// A bridge backfills as soon as its login completes, and only shares the history's room keys with
/// devices that have uploaded keys at that moment, so a device that comes online later can never
/// decrypt that history. This makes sure the restored device is syncing and has its identity keys
/// before Witly allows any bridge login (the backend re-checks the keys on the server).
nonisolated struct WitlyEncryptionReadiness: Sendable {
    let syncTimeout: Duration
    
    init(syncTimeout: Duration = .seconds(30)) {
        self.syncTimeout = syncTimeout
    }
    
    @MainActor
    func prepare(clientProxy: ClientProxyProtocol) async -> Result<Void, WitlyEncryptionReadinessError> {
        // `ClientProxy` starts to sync by itself as soon as it exists, so the first answer may have come long ago. The next one
        // can take as long as the server holds a request open.
        let firstSync = AsyncStream<Void> { continuation in
            // AnyCancellable.cancel() is thread-safe.
            nonisolated(unsafe) let cancellable = clientProxy.actionsPublisher
                .first(where: \.isSyncUpdate)
                .sink { _ in
                    continuation.yield()
                    continuation.finish()
                }
            continuation.onTermination = { _ in cancellable.cancel() }
            
            if clientProxy.witlyHasSynced {
                continuation.yield()
                continuation.finish()
            }
        }
        
        await clientProxy.resumeServices()
        
        let synced = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await _ in firstSync {
                    return true
                }
                return false
            }
            group.addTask { [syncTimeout] in
                try? await Task.sleep(for: syncTimeout)
                return false
            }
            let result = await group.next() ?? false
            group.cancelAll()
            return result
        }
        guard synced else { return .failure(.syncDidNotStart) }
        
        guard await clientProxy.curve25519Base64() != nil, await clientProxy.ed25519Base64() != nil else {
            return .failure(.missingIdentityKeys)
        }
        return .success(())
    }
}

enum WitlyMatrixSessionPreparationError: Error {
    case restore(WitlySessionRestoreError)
    case encryption(WitlyEncryptionReadinessError)
}

/// Restores the installation's Matrix session exactly once and gets its encryption ready, retrying
/// with a delay. The same `UserSession` (and so the same client and crypto store) is reused by every
/// retry and handed on to the main app.
@MainActor
final class WitlyMatrixSessionPreparer {
    typealias Restore = (WitlyInstallationMatrixCredentials) async -> Result<UserSessionProtocol, WitlySessionRestoreError>
    typealias Readiness = (ClientProxyProtocol) async -> Result<Void, WitlyEncryptionReadinessError>
    
    private let restore: Restore
    private let readiness: Readiness
    private let maxAttempts: Int
    private let retryDelay: Duration
    
    private(set) var restoredSession: UserSessionProtocol?
    /// While the SDK opens the session, which makes its keys.
    private(set) var isRestoring = false
    
    init(restore: @escaping Restore,
         readiness: @escaping Readiness,
         maxAttempts: Int = 3,
         retryDelay: Duration = .seconds(2)) {
        self.restore = restore
        self.readiness = readiness
        self.maxAttempts = max(1, maxAttempts)
        self.retryDelay = retryDelay
    }
    
    func prepare(credentials: WitlyInstallationMatrixCredentials) async -> Result<UserSessionProtocol, WitlyMatrixSessionPreparationError> {
        var lastError = WitlyMatrixSessionPreparationError.encryption(.syncDidNotStart)
        for attempt in 1...maxAttempts {
            if attempt > 1 {
                try? await Task.sleep(for: retryDelay)
            }
            if Task.isCancelled {
                break
            }
            
            let session: UserSessionProtocol
            if let restoredSession {
                session = restoredSession
            } else {
                isRestoring = true
                let result = await restore(credentials)
                isRestoring = false
                switch result {
                case .success(let restored):
                    restoredSession = restored
                    session = restored
                case .failure(let error):
                    WitlyLog.error("Matrix session restore attempt \(attempt) failed")
                    lastError = .restore(error)
                    continue
                }
            }
            
            // The user may have logged out meanwhile. Then it shouldn't start to sync.
            if Task.isCancelled {
                break
            }
            
            switch await readiness(session.clientProxy) {
            case .success:
                WitlyLog.info("Matrix session restored and encryption ready")
                return .success(session)
            case .failure(let error):
                WitlyLog.error("Encryption not ready on attempt \(attempt): \(error)")
                lastError = .encryption(error)
            }
        }
        return .failure(lastError)
    }
    
    /// Lets go of the session. Its client would sync again with the next connection for as long as anything holds it.
    func forgetSession() {
        restoredSession = nil
    }
}

/// Why an attempt to set up the account failed. Another one follows by itself, but not for an account that is being deleted.
nonisolated enum WitlySetupFailure: Equatable {
    /// The server said that the account is being deleted.
    case accountDeletion
    case other
}

/// Onboarding's single source of a ready Matrix session: provisions this installation, then restores
/// and prepares its session, retrying until both succeed. The Connect step and the hand-off to the
/// main app both await the same result, so no bridge login can start before encryption is ready and
/// the session is restored only once.
@MainActor
final class WitlyOnboardingSessionGate {
    typealias Provision = () async throws -> WitlyInstallationMatrixCredentials
    typealias OnReady = (UserSessionProtocol, WitlyInstallationMatrixCredentials) async -> Void
    
    private let provision: Provision
    private let preparer: WitlyMatrixSessionPreparer
    private let retryInterval: Duration
    private let isNewDevice: (WitlyInstallationMatrixCredentials) -> Bool
    private let isServerAnswering: () async -> Bool
    private let onFailure: () async -> Void
    private let onReady: OnReady
    
    private let failureSubject = CurrentValueSubject<WitlySetupFailure?, Never>(nil)
    /// Sent again for each attempt that failed. One without an answer of the server doesn't count, as `WitlySetupConnection` tells of that.
    var failurePublisher: CurrentValuePublisher<WitlySetupFailure?, Never> {
        failureSubject.asCurrentValuePublisher()
    }
    
    /// Before the next attempt.
    private var pauseTask: Task<Void, Never>?
    private var task: Task<UserSessionProtocol, Error>?
    private var credentials: WitlyInstallationMatrixCredentials?
    private var isEnded = false
    private(set) var isReady = false
    /// Whether this phone certainly had no chats of the account before this setup.
    private(set) var hadNoChats = false
    
    var restoredSession: UserSessionProtocol? {
        preparer.restoredSession
    }
    
    /// Whether this phone has the keys of its new device, or gets them right now.
    var holdsKeys: Bool {
        preparer.restoredSession != nil || preparer.isRestoring
    }
    
    var deviceID: String? {
        preparer.restoredSession?.clientProxy.deviceID ?? credentials?.deviceID
    }
    
    /// The Matrix user that it is set up for, once that is known.
    var userID: String? {
        credentials?.userID
    }
    
    /// Known once the homeserver runs. From then on the set-up waits for it alone, until it's ready.
    var homeserverURL: String? {
        credentials?.homeserverURL
    }
    
    /// - Parameter isNewDevice: whether this phone certainly never had the device. Asked before its session is opened.
    init(provision: @escaping Provision,
         preparer: WitlyMatrixSessionPreparer,
         retryInterval: Duration = .seconds(10),
         isNewDevice: @escaping (WitlyInstallationMatrixCredentials) -> Bool = { _ in false },
         isServerAnswering: @escaping () async -> Bool = { true },
         onFailure: @escaping () async -> Void = { },
         onReady: @escaping OnReady = { _, _ in }) {
        self.provision = provision
        self.preparer = preparer
        self.retryInterval = retryInterval
        self.isNewDevice = isNewDevice
        self.isServerAnswering = isServerAnswering
        self.onFailure = onFailure
        self.onReady = onReady
    }
    
    func start() {
        guard task == nil, !isEnded else { return }
        task = Task { try await run() }
    }
    
    func readySession() async throws -> UserSessionProtocol {
        start()
        guard let task else { throw CancellationError() }
        return try await task.value
    }
    
    /// Starts the next attempt without the pause before it. One that is under way goes on.
    func retryNow() {
        pauseTask?.cancel()
    }
    
    func cancel() {
        task?.cancel()
    }
    
    /// For a set-up that was left. What has begun can't be broken off everywhere, so this waits for it.
    /// - Returns: The session, if it was restored and so saved. The gate itself doesn't keep it.
    func end() async -> UserSessionProtocol? {
        isEnded = true
        cancel()
        _ = await task?.result
        let session = restoredSession
        preparer.forgetSession()
        task = nil // Its result is the session too.
        return session
    }
    
    private func run() async throws -> UserSessionProtocol {
        while true {
            try Task.checkCancellation()
            var isConnectionLost = false
            do {
                // Provisioning mints a token for this device, so it's done once and reused by every retry.
                let credentials: WitlyInstallationMatrixCredentials
                if let cached = self.credentials {
                    credentials = cached
                } else {
                    credentials = try await provision()
                    self.credentials = credentials
                    hadNoChats = isNewDevice(credentials)
                }
                let preparation = await preparer.prepare(credentials: credentials)
                try Task.checkCancellation()
                if case .success(let session) = preparation {
                    await onReady(session, credentials)
                    isReady = true
                    return session
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch WitlyProvisioningError.timedOut {
                // The server is still at it, so nothing has failed.
                WitlyLog.warning("Provisioning takes long, asking on")
                continue
            } catch let error as AGChatAPIError where error.isAccountBeingDeleted {
                // Asking on would end in another refusal, once the sign-in is deleted too.
                WitlyLog.warning("The account is being deleted, so there is nothing to set up")
                try Task.checkCancellation()
                failureSubject.send(.accountDeletion)
                throw error
            } catch {
                WitlyLog.error("Provisioning failed: \(error)")
                isConnectionLost = (error as? URLError)?.isWitlyOffline == true
            }
            // Whatever a log-out cut off didn't fail.
            try Task.checkCancellation()
            // It can end the set-up, and then there is nothing to say.
            await onFailure()
            try Task.checkCancellation()
            if !isConnectionLost, await isServerAnswering() {
                try Task.checkCancellation()
                failureSubject.send(.other)
            }
            try await pause()
        }
    }
    
    private func pause() async throws {
        let task = Task { [retryInterval] in
            _ = try? await Task.sleep(for: retryInterval)
        }
        pauseTask = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        pauseTask = nil
        try Task.checkCancellation()
    }
}

/// Retries a bridge-login call while the backend reports the device's encryption isn't ready yet
/// (`409 client_encryption_not_ready`) or that it couldn't check (`503 encryption_check_failed`).
nonisolated enum WitlyEncryptionGateRetry {
    static let defaultDelays: [Duration] = [.seconds(1), .seconds(2), .seconds(4), .seconds(8)]
    
    static func isRetryable(_ error: Error) -> Bool {
        guard let error = error as? AGChatAPIError else { return false }
        return (error.status == 409 && error.code == "client_encryption_not_ready")
            || (error.status == 503 && error.code == "encryption_check_failed")
    }
    
    static func run<T: Sendable>(delays: [Duration] = defaultDelays,
                                 sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                                 operation: @Sendable () async throws -> T) async throws -> T {
        var remaining = delays[...]
        while true {
            do {
                return try await operation()
            } catch where isRetryable(error) && !remaining.isEmpty {
                WitlyLog.warning("Encryption not confirmed by the server yet — retrying bridge login start")
                try await sleep(remaining.removeFirst())
            }
        }
    }
}
