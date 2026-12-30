//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// Which messages of which chats the user hears about, on all of their devices.
///
/// The server keeps four rules for chats without one of their own: for groups and for pairs, encrypted or not. Witly has one
/// for all of them. If they differ, as an older app or Element could leave them, `usual` says so and nothing is changed
/// before the user has read what that does and agreed.
@Observable
final class WitlyNotificationRules {
    enum Usual: Equatable {
        case loading
        case same(RoomNotificationModeProxy)
        /// The four aren't the same, so none of them can be shown as the rule for all chats.
        case different
    }
    
    /// A chat that doesn't follow the usual rule.
    struct Chat: Identifiable, Equatable {
        let id: String
        let name: String
        let avatar: RoomAvatar
        let mode: RoomNotificationModeProxy
    }
    
    private(set) var usual = Usual.loading
    private(set) var chats: [Chat] = []
    /// Not every server can do that in an encrypted chat.
    private(set) var canAlertForMentionsOnly = true
    /// The rule that is being saved.
    private(set) var saving: RoomNotificationModeProxy?
    
    /// The one to show as chosen.
    var chosen: RoomNotificationModeProxy? {
        if let saving {
            saving
        } else if case .same(let mode) = usual {
            mode
        } else {
            nil
        }
    }
    
    @ObservationIgnored private let clientProxy: ClientProxyProtocol
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    private var settings: NotificationSettingsProxyProtocol {
        clientProxy.notificationSettings
    }
    
    init(clientProxy: ClientProxyProtocol) {
        self.clientProxy = clientProxy
        settings.callbacks
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                Task { await self.load() }
            }
            .store(in: &cancellables)
    }
    
    /// Does nothing while a rule is saved: until all four have it they differ, which is no reason for a warning. Saving ends
    /// with a load of its own.
    func load() async {
        guard saving == nil else { return }
        await loadNow()
    }
    
    /// Uses this one for all chats that have none of their own. False if that failed. Afterwards `usual` is what the server
    /// has, also when it took only some of the four.
    func use(_ mode: RoomNotificationModeProxy) async -> Bool {
        guard saving == nil, usual != .same(mode) else { return true }
        loading?.cancel()
        saving = mode
        var isSaved = true
        do {
            for kind in Self.kinds {
                try await settings.setDefaultRoomNotificationMode(isEncrypted: kind.isEncrypted, isOneToOne: kind.isOneToOne, mode: mode)
            }
        } catch {
            MXLog.error("Failed saving the notification rule for all chats: \(error)")
            isSaved = false
        }
        await loadNow()
        saving = nil
        return isSaved
    }
    
    // MARK: - Private
    
    private static let kinds = [(isEncrypted: true, isOneToOne: true), (isEncrypted: false, isOneToOne: true),
                                (isEncrypted: true, isOneToOne: false), (isEncrypted: false, isOneToOne: false)]
    
    private func loadNow() async {
        loading?.cancel()
        let task = Task {
            var modes = Set<RoomNotificationModeProxy>()
            for kind in Self.kinds {
                await modes.insert(settings.getDefaultRoomNotificationMode(isEncrypted: kind.isEncrypted, isOneToOne: kind.isOneToOne))
            }
            let canAlertForMentionsOnly = await settings.canPushEncryptedEventsToDevice()
            let chats = await chatsWithTheirOwnRule()
            guard !Task.isCancelled else { return }
            usual = modes.count == 1 ? modes.first.map(Usual.same) ?? .loading : .different
            self.canAlertForMentionsOnly = canAlertForMentionsOnly
            self.chats = chats
        }
        loading = task
        await task.value
    }
    
    private func chatsWithTheirOwnRule() async -> [Chat] {
        guard let ids = try? await Set(settings.getRoomsWithUserDefinedRules()) else { return chats }
        var found: [Chat] = []
        // Witly's technical chats are muted by Witly itself.
        for room in clientProxy.staticRoomSummaryProvider.roomListPublisher.value.witlyCustomerRooms where ids.contains(room.id) {
            guard let mode = try? await settings.getUserDefinedRoomNotificationMode(roomId: room.id) else { continue }
            found.append(.init(id: room.id, name: room.name, avatar: room.avatar, mode: mode))
        }
        return found.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }
}
