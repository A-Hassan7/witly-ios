//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyPlatformsViewModelType = StateStoreViewModelV2<WitlyPlatformsViewState, WitlyPlatformsViewAction>

/// The backend surface the platforms screen needs; injected so tests and previews use synthetic services.
nonisolated protocol WitlyPlatformsService: Sendable {
    func bridges() async throws -> [BridgeStatusResponse]
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome
}

extension AGChatAPIClient: WitlyPlatformsService { }

@MainActor
protocol WitlyPlatformsViewModelProtocol {
    var actionsPublisher: AnyPublisher<WitlyPlatformsViewModelAction, Never> { get }
    var context: WitlyPlatformsViewModelType.Context { get }
}

/// Lists the supported platforms with their honest status, and owns permanent removal. Every action is
/// scoped to one platform; a load or a removal never changes another platform's row.
final class WitlyPlatformsViewModel: WitlyPlatformsViewModelType, WitlyPlatformsViewModelProtocol {
    private let service: any WitlyPlatformsService
    /// Bumped by every load so only the newest load may write its result.
    private var loadGeneration = 0
    
    private let actionsSubject: PassthroughSubject<WitlyPlatformsViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPlatformsViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(service: any WitlyPlatformsService, initialState: WitlyPlatformsViewState = .init()) {
        self.service = service
        super.init(initialViewState: initialState)
    }
    
    override func process(viewAction: WitlyPlatformsViewAction) {
        switch viewAction {
        case .refresh:
            Task { await refresh() }
        case .connect(let platform):
            connect(platform)
        case .requestRemoval(let platform):
            guard row(for: platform)?.status == .connected, row(for: platform)?.removal != .removing else { return }
            state.bindings.platformPendingRemoval = platform
        case .confirmRemoval(let platform):
            state.bindings.platformPendingRemoval = nil
            Task { await remove(platform) }
        case .cancelRemoval:
            state.bindings.platformPendingRemoval = nil
        }
    }
    
    /// Loads every platform's status in one request. A failed load marks the rows `unknown` rather than
    /// keeping a state that can no longer be vouched for.
    func refresh() async {
        loadGeneration += 1
        let generation = loadGeneration
        
        // A retry visibly re-checks instead of leaving the previous "unavailable" on screen.
        for index in state.rows.indices where state.rows[index].status == .unknown && state.rows[index].removal != .removing {
            state.rows[index].status = .checking
        }
        
        let bridges: [BridgeStatusResponse]?
        do {
            bridges = try await service.bridges()
        } catch {
            WitlyLog.warning("Couldn't load platform status")
            bridges = nil
        }
        guard generation == loadGeneration else { return }
        
        for index in state.rows.indices where state.rows[index].removal != .removing {
            let platform = state.rows[index].platform
            let newStatus: WitlyPlatformStatus = if let bridges {
                WitlyPlatformStatus(bridge: bridges.first { $0.service == platform.service })
            } else {
                .unknown
            }
            apply(newStatus, toRowAt: index)
        }
    }
    
    /// Permanently removes one platform. `204` is completion; `202` is only "queued" and never reported
    /// as success until a later status check shows the platform gone.
    func remove(_ platform: WitlyPlatform) async {
        guard let row = row(for: platform), row.status == .connected, row.removal != .removing else { return }
        update(platform) { $0.removal = .removing }
        
        do {
            switch try await service.removeBridge(service: platform.service) {
            case .completed:
                update(platform) {
                    $0.removal = .removed
                    $0.status = .checking
                }
            case .queued:
                update(platform) { $0.removal = .queued }
            }
        } catch {
            WitlyLog.error("Failed removing \(platform.name)")
            update(platform) { $0.removal = .failed }
        }
        
        // Whatever the outcome, the server's own status has the final word.
        await refresh()
    }
    
    // MARK: - Private
    
    private func connect(_ platform: WitlyPlatform) {
        guard let row = row(for: platform), row.removal != .removing else { return }
        switch row.status {
        case .notConfigured, .readyToLink, .loggedOut:
            update(platform) { $0.removal = .idle }
            actionsSubject.send(.connect(platform, reusingExistingBridge: row.status.hasExistingBridge))
        case .checking, .connected, .unknown:
            break
        }
    }
    
    private func apply(_ status: WitlyPlatformStatus, toRowAt index: Int) {
        state.rows[index].status = status
        switch (status, state.rows[index].removal) {
        case (.notConfigured, .queued), (.notConfigured, .failed):
            state.rows[index].removal = .removed
        case (.readyToLink, .removed), (.loggedOut, .removed), (.connected, .removed):
            state.rows[index].removal = .idle
        default:
            break
        }
    }
    
    private func row(for platform: WitlyPlatform) -> WitlyPlatformRow? {
        state.rows.first { $0.platform == platform }
    }
    
    private func update(_ platform: WitlyPlatform, _ change: (inout WitlyPlatformRow) -> Void) {
        guard let index = state.rows.firstIndex(where: { $0.platform == platform }) else { return }
        change(&state.rows[index])
    }
}
