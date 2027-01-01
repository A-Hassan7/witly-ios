//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

typealias BlockedUsersScreenViewModelType = StateStoreViewModelV2<BlockedUsersScreenViewState, BlockedUsersScreenViewAction>

class BlockedUsersScreenViewModel: BlockedUsersScreenViewModelType, BlockedUsersScreenViewModelProtocol {
    let hideProfiles: Bool
    let clientProxy: ClientProxyProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    
    // WITLY SEAM (real block)
    private let witlyBlocking: WitlyBlocking
    private var witlyReading: Task<Void, Never>?
    private var witlyReads = 0
    
    init(hideProfiles: Bool,
         userSession: UserSessionProtocol,
         userIndicatorController: UserIndicatorControllerProtocol,
         witlyBlocking: WitlyBlocking? = nil,
         witlyReadsAgainAfter: Duration = .seconds(15)) {
        self.hideProfiles = hideProfiles
        clientProxy = userSession.clientProxy
        self.userIndicatorController = userIndicatorController
        self.witlyBlocking = witlyBlocking ?? .init(clientProxy: userSession.clientProxy) // WITLY SEAM (real block)
        
        let ignoredUsers = clientProxy.ignoredUsersPublisher.value?.map { UserProfile(userID: $0) }
        
        super.init(initialViewState: BlockedUsersScreenViewState(blockedUsers: ignoredUsers ?? []),
                   mediaProvider: userSession.mediaProvider)
        
        showLoadingIndicator()
        
        clientProxy.ignoredUsersPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] blockedUsers in
                guard let blockedUsers else { return }
                Task { await self?.updateUsers(blockedUsers) }
            }
            .store(in: &cancellables)
        
        // WITLY SEAM (real block): the bridge can confirm it later, or the user changes it in WhatsApp, while the page is open.
        guard self.witlyBlocking.isOn else { return }
        witlyReading = Task { [weak self] in
            while !Task.isCancelled {
                await self?.readWitlyBlocks()
                guard self != nil else { return }
                try? await Task.sleep(for: witlyReadsAgainAfter)
            }
        }
    }
    
    isolated deinit {
        witlyReading?.cancel() // WITLY SEAM (real block)
    }
    
    // MARK: - Public
    
    override func process(viewAction: BlockedUsersScreenViewAction) {
        switch viewAction {
        case .unblockUser(let user):
            state.bindings.alertInfo = .init(id: .unblock,
                                             title: L10n.screenBlockedUsersUnblockAlertTitle,
                                             // WITLY SEAM (block words)
                                             message: WitlyBlockWords.unblockMessage(alsoIn: state.witly.places[user.id]?.isInOtherApp == true ? state.witly.chats[user.id]?.appName : nil),
                                             primaryButton: .init(title: L10n.screenBlockedUsersUnblockAlertAction, role: .destructive) { [weak self] in
                                                 self?.unblockUser(user)
                                             },
                                             secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil))
        case .copyUserID(let user):
            UIPasteboard.general.string = user.id
            userIndicatorController.submitIndicator(UserIndicator(id: Self.copiedIndicatorIdentifier,
                                                                  type: .toast,
                                                                  title: L10n.commonCopiedToClipboard,
                                                                  icon: \.check))
        }
    }
    
    func stop() {
        witlyReading?.cancel() // WITLY SEAM (real block)
        hideLoadingIndicator()
    }
    
    // MARK: - Private
    
    private func updateUsers(_ blockedUsers: [String]) async {
        defer { hideLoadingIndicator() }
        Task { await readWitlyBlocks() } // WITLY SEAM (real block)
        
        if hideProfiles {
            state.blockedUsers = blockedUsers.map { UserProfile(userID: $0) }
        } else {
            state.blockedUsers = await withTaskGroup(of: UserProfile.self) { group in
                for userID in blockedUsers {
                    group.addTask {
                        await self.profile(for: userID)
                    }
                }
                
                var profiles = [UserProfile]()
                for await profile in group {
                    profiles.append(profile)
                }
                return profiles
            }
        }
    }
    
    /// The client proxy isn't Sendable, fetch through this helper so that it
    /// never leaves the main actor when running calls in parallel.
    private func profile(for userID: String) async -> UserProfile {
        switch await clientProxy.profile(for: userID) {
        case .success(let profile): profile
        case .failure: UserProfile(userID: userID)
        }
    }
    
    private func unblockUser(_ user: UserProfile) {
        showLoadingIndicator()
        state.processingUserID = user.id
        
        Task {
            // WITLY SEAM (real block)
            let isBlockedInWitly = !witlyBlocking.isOn || clientProxy.ignoredUsersPublisher.value?.contains(user.id) != false
            switch await witlyBlocking.unblock(user.id, in: state.witly.chats[user.id], isBlockedInWitly: isBlockedInWitly) {
            case .success(.done), .success(.blocked):
                state.witly.remove(user.id)
            case .success(.onlyInWitly(let appName)):
                let words = WitlyBlockWords.onlyInWitly(isBlocked: false, appName: appName)
                state.bindings.alertInfo = .init(id: .error, title: words.title, message: words.message)
            case .failure:
                state.bindings.alertInfo = .init(id: .error)
            }
            await readWitlyBlocks()
            
            state.processingUserID = nil
            hideLoadingIndicator()
        }
    }
    
    // WITLY SEAM (real block)
    private func readWitlyBlocks() async {
        guard witlyBlocking.isOn, let blockedUsers = clientProxy.ignoredUsersPublisher.value else { return }
        witlyReads += 1
        let read = witlyReads
        let people = await witlyBlocking.people(blockedInWitly: blockedUsers, known: state.witly)
        // A later one knows more.
        if read == witlyReads {
            state.witly = people
        }
    }
    
    // MARK: Loading indicator
    
    private static let loadingIndicatorIdentifier = "\(BlockedUsersScreenViewModel.self)-Loading"
    private static let copiedIndicatorIdentifier = "\(BlockedUsersScreenViewModel.self)-Copied"
    
    private func showLoadingIndicator() {
        userIndicatorController.submitIndicator(UserIndicator(id: Self.loadingIndicatorIdentifier,
                                                              type: .modal(progress: .indeterminate, interactiveDismissDisabled: false, allowsInteraction: true),
                                                              title: L10n.commonLoading,
                                                              persistent: true),
                                                delay: .milliseconds(100))
    }
    
    private func hideLoadingIndicator() {
        userIndicatorController.retractIndicatorWithId(Self.loadingIndicatorIdentifier)
    }
}
