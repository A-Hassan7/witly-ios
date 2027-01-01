//
// Copyright 2025 Element Creations Ltd.
// Copyright 2024-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Combine

protocol RoomScreenViewModelProtocol {
    var actions: AnyPublisher<RoomScreenViewModelAction, Never> { get }
    var context: RoomScreenViewModel.Context { get }
    
    /// WITLY SEAM (read once seen)
    /// - Parameter witlyHasUnseen: Whether there is a message that hasn't been in view. The chat stays unread then.
    func stop(witlyHasUnseen: Bool)
    
    func timelineHasScrolled(direction: ScrollDirection)
    func setSelectedPinnedEventID(_ eventID: String)
    func displayMediaPreview(_ mediaPreviewViewModel: TimelineMediaPreviewViewModel)
}
