//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

@MainActor
struct WitlyWaitingMessagesTests {
    private static let failed = TimelineItemDeliveryStatus.sendingFailed(.unknown(reason: "Too large"))
    private static let failedForDevices = TimelineItemDeliveryStatus.sendingFailed(.verifiedUser(.hasUnsignedDevice(devices: ["@me:example.com": ["PHONE"]])))
    private static let offline = TimelineItemDeliveryStatus.sendingFailed(.unknown(reason: "No network", witlyIsTemporary: true))
    
    @Test
    func onlyWhatIsBehindAFailedMessageWaits() {
        #expect(waiting(nil, .sending, Self.failed, .sending, .sending) == [3, 4])
        #expect(waiting(nil, Self.failedForDevices, .sending) == [2])
    }
    
    @Test
    func aFailedMessageDoesNotWait() {
        #expect(waiting(Self.failed, Self.failed, .sending) == [2])
        // The first one is on its way again.
        #expect(waiting(.sending, Self.failed, .sending) == [2])
    }
    
    @Test
    func withoutAFailureNothingWaits() {
        #expect(waiting() == [])
        #expect(waiting(nil, .sent, .sending, .sending) == [])
    }
    
    @Test
    func aFailureThatPassesByItselfHoldsNothingUp() {
        #expect(waiting(Self.offline, .sending) == [])
        #expect(waiting(Self.offline, Self.failed, .sending) == [2])
    }
    
    @Test
    func theAppTellsTheTwoKindsOfFailureApart() {
        #expect(status(.sendingFailed(error: .genericApiError(msg: "Too large"), isRecoverable: false)) == Self.failed)
        #expect(status(.sendingFailed(error: .genericApiError(msg: "No network"), isRecoverable: true)) == Self.offline)
        #expect(status(.sendingFailed(error: .expiredAccessToken, isRecoverable: false)) == .sendingFailed(.unknown(reason: nil, witlyIsTemporary: true)))
        // One that is only marked because of an earlier one.
        #expect(status(.sendingFailed(error: .genericApiError(msg: ""), isRecoverable: false)) == .sendingFailed(.unknown(reason: nil)))
    }
    
    // MARK: - Helpers
    
    /// The positions of the messages that wait, in a chat whose messages have these states.
    private func waiting(_ statuses: TimelineItemDeliveryStatus?...) -> [Int] {
        let items = statuses.enumerated().map { index, status in
            TextRoomTimelineItem(id: .event(uniqueID: .init("\(index)"), eventOrTransactionID: .transactionID("\(index)")),
                                 timestamp: .mock,
                                 isOutgoing: true,
                                 isEditable: false,
                                 canBeRepliedTo: false,
                                 sender: .init(id: "@me:example.com"),
                                 content: .init(body: "Invented"),
                                 properties: .init(deliveryStatus: status))
        }
        let ids = WitlyWaitingMessages.ids(in: items)
        return items.indices.filter { ids.contains(items[$0].id) }
    }
    
    private func status(_ state: EventSendState) -> TimelineItemDeliveryStatus? {
        EventTimelineItemProxy(item: .init(configuration: .init(localSendState: state)), uniqueID: .init("0")).deliveryStatus
    }
}
