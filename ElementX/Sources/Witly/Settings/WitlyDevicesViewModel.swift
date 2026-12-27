//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyDevicesViewModelType = StateStoreViewModelV2<WitlyDevicesViewState, WitlyDevicesViewAction>

final class WitlyDevicesViewModel: WitlyDevicesViewModelType {
    private let service: any WitlyDevicesService
    private var loadGeneration = 0
    
    private let actionsSubject: PassthroughSubject<WitlyDevicesViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyDevicesViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(service: any WitlyDevicesService, initialState: WitlyDevicesViewState = .init()) {
        self.service = service
        super.init(initialViewState: initialState)
    }
    
    override func process(viewAction: WitlyDevicesViewAction) {
        switch viewAction {
        case .load:
            state.notice = nil
            Task { await load() }
        case .requestSignOut(let request):
            state.notice = nil
            state.signOutError = nil
            state.bindings.pendingSignOut = request
        case .confirmSignOut:
            Task { await signOut() }
        case .cancelSignOut:
            guard !state.isSigningOut else { return }
            state.bindings.pendingSignOut = nil
        }
    }
    
    func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        if case .failed = state.list {
            state.list = .loading
        }
        
        do {
            let devices = try await service.devices()
            guard generation == loadGeneration else { return }
            state.list = .loaded(devices)
        } catch {
            guard generation == loadGeneration else { return }
            let failure = WitlyDevicesFailure(error)
            WitlyLog.warning("Couldn't load devices")
            if failure == .signedOut {
                actionsSubject.send(.signedOutElsewhere)
            } else if case .loaded = state.list {
                // Keep what is on screen rather than replacing it with an error.
                state.notice = failure == .offline ? UntranslatedL10n.screenWitlyDevicesOffline : UntranslatedL10n.screenWitlyDevicesRefreshFailed
            } else {
                state.list = .failed(failure)
            }
        }
    }
    
    func signOut() async {
        guard let request = state.bindings.pendingSignOut, !state.isSigningOut else { return }
        state.isSigningOut = true
        state.signOutError = nil
        defer { state.isSigningOut = false }
        
        do {
            switch request {
            case .one(let device): try await service.signOut(deviceID: device.id)
            case .allOthers: try await service.signOutOtherDevices()
            }
            state.bindings.pendingSignOut = nil
            await load()
        } catch {
            WitlyLog.error("Couldn't sign out a device")
            switch WitlyDevicesFailure(error) {
            case .signedOut:
                state.bindings.pendingSignOut = nil
                actionsSubject.send(.signedOutElsewhere)
            case .deviceGone:
                state.bindings.pendingSignOut = nil
                await load()
                state.notice = UntranslatedL10n.screenWitlyDevicesAlreadyGone
            case .offline:
                state.signOutError = UntranslatedL10n.screenWitlyDevicesOffline
            case .thisDeviceUnknown:
                state.signOutError = UntranslatedL10n.screenWitlyDevicesThisUnknown
            case .unconfirmed:
                state.signOutError = UntranslatedL10n.screenWitlyDevicesUnconfirmed
            case .other:
                state.signOutError = UntranslatedL10n.screenWitlyDevicesSignOutFailed
            }
        }
    }
}
