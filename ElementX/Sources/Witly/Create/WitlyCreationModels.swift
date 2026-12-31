//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import ImageIO
import SwiftUI

nonisolated enum WitlyCreationKind: String, CaseIterable, Sendable, Codable {
    case image
    case video
    case meme
    
    /// What the user can ask for in this app. A meme can't be yet: the tool has no field for its lettering.
    static let askable: [Self] = [.image, .video]
    
    /// What it is to look at, save and send: a meme is an image with lettering in it.
    var medium: Self {
        self == .meme ? .image : self
    }
}

/// An image, video or meme the user asked for, as the backend reports it.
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
    
    /// The company behind the model turned it down, which Witly's own check had allowed.
    nonisolated struct ModelRefusal: Equatable, Sendable, Decodable {
        /// Nil when the backend doesn't know it.
        var maker: String?
        /// The company's own words.
        let said: String
        /// What probably caused it, and what may work instead. Both are a guess, which isn't always there.
        var why: String?
        var tryInstead: String?
        
        enum CodingKeys: String, CodingKey {
            case maker, said, why
            case tryInstead = "try_instead"
        }
    }
    
    let id: String
    let kind: WitlyCreationKind
    var status: Status
    var reason: String?
    var refusal: ModelRefusal?
    /// Of a meme, what is to be seen in it.
    var prompt: String?
    /// What is written in a meme. Only a meme has it, and older backends leave it out.
    var lettering: String?
    /// What it was made with. Older backends leave these out.
    var photoIDs: [String]?
    var aspectRatio: String?
    var seconds: Int?
    /// The chat it was made for, and what led to it. Older backends leave these out, and they are gone after 7 days.
    var roomID: String?
    var requestID: String?
    var afterEventID: String?
    /// The idea of Witly it was made from.
    var ideaID: String?
    /// The order it came from. Older backends leave it out.
    var orderID: String?
    /// What it cost, once it is done.
    var credits: Int?
    let createdAt: Date
    var finishedAt: Date?
    var result: Output?
    
    enum CodingKeys: String, CodingKey {
        case id, kind, status, reason, refusal, prompt, lettering, seconds, credits, result
        case photoIDs = "photo_ids"
        case aspectRatio = "aspect_ratio"
        case roomID = "room_id"
        case requestID = "request_id"
        case afterEventID = "after_event_id"
        case ideaID = "idea_id"
        case orderID = "order_id"
        case createdAt = "created_at"
        case finishedAt = "finished_at"
    }
    
    var isInProgress: Bool {
        status == .queued || status == .running
    }
    
    /// Why there is nothing to show, for one that ended without a result.
    var problem: WitlyCreationProblem? {
        switch status {
        case .queued, .running: nil
        case .done: result == nil ? .expired : nil
        case .refused: refusal.map(WitlyCreationProblem.refusedByModel) ?? .refused(WitlyCreationProblem.Refusal(rawValue: reason ?? "") ?? .other)
        case .failed:
            switch reason {
            case "timeout": .tookTooLong
            case "photo_gone": .photoGone
            case "model_error": .modelError
            case "idea_gone": .ideaGone
            // One of an idea has lost its words then, too.
            case "check_failed" where prompt == nil: .ideaGone
            default: .failed
            }
        }
    }
}

/// What something costs, in AI credits.
nonisolated struct WitlyCreationPrice: Equatable, Sendable, Decodable {
    let credits: Int
    /// Of a video, the length it is for.
    var seconds: Int?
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
    case refusedByModel(WitlyCreation.ModelRefusal)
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
    /// Another photo of the user is being uploaded, which takes seconds. Only the Make sheet has words of its own for it.
    case stillUploading
    case dailyLimit
    /// Nobody can make more today.
    case totalLimit
    case outOfCredits
    /// The user agreed to another price, or to none. Nothing was made: show this one, and send it once the user agrees. The Make
    /// sheet says it in its own place, so it has no text here.
    case priceFirst(WitlyCreationPrice)
    case unavailable
    /// Witly can't check the idea right now. The same again may work in a moment. Only an idea gets this.
    case notNow
    /// The idea isn't there any more: too old, or what it was about is gone. Its words are gone too, so there is nothing to
    /// try again or to change.
    case ideaGone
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
        case "still_busy": .busy
        case "still_uploading": .stillUploading
        case "daily_limit", "too_many_photos": .dailyLimit
        case "total_limit": .totalLimit
        case "credit_exceeded": .outOfCredits
        case "try_again": .notNow
        case "idea_gone": .ideaGone
        case "price_first": error.price.map(Self.priceFirst) ?? .failed
        default: error.status == 503 ? .unavailable : .failed
        }
    }
    
    /// Another photo may solve it.
    var isAboutPhoto: Bool {
        switch self {
        case .refused, .photoGone, .photoUnreadable, .photoTooSmall, .photoTooNarrow, .photoTooLarge: true
        case .refusedByModel, .failed, .modelError, .tookTooLong, .busy, .stillUploading, .dailyLimit, .totalLimit, .outOfCredits, .priceFirst, .unavailable,
             .notNow, .ideaGone, .expired: false
        }
    }
    
    var canTryAgain: Bool {
        switch self {
        case .failed, .modelError, .tookTooLong, .busy, .stillUploading, .notNow: true
        default: false
        }
    }
}

extension WitlyCreationProblem {
    var title: String {
        switch self {
        case .refused: UntranslatedL10n.screenWitlyCreateRefusedTitle
        case .refusedByModel(let refusal):
            refusal.maker.map { UntranslatedL10n.screenWitlyCreateRefusedByModelTitle($0) } ?? UntranslatedL10n.screenWitlyCreateRefusedTitle
        case .failed, .modelError, .tookTooLong, .priceFirst, .notNow, .ideaGone: UntranslatedL10n.screenWitlyCreateFailedTitle
        case .photoGone, .photoUnreadable, .photoTooSmall, .photoTooNarrow, .photoTooLarge: UntranslatedL10n.screenWitlyCreatePhotoProblemTitle
        case .busy, .stillUploading: UntranslatedL10n.screenWitlyCreateBusyTitle
        case .dailyLimit, .totalLimit: UntranslatedL10n.screenWitlyCreateLimitTitle
        case .outOfCredits: UntranslatedL10n.screenWitlyCreateOutOfCreditsTitle
        case .unavailable: UntranslatedL10n.screenWitlyCreateUnavailableTitle
        case .expired: UntranslatedL10n.screenWitlyCreateExpiredTitle
        }
    }
    
    /// What to say about a creation of this kind.
    func message(for kind: WitlyCreationKind) -> String {
        // Nothing costs less than an image.
        self == .outOfCredits && kind != .video ? UntranslatedL10n.screenWitlyCreateOutOfCreditsMessageImage : message
    }
    
    var message: String {
        switch self {
        case .refused(.underAge): UntranslatedL10n.screenWitlyCreateRefusedUnderAge
        case .refused(.sexual): UntranslatedL10n.screenWitlyCreateRefusedSexual
        case .refused(.harmful): UntranslatedL10n.screenWitlyCreateRefusedHarmful
        case .refused(.deceptive): UntranslatedL10n.screenWitlyCreateRefusedDeceptive
        case .refused(.other): UntranslatedL10n.screenWitlyCreateRefusedOther
        case .refusedByModel(let refusal): refusal.why ?? UntranslatedL10n.screenWitlyCreateRefusedByModelMessage
        case .failed, .priceFirst, .notNow, .ideaGone: UntranslatedL10n.screenWitlyCreateFailedMessage
        case .modelError: UntranslatedL10n.screenWitlyCreateModelErrorMessage
        case .tookTooLong: UntranslatedL10n.screenWitlyCreateTimeoutMessage
        case .photoGone: UntranslatedL10n.screenWitlyCreatePhotoGone
        case .photoUnreadable: UntranslatedL10n.screenWitlyCreatePhotoUnreadable
        case .photoTooSmall: UntranslatedL10n.screenWitlyCreatePhotoTooSmall
        case .photoTooNarrow: UntranslatedL10n.screenWitlyCreatePhotoTooNarrow
        case .photoTooLarge: UntranslatedL10n.screenWitlyCreatePhotoTooLarge
        case .busy, .stillUploading: UntranslatedL10n.screenWitlyCreateBusyMessage
        case .dailyLimit: UntranslatedL10n.screenWitlyCreateDailyLimitMessage
        case .totalLimit: UntranslatedL10n.screenWitlyCreateTotalLimitMessage
        case .outOfCredits: UntranslatedL10n.screenWitlyCreateOutOfCreditsMessage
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
