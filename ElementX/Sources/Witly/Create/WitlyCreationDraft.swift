//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Observation
import SwiftUI

/// What the user is filling in before pressing Make, in the Create sheet, in a conversation or from a photo.
@Observable
final class WitlyCreationDraft: Identifiable {
    static let maxPhotos = 4
    static let maxPromptLength = 2000
    static let shapes = ["1:1", "4:5", "3:4", "9:16", "5:4", "4:3", "16:9"]
    /// What a video can be when it doesn't start from a photo.
    static let videoShapes = ["9:16", "1:1", "16:9"]
    static let lengths = [3, 5, 8, 10]
    static let defaultLength = 5
    
    /// What it was made from, when some or all of that couldn't be loaded to fill it in again.
    enum MissingPhotos: Equatable {
        case one, several
        /// All of them are missing, and the finished picture stands in for them.
        case replaced(wereSeveral: Bool)
        /// It was made from words alone, and the picture that came of it is what couldn't be loaded.
        case finished(isMeme: Bool)
    }
    
    let id = UUID()
    let scope: WitlyAskScope
    /// The answer of Ask Witly that opened this.
    let requestID: String?
    /// The idea of Witly that is filled in. Only the Make sheet can order one.
    let idea: WitlyIdea?
    /// It is about a photo, so a description alone isn't enough.
    let needsPhoto: Bool
    /// Only the Make sheet says so.
    let missingPhotos: MissingPhotos?
    var kind: WitlyCreationKind {
        didSet { problem = nil }
    }
    
    var prompt: String
    /// What is to be written in a meme. Only the Make sheet can ask for one.
    let lettering: String
    /// What the user or Ask Witly chose. Like the first photo when nil, or `shape` without one.
    var aspectRatio: String?
    var seconds: Int?
    /// Kept when switching to a video, which uses only the first.
    private(set) var photos: [WitlyCreationPhoto]
    private(set) var isStarting = false
    private(set) var problem: WitlyCreationProblem?
    
    /// The photos that will be used for this kind.
    var usedPhotos: [WitlyCreationPhoto] {
        kind == .video ? Array(photos.prefix(1)) : photos
    }
    
    var canAddPhoto: Bool {
        usedPhotos.count < (kind == .video ? 1 : Self.maxPhotos)
    }
    
    var remainingPhotos: Int {
        max((kind == .video ? 1 : Self.maxPhotos) - usedPhotos.count, 0)
    }
    
    /// The shapes to choose from. A video has the shape of its photo.
    var shapes: [String] {
        switch kind {
        case .image, .meme: Self.shapes
        case .video: usedPhotos.isEmpty ? Self.videoShapes : []
        }
    }
    
    /// The shape it will have. Nil means like the photo.
    var shape: String? {
        if let aspectRatio, shapes.contains(aspectRatio) {
            return aspectRatio
        }
        guard usedPhotos.isEmpty else { return nil }
        return kind == .image ? "1:1" : "9:16"
    }
    
    var trimmedPrompt: String {
        String(prompt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxPromptLength))
    }
    
    var canMake: Bool {
        !(needsPhoto && usedPhotos.isEmpty) && !trimmedPrompt.isEmpty && !isStarting
    }
    
    init(scope: WitlyAskScope, kind: WitlyCreationKind = .image, prompt: String = "", lettering: String = "",
         photos: [WitlyCreationPhoto] = [], aspectRatio: String? = nil, seconds: Int? = nil, needsPhoto: Bool = false, missingPhotos: MissingPhotos? = nil,
         requestID: String? = nil, idea: WitlyIdea? = nil) {
        self.scope = scope
        self.requestID = requestID
        self.idea = idea
        self.needsPhoto = needsPhoto
        self.missingPhotos = missingPhotos
        self.kind = kind
        self.prompt = prompt
        self.lettering = lettering
        self.photos = photos
        self.aspectRatio = aspectRatio
        self.seconds = seconds
    }
    
    convenience init(request: WitlyCreationRequest, scope: WitlyAskScope, photos: [WitlyCreationPhoto] = [], missingPhotos: MissingPhotos? = nil,
                     requestID: String? = nil) {
        self.init(scope: scope, kind: request.kind, prompt: request.prompt, photos: photos,
                  aspectRatio: request.aspectRatio, seconds: request.seconds, missingPhotos: missingPhotos, requestID: requestID)
    }
    
    convenience init(idea: WitlyIdea, scope: WitlyAskScope) {
        // One without a kind never gets here: Witly's ideas for popular memes and GIFs show nowhere.
        self.init(scope: scope, kind: idea.format.kind ?? .meme, prompt: idea.prompt, lettering: idea.lettering, idea: idea)
    }
    
    func addPhoto(_ photo: WitlyCreationPhoto) {
        guard canAddPhoto else { return }
        photos.append(photo)
        problem = nil
    }
    
    func addPhoto(_ data: Data) async {
        do {
            try await addPhoto(.load(data))
        } catch {
            problem = WitlyCreationProblem(error)
        }
    }
    
    func photoCouldNotBeRead() {
        problem = .photoUnreadable
    }
    
    func removePhoto(id: WitlyCreationPhoto.ID) {
        photos.removeAll { $0.id == id }
        problem = nil
    }
    
    /// Starts making it. Returns nil and sets `problem` when that didn't work, with everything still filled in.
    func make(in store: WitlyCreationStore) async -> WitlyCreation? {
        guard canMake else { return nil }
        isStarting = true
        problem = nil
        defer { isStarting = false }
        do {
            return try await store.make(kind: kind, prompt: trimmedPrompt,
                                        origin: .init(photos: usedPhotos, scope: scope,
                                                      aspectRatio: shape,
                                                      seconds: kind == .video ? seconds : nil,
                                                      requestID: requestID))
        } catch {
            problem = WitlyCreationProblem(error)
            return nil
        }
    }
}
