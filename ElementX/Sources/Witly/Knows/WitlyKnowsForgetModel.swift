//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// Making Witly forget one line of a chat, or everything of it: first what goes, then doing it once the user has
/// confirmed that. "Make Witly forget" in AGChat's `docs/mobile-integration.md`. There is no Undo.
@Observable
final class WitlyKnowsForgetModel: Identifiable {
    enum Phase: Equatable {
        case checking
        case ready(WitlyForgetCheck)
        case forgetting(WitlyForgetCheck)
        /// `confirmed` is what the user had confirmed, and nil when it was the check that failed.
        case failed(isOffline: Bool, confirmed: WitlyForgetCheck?)
    }
    
    enum Outcome: Equatable {
        /// With the IDs of the lines that went, or nil for the whole chat.
        case forgotten(memoryIDs: Set<String>?)
        /// Witly didn't remember it any more.
        case gone
    }
    
    /// How often a call is made while the one before it is still running on the backend.
    static let maxAttempts = 10
    
    let chatName: String
    /// Nil for the whole chat.
    let line: WitlyKnowsLine?
    private(set) var phase = Phase.checking
    /// Set once there is nothing left to do here.
    private(set) var outcome: Outcome?
    
    @ObservationIgnored private let roomID: String
    @ObservationIgnored private let service: WitlyContextServiceProtocol
    @ObservationIgnored private let retryDelay: Duration
    @ObservationIgnored private let onEnd: (Outcome) async -> Void
    
    var isForgetting: Bool {
        if case .forgetting = phase {
            true
        } else {
            false
        }
    }
    
    init(roomID: String, chatName: String, line: WitlyKnowsLine?, service: WitlyContextServiceProtocol,
         retryDelay: Duration = .seconds(2), onEnd: @escaping (Outcome) async -> Void = { _ in }) {
        self.roomID = roomID
        self.chatName = chatName
        self.line = line
        self.service = service
        self.retryDelay = retryDelay
        self.onEnd = onEnd
    }
    
    func check() async {
        guard phase == .checking else { return }
        do {
            // Awaited on its own first: waiting inside the case has crashed optimised builds (AGENTS.md §6).
            let check = try await whileBusy { try await service.forgetCheck(roomID: roomID, id: line?.memoryID) }
            phase = .ready(check)
        } catch {
            await failed(error, confirmed: nil)
        }
    }
    
    /// Only what is on the screen is ever confirmed.
    func forget() async {
        guard case .ready(let check) = phase else { return }
        await send(check)
    }
    
    func tryAgain() async {
        guard case .failed(_, let confirmed) = phase else { return }
        if let confirmed {
            await send(confirmed)
        } else {
            phase = .checking
            await check()
        }
    }
    
    // MARK: - Private
    
    private func send(_ check: WitlyForgetCheck) async {
        phase = .forgetting(check)
        do {
            try await whileBusy { try await service.forget(roomID: roomID, id: line?.memoryID, code: check.code) }
            await end(.forgotten(memoryIDs: line?.memoryID.map { Set([$0] + (check.also + check.rewritten).map(\.id)) }))
        } catch let error as AGChatAPIError where error.status == 409 {
            // Something else would go now, so the user has to see that first.
            phase = .checking
            await self.check()
        } catch {
            await failed(error, confirmed: check)
        }
    }
    
    /// The backend takes these calls one at a time and answers 429 meanwhile.
    private func whileBusy<Value>(_ call: () async throws -> Value) async throws -> Value {
        for _ in 1..<Self.maxAttempts {
            do {
                return try await call()
            } catch let error as AGChatAPIError where error.status == 429 {
                try await Task.sleep(for: retryDelay)
            }
        }
        return try await call()
    }
    
    private func failed(_ error: Error, confirmed: WitlyForgetCheck?) async {
        // The screen went, or the lock closed. It checks again when it is back.
        guard !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
        if (error as? AGChatAPIError)?.status == 404 {
            await end(.gone)
        } else {
            WitlyLog.warning("knows: forgetting failed: \(type(of: error))")
            phase = .failed(isOffline: (error as? URLError)?.isWitlyOffline == true, confirmed: confirmed)
        }
    }
    
    private func end(_ outcome: Outcome) async {
        self.outcome = outcome
        await onEnd(outcome)
    }
}

// MARK: - What goes

extension WitlyForgetCheck {
    /// "These go with it" for one line, "This goes" for a whole chat. Empty when nothing else does.
    func goes(isWholeChat: Bool) -> [String] {
        func counted(_ count: Int, _ one: String, _ many: (Int) -> String) -> [String] {
            count > 0 ? [count == 1 ? one : many(count)] : []
        }
        let kinds: [(String, String, (Int) -> String)] = [
            ("photo", UntranslatedL10n.screenWitlyKnowsForgetOnePhoto, UntranslatedL10n.screenWitlyKnowsForgetPhotos),
            ("voice_note", UntranslatedL10n.screenWitlyKnowsForgetOneVoiceNote, UntranslatedL10n.screenWitlyKnowsForgetVoiceNotes),
            ("sticker", UntranslatedL10n.screenWitlyKnowsForgetOneSticker, UntranslatedL10n.screenWitlyKnowsForgetStickers),
            ("gif", UntranslatedL10n.screenWitlyKnowsForgetOneGif, UntranslatedL10n.screenWitlyKnowsForgetGifs),
            ("video", UntranslatedL10n.screenWitlyKnowsForgetOneVideo, UntranslatedL10n.screenWitlyKnowsForgetVideos)
        ]
        let noted = kinds.flatMap { kind, one, many in counted(media[kind] ?? 0, one, many) }
        let answers = counted(askAnswers, UntranslatedL10n.screenWitlyKnowsForgetOneAnswer, UntranslatedL10n.screenWitlyKnowsForgetAnswers)
        let you = counted(aboutYou, UntranslatedL10n.screenWitlyKnowsForgetOneAboutYou, UntranslatedL10n.screenWitlyKnowsForgetAboutYou)
        if isWholeChat {
            let learned = counted(things, UntranslatedL10n.screenWitlyKnowsForgetOneThing, UntranslatedL10n.screenWitlyKnowsForgetThings)
            return learned + noted + answers + you
        } else {
            return also.map(\.text) + answers + noted + you
        }
    }
}
