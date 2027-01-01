//
// Copyright 2025 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import MatrixRustSDK

struct NSEUserSessionMockConfiguration {
    var userID = "@me:example.com"
    var userSettings = UserSettings.mock()
    var inviteAvatarsVisibility = InviteAvatars.on
    var mediaPreviewVisibility = MediaPreviews.on
    var threadsEnabled = true
    /// Nil for one that the SDK has nothing to say about.
    var notificationItem: NotificationItemProxyProtocol?
    var room: Room?
    var witlyServer: WitlyAlertServer?
}

extension NSEUserSessionMock {
    convenience init(_ configuration: NSEUserSessionMockConfiguration) {
        self.init()
        
        userID = configuration.userID
        underlyingUserSettings = configuration.userSettings
        underlyingInviteAvatarsVisibility = configuration.inviteAvatarsVisibility
        underlyingMediaPreviewVisibility = configuration.mediaPreviewVisibility
        threadsEnabled = configuration.threadsEnabled
        mediaProvider = MediaProviderMock(.init())
        notificationItemProxyRoomIDEventIDReturnValue = configuration.notificationItem
        roomForIdentifierReturnValue = configuration.room
        witlyServer = configuration.witlyServer
    }
}
