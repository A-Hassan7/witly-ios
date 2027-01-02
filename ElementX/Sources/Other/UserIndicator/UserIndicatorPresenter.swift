//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import SwiftUI

struct UserIndicatorPresenter: View {
    @ObservedObject var userIndicatorController: UserIndicatorController
    
    var body: some View {
        indicatorViewFor(indicator: userIndicatorController.activeIndicator)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .witlyForgetsConnectionNotice(unless: userIndicatorController.activeIndicator) // WITLY SEAM (chat-signal)
            .animation(.elementDefault, value: userIndicatorController.activeIndicator)
            .witlyTakesTapsAfterNotice(userIndicatorController.activeIndicator?.witlyUndo?.buttonID) // WITLY SEAM (real block)
            .onAppear { _ = WitlyFoot.shared } // WITLY SEAM (real block): it has to hear of the keyboard before a notice shows.
    }
    
    private func indicatorViewFor(indicator: UserIndicator?) -> some View {
        ZStack { // Need a container to properly animate transitions
            if let indicator {
                switch indicator.type {
                case .toast:
                    if let witlyReadyToast = indicator.witlyReadyToast { // WITLY SEAM (assistant)
                        WitlyReadyToastView(toast: witlyReadyToast)
                    } else if let witlyUndo = indicator.witlyUndo { // WITLY SEAM (real block)
                        WitlyUndoIndicatorView(indicator: witlyUndo)
                    } else {
                        WitlyConnectionNoticeView(indicator: indicator) { UserIndicatorToastView(indicator: $0) } // WITLY SEAM (chat-signal)
                    }
                case .modal:
                    UserIndicatorModalView(indicator: indicator)
                }
            }
        }
    }
}
