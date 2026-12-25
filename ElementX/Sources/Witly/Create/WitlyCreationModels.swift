//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import ImageIO
import SwiftUI

nonisolated enum WitlyCreationKind: String, CaseIterable, Sendable, Codable {
    case image
    case video
}

/// An image or video made from the user's photos, as the backend reports it.
nonisolated struct WitlyCreation: Identifiable, Equatable, Sendable, Decodable {
    nonisolated enum Status: String, Sendable, Decodable {
        case queued
        case running
        case done
        case refused
        case failed
    }
    
    nonisolated struct Output: Equatable, Sendable, Decodable {
        let fileID: String
        let mediaType: String
        /// Not known for videos.
        var width: Int?
        var height: Int?
        let expiresAt: Date
        
        enum CodingKeys: String, CodingKey {
            case fileID = "file_id"
            case mediaType = "media_type"
            case width, height
            case expiresAt = "expires_at"
        }
    }
    
    let id: String
    let kind: WitlyCreationKind
    var status: Status
    var reason: String?
    var prompt: String?
    let createdAt: Date
    var result: Output?
    
    enum CodingKeys: String, CodingKey {
        case id, kind, status, reason, prompt, result
        case createdAt = "created_at"
    }
    
    var isInProgress: Bool {
        status == .queued || status == .running
    }
    
    /// Why there is nothing to show, for one that ended without a result.
    var problem: WitlyCreationProblem? {
        switch status {
        case .queued, .running: nil
        case .done: result == nil ? .expired : nil
        case .refused: .refused(WitlyCreationProblem.Refusal(rawValue: reason ?? "") ?? .other)
        case .failed:
            switch reason {
            case "timeout": .tookTooLong
            case "photo_gone": .photoGone
            case "model_error": .modelError
            default: .failed
            }
        }
    }
}

/// Why an image or video wasn't made.
nonisolated enum WitlyCreationProblem: Error, Equatable, Sendable {
    nonisolated enum Refusal: String, Sendable {
        case underAge = "under_18"
        case sexual
        case harmful
        case deceptive
        /// Also any reason this app doesn't know.
        case other
    }
    
    case refused(Refusal)
    case failed
    /// The model didn't make it. It may have turned down the photo, so the same again may not work.
    case modelError
    case tookTooLong
    case photoGone
    case photoUnreadable
    case photoTooSmall
    case photoTooNarrow
    case photoTooLarge
    /// Two are already being made.
    case busy
    case dailyLimit
    /// Nobody can make more today.
    case totalLimit
    case unavailable
    /// The result was deleted, by the user or after 7 days.
    case expired
    
    init(_ error: Error) {
        if let problem = error as? WitlyCreationProblem {
            self = problem
            return
        }
        guard let error = error as? AGChatAPIError else {
            self = .failed
            return
        }
        self = switch error.code {
        case "not_a_photo": .photoUnreadable
        case "photo_too_small": .photoTooSmall
        case "photo_too_narrow": .photoTooNarrow
        case "photo_too_large": .photoTooLarge
        case "photo_gone": .photoGone
        case "still_busy", "still_uploading": .busy
        case "daily_limit", "too_many_photos": .dailyLimit
        case "total_limit": .totalLimit
        default: error.status == 503 ? .unavailable : .failed
        }
    }
    
    /// Another photo may solve it.
    var isAboutPhoto: Bool {
        switch self {
        case .refused, .photoGone, .photoUnreadable, .photoTooSmall, .photoTooNarrow, .photoTooLarge: true
        case .failed, .modelError, .tookTooLong, .busy, .dailyLimit, .totalLimit, .unavailable, .expired: false
        }
    }
    
    var canTryAgain: Bool {
        switch self {
        case .failed, .modelError, .tookTooLong, .busy: true
        default: false
        }
    }
}

extension WitlyCreationProblem {
    var title: String {
        switch self {
        case .refused: UntranslatedL10n.screenWitlyCreateRefusedTitle
        case .failed, .modelError, .tookTooLong: UntranslatedL10n.screenWitlyCreateFailedTitle
        case .photoGone, .photoUnreadable, .photoTooSmall, .photoTooNarrow, .photoTooLarge: UntranslatedL10n.screenWitlyCreatePhotoProblemTitle
        case .busy: UntranslatedL10n.screenWitlyCreateBusyTitle
        case .dailyLimit, .totalLimit: UntranslatedL10n.screenWitlyCreateLimitTitle
        case .unavailable: UntranslatedL10n.screenWitlyCreateUnavailableTitle
        case .expired: UntranslatedL10n.screenWitlyCreateExpiredTitle
        }
    }
    
    var message: String {
        switch self {
        case .refused(.underAge): UntranslatedL10n.screenWitlyCreateRefusedUnderAge
        case .refused(.sexual): UntranslatedL10n.screenWitlyCreateRefusedSexual
        case .refused(.harmful): UntranslatedL10n.screenWitlyCreateRefusedHarmful
        case .refused(.deceptive): UntranslatedL10n.screenWitlyCreateRefusedDeceptive
        case .refused(.other): UntranslatedL10n.screenWitlyCreateRefusedOther
        case .failed: UntranslatedL10n.screenWitlyCreateFailedMessage
        case .modelError: UntranslatedL10n.screenWitlyCreateModelErrorMessage
        case .tookTooLong: UntranslatedL10n.screenWitlyCreateTimeoutMessage
        case .photoGone: UntranslatedL10n.screenWitlyCreatePhotoGone
        case .photoUnreadable: UntranslatedL10n.screenWitlyCreatePhotoUnreadable
        case .photoTooSmall: UntranslatedL10n.screenWitlyCreatePhotoTooSmall
        case .photoTooNarrow: UntranslatedL10n.screenWitlyCreatePhotoTooNarrow
        case .photoTooLarge: UntranslatedL10n.screenWitlyCreatePhotoTooLarge
        case .busy: UntranslatedL10n.screenWitlyCreateBusyMessage
        case .dailyLimit: UntranslatedL10n.screenWitlyCreateDailyLimitMessage
        case .totalLimit: UntranslatedL10n.screenWitlyCreateTotalLimitMessage
        case .unavailable: UntranslatedL10n.screenWitlyCreateUnavailableMessage
        case .expired: UntranslatedL10n.screenWitlyCreateExpiredMessage
        }
    }
}

/// A photo to make something from, uploaded only when the user presses Make.
final class WitlyCreationPhoto: Identifiable {
    struct Upload {
        let id: String
        let expiresAt: Date
    }
    
    nonisolated static let shortestSide: CGFloat = 300
    nonisolated static let widestRatio: CGFloat = 2.5
    
    let id = UUID()
    let image: UIImage
    /// The photo as a JPEG without its metadata, such as where it was taken.
    let data: Data
    /// The copy on the server, which lasts 24 hours, or 7 days for an image Witly made.
    var upload: Upload?
    
    /// The ID to make something from without uploading it again.
    var uploadedID: String? {
        upload.flatMap { $0.expiresAt > .now.addingTimeInterval(60) ? $0.id : nil }
    }
    
    init(image: UIImage, data: Data, upload: Upload? = nil) {
        self.image = image
        self.data = data
        self.upload = upload
    }
    
    /// Reads any photo the system can open, HEIC included. Throws a `WitlyCreationProblem`.
    static func load(_ data: Data, upload: Upload? = nil) async throws -> WitlyCreationPhoto {
        let prepared = try await prepare(data)
        guard let image = UIImage(data: prepared) else { throw WitlyCreationProblem.photoUnreadable }
        return WitlyCreationPhoto(image: image, data: prepared, upload: upload)
    }
    
    // MARK: - Private
    
    @concurrent
    private nonisolated static func prepare(_ data: Data) async throws -> Data {
        // Applies the orientation, and a size beyond which nothing is gained.
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: 2048] as [CFString: Any] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            throw WitlyCreationProblem.photoUnreadable
        }
        
        let sides = [CGFloat(image.width), CGFloat(image.height)].sorted()
        guard sides[1] / sides[0] <= widestRatio else { throw WitlyCreationProblem.photoTooNarrow }
        guard sides[0] >= shortestSide else { throw WitlyCreationProblem.photoTooSmall }
        
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, "public.jpeg" as CFString, 1, nil) else {
            throw WitlyCreationProblem.photoUnreadable
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw WitlyCreationProblem.photoUnreadable }
        return output as Data
    }
}
