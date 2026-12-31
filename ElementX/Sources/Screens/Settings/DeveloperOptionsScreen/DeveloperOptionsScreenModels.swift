//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Foundation

enum DeveloperOptionsScreenViewModelAction {
    case clearCache
    // WITLY SEAM (developer)
    case labs
    case moderationAndSafety
    case mediaUploadQuality
    case locationSharing
}

struct DeveloperOptionsScreenViewState: BindableState {
    let screenHook: DeveloperOptionsScreenHookProtocol
    var storeSizes: [StoreSize]?
    let isSignedIn: Bool
    /// WITLY SEAM (developer): diagnostic only; nowhere else in Settings.
    let deviceID: String?
    
    var bindings: DeveloperOptionsScreenViewStateBindings
    
    struct StoreSize: Identifiable {
        let name: String
        let size: String
        
        var id: String {
            name + size
        }
    }
}

@dynamicMemberLookup
struct DeveloperOptionsScreenViewStateBindings {
    private let developerOptions: DeveloperOptionsProtocol
    
    init(developerOptions: DeveloperOptionsProtocol) {
        self.developerOptions = developerOptions
    }
    
    subscript<Setting>(dynamicMember keyPath: ReferenceWritableKeyPath<DeveloperOptionsProtocol, Setting>) -> Setting {
        get { developerOptions[keyPath: keyPath] }
        set { developerOptions[keyPath: keyPath] = newValue }
    }
}

enum DeveloperOptionsScreenViewAction {
    case clearCache
    case markAllRoomsAsRead
    // WITLY SEAM (developer)
    case labs
    case moderationAndSafety
    case mediaUploadQuality
    case locationSharing
}

protocol DeveloperOptionsProtocol: AnyObject {
    var logLevel: LogLevel { get set }
    var traceLogPacks: Set<TraceLogPack> { get set }
    
    var enableOnlySignedDeviceIsolationMode: Bool { get set }
    var hideQuietNotificationAlerts: Bool { get set }
    var focusEventOnNotificationTap: Bool { get set }
    
    var elementCallBaseURLOverride: URL? { get set }
    
    var fuzzyRoomListSearchEnabled: Bool { get set }
    var lowPriorityFilterEnabled: Bool { get set }
    var mentionsFilterEnabled: Bool { get set }
    var prominentInvitesFilterEnabled: Bool { get set }
    
    var viewSourceEnabled: Bool { get set }
    var unencryptedRoomsLinkPreviewsEnabled: Bool { get set }
    var encryptedRoomsLinkPreviewsMode: LinkPreviewMode { get set }
    var jumpToReadMarkerEnabled: Bool { get set }
    
    var linkNewDeviceEnabled: Bool { get set }
    var globalSearchEnabled: Bool { get set }
    var permalinkType: PermalinkType? { get set }
    var defaultPermalinkType: PermalinkType { get }
    
    var multiAccountEnabled: Bool { get set }
    var multiAccountEnabledPublisher: AnyPublisher<Bool, Never> { get }
    var hasSeenMultiAccountAnnouncement: Bool { get set }
    var hasSeenMultiAccountGestureBanner: Bool { get set }
    
    var snowEnabled: Bool { get set }
    
    var witlyFlirtingEnabled: Bool { get set } // WITLY SEAM (flirting option)
}

extension DeveloperOptionsProtocol {
    /// Whether permalinks are generated as `matrix:` URIs, reflecting the default until toggled.
    var usesMatrixURIPermalinkType: Bool {
        get { (permalinkType ?? defaultPermalinkType) == .uri }
        set { permalinkType = newValue ? .uri : .matrixTo }
    }
}

extension AppSettings: DeveloperOptionsProtocol { }
