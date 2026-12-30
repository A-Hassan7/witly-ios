//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

@testable import ElementX
import Testing

@MainActor
struct ResolveVerifiedUserSendFailureScreenViewModelTests {
    private let roomProxy = JoinedRoomProxyMock(.init())
    
    @Test
    func unsignedDevice() async throws {
        // Given a failure where a single user has an unverified device
        let userID = "@alice:matrix.org"
        let viewModel = makeViewModel(with: .hasUnsignedDevice(devices: [userID: ["DEVICE1"]]))
        
        try await verifyResolving(viewModel: viewModel, userIDs: [userID])
    }
    
    @Test
    func multipleUnsignedDevices() async throws {
        // Given a failure where a multiple users have unverified devices.
        let userIDs = ["@alice:matrix.org", "@bob:matrix.org", "@charlie:matrix.org"]
        let devices = Dictionary(uniqueKeysWithValues: userIDs.map { ($0, ["DEVICE1, DEVICE2"]) })
        let viewModel = makeViewModel(with: .hasUnsignedDevice(devices: devices))
        
        try await verifyResolving(viewModel: viewModel, userIDs: userIDs, assertStrings: false)
    }
    
    @Test
    func changedIdentity() async throws {
        // Given a failure where a single user's identity has changed.
        let userID = "@alice:matrix.org"
        let viewModel = makeViewModel(with: .changedIdentity(users: [userID]))
        
        try await verifyResolving(viewModel: viewModel, userIDs: [userID])
    }
    
    @Test
    func multipleChangedIdentities() async throws {
        // Given a failure where a multiple users have unverified devices.
        let userIDs = ["@alice:matrix.org", "@bob:matrix.org", "@charlie:matrix.org"]
        let viewModel = makeViewModel(with: .changedIdentity(users: userIDs))
        
        try await verifyResolving(viewModel: viewModel, userIDs: userIDs)
    }
    
    // MARK: Witly: the user's own devices
    
    @Test
    func ownUnsignedDeviceCannotBeAccepted() async throws {
        // Given a failure because of the user's own unconfirmed device.
        let viewModel = makeViewModel(with: .hasUnsignedDevice(devices: [roomProxy.ownUserID: ["DEVICE1"]]))
        #expect(viewModel.context.viewState.isYou)
        #expect(!viewModel.context.viewState.witlyCanResolve)
        #expect(viewModel.context.viewState.witlySubtitle == nil)
        
        // When trying to send the message anyway, then nothing happens.
        let deferred = deferFailure(viewModel.actionsPublisher, timeout: .seconds(1)) { $0 == .dismiss }
        viewModel.context.send(viewAction: .resolveAndResend)
        try await deferred.fulfill()
        #expect(!roomProxy.ignoreDeviceTrustAndResendDevicesSendHandleCalled)
    }
    
    @Test
    func sendingAnywayLeavesOwnDevicesOut() async throws {
        // Given a failure because of the user's own device and one of somebody else.
        let viewModel = makeViewModel(with: .hasUnsignedDevice(devices: [roomProxy.ownUserID: ["DEVICE1"], "@alice:matrix.org": ["DEVICE2"]]))
        #expect(!viewModel.context.viewState.isYou)
        #expect(viewModel.context.viewState.witlyCanResolve)
        #expect(viewModel.context.viewState.witlySubtitle == viewModel.context.viewState.subtitle)
        
        // When sending the message anyway.
        let deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .dismiss }
        viewModel.context.send(viewAction: .resolveAndResend)
        try await deferred.fulfill()
        
        // Then only the device of the other person is accepted.
        #expect(roomProxy.ignoreDeviceTrustAndResendDevicesSendHandleReceivedArguments?.devices == ["@alice:matrix.org": ["DEVICE2"]])
    }
    
    @Test
    func ownChangedIdentityCannotBeAccepted() async throws {
        // Given a failure because of the user's own changed identity.
        let viewModel = makeViewModel(with: .changedIdentity(users: [roomProxy.ownUserID]))
        #expect(viewModel.context.viewState.isYou)
        #expect(!viewModel.context.viewState.witlyCanResolve)
        #expect(viewModel.context.viewState.witlySubtitle == nil)
        
        // When trying to send the message anyway, then nothing happens.
        let deferred = deferFailure(viewModel.actionsPublisher, timeout: .seconds(1)) { $0 == .dismiss }
        viewModel.context.send(viewAction: .resolveAndResend)
        try await deferred.fulfill()
        #expect(!roomProxy.withdrawVerificationAndResendUserIDsSendHandleCalled)
    }
    
    @Test
    func sendingAnywayLeavesTheOwnIdentityOut() async throws {
        // Given a failure because of the user's own changed identity and the one of somebody else.
        let viewModel = makeViewModel(with: .changedIdentity(users: [roomProxy.ownUserID, "@alice:matrix.org"]))
        #expect(!viewModel.context.viewState.isYou)
        #expect(viewModel.context.viewState.witlyCanResolve)
        #expect(viewModel.context.viewState.witlySubtitle == viewModel.context.viewState.subtitle)
        
        // When sending the message anyway.
        let deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .dismiss }
        viewModel.context.send(viewAction: .resolveAndResend)
        try await deferred.fulfill()
        
        // Then only the identity of the other person is accepted.
        #expect(roomProxy.withdrawVerificationAndResendUserIDsSendHandleReceivedArguments?.userIDs == ["@alice:matrix.org"])
    }
    
    // MARK: Helpers
    
    private func makeViewModel(with failure: TimelineItemSendFailure.VerifiedUser) -> ResolveVerifiedUserSendFailureScreenViewModel {
        ResolveVerifiedUserSendFailureScreenViewModel(failure: failure,
                                                      sendHandle: .mock,
                                                      roomProxy: roomProxy,
                                                      userIndicatorController: UserIndicatorControllerMock())
    }
    
    private func verifyResolving(viewModel: ResolveVerifiedUserSendFailureScreenViewModel, userIDs: [String], assertStrings: Bool = true) async throws {
        var remainingUserIDs = userIDs
        let context = viewModel.context
        
        while remainingUserIDs.count > 1 {
            // Verify that the strings are being updated.
            if assertStrings {
                try verifyDisplayName(context: context, from: remainingUserIDs)
            }
            
            // When resolving the first failure.
            let deferredFailure = deferFailure(viewModel.actionsPublisher, timeout: .milliseconds(300)) { $0 == .dismiss }
            context.send(viewAction: .resolveAndResend)
            
            // Then the sheet should remain open for the next failure.
            try await deferredFailure.fulfill()
            
            remainingUserIDs.removeFirst()
        }
        
        // Verify the final string.
        if assertStrings {
            try verifyDisplayName(context: context, from: remainingUserIDs)
        }
        
        // When resolving the final failure.
        let deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .dismiss }
        context.send(viewAction: .resolveAndResend)
        
        // Then the sheet should be dismissed.
        try await deferred.fulfill()
    }
    
    private func verifyDisplayName(context: ResolveVerifiedUserSendFailureScreenViewModel.Context, from remainingUserIDs: [String]) throws {
        let userID = try #require(remainingUserIDs.first, "There should be a user ID to check.")
        let displayName = try #require(roomProxy.membersPublisher.value.first { $0.userID == userID }?.displayName,
                                       "There should be a matching mock user")
        
        #expect(context.viewState.title.contains(displayName))
        #expect(context.viewState.subtitle.contains(displayName))
    }
}
