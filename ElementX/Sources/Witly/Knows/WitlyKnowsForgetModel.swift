//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// Making Witly forget one line of a chat, or everything of it, or switching it off there: first what goes, then doing it
/// once the user has confirmed that. "Make Witly forget" and "Switch Witly off in a chat" in AGChat's
/// `docs/mobile-integration.md`. There is no Undo.
@Observable
final class WitlyKnowsForgetModel: Identifiable {
    enum Phase: Equatable {
        case checking
        case ready(WitlyForgetCheck)
        case forgetting(WitlyForgetCheck)
        /// `confirmed` is what the user had confirmed, and nil when it was the check that failed.
        case failed(Failure, confirmed: WitlyForgetCheck?)
    }
    
    enum Failure: Equatable {
        case offline
        /// A confirmed call got no answer, so it may or may not have happened.
        case unconfirmed
        case nothingDone
    }
    
    enum Outcome: Equatable {
        /// With the IDs of the lines that went, or nil for the whole chat.
        case forgotten(memoryIDs: Set<String>?)
        /// Witly didn't remember it any more.
        case gone
        /// A confirmed call got no answer. The screen stays, to try again or close.
        case unconfirmed
        case turnedOff
    }
    
    /// How often a call is made while the one before it is still running on the backend.
    static let maxAttempts = 10
    
    let chatName: String
    /// Nil for the whole chat.
    let line: WitlyKnowsLine?
    /// Switching Witly off in the chat, which deletes what forgetting the whole chat would.
    let isTurningOff: Bool
    /// The line under the title of that: the chat's name and app.
    let subtitle: String?
    private(set) var phase = Phase.checking
    /// Set once there is nothing left to do here.
    private(set) var outcome: Outcome?
    
    @ObservationIgnored private let roomID: String
    @ObservationIgnored private let service: WitlyContextServiceProtocol
    @ObservationIgnored private let retryDelay: Duration
    @ObservationIgnored private let onOutcome: (Outcome) async -> Void
    /// What a Forget that got no answer had confirmed. A later try that fails says nothing about it, so it stays until a
    /// check shows that there is still something to forget.
    @ObservationIgnored private var unconfirmed: WitlyForgetCheck?
    
    var isForgetting: Bool {
        if case .forgetting = phase {
            true
        } else {
            false
        }
    }
    
    init(roomID: String, chatName: String, line: WitlyKnowsLine?, isTurningOff: Bool = false, subtitle: String? = nil,
         service: WitlyContextServiceProtocol, retryDelay: Duration = .seconds(2), onOutcome: @escaping (Outcome) async -> Void = { _ in }) {
        self.roomID = roomID
        self.chatName = chatName
        self.line = line
        self.isTurningOff = isTurningOff
        self.subtitle = subtitle
        self.service = service
        self.retryDelay = retryDelay
        self.onOutcome = onOutcome
    }
    
    func check() async {
        guard phase == .checking else { return }
        do {
            // Awaited on its own first: waiting inside the case has crashed optimised builds (AGENTS.md §6).
            let check = try await whileBusy {
                try await isTurningOff ? service.offCheck(roomID: roomID) : service.forgetCheck(roomID: roomID, id: line?.memoryID)
            }
            unconfirmed = nil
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
            try await whileBusy {
                if isTurningOff {
                    try await service.turnOff(roomID: roomID, code: check.code)
                } else {
                    try await service.forget(roomID: roomID, id: line?.memoryID, code: check.code)
                }
            }
            await end(done(check))
        } catch let error as AGChatAPIError where error.status == 409 && (!isTurningOff || error.code == "changed") {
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
        if confirmed == nil, error is CancellationError || (error as? URLError)?.code == .cancelled {
            return
        }
        if !isTurningOff, (error as? AGChatAPIError)?.status == 404 {
            // Gone after a Forget that got no answer: that one did it.
            await end(unconfirmed.map(done) ?? .gone)
            return
        }
        WitlyLog.warning("knows: forgetting failed: \(type(of: error))")
        let isUnanswered = confirmed != nil && Self.isUnanswered(error)
        if isUnanswered {
            unconfirmed = confirmed
        }
        let isOffline = (error as? URLError)?.isWitlyOffline == true
        phase = .failed(unconfirmed != nil ? .unconfirmed : isOffline ? .offline : .nothingDone, confirmed: confirmed)
        if isUnanswered {
            await onOutcome(.unconfirmed)
        }
    }
    
    private func done(_ check: WitlyForgetCheck) -> Outcome {
        isTurningOff ? .turnedOff : .forgotten(memoryIDs: line?.memoryID.map { Set([$0] + (check.also + check.rewritten).map(\.id)) })
    }
    
    /// Whether a change that failed this way may have happened: the connection went after sending it, it timed out, or only
    /// a gateway answered.
    static func isUnanswered(_ error: Error) -> Bool {
        switch error {
        case let error as URLError: ![.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff].contains(error.code)
        case let error as AGChatAPIError: [-1, 502, 504].contains(error.status)
        default: error is CancellationError
        }
    }
    
    private func end(_ outcome: Outcome) async {
        self.outcome = outcome
        await onOutcome(outcome)
    }
}

// MARK: - What goes

extension WitlyForgetCheck {
    /// Before Witly is turned off, in both looks: what goes where Witly has learned nothing. The saved answers are the last point. Empty where nothing
    /// but them goes, as a sentence says that (`answersWithOff`).
    var goesWithOff: [String] {
        let others = things > 0 ? [] : goes(isWholeChat: true, listsAnswers: false)
        return others.isEmpty ? [] : others + savedAnswers
    }
    
    /// Before Witly is turned off, in both looks: how many saved answers go. Nil with none, and where they are in the list (`goesWithOff`).
    var answersWithOff: String? {
        guard goesWithOff.isEmpty else { return nil }
        return switch askAnswers {
        case ...0: nil
        case 1: UntranslatedL10n.screenWitlyOffAnswersOne
        default: UntranslatedL10n.screenWitlyOffAnswers(askAnswers)
        }
    }
    
    private var savedAnswers: [String] {
        switch askAnswers {
        case ...0: []
        case 1: [UntranslatedL10n.screenWitlyKnowsForgetOneAnswer]
        default: [UntranslatedL10n.screenWitlyKnowsForgetAnswers(askAnswers)]
        }
    }
    
    /// "These go with it" for one line, "This goes" for a whole chat. Empty when nothing else does.
    /// - Parameters:
    ///   - isWholeChat: everything of the chat goes, and not one line with what rests on it.
    ///   - listsAnswers: false for `goesWithOff`, which has the saved answers in another place.
    func goes(isWholeChat: Bool, listsAnswers: Bool = true) -> [String] {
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
        let answers = listsAnswers ? savedAnswers : []
        let you = counted(aboutYou, UntranslatedL10n.screenWitlyKnowsForgetOneAboutYou, UntranslatedL10n.screenWitlyKnowsForgetAboutYou)
        if isWholeChat {
            let learned = counted(things, UntranslatedL10n.screenWitlyKnowsForgetOneThing, UntranslatedL10n.screenWitlyKnowsForgetThings)
            return learned + noted + answers + you
        } else {
            return also.map(\.text) + answers + noted + you
        }
    }
}
