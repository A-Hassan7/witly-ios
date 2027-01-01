//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Observation
import SwiftUI

/// Everything the user has made in the last 7 days, and what is being made now. Lives as long as the session,
/// so that something keeps going while its screen is closed.
@Observable
final class WitlyCreationStore {
    enum LoadState {
        case loading, failed, loaded
    }
    
    /// What only this device knows about something it asked for.
    struct Origin {
        let photos: [WitlyCreationPhoto]
        let scope: WitlyAskScope
        var aspectRatio: String?
        var seconds: Int?
        var requestID: String?
    }
    
    /// How many the server makes at the same time.
    static let atOnce = 2
    
    /// What can be made now. Empty until the backend has said so.
    private(set) var kinds: [WitlyCreationKind] = [] {
        didSet { onAvailabilityChange?(isAvailable) }
    }
    
    /// What the Make sheet offers. Nil until the backend has said so, and from an older one, which only has `kinds`.
    private(set) var makeKinds: [WitlyMakeKind]?
    
    @ObservationIgnored var onAvailabilityChange: ((Bool) -> Void)?
    /// Newest first.
    private(set) var creations: [WitlyCreation] = [] {
        didSet {
            madeFromPhotos.formUnion(creations.filter { $0.photoIDs?.isEmpty == false }.map(\.id))
            finished.formUnion(creations.filter { $0.status == .done }.map(\.id))
        }
    }
    
    /// Also those that are gone by now: only for these a photo can be missing.
    @ObservationIgnored private var madeFromPhotos: Set<WitlyCreation.ID> = []
    /// The same for those that were done. Any other has no finished picture that could be missing.
    @ObservationIgnored private var finished: Set<WitlyCreation.ID> = []
    private(set) var hasLoaded = false
    /// The last load failed, or is being tried again.
    private(set) var loadState = LoadState.loading
    /// The last load didn't reach the backend.
    private(set) var isOffline = false
    
    /// Deleted or stopped on this device, unlike one that turned out to be gone.
    private(set) var deletedIDs: Set<WitlyCreation.ID> = []
    
    /// On their way into a chat. They show on several screens, and a second Send on another one would send them twice.
    var sendingIDs: Set<WitlyCreation.ID> = []
    
    @ObservationIgnored private var origins: [WitlyCreation.ID: Origin] = [:]
    @ObservationIgnored private var pollingTasks: [WitlyCreation.ID: Task<Void, Never>] = [:]
    @ObservationIgnored private var downloads: [WitlyCreation.ID: Task<URL, Error>] = [:]
    @ObservationIgnored private var images: [WitlyCreation.ID: UIImage] = [:]
    @ObservationIgnored private let service: WitlyCreationServiceProtocol
    @ObservationIgnored private let files: WitlyCreationFiles
    @ObservationIgnored private let pollingInterval: (WitlyCreationKind) -> Duration
    @ObservationIgnored let memory: WitlyCreationMemory
    @ObservationIgnored let counts: WitlyIdeaCounts
    
    /// The newest message of a chat, as far as it is open.
    @ObservationIgnored var newestEventID: (_ roomID: String) -> String? = { _ in nil }
    
    /// Sends something as soon as it is ready.
    @ObservationIgnored let readyPublisher = PassthroughSubject<WitlyCreation, Never>()
    /// The same for something that wasn't made.
    @ObservationIgnored let failedPublisher = PassthroughSubject<WitlyCreation, Never>()
    
    /// As many are being made as the server makes at the same time, wherever they were asked for.
    var isBusy: Bool {
        creations.count(where: \.isInProgress) >= Self.atOnce
    }
    
    var isAvailable: Bool {
        !kinds.isEmpty
    }
    
    init(service: WitlyCreationServiceProtocol,
         files: WitlyCreationFiles = .shared,
         memory: WitlyCreationMemory = .init(),
         counts: WitlyIdeaCounts = .init(),
         pollingInterval: @escaping (WitlyCreationKind) -> Duration = WitlyCreationStore.pollingInterval) {
        self.service = service
        self.files = files
        self.memory = memory
        self.counts = counts
        self.pollingInterval = pollingInterval
    }
    
    deinit {
        pollingTasks.values.forEach { $0.cancel() }
    }
    
    nonisolated static func pollingInterval(for kind: WitlyCreationKind) -> Duration {
        kind == .image ? .seconds(3) : .seconds(10)
    }
    
    func creation(id: WitlyCreation.ID) -> WitlyCreation? {
        creations.first { $0.id == id }
    }
    
    func origin(of id: WitlyCreation.ID) -> Origin? {
        origins[id]
    }
    
    /// The chat it was made for. The backend knows it, also after a restart; an older one doesn't, and then only this device does.
    func roomID(of creation: WitlyCreation) -> String? {
        creation.roomID ?? origins[creation.id]?.scope.roomID
    }
    
    /// Everything outside of a chat. In a chat only what was made for it, and what wasn't made for any.
    func creations(offeredIn roomID: String?) -> [WitlyCreation] {
        guard let roomID else { return creations }
        return creations.filter { [nil, roomID].contains(self.roomID(of: $0)) }
    }
    
    /// For what only has to know whether anything can be made. Asks again until the backend has answered once.
    func loadIfNeeded() async {
        guard !hasLoaded else { return }
        await refresh()
    }
    
    func refresh() async {
        if loadState == .failed {
            loadState = .loading
        }
        do {
            let known = Set(creations.map(\.id))
            let list = try await service.creations()
            kinds = list.availableKinds
            makeKinds = list.makeKinds
            // One that was ordered meanwhile may not be in the list yet.
            let listed = Set(list.creations.map(\.id))
            creations = creations.filter { !known.contains($0.id) && !listed.contains($0.id) } + list.creations
            hasLoaded = true
            loadState = .loaded
            isOffline = false
            countMade()
            for creation in creations where creation.isInProgress {
                poll(creation)
            }
        } catch {
            // The screen was closed: nothing is known to be wrong.
            guard !Task.isCancelled else { return }
            WitlyLog.warning("create: couldn't load the list: \(type(of: error))")
            loadState = .failed
            isOffline = error is URLError || [-1, 502, 504].contains((error as? AGChatAPIError)?.status)
            if (error as? AGChatAPIError)?.status == 503 {
                kinds = []
                makeKinds = []
            }
        }
    }
    
    /// Uploads what isn't uploaded yet and starts making it. Throws a `WitlyCreationProblem`.
    /// - Parameters:
    ///   - lettering: what is to be written in a meme, which needs it.
    ///   - agreedCredits: the price the user was shown.
    func make(kind: WitlyCreationKind, prompt: String, lettering: String? = nil, agreedCredits: Int? = nil,
              origin: Origin) async throws -> WitlyCreation {
        do {
            let order = try await prepare(kind: kind, prompt: prompt, lettering: lettering, agreedCredits: agreedCredits, orderID: nil, origin: origin)
            return try await place(order, origin: origin)
        } catch {
            throw problem(of: error, photos: origin.photos)
        }
    }
    
    // The steps of `make`, for the Make sheet, which can be cancelled between them. They throw what the service does.
    
    /// Uploads what isn't uploaded yet. Nothing more is once its task is cancelled.
    func prepare(kind: WitlyCreationKind, prompt: String, lettering: String?, agreedCredits: Int?, orderID: UUID?,
                 ideaID: WitlyIdea.ID? = nil, origin: Origin) async throws -> WitlyCreationOrder {
        // Uploading takes a while, in which more messages may come.
        let afterEventID = origin.scope.roomID.flatMap(newestEventID)
        var photoIDs: [String] = []
        for photo in origin.photos {
            try Task.checkCancellation()
            try await photoIDs.append(uploadedID(of: photo))
        }
        return .init(kind: kind, prompt: prompt, lettering: lettering, photoIDs: photoIDs, aspectRatio: origin.aspectRatio, seconds: origin.seconds,
                     roomID: origin.scope.roomID, requestID: origin.requestID, afterEventID: afterEventID, agreedCredits: agreedCredits, orderID: orderID,
                     ideaID: ideaID)
    }
    
    /// Starts making it.
    /// - Parameter isCancelled: asked before it is ordered once more without its request.
    func place(_ order: WitlyCreationOrder, origin: Origin, isCancelled: () -> Bool = { false }) async throws -> WitlyCreation {
        let creation = try await start(order, isCancelled: isCancelled)
        WitlyLog.info("create: started a new \(order.kind.rawValue)")
        add(creation, origin: origin)
        return creation
    }
    
    /// What came of an order without an answer. Nil if there is nothing, and throws if that can't be known now.
    /// - Parameter known: what there was before it, for an older server, which doesn't list the ID of the order.
    func find(_ order: WitlyCreationOrder, origin: Origin, besides known: Set<WitlyCreation.ID>) async throws -> WitlyCreation? {
        let list = try await service.creations()
        let isIt = { (creation: WitlyCreation) in
            // An idea can have been made before, and have failed then.
            guard order.ideaID == nil else { return !known.contains(creation.id) && order.hasID(of: creation) }
            return list.hasOrderIDs ? order.hasID(of: creation) : !known.contains(creation.id) && order.isFor(creation)
        }
        guard let creation = list.creations.first(where: isIt) else { return nil }
        WitlyLog.info("create: found the \(order.kind.rawValue) whose answer was lost")
        add(creation, origin: origin)
        return creation
    }
    
    /// Why it couldn't be made. What was wrong is put right for the next try.
    func problem(of error: Error, photos: [WitlyCreationPhoto]) -> WitlyCreationProblem {
        let problem = WitlyCreationProblem(error)
        WitlyLog.warning("create: couldn't start: \(problem)")
        if problem == .photoGone {
            // Uploaded again on the next try.
            photos.forEach { $0.upload = nil }
        }
        if problem == .unavailable {
            kinds = []
            makeKinds = []
        }
        return problem
    }
    
    /// The backend may have done what was asked, but its answer didn't arrive or came from something in between.
    nonisolated static func isAnswerLost(_ error: Error) -> Bool {
        guard let error = error as? AGChatAPIError else { return !(error is CancellationError) }
        return error.status < 0 || error.status >= 500 && error.status != 503
    }
    
    /// Nothing reached the backend.
    nonisolated static func hasNoConnection(_ error: Error) -> Bool {
        error is URLError || ((error as? AGChatAPIError)?.status ?? 0) < 0
    }
    
    /// The server doesn't have it any more: it was deleted, also on another device, or its 7 days have passed.
    nonisolated static func isGone(_ error: Error) -> Bool {
        (error as? AGChatAPIError)?.status == 404 || error as? WitlyCreationProblem == .expired
    }
    
    /// Stops something that is being made, which then costs nothing, and removes it. One that was done by then stays and is
    /// returned. Throws if it isn't known.
    func stop(_ creation: WitlyCreation) async throws -> WitlyCreation? {
        guard creation.status != .done else { return creation }
        do {
            let latest = try await service.cancel(id: creation.id)
            guard latest.status != .done else {
                // Every page says so now, and not only after the next look, which would say it a second time. That one can also have been faster.
                if self.creation(id: creation.id)?.isInProgress == true {
                    pollingTasks[creation.id]?.cancel()
                    update(latest)
                }
                return latest
            }
        } catch where Self.isGone(error) {
            // Already gone.
        }
        // It was stopped, so it does no harm if it stays.
        _ = await delete(id: creation.id)
        return nil
    }
    
    /// For those who don't say why it didn't work.
    func delete(id: WitlyCreation.ID) async -> Bool {
        do {
            try await remove(id: id)
            return true
        } catch {
            return false
        }
    }
    
    /// Deletes something, or cancels it while it is being made. Throws what the service does, but not if it is already gone.
    func remove(id: WitlyCreation.ID) async throws {
        do {
            try await service.delete(id: id)
        } catch where Self.isGone(error) {
            // Already gone.
        } catch {
            WitlyLog.warning("create: couldn't delete: \(type(of: error))")
            throw error
        }
        deletedIDs.insert(id)
        await forget(id: id)
    }
    
    /// Takes away everything that this device has of one that the server doesn't have any more.
    func forget(id: WitlyCreation.ID) async {
        pollingTasks.removeValue(forKey: id)?.cancel()
        if let file = try? await downloads.removeValue(forKey: id)?.value {
            try? FileManager.default.removeItem(at: file)
        }
        images[id] = nil
        origins[id] = nil
        memory.forget(id)
        creations.removeAll { $0.id == id }
    }
    
    // MARK: - Files
    
    /// The finished image or video, kept in the temporary folder while the app runs.
    func file(for creation: WitlyCreation) async throws -> URL {
        if let download = downloads[creation.id] {
            return try await download.value
        }
        guard let result = creation.result else { throw WitlyCreationProblem.expired }
        
        let round = files.round
        let task = Task { [service, files] in
            let data = try await service.file(id: result.fileID)
            let file = try await Self.store(data, name: "\(result.fileID).\(creation.kind.medium == .image ? "jpg" : "mp4")", in: files.downloads)
            return try files.keep(file, from: round)
        }
        downloads[creation.id] = task
        do {
            return try await task.value
        } catch {
            downloads[creation.id] = nil
            throw error
        }
    }
    
    /// The finished image, or the first picture of the video.
    func image(for creation: WitlyCreation) async -> UIImage? {
        if let image = images[creation.id] {
            return image
        }
        guard let file = try? await file(for: creation) else { return nil }
        let image = switch creation.kind {
        case .image, .meme: UIImage(contentsOfFile: file.path())
        case .video: await WitlyCreationMedia.firstFrame(ofVideoAt: file)
        }
        images[creation.id] = image
        return image
    }
    
    /// The finished image as a photo to make something else from.
    func photo(from creation: WitlyCreation) async -> WitlyCreationPhoto? {
        try? await loadPhoto(from: creation)
    }
    
    /// The same for those who say why it can't be loaded. Throws what `file(for:)` does.
    func loadPhoto(from creation: WitlyCreation) async throws -> WitlyCreationPhoto {
        guard creation.kind.medium == .image else { throw WitlyCreationProblem.photoUnreadable }
        guard let result = creation.result else { throw WitlyCreationProblem.expired }
        let file = try await file(for: creation)
        return try await .load(Data(contentsOf: file), upload: .init(id: result.fileID, expiresAt: result.expiresAt))
    }
    
    /// What to make something else of this from: the finished image for a video, and the original photos for a
    /// changed image while they last, because faces lose detail with every change. Also what of that couldn't be loaded, which has to be said,
    /// but not because it isn't finished or the list of them can't be loaded.
    /// - Parameter oldKind: what it was, for one that isn't there any more.
    func photos(for kind: WitlyCreationKind, from id: WitlyCreation.ID,
                madeAs oldKind: WitlyCreationKind? = nil) async -> (photos: [WitlyCreationPhoto], missing: WitlyCreationDraft.MissingPhotos?) {
        if creation(id: id) == nil {
            // Or it would be taken for one that is gone.
            await loadIfNeeded()
        }
        let last = creation(id: id)
        let isVideo = (last?.kind ?? oldKind)?.medium == .video
        var own = origins[id]?.photos ?? []
        var missing: WitlyCreationDraft.MissingPhotos?
        if kind == .image || isVideo {
            if let last {
                (own, missing) = await ownPhotos(of: last)
            }
            // A video has no picture of its own to start from.
            if !own.isEmpty || isVideo && last != nil {
                return (own, missing)
            }
        }
        let picture = await finishedPhoto(of: id)
        guard picture.isEmpty else {
            return (picture, missing.map { WitlyCreationDraft.MissingPhotos.replaced(wereSeveral: $0 == .several) })
        }
        // One that is being made or wasn't made has no finished picture yet, and that isn't a photo that is missing.
        let isOver = last.map { $0.status == .done } ?? hasLoaded
        if missing == nil, isOver {
            missing = madeFromPhotos.contains(id) ? .one : missingPicture(of: id, madeAs: last?.kind ?? oldKind)
        }
        return ([], missing)
    }
    
    /// Everything this was made with, to change it. The photos are downloaded again after the app was restarted. If some of them can't
    /// be, which is usual as the server keeps them for 24 hours only, the draft says so.
    func draft(toChange creation: WitlyCreation, scope: WitlyAskScope) async -> WitlyCreationDraft {
        var (photos, missing) = await ownPhotos(of: creation)
        let origin = origins[creation.id]
        if photos.isEmpty, creation.kind == .image {
            photos = await finishedPhoto(of: creation.id)
            if !photos.isEmpty, let lost = missing {
                missing = .replaced(wereSeveral: lost == .several)
            } else if photos.isEmpty, missing == nil {
                missing = missingPicture(of: creation.id, madeAs: creation.kind)
            }
        }
        return .init(scope: scope, kind: creation.kind, prompt: creation.prompt ?? "", lettering: creation.lettering ?? "", photos: photos,
                     aspectRatio: origin?.aspectRatio ?? creation.aspectRatio, seconds: origin?.seconds ?? creation.seconds,
                     missingPhotos: missing)
    }
    
    /// What it was made from, as far as it can be loaded, and whether some of that is missing.
    func ownPhotos(of creation: WitlyCreation) async -> (photos: [WitlyCreationPhoto], missing: WitlyCreationDraft.MissingPhotos?) {
        let count = origins[creation.id]?.photos.count ?? creation.photoIDs?.count ?? 0
        let photos = await originalPhotos(of: creation.id)
        return (photos, photos.count >= count ? nil : count == 1 ? .one : .several)
    }
    
    /// Those that are still there.
    func originalPhotos(of id: WitlyCreation.ID) async -> [WitlyCreationPhoto] {
        if let origin = origins[id] {
            return origin.photos
        }
        var photos: [WitlyCreationPhoto] = []
        for photoID in creation(id: id)?.photoIDs ?? [] {
            // How long it stays isn't known here, so it is uploaded again.
            if let data = try? await service.file(id: photoID), let photo = try? await WitlyCreationPhoto.load(data) {
                photos.append(photo)
            }
        }
        return photos
    }
    
    // MARK: - Private
    
    /// For one from words alone whose finished picture can't be loaded. Nil for one that never had any, as far as is known here.
    private func missingPicture(of id: WitlyCreation.ID, madeAs kind: WitlyCreationKind?) -> WitlyCreationDraft.MissingPhotos? {
        guard finished.contains(id), let kind, kind.medium == .image else { return nil }
        return .finished(isMeme: kind == .meme)
    }
    
    private func finishedPhoto(of id: WitlyCreation.ID) async -> [WitlyCreationPhoto] {
        guard let creation = creation(id: id) else { return [] }
        return await photo(from: creation).map { [$0] } ?? []
    }
    
    /// Without the request it is still what the user asked for. Without its chat it could be offered in any other, so
    /// `unknown_chat` is a failure.
    private func start(_ order: WitlyCreationOrder, isCancelled: () -> Bool) async throws -> WitlyCreation {
        if let ideaID = order.ideaID {
            return try await service.make(ideaID: ideaID, agreedCredits: order.agreedCredits)
        }
        do {
            return try await service.make(order)
        } catch let error as AGChatAPIError where error.code == "unknown_request" {
            guard !isCancelled() else { throw error }
            WitlyLog.warning("create: the backend doesn't know the request, starting without it")
            var order = order
            order.requestID = nil
            return try await service.make(order)
        }
    }
    
    private func add(_ creation: WitlyCreation, origin: Origin) {
        origins[creation.id] = origin
        if !origin.photos.isEmpty {
            madeFromPhotos.insert(creation.id)
        }
        memory.asked(for: creation.id)
        // A reload can have been faster.
        if self.creation(id: creation.id) == nil {
            creations.insert(creation, at: 0)
        }
        countMade()
        poll(creation)
    }
    
    private func uploadedID(of photo: WitlyCreationPhoto) async throws -> String {
        if let id = photo.uploadedID {
            return id
        }
        let upload = try await service.upload(photo.data)
        photo.upload = .init(id: upload.photoID, expiresAt: upload.expiresAt)
        return upload.photoID
    }
    
    private func poll(_ creation: WitlyCreation) {
        guard pollingTasks[creation.id] == nil else { return }
        let interval = pollingInterval(creation.kind.medium)
        pollingTasks[creation.id] = Task { [weak self, service] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else { return }
                do {
                    let latest = try await service.creation(id: creation.id)
                    guard !Task.isCancelled, let self else { return }
                    update(latest)
                    if !latest.isInProgress {
                        return
                    }
                } catch where (error as? AGChatAPIError)?.status == 404 {
                    self?.creations.removeAll { $0.id == creation.id }
                    self?.pollingTasks[creation.id] = nil
                    return
                } catch {
                    // Most likely no connection for now: the next round tries again.
                    WitlyLog.verbose("create: couldn't check progress: \(type(of: error))")
                }
            }
        }
    }
    
    private func update(_ creation: WitlyCreation) {
        guard let index = creations.firstIndex(where: { $0.id == creation.id }) else { return }
        if creations[index] != creation {
            creations[index] = creation
        }
        guard !creation.isInProgress else { return }
        pollingTasks[creation.id] = nil
        WitlyLog.info("create: a \(creation.kind.rawValue) ended as \(creation.status.rawValue)")
        if creation.status == .done {
            countMade()
            readyPublisher.send(creation)
        } else {
            failedPublisher.send(creation)
        }
    }
    
    @concurrent
    private nonisolated static func store(_ data: Data, name: String, in folder: URL) async throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(component: name)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
