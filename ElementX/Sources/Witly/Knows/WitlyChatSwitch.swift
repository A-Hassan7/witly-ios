//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// "Witly in this chat": what switching it does, from wherever that is done. Off is checked first, on needs no check.
@Observable
final class WitlyChatSwitch {
    let roomID: String
    /// The check before it is switched off, while it is open.
    var check: WitlyKnowsForgetModel?
    /// Why switching it on didn't work.
    var problem: WitlyKnowsForgetModel.Failure?
    private(set) var isTurningOn = false
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    
    var isOn: Bool {
        !loader.chatsOff.isOff(roomID)
    }
    
    init(roomID: String, loader: WitlyKnowsLoader) {
        self.roomID = roomID
        self.loader = loader
    }
    
    /// Asks the server, as another device may have switched. False when it couldn't say.
    func refresh() async -> Bool {
        await loader.chatsOff.load()
    }
    
    func set(_ isOn: Bool) {
        if isOn {
            Task { await turnOn() }
        } else {
            check = loader.turnOffModel(roomID: roomID)
        }
    }
    
    func turnOn() async {
        guard !isTurningOn else { return }
        isTurningOn = true
        defer { isTurningOn = false }
        problem = nil
        do {
            try await loader.turnOn(roomID: roomID)
        } catch {
            WitlyLog.warning("off: turning on failed: \(type(of: error))")
            if !WitlyKnowsForgetModel.isUnanswered(error) {
                problem = (error as? URLError)?.isWitlyOffline == true ? .offline : .nothingDone
            } else if await loader.chatsOff.load() {
                // It may have happened, and now it shows whether it did.
                loader.changed(roomID: roomID)
            } else {
                problem = .unconfirmed
            }
        }
    }
}
