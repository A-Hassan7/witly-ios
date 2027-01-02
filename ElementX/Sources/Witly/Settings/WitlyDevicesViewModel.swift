//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyDevicesViewModelType = StateStoreViewModelV2<WitlyDevicesViewState, WitlyDevicesViewAction>

final class WitlyDevicesViewModel: WitlyDevicesViewModelType {
    /// The app goes by its own device ID.
    private let ownDeviceID: String?
    private let service: any WitlyDevicesService
    private let confirmedDevices: @MainActor () async -> WitlyConfirmedDevices
    private let checkDelay: Duration
    private let checkLimit: Duration
    /// Runs from the first look that the homeserver didn't answer until it has answered one.
    private var checkClock: Task<Void, Never>?
    private var loadGeneration = 0
    private var runningLoads = 0
    /// Whether the last list names the same device as this one as the app does.
    private var isOwnDeviceAgreed = true
    /// Waits until the confirmation page is gone, as iOS opens no question while it closes.
    private var refusedSignOut: WitlyDeviceSignOut?
    
    private let actionsSubject: PassthroughSubject<WitlyDevicesViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyDevicesViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// - Parameters:
    ///   - checkDelay: how long the list waits for what the homeserver says about the devices. Then the page says that it checks.
    ///   - checkLimit: and then that it can't.
    init(ownDeviceID: String?, service: any WitlyDevicesService, confirmedDevices: @escaping @MainActor () async -> WitlyConfirmedDevices = { .noAnswer },
         checkDelay: Duration = .seconds(2), checkLimit: Duration = .seconds(30), initialState: WitlyDevicesViewState = .init()) {
        self.ownDeviceID = ownDeviceID
        self.service = service
        self.confirmedDevices = confirmedDevices
        self.checkDelay = checkDelay
        self.checkLimit = checkLimit
        super.init(initialViewState: initialState)
    }
    
    override func process(viewAction: WitlyDevicesViewAction) {
        switch viewAction {
        case .load:
            state.notice = nil
            Task { await load() }
        case .refresh:
            Task { await refresh() }
        case .requestSignOut(let request):
            state.notice = nil
            state.signOutError = nil
            state.bindings.pendingSignOut = request
        case .confirmSignOut:
            Task { await signOut() }
        case .cancelSignOut:
            guard !state.isSigningOut else { return }
            state.bindings.pendingSignOut = nil
        case .signOutPageClosed:
            guard let refusedSignOut else { return }
            self.refusedSignOut = nil
            state.bindings.signInRequiredFor = refusedSignOut
        case .logOutHere:
            actionsSubject.send(.logOut)
        }
    }
    
    /// The list and its marks come together, so that no mark moves the rows under a finger. Only if the homeserver takes long does the list
    /// come first.
    /// - Parameter showsAtOnce: after a sign-out. The marks then go by what was known, until the homeserver has answered.
    func load(isQuiet: Bool = false, showsAtOnce: Bool = false) async {
        runningLoads += 1
        defer { runningLoads -= 1 }
        guard let (devices, generation) = await fetch(isQuiet: isQuiet) else { return }
        if showsAtOnce {
            show(devices)
        }
        
        let withoutMarks = Task {
            try? await Task.sleep(for: checkDelay)
            guard !Task.isCancelled, generation == loadGeneration else { return }
            show(devices)
        }
        startCheckClock()
        // After the list, so that a device which was confirmed meanwhile isn't marked.
        let confirmed = await confirmedDevices()
        withoutMarks.cancel()
        guard generation == loadGeneration else { return }
        mark(confirmed)
        show(devices)
    }
    
    /// Not while something is asked or under way: a load that is replaced doesn't get to its end.
    func refresh() async {
        guard runningLoads == 0, !state.isSigningOut, state.bindings.pendingSignOut == nil,
              refusedSignOut == nil, state.bindings.signInRequiredFor == nil else { return }
        await load(isQuiet: true)
    }
    
    private func mark(_ answer: WitlyConfirmedDevices) {
        var confirmed: Set<String>?
        switch answer {
        case .noAnswer: return
        case .known(let known): confirmed = known
        case .notThisOne, .unclear: break
        }
        // An answer that doesn't fit says nothing about the others.
        if answer != .unclear {
            stopCheckClock()
        }
        // The page isn't drawn anew for the same. That goes for the list too.
        if state.confirmedDevices != confirmed {
            state.confirmedDevices = confirmed
        }
        if state.isThisDeviceUnconfirmed != (answer == .notThisOne) {
            state.isThisDeviceUnconfirmed.toggle()
        }
    }
    
    private func startCheckClock() {
        guard checkClock == nil else { return }
        checkClock = Task { [weak self, checkDelay, checkLimit] in
            for (check, wait) in [(WitlyDevicesViewState.Check.running, checkDelay), (.failing, checkLimit - checkDelay)] {
                try? await Task.sleep(for: wait)
                guard !Task.isCancelled else { return }
                self?.state.check = check
            }
        }
    }
    
    private func stopCheckClock() {
        checkClock?.cancel()
        checkClock = nil
        if state.check != nil {
            state.check = nil
        }
    }
    
    /// Our server sorts them by their last activity. Here each keeps its place while the page is open, and a new one comes last.
    private func show(_ devices: [WitlyDevice]) {
        var devices = devices
        if case .loaded(let shown) = state.list {
            let known = shown.compactMap { old in devices.first { $0.id == old.id } }
            devices = known + devices.filter { new in !known.contains { $0.id == new.id } }
        }
        if state.list != .loaded(devices) {
            state.list = .loaded(devices)
        }
    }
    
    /// - Returns: Nil if it failed or a newer one has begun.
    private func fetch(isQuiet: Bool) async -> (devices: [WitlyDevice], generation: Int)? {
        loadGeneration += 1
        let generation = loadGeneration
        if !isQuiet, case .failed = state.list {
            state.list = .loading
        }
        
        do {
            let devices = try await service.devices()
            guard generation == loadGeneration else { return nil }
            isOwnDeviceAgreed = devices.filter(\.isThisDevice).map(\.id) == [ownDeviceID]
            return (devices.map { $0.seen(from: ownDeviceID) }, generation)
        } catch {
            guard generation == loadGeneration else { return nil }
            let failure = WitlyDevicesFailure(error)
            WitlyLog.warning("Couldn't load devices")
            if failure == .signedOut {
                actionsSubject.send(.signedOutElsewhere)
            } else if isQuiet {
                return nil
            } else if case .loaded = state.list {
                // Keep what is on screen rather than replacing it with an error.
                state.notice = failure == .offline ? UntranslatedL10n.screenWitlyDevicesOffline : UntranslatedL10n.screenWitlyDevicesRefreshFailed
            } else {
                state.list = .failed(failure)
            }
            return nil
        }
    }
    
    func signOut() async {
        guard let request = state.bindings.pendingSignOut, !state.isSigningOut else { return }
        state.isSigningOut = true
        state.signOutError = nil
        let isOver = await signOut(request)
        state.isSigningOut = false
        guard isOver else { return }
        state.bindings.pendingSignOut = nil
        await load(showsAtOnce: true)
    }
    
    /// - Returns: Whether the question is answered and the list has to be asked for again.
    private func signOut(_ request: WitlyDeviceSignOut) async -> Bool {
        do {
            switch request {
            case .one(let device): try await service.signOut(deviceID: device.id)
            case .allOthers: try await signOutOthers()
            }
            return true
        } catch {
            WitlyLog.error("Couldn't sign out a device")
            switch WitlyDevicesFailure(error) {
            case .signedOut:
                state.bindings.pendingSignOut = nil
                actionsSubject.send(.signedOutElsewhere)
            case .signInRequired:
                refusedSignOut = request
                state.bindings.pendingSignOut = nil
            case .deviceGone:
                // Only the list shows whether it is.
                let devices = await fetch(isQuiet: true)?.devices
                if let devices {
                    show(devices)
                }
                guard let devices, !devices.contains(where: { isStillThere($0, after: request) }) else {
                    state.signOutError = UntranslatedL10n.screenWitlyDevicesUnconfirmed
                    return false
                }
                state.notice = UntranslatedL10n.screenWitlyDevicesAlreadyGone
                return true
            case .offline:
                state.signOutError = UntranslatedL10n.screenWitlyDevicesOffline
            case .thisDeviceUnknown:
                state.signOutError = UntranslatedL10n.screenWitlyDevicesThisUnknown
            case .unconfirmed:
                state.signOutError = UntranslatedL10n.screenWitlyDevicesUnconfirmed
            case .other:
                state.signOutError = UntranslatedL10n.screenWitlyDevicesSignOutFailed
            }
            return false
        }
    }
    
    /// Those that the page lists as others, as the app goes by its own device ID.
    private func signOutOthers() async throws {
        guard !isOwnDeviceAgreed, case .loaded(let devices) = state.list else { return try await service.signOutOtherDevices() }
        var failure: Error?
        for device in devices where !device.isThisDevice {
            do {
                try await service.signOut(deviceID: device.id)
            } catch {
                // It is about this phone, so the others would get the same answer.
                guard WitlyDevicesFailure(error) != .signInRequired else { throw error }
                failure = failure ?? error
            }
        }
        if let failure {
            throw failure
        }
    }
    
    private func isStillThere(_ device: WitlyDevice, after request: WitlyDeviceSignOut) -> Bool {
        switch request {
        case .one(let asked): device.id == asked.id
        case .allOthers: !device.isThisDevice
        }
    }
}
