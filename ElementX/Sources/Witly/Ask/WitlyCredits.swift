//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation
import SwiftUI

/// What is left of the user's AI credits, shared by Suggestions and Ask Witly.
@Observable
final class WitlyCredits {
    /// A question can use up to about this many tokens.
    static let tokensPerQuestion = 20000
    
    private(set) var remaining: Int?
    /// The day the allowance is refilled, if the backend said so.
    private(set) var resetDate: Date?
    /// The backend turned down a request for lack of credits, whatever the balance says.
    private(set) var isRefused = false
    
    @ObservationIgnored private let load: () async throws -> WitlyCreditsResponse
    
    var isUsedUp: Bool {
        isRefused || remaining.map { $0 <= 0 } ?? false
    }
    
    var isNearlyUsedUp: Bool {
        !isUsedUp && remaining.map { $0 < Self.tokensPerQuestion } ?? false
    }
    
    /// "1 January", in words that fit in a sentence.
    var resetDateText: String? {
        resetDate.map(Self.text)
    }
    
    init(load: @escaping () async throws -> WitlyCreditsResponse) {
        self.load = load
    }
    
    func refresh() async {
        guard let response = try? await load() else { return }
        // A balance that can't be counted doesn't take a refusal back, and nor does a free answer.
        update(response, isRefused: isRefused && (response.tokensAllocated ?? 0) <= 0)
    }
    
    /// A request was turned down for lack of credits.
    @discardableResult
    func requestWasRefused() -> Task<Void, Never> {
        isRefused = true
        return Task {
            if let response = try? await load() {
                update(response, isRefused: true)
            }
        }
    }
    
    static func text(for resetDate: Date) -> String {
        resetDate.formatted(.dateTime.day().month(.wide))
    }
    
    nonisolated static func nextReset(after date: Date, period: String?) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(byAdding: period == "day" ? .day : .month, value: 1, to: date)
    }
    
    // MARK: - Private
    
    private func update(_ response: WitlyCreditsResponse, isRefused: Bool) {
        // Without an allowance there is nothing to count: the backend decides.
        remaining = (response.tokensAllocated ?? 0) > 0 ? response.tokensRemaining : nil
        resetDate = response.lastResetAt.flatMap { Self.nextReset(after: $0, period: response.resetPeriod) }
        self.isRefused = isRefused
    }
}

/// Says that the AI credits are used up and when there are more. The same card wherever they are needed.
struct WitlyCreditsUsedUpCard: View {
    let credits: WitlyCredits
    let action: () -> Void
    
    var body: some View {
        WitlyNoticeCard(title: UntranslatedL10n.screenWitlyCreditsUsedUpTitle,
                        message: credits.resetDateText.map { UntranslatedL10n.screenWitlyCreditsUsedUpMessage($0) },
                        actionTitle: UntranslatedL10n.screenWitlyCreditsAction, action: action)
    }
}
