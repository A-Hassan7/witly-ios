//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

typealias RoomMemberDetailsScreenViewModelType = StateStoreViewModel<RoomMemberDetailsScreenViewState, RoomMemberDetailsScreenViewAction>

class RoomMemberDetailsScreenViewModel: RoomMemberDetailsScreenViewModelType, RoomMemberDetailsScreenViewModelProtocol {
    private let roomProxy: JoinedRoomProxyProtocol
    private let userSession: UserSessionProtocol
    private let analytics: AnalyticsServiceProtocol
    private let userIndicatorController: UserIndicatorControllerProtocol
    private let permalinkBuilder: PermalinkBuilder
    private let witlyBlocking: WitlyBlocking // WITLY SEAM (real block)
    private var witlyIsClosed = false // WITLY SEAM (real block)
    
    private var actionsSubject: PassthroughSubject<RoomMemberDetailsScreenViewModelAction, Never> = .init()
    
    private var roomMemberProxy: RoomMemberProxyProtocol?
    
    var actions: AnyPublisher<RoomMemberDetailsScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(userID: String,
         roomProxy: JoinedRoomProxyProtocol,
         userSession: UserSessionProtocol,
         analytics: AnalyticsServiceProtocol,
         userIndicatorController: UserIndicatorControllerProtocol,
         witlyBlocking: WitlyBlocking? = nil) {
        self.roomProxy = roomProxy
        self.userSession = userSession
        self.userIndicatorController = userIndicatorController
        self.analytics = analytics
        permalinkBuilder = PermalinkBuilder(userSettings: userSession.userSettings)
        self.witlyBlocking = witlyBlocking ?? .init(clientProxy: userSession.clientProxy) // WITLY SEAM (real block)
        
        let initialViewState = RoomMemberDetailsScreenViewState(userID: userID, bindings: .init())
        
        super.init(initialViewState: userSession.userHooks.roomMemberDetailsScreenHook.update(initialViewState),
                   mediaProvider: userSession.mediaProvider)
        
        showMemberLoadingIndicator()
        
        Task {
            await loadMember()
            hideMemberLoadingIndicator()
        }
        
        roomProxy.identityStatusChangesPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] changes in
                if changes.map(\.userId).contains(userID) {
                    Task { await self?.loadMember() }
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Public
    
    func stop() {
        state.bindings.mediaPreviewItem?.dismissImmediately()
        state.bindings.mediaPreviewItem = nil
        
        hideMemberLoadingIndicator()
        // WITLY SEAM (real block)
        witlyIsClosed = true
        userIndicatorController.retractWitlyBlockNotice()
    }
    
    override func process(viewAction: RoomMemberDetailsScreenViewAction) {
        switch viewAction {
        case .showUnignoreAlert:
            // WITLY SEAM (block words)
            state.bindings.ignoreUserAlert = .init(action: .unignore, witlyUnblockMessage: state.witlyBlock.unblockQuestion)
        case .showIgnoreAlert:
            // WITLY SEAM (block words)
            updateWitlyBlockedChat() // WITLY SEAM (real block)
            state.bindings.ignoreUserAlert = .init(action: .ignore, witlyMessage: state.witlyBlock.question ?? WitlyBlockWords.message(userID: state.userID, roomID: roomProxy.id, clientProxy: userSession.clientProxy))
        case .ignoreConfirmed:
            Task { await ignoreUser() }
        case .unignoreConfirmed:
            Task { await unignoreUser() }
        case .displayAvatar(let url):
            Task { await displayFullScreenAvatar(url) }
        case .openDirectChat:
            openDirectChat()
        case .createDirectChat:
            Task { await createDirectChat() }
        case .startCall(let roomID, let isVoiceCall):
            Task { await startCall(roomID: roomID, isVoiceCall: isVoiceCall) }
        case .verifyUser:
            actionsSubject.send(.verifyUser(userID: state.userID))
        case .withdrawVerification:
            Task { await userSession.clientProxy.withdrawUserIdentityVerification(state.userID) }
        }
    }
    
    // MARK: - Private
    
    private func loadMember() async {
        switch await roomProxy.getMember(userID: state.userID) {
        case .success(let member):
            roomMemberProxy = member
            state.memberDetails = RoomMemberDetails(withProxy: member)
            Task { await updateWitlyBlock() } // WITLY SEAM (real block)
            state.permalink = permalinkBuilder.fromUserID(member.userID)
            state.isOwnMemberDetails = member.userID == roomProxy.ownUserID
            switch userSession.clientProxy.directRoomForUserID(member.userID) {
            case .success(let roomID):
                state.dmRoomID = roomID
                state.witlyOtherApp = state.witlyOtherApp ?? WitlyOtherAppLink.inPlaceOfCalls(inRoom: roomID, clientProxy: userSession.clientProxy) // WITLY SEAM (open-app)
            case .failure:
                break
            }
        case .failure(let error):
            MXLog.warning("Failed to find member: \(error)")
            // As we didn't find a member with the specified user ID in this room we instead
            // fall back to showing a generic user profile screen as the source is likely
            // a message containing a permalink to someone who's not in this room.
            actionsSubject.send(.openUserProfile)
        }
        
        if case .success(.some(let identity)) = await userSession.clientProxy.userIdentity(for: state.userID, fallBackToServer: true) {
            state.verificationState = .witlyEffective(for: state.userID, identity: identity)
        } else {
            MXLog.error("Failed to find the member's identity.")
        }
    }
    
    private func ignoreUser() async {
        guard let roomMemberProxy else {
            fatalError()
        }
        
        userIndicatorController.retractWitlyBlockNotice() // WITLY SEAM (real block)
        state.isProcessingIgnoreRequest = true
        // WITLY SEAM (real block)
        let result = await witlyBlocking.block(roomMemberProxy.userID, in: witlyBlocking.chat(roomProxy.id, with: roomMemberProxy.userID), isBlockedInWitly: false)
        state.isProcessingIgnoreRequest = false
        witlyShowAfterClosing(result, isBlocked: true) // WITLY SEAM (real block)
        switch result {
        case .success(let answer):
            var details = state.memberDetails
            details?.isIgnored = true
            state.memberDetails = details
            
            Task { await updateMembers() }
            await witlyShow(answer, isBlocked: true) // WITLY SEAM (real block)
        case .failure:
            state.bindings.alertInfo = .init(id: .unknown)
        }
    }
    
    private func unignoreUser(_ witlyChange: WitlyBlocking.Change? = nil) async {
        guard let roomMemberProxy else {
            fatalError()
        }
        
        userIndicatorController.retractWitlyBlockNotice() // WITLY SEAM (real block)
        state.isProcessingIgnoreRequest = true
        // WITLY SEAM (real block)
        let result = if let witlyChange {
            await witlyBlocking.undo(witlyChange)
        } else {
            await witlyBlocking.unblock(roomMemberProxy.userID, in: witlyBlocking.chat(roomProxy.id, with: roomMemberProxy.userID))
        }
        state.isProcessingIgnoreRequest = false
        witlyShowAfterClosing(result, isBlocked: false) // WITLY SEAM (real block)
        switch result {
        case .success(let answer):
            var details = state.memberDetails
            details?.isIgnored = false
            state.memberDetails = details
            
            Task { await updateMembers() }
            await witlyShow(answer, isBlocked: false) // WITLY SEAM (real block)
        case .failure:
            state.bindings.alertInfo = .init(id: .unknown)
        }
    }
    
    // WITLY SEAM (real block)
    
    private func updateWitlyBlockedChat() {
        state.witlyBlock.isOn = witlyBlocking.isOn
        state.witlyBlock.chat = witlyBlocking.chat(roomProxy.id, with: state.userID)
        state.witlyBlock.appName = WitlyBlockWords.platform(userID: state.userID, roomID: roomProxy.id, clientProxy: userSession.clientProxy).displayName
    }
    
    /// Where the person is blocked, for the row and the question.
    private func updateWitlyBlock() async {
        guard witlyBlocking.isOn else { return }
        updateWitlyBlockedChat()
        guard state.memberDetails?.isIgnored == true else {
            state.witlyBlock.place = nil
            return
        }
        let place = await witlyBlocking.place(of: state.userID, in: state.witlyBlock.chat)
        if state.memberDetails?.isIgnored == true {
            state.witlyBlock.place = place
        }
    }
    
    /// An alert would belong to a page that is gone.
    private func witlyShowAfterClosing(_ result: Result<WitlyBlocking.Answer, ClientProxyError>, isBlocked: Bool) {
        guard witlyIsClosed else { return }
        witlyBlocking.showAfterClosing(result, isBlocked: isBlocked, in: userIndicatorController)
    }
    
    private func witlyShow(_ answer: WitlyBlocking.Answer, isBlocked: Bool) async {
        guard !witlyIsClosed else { return }
        switch answer {
        case .done:
            break
        case .blocked(let change):
            userIndicatorController.showWitlyBlockNotice(change) { await self.unignoreUser(change) }
        case .onlyInWitly(let appName):
            let words = WitlyBlockWords.onlyInWitly(isBlocked: isBlocked, appName: appName)
            state.bindings.alertInfo = .init(id: .unknown, title: words.title, message: words.message)
        }
        await updateWitlyBlock()
    }
    
    private func updateMembers() async {
        // Manually update the room's members to recompute with the new ignored state.
        await roomProxy.updateMembers()
    }
    
    private func displayFullScreenAvatar(_ url: URL) async {
        guard let roomMemberProxy else {
            fatalError()
        }
        
        let loadingIndicatorIdentifier = "roomMemberAvatarLoadingIndicator"
        userIndicatorController.submitIndicator(UserIndicator(id: loadingIndicatorIdentifier, type: .modal, title: L10n.commonLoading, persistent: true))
        defer { userIndicatorController.retractIndicatorWithId(loadingIndicatorIdentifier) }
        
        state.bindings.mediaPreviewItem = await MediaPreviewItem.load(from: url, title: roomMemberProxy.displayName, using: userSession.mediaProvider)
    }
    
    private func openDirectChat() {
        guard let roomMemberProxy else { fatalError() }
        
        let loadingIndicatorIdentifier = "openDirectChatLoadingIndicator"
        userIndicatorController.submitIndicator(UserIndicator(id: loadingIndicatorIdentifier,
                                                              type: .modal(progress: .indeterminate, interactiveDismissDisabled: true, allowsInteraction: false),
                                                              title: L10n.commonLoading,
                                                              persistent: true),
                                                delay: .milliseconds(200))
        defer { userIndicatorController.retractIndicatorWithId(loadingIndicatorIdentifier) }
        
        switch userSession.clientProxy.directRoomForUserID(roomMemberProxy.userID) {
        case .success(let roomID):
            if let roomID {
                actionsSubject.send(.openDirectChat(roomID: roomID))
            } else if roomProxy.details.historySharingState != RoomHistorySharingState.hidden {
                Task {
                    let identity = await self.userSession.clientProxy.userIdentity(for: roomMemberProxy.userID, fallBackToServer: false)
                    let user: UserProfile = .init(userID: roomMemberProxy.userID, displayName: roomMemberProxy.displayName, avatarURL: roomMemberProxy.avatarURL)
                    let isUnknown = if case .success(let identity) = identity {
                        identity == nil
                    } else {
                        true
                    }
                    self.state.bindings.inviteConfirmationUser = .init(user: user, isUnknown: isUnknown)
                }
            } else {
                state.bindings.inviteConfirmationUser = .init(user: .init(userID: roomMemberProxy.userID, displayName: roomMemberProxy.displayName, avatarURL: roomMemberProxy.avatarURL), isUnknown: false)
            }
        case .failure:
            state.bindings.alertInfo = .init(id: .failedOpeningDirectChat)
        }
    }
    
    private func createDirectChat() async {
        guard let roomMemberProxy else { fatalError() }
        
        let loadingIndicatorIdentifier = "createDirectChatLoadingIndicator"
        userIndicatorController.submitIndicator(UserIndicator(id: loadingIndicatorIdentifier,
                                                              type: .modal(progress: .indeterminate, interactiveDismissDisabled: true, allowsInteraction: false),
                                                              title: L10n.commonLoading,
                                                              persistent: true),
                                                delay: .milliseconds(200))
        defer { userIndicatorController.retractIndicatorWithId(loadingIndicatorIdentifier) }
        
        let parameters = userSession.userHooks.roomMemberDetailsScreenHook.update(.directRoom(userID: roomMemberProxy.userID))
        switch await userSession.clientProxy.createRoom(parameters) {
        case .success(let roomID):
            analytics.trackCreatedRoom(isDM: true, joinRule: .Invite)
            actionsSubject.send(.openDirectChat(roomID: roomID))
        case .failure:
            state.bindings.alertInfo = .init(id: .failedOpeningDirectChat)
        }
    }
    
    private func startCall(roomID: String, isVoiceCall: Bool) async {
        guard case let .joined(roomProxy) = await userSession.clientProxy.roomForIdentifier(roomID) else {
            showErrorIndicator()
            return
        }
        userSession.elementCallService.requestCall(roomProxy: roomProxy, isVoiceCall: isVoiceCall)
    }
    
    // MARK: User Indicators
    
    private var loadingIndicatorIdentifier: String {
        "\(Self.self)-Loading"
    }
    
    private var statusIndicatorIdentifier: String {
        "\(Self.self)-Status"
    }
    
    private func showMemberLoadingIndicator() {
        userIndicatorController.submitIndicator(UserIndicator(id: loadingIndicatorIdentifier,
                                                              type: .modal(progress: .indeterminate, interactiveDismissDisabled: false, allowsInteraction: true),
                                                              title: L10n.commonLoading,
                                                              persistent: true),
                                                delay: .milliseconds(100))
    }
    
    private func hideMemberLoadingIndicator() {
        userIndicatorController.retractIndicatorWithId(loadingIndicatorIdentifier)
    }
    
    private func showErrorIndicator() {
        userIndicatorController.submitIndicator(UserIndicator(id: statusIndicatorIdentifier,
                                                              type: .toast,
                                                              title: L10n.errorUnknown,
                                                              icon: \.close))
    }
}
