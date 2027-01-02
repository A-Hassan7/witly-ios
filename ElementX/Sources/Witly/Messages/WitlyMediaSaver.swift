//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import Photos
import SwiftUI

/// Puts a photo or a video into the user's photo library, and says at the top how that went. The page of a photo and the menu
/// of a held message both save with it.
struct WitlyMediaSaver {
    enum Outcome {
        case saved
        /// The user doesn't let the app add photos. Who saves asks, as only they know where the question can stand.
        case noAccess
        case failed
    }
    
    let photoLibrary: PhotoLibraryManagerProtocol
    let userIndicatorController: UserIndicatorControllerProtocol
    var indicatorID = "io.element.elementx.witly.media_saver"
    
    /// Saves a file that is on the phone already.
    @discardableResult
    func save(_ type: PHAssetResourceType, at url: URL) async -> Outcome {
        switch await photoLibrary.addResource(type, at: url) {
        case .success:
            show(L10n.commonFileSaved, icon: \.check)
            return .saved
        case .failure(.notAuthorized):
            MXLog.error("Not authorised to save item to photo library")
            return .noAccess
        case .failure(let error):
            MXLog.error("Failed saving item: \(error)")
            showError()
            return .failed
        }
    }
    
    /// Loads the photo of a message in full and saves it. What the content scanner doesn't call safe isn't loaded.
    @discardableResult
    func savePhoto(of item: ImageRoomTimelineItem, from mediaProvider: MediaProviderProtocol, scanner: ContentScannerServiceProtocol?) async -> Outcome {
        // Only if it takes a while: the photo is mostly on the phone.
        userIndicatorController.submitIndicator(UserIndicator(id: indicatorID, type: .toast(progress: .indeterminate), title: L10n.commonLoading, persistent: true),
                                                delay: .seconds(1))
        
        let source = item.content.source
        if let scanner {
            let sources = [source, item.content.imageInfo.thumbnailSource].compactMap(\.self)
            guard case .success(true) = await scanner.loadScanResultFromSources(sources) else {
                MXLog.error("Not saving a photo that isn't known to be safe")
                showError()
                return .failed
            }
        }
        
        switch await mediaProvider.loadFileFromSource(source, filename: item.content.filename) {
        case .success(let file):
            // The file goes with its handle.
            defer { withExtendedLifetime(file) { } }
            guard let url = file.url else {
                showError()
                return .failed
            }
            let outcome = await save(.photo, at: url)
            if outcome == .noAccess {
                userIndicatorController.retractIndicatorWithId(indicatorID)
            }
            return outcome
        case .failure(let error):
            MXLog.error("Failed loading media: \(error)")
            showError()
            return .failed
        }
    }
    
    private func showError() {
        show(L10n.errorUnknown, icon: \.close)
    }
    
    private func show(_ title: String, icon: KeyPath<CompoundIcons, Image>) {
        userIndicatorController.submitIndicator(UserIndicator(id: indicatorID, type: .toast, title: title, icon: icon))
    }
}

extension AlertInfo {
    /// The question for access to the photos, as on the page of a photo.
    static func witlyPhotoAccess(id: T, openSettings: @escaping () -> Void) -> Self {
        .init(id: id,
              title: L10n.dialogPermissionPhotoLibraryTitleIos(InfoPlistReader.main.bundleDisplayName),
              primaryButton: .init(title: L10n.commonSettings, action: openSettings),
              secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil))
    }
}
