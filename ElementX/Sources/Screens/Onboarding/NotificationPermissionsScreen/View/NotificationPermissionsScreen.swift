//
// Copyright 2025 Element Creations Ltd.
// Copyright 2021-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

/// A prompt that asks the user whether they would like to enable Analytics or not.
struct NotificationPermissionsScreen: View {
    @ObservedObject var context: NotificationPermissionsScreenViewModel.Context
    
    var body: some View {
        // WITLY SEAM (plain sign-up): as Witly's other pages before the chats, without Element's glow and picture.
        WitlyWayInPage(mark: .icon(\.notifications), title: L10n.screenNotificationOptinTitle, message: L10n.screenNotificationOptinSubtitle, hasBar: false) {
            EmptyView()
        } buttons: {
            WitlyMainButton(title: L10n.actionOk) { context.send(viewAction: .enable) }
            WitlyTextButton(title: L10n.actionNotNow) { context.send(viewAction: .notNow) }
        }
        .navigationBarHidden(true)
        .navigationBarBackButtonHidden(true)
        .interactiveDismissDisabled()
    }
}

// MARK: - Previews

struct NotificationPermissionsScreen_Previews: PreviewProvider, TestablePreview {
    static let viewModel = NotificationPermissionsScreenViewModel(notificationService: NotificationServiceMock(.init()))
    static var previews: some View {
        NotificationPermissionsScreen(context: viewModel.context)
    }
}
