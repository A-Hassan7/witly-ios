//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

@MainActor
struct WitlyCreationTests {
    // MARK: - Requests
    
    @Test
    func anOrderOnlyCarriesTheSettingsOfItsKind() {
        let image = WitlyCreationOrder(kind: .image, prompt: "Moon", photoIDs: ["1"], aspectRatio: "1:1", seconds: 5).jsonObject
        #expect(image["aspect_ratio"] as? String == "1:1")
        #expect(image["seconds"] == nil)
        #expect(image["people_agreed"] as? Bool == true)
        
        let video = WitlyCreationOrder(kind: .video, prompt: "Wave", photoIDs: ["1"], aspectRatio: "1:1", seconds: 5).jsonObject
        #expect(video["aspect_ratio"] == nil)
        #expect(video["seconds"] as? Int == 5)
    }
    
    @Test
    func anOrderWithoutPhotosHasAShapeAndNoPermission() {
        for kind in WitlyCreationKind.allCases {
            let order = WitlyCreationOrder(kind: kind, prompt: "Dragon", photoIDs: [], aspectRatio: "1:1").jsonObject
            #expect(order["aspect_ratio"] as? String == "1:1")
            #expect(order["people_agreed"] == nil)
        }
    }
    
    @Test
    func missingKindsMeanEverythingAndEmptyKindsMeanOff() {
        #expect(WitlyCreationList(creations: []).availableKinds == [.image, .video])
        #expect(WitlyCreationList(creations: [], kinds: []).availableKinds.isEmpty)
        #expect(WitlyCreationList(creations: [], kinds: ["image", "song"]).availableKinds == [.image])
    }
    
    @Test
    func aMemeCanNotBeAskedForYet() {
        #expect(WitlyCreationList(creations: [], kinds: ["image", "video", "meme"]).availableKinds == [.image, .video])
        #expect(WitlyCreationList(creations: [], kinds: ["meme"]).availableKinds.isEmpty)
    }
    
    // MARK: - Problems
    
    @Test(arguments: [(400, "not_a_photo", WitlyCreationProblem.photoUnreadable),
                      (404, "photo_gone", .photoGone),
                      (429, "still_busy", .busy),
                      (429, "daily_limit", .dailyLimit),
                      (429, "total_limit", .totalLimit),
                      (402, "credit_exceeded", .outOfCredits),
                      // Without the price there is nothing to show.
                      (409, "price_first", .failed),
                      (503, nil, .unavailable),
                      // Of one idea, and nothing about whether others can be made.
                      (503, "try_again", .notNow),
                      (404, "idea_gone", .ideaGone),
                      (500, nil, .failed)] as [(Int, String?, WitlyCreationProblem)])
    func errorsBecomeProblems(status: Int, code: String?, problem: WitlyCreationProblem) {
        #expect(WitlyCreationProblem(AGChatAPIError(status: status, detail: "", code: code)) == problem)
    }
    
    @Test
    func aReasonTheAppDoesNotKnowIsStillARefusal() {
        let creation = WitlyCreation(id: "1", kind: .image, status: .refused, reason: "public_figure", createdAt: .now)
        #expect(creation.problem == .refused(.other))
    }
    
    @Test
    func aRefusalByTheModelSaysWhy() throws {
        let json = """
        {"id": "1", "kind": "video", "status": "refused", "reason": "model_refused", "prompt": "Jump", "photo_ids": [], "aspect_ratio": null,
         "seconds": 5, "credits": null, "created_at": "2026-12-26T01:29:41", "finished_at": "2026-12-26T01:30:00", "result": null,
         "refusal": {"maker": "Kling", "said": "Flagged as sensitive.", "why": "A fall may look dangerous.", "try_instead": "Fly"}}
        """
        let creation = try AGChatAPIClient.jsonDecoder.decode(WitlyCreation.self, from: Data(json.utf8))
        let refusal = WitlyCreation.ModelRefusal(maker: "Kling", said: "Flagged as sensitive.", why: "A fall may look dangerous.", tryInstead: "Fly")
        #expect(creation.problem == .refusedByModel(refusal))
        #expect(creation.problem?.title.contains("Kling") == true)
        #expect(creation.problem?.message == "A fall may look dangerous.")
        #expect(creation.finishedAt?.timeIntervalSince(creation.createdAt) == 19)
    }
    
    // MARK: - Photos
    
    @Test
    func photosAreCheckedBeforeTheyAreUploaded() async throws {
        await #expect(throws: WitlyCreationProblem.photoUnreadable) { try await WitlyCreationPhoto.load(Data("no".utf8)) }
        await #expect(throws: WitlyCreationProblem.photoTooSmall) { try await WitlyCreationPhoto.load(jpeg(width: 200, height: 250)) }
        await #expect(throws: WitlyCreationProblem.photoTooNarrow) { try await WitlyCreationPhoto.load(jpeg(width: 400, height: 1200)) }
        
        let photo = try await WitlyCreationPhoto.load(jpeg(width: 3000, height: 2000))
        #expect(photo.image.size.width * photo.image.scale == 2048)
    }
    
    // MARK: - Draft
    
    @Test
    func aVideoUsesTheFirstPhotoOnlyAndKeepsTheRest() {
        let draft = WitlyCreationDraft(scope: .inbox, prompt: "Moon", photos: [.preview(.red), .preview(.blue)])
        #expect(draft.canAddPhoto)
        
        draft.kind = .video
        #expect(draft.usedPhotos.count == 1)
        #expect(!draft.canAddPhoto)
        
        draft.kind = .image
        #expect(draft.usedPhotos.count == 2)
    }
    
    @Test
    func aDescriptionAloneIsEnough() {
        let draft = WitlyCreationDraft(scope: .inbox, prompt: "Dragon")
        #expect(draft.canMake)
        #expect(draft.shape == "1:1")
        
        draft.aspectRatio = "4:5"
        #expect(draft.shape == "4:5")
        draft.kind = .video
        #expect(draft.shape == "9:16")
        
        draft.addPhoto(.preview(.red))
        #expect(draft.shape == nil)
        #expect(draft.shapes.isEmpty)
    }
    
    @Test
    func somethingAboutAPhotoWaitsForIt() {
        let draft = WitlyCreationDraft(scope: .inbox, prompt: "In space", needsPhoto: true)
        #expect(!draft.canMake)
        draft.addPhoto(.preview(.red))
        #expect(draft.canMake)
    }
    
    // MARK: - Store
    
    @Test
    func makingUploadsOnceAndSaysWhenItIsReady() async throws {
        let service = FakeCreationService()
        let store = WitlyCreationStore(service: service) { _ in .milliseconds(5) }
        var ready: [WitlyCreation.ID] = []
        let cancellable = store.readyPublisher.sink { ready.append($0.id) }
        defer { cancellable.cancel() }
        
        let photo = WitlyCreationPhoto.preview(.red)
        let origin = WitlyCreationStore.Origin(photos: [photo], scope: .inbox)
        let first = try await store.make(kind: .image, prompt: "Moon", origin: origin)
        #expect(store.creation(id: first.id)?.isInProgress == true)
        
        try await waitUntil { ready == [first.id] }
        #expect(store.creation(id: first.id)?.status == .done)
        
        _ = try await store.make(kind: .image, prompt: "Mars", origin: origin)
        #expect(await service.uploads == 1)
        #expect(await store.photos(for: .image, from: first.id).photos.first === photo)
    }
    
    @Test
    func changingAnImageMadeWithoutPhotosStartsFromTheImage() async throws {
        let service = FakeCreationService(file: jpeg(width: 600, height: 600))
        let store = WitlyCreationStore(service: service) { _ in .milliseconds(5) }
        let creation = try await store.make(kind: .image, prompt: "Dragon", origin: .init(photos: [], scope: .inbox))
        try await waitUntil { store.creation(id: creation.id)?.status == .done }
        
        #expect(await store.photos(for: .image, from: creation.id).photos.first?.uploadedID == "file-\(creation.id)")
    }
    
    @Test
    func changingAVideoFillsEverythingInAfterARestart() async {
        let video = WitlyCreation(id: "1", kind: .video, status: .done, prompt: "Wave", photoIDs: ["photo"], seconds: 8, createdAt: .now)
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 600, height: 800), made: [video]))
        await store.refresh()
        
        let draft = await store.draft(toChange: video, scope: .inbox)
        #expect(draft.kind == .video)
        #expect(draft.prompt == "Wave")
        #expect(draft.seconds == 8)
        #expect(draft.photos.count == 1)
        #expect(draft.missingPhotos == nil)
    }
    
    @Test
    func changingSaysThatPhotosAreMissing() async {
        let cases: [(gone: [String], missing: WitlyCreationDraft.MissingPhotos?)] = [([], nil), (["b"], .several), (["a", "b"], .several)]
        for (gone, missing) in cases {
            let filledIn = await draft(toChangeAVideoOf: ["a", "b"], without: Set(gone))
            #expect(filledIn.missingPhotos == missing)
            #expect(filledIn.photos.count == 2 - gone.count)
            #expect(filledIn.prompt == "Wave")
            #expect(filledIn.seconds == 8)
        }
        #expect(await draft(toChangeAVideoOf: ["a"], without: ["a"]).missingPhotos == .one)
        #expect(await draft(toChangeAVideoOf: [], without: []).missingPhotos == nil)
    }
    
    private func draft(toChangeAVideoOf photoIDs: [String], without gone: Set<String>) async -> WitlyCreationDraft {
        let video = WitlyCreation(id: "1", kind: .video, status: .done, prompt: "Wave", photoIDs: photoIDs, seconds: 8, createdAt: .now)
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 600, height: 800), made: [video], goneFiles: gone))
        await store.refresh()
        return await store.draft(toChange: video, scope: .inbox)
    }
    
    @Test("With all of its photos gone the finished picture stands in for them, which has to be said too", arguments: [["a"], ["a", "b"]])
    func changingAnImageWithoutItsPhotosStartsFromTheImage(photoIDs: [String]) async {
        let image = WitlyCreation(id: "1", kind: .image, status: .done, prompt: "Moon", photoIDs: photoIDs, createdAt: .now,
                                  result: .init(fileID: "finished", mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(86400)))
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 600, height: 600), made: [image], goneFiles: Set(photoIDs)))
        await store.refresh()
        
        let draft = await store.draft(toChange: image, scope: .inbox)
        #expect(draft.photos.map(\.uploadedID) == ["finished"])
        #expect(draft.missingPhotos == .replaced(wereSeveral: photoIDs.count > 1))
    }
    
    @Test("With the finished picture gone too, nothing stands in for the photo")
    func changingAnImageWithNothingLeft() async {
        let image = WitlyCreation(id: "1", kind: .image, status: .done, prompt: "Moon", photoIDs: ["a"], createdAt: .now,
                                  result: .init(fileID: "finished", mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(86400)))
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 600, height: 600), made: [image], goneFiles: ["a", "finished"]))
        await store.refresh()
        
        let draft = await store.draft(toChange: image, scope: .inbox)
        #expect(draft.photos.isEmpty)
        #expect(draft.missingPhotos == .one)
    }
    
    @Test("A picture from words alone that can't be loaded is said too, when it is changed")
    func changingAnImageFromWordsThatIsGone() async {
        let image = creation(.image, madeFrom: [])
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 600, height: 600), made: [image], goneFiles: ["finished"]))
        await store.refresh()
        
        let draft = await store.draft(toChange: image, scope: .inbox)
        #expect(draft.photos.isEmpty)
        #expect(draft.prompt == "Moon")
        #expect(draft.missingPhotos == .finished(isMeme: false))
    }
    
    @Test("What something else is made from can be gone too, and then it says so")
    func makingSomethingElseSaysThatPhotosAreMissing() async {
        // To change it: what is left of its own photos, then the finished picture.
        var (photos, missing) = await self.photos(for: .image, fromA: .image, madeFrom: ["a", "b"], without: [])
        #expect(photos.count == 2)
        #expect(missing == nil)
        (photos, missing) = await self.photos(for: .image, fromA: .image, madeFrom: ["a", "b"], without: ["b"])
        #expect(photos.count == 1)
        #expect(missing == .several)
        (photos, missing) = await self.photos(for: .image, fromA: .image, madeFrom: ["a"], without: ["a"])
        #expect(photos.map(\.uploadedID) == ["finished"])
        #expect(missing == .replaced(wereSeveral: false))
        (photos, missing) = await self.photos(for: .image, fromA: .image, madeFrom: ["a"], without: ["a", "finished"])
        #expect(photos.isEmpty)
        #expect(missing == .one)
        
        // A video of it starts from the finished picture alone.
        (photos, missing) = await self.photos(for: .video, fromA: .image, madeFrom: ["a"], without: ["a"])
        #expect(photos.map(\.uploadedID) == ["finished"])
        #expect(missing == nil)
        (photos, missing) = await self.photos(for: .video, fromA: .image, madeFrom: ["a"], without: ["finished"])
        #expect(photos.isEmpty)
        #expect(missing == .one)
        
        // A video has no picture of its own, and one from words alone misses nothing.
        (photos, missing) = await self.photos(for: .video, fromA: .video, madeFrom: ["a"], without: [])
        #expect(photos.count == 1)
        #expect(missing == nil)
        (photos, missing) = await self.photos(for: .video, fromA: .video, madeFrom: ["a"], without: ["a"])
        #expect(photos.isEmpty)
        #expect(missing == .one)
        (photos, missing) = await self.photos(for: .video, fromA: .video, madeFrom: [], without: [])
        #expect(photos.isEmpty)
        #expect(missing == nil)
    }
    
    @Test("When the finished picture of one from words alone can't be loaded, that is said, also once it is gone from the list",
          arguments: [.image, .video] as [WitlyCreationKind], [.image, .meme] as [WitlyCreationKind])
    func whatWasMadeFromWordsMissesItsPicture(kind: WitlyCreationKind, last: WitlyCreationKind) async {
        let made = creation(last, madeFrom: [])
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 600, height: 600), made: [made], goneFiles: ["finished"]))
        await store.refresh()
        for isGone in [false, true] {
            if isGone {
                await store.forget(id: made.id)
            }
            let (photos, missing) = await store.photos(for: kind, from: made.id, madeAs: last)
            #expect(photos.isEmpty)
            #expect(missing == .finished(isMeme: last == .meme), "gone: \(isGone)")
        }
    }
    
    @Test("One from words alone that wasn't made misses nothing, as it never had a picture",
          arguments: [.image, .video] as [WitlyCreationKind], [.queued, .running, .refused, .failed] as [WitlyCreation.Status])
    func whatHadNoPhotoMissesNone(kind: WitlyCreationKind, status: WitlyCreation.Status) async {
        let (photos, missing) = await self.photos(for: kind, fromA: .image, madeFrom: [], without: ["finished"], status: status)
        #expect(photos.isEmpty)
        #expect(missing == nil)
    }
    
    @Test("The picture of one that is still being made, or wasn't made, isn't a photo that is missing",
          arguments: [.queued, .running, .refused, .failed] as [WitlyCreation.Status])
    func aPictureThatIsNotFinishedIsNotMissing(status: WitlyCreation.Status) async {
        var (photos, missing) = await self.photos(for: .video, fromA: .image, madeFrom: ["a"], without: [], status: status)
        #expect(photos.isEmpty)
        #expect(missing == nil)
        // To change it, its own photos are enough.
        (photos, missing) = await self.photos(for: .image, fromA: .image, madeFrom: ["a"], without: [], status: status)
        #expect(photos.count == 1)
        #expect(missing == nil)
    }
    
    @Test("Before the list has loaded nothing is taken for gone, and it is waited for")
    func somethingElseBeforeTheListHasLoaded() async {
        let service = FakeCreationService(file: jpeg(width: 600, height: 600), made: [creation(.image, madeFrom: ["a"])])
        let store = WitlyCreationStore(service: service)
        await service.failList(with: .init(status: 502, detail: ""))
        var (photos, missing) = await store.photos(for: .video, from: "1", madeAs: .image)
        #expect(photos.isEmpty)
        #expect(missing == nil)
        
        await service.failList(with: nil)
        (photos, missing) = await store.photos(for: .video, from: "1", madeAs: .image)
        #expect(photos.map(\.uploadedID) == ["finished"])
        #expect(missing == nil)
    }
    
    /// One that isn't done has no result.
    private func creation(_ kind: WitlyCreationKind, madeFrom photoIDs: [String], status: WitlyCreation.Status = .done) -> WitlyCreation {
        .init(id: "1", kind: kind, status: status, prompt: "Moon", photoIDs: photoIDs, createdAt: .now,
              result: status != .done ? nil : .init(fileID: "finished", mediaType: kind == .video ? "video/mp4" : "image/jpeg",
                                                    expiresAt: .now.addingTimeInterval(86400)))
    }
    
    private func photos(for kind: WitlyCreationKind, fromA last: WitlyCreationKind, madeFrom photoIDs: [String],
                        without gone: Set<String>,
                        status: WitlyCreation.Status = .done) async -> (photos: [WitlyCreationPhoto], missing: WitlyCreationDraft.MissingPhotos?) {
        let made = creation(last, madeFrom: photoIDs, status: status)
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 600, height: 600), made: [made], goneFiles: gone))
        await store.refresh()
        return await store.photos(for: kind, from: "1")
    }
    
    @Test
    func aRefusedStartKeepsTheDraft() async {
        let service = FakeCreationService()
        await service.refuse(with: AGChatAPIError(status: 429, detail: "", code: "still_busy"))
        let draft = WitlyCreationDraft(scope: .inbox, prompt: "Moon", photos: [.preview(.red)])
        let creation = await draft.make(in: .init(service: service))
        
        #expect(creation == nil)
        #expect(draft.problem == .busy)
        #expect(draft.canMake)
    }
    
    @Test
    func cancellingRemovesIt() async throws {
        let store = WitlyCreationStore(service: FakeCreationService()) { _ in .seconds(60) }
        let creation = try await store.make(kind: .video, prompt: "Wave", origin: .init(photos: [.preview(.red)], scope: .inbox))
        
        #expect(await store.delete(id: creation.id))
        #expect(store.creations.isEmpty)
    }
    
    // MARK: - Loading the list
    
    @Test
    func theListIsLoadingUntilTheFirstAnswer() async {
        let store = WitlyCreationStore(service: FakeCreationService())
        #expect(store.loadState == .loading)
        
        await store.refresh()
        #expect(store.loadState == .loaded)
        #expect(store.creations.isEmpty)
    }
    
    @Test
    func oneThatCanNotBeReadDoesNotHideTheOthers() throws {
        let list = try list(#"""
        {"creations":[\#(Self.json(id: "1", kind: "image")),
                      \#(Self.json(id: "2", kind: "song")),
                      \#(Self.json(id: "3", kind: "video", status: "paused")),
                      {"id":"4"}, null, 5,
                      \#(Self.json(id: "6", kind: "video"))],
         "kinds":["image","song"]}
        """#)
        
        #expect(list.creations.map(\.id) == ["1", "6"])
        #expect(list.availableKinds == [.image])
    }
    
    @Test
    func aListThatIsNoListIsStillAFailure() {
        #expect(throws: DecodingError.self) { try list(#"{"kinds":["image"]}"#) }
        #expect(throws: DecodingError.self) { try list(#"{"creations":{}}"#) }
    }
    
    @Test
    func aMemeComesWithItsLettering() throws {
        let meme = Self.json(id: "1", kind: "meme", extra: #","lettering":"Never used.","aspect_ratio":"1:1""#)
        let list = try list(#"{"creations":[\#(meme),\#(Self.json(id: "2", kind: "image", extra: #","lettering":null"#))]}"#)
        
        #expect(list.creations.map(\.kind) == [.meme, .image])
        #expect(list.creations.map(\.lettering) == ["Never used.", nil])
        #expect(list.creations.first?.prompt == "A gym bag")
    }
    
    @Test
    func anOlderServerHasNoLetteringAndNoKinds() throws {
        let list = try list(#"{"creations":[\#(Self.json(id: "1", kind: "image"))]}"#)
        
        #expect(list.creations.map(\.id) == ["1"])
        #expect(list.creations.first?.lettering == nil)
        #expect(list.availableKinds == [.image, .video])
    }
    
    @Test
    func aFinishedMemeIsAnImage() async throws {
        var meme = WitlyCreation(id: "1", kind: .meme, status: .done, prompt: "A gym bag", lettering: "Never used.", createdAt: .now)
        meme.result = .init(fileID: "file", mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(3600))
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 400, height: 400), made: [meme]))
        await store.refresh()
        
        #expect(store.creations == [meme])
        let file = try await store.file(for: meme)
        #expect(file.pathExtension == "jpg")
        #expect(await store.image(for: meme) != nil)
        // To make a video of it.
        #expect(await store.photos(for: .video, from: "1").photos.first?.uploadedID == "file")
        #expect(try await WitlyCreationMedia.markedCopy(of: file, kind: .meme, label: "Made with AI").pathExtension == "jpg")
    }
    
    @Test
    func aSignOutRemovesTheFiles() async throws {
        let directory = URL.temporaryDirectory.appending(component: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = WitlyCreationFiles(directory: directory)
        var image = WitlyCreation(id: "1", kind: .image, status: .done, createdAt: .now)
        image.result = .init(fileID: "file", mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(3600))
        let store = WitlyCreationStore(service: FakeCreationService(file: jpeg(width: 400, height: 400), made: [image]), files: files)
        
        let file = try await store.file(for: image)
        let copy = try await WitlyCreationMedia.markedCopy(of: file, kind: .image, label: "Made with AI", files: files)
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        #expect(FileManager.default.fileExists(atPath: copy.path(percentEncoded: false)))
        
        files.removeAll()
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: copy.path(percentEncoded: false)))
    }
    
    @Test
    func aMemeIsLookedAtAsOftenAsAnImage() async throws {
        let meme = WitlyCreation(id: "1", kind: .meme, status: .running, createdAt: .now)
        let store = WitlyCreationStore(service: FakeCreationService(made: [meme])) { $0 == .image ? .milliseconds(5) : .seconds(600) }
        await store.refresh()
        
        try await waitUntil { store.creations.first?.status == .done }
    }
    
    @Test
    func aFailedFirstLoadCanBeTriedAgain() async {
        let service = FakeCreationService()
        await service.failList(with: AGChatAPIError(status: 500, detail: ""))
        let store = WitlyCreationStore(service: service)
        
        await store.refresh()
        #expect(store.loadState == .failed)
        
        await service.failList(with: nil)
        await store.refresh()
        #expect(store.loadState == .loaded)
    }
    
    @Test
    func aFailedReloadKeepsWhatIsThere() async {
        let done = WitlyCreation(id: "1", kind: .image, status: .done, createdAt: .now)
        let service = FakeCreationService(made: [done])
        let store = WitlyCreationStore(service: service)
        await store.refresh()
        
        await service.failList(with: AGChatAPIError(status: 500, detail: ""))
        await store.refresh()
        #expect(store.creations == [done])
        #expect(store.loadState == .failed)
    }
    
    @Test
    func tryingAgainShowsLoadingNotEmpty() async throws {
        let service = FakeCreationService()
        let store = WitlyCreationStore(service: service)
        await store.refresh()
        await service.failList(with: AGChatAPIError(status: 500, detail: ""))
        await store.refresh()
        #expect(store.loadState == .failed)
        
        await service.holdList()
        let retry = Task { await store.refresh() }
        try await waitUntil { store.loadState == .loading }
        
        await service.failList(with: nil)
        await service.releaseList()
        await retry.value
        #expect(store.loadState == .loaded)
    }
    
    @Test
    func theMarkIsDrawnIntoTheCopy() async throws {
        let file = URL.temporaryDirectory.appending(component: "\(UUID().uuidString).jpg")
        let original = jpeg(width: 600, height: 800)
        try original.write(to: file)
        
        let copy = try await WitlyCreationMedia.markedCopy(of: file, kind: .image, label: "Made with AI")
        let image = try #require(UIImage(contentsOfFile: copy.path(percentEncoded: false)))
        #expect(image.size == CGSize(width: 600, height: 800))
        #expect(try Data(contentsOf: copy) != original)
        #expect(try Data(contentsOf: file) == original)
    }
    
    // MARK: - Helpers
    
    private func list(_ json: String) throws -> WitlyCreationList {
        try AGChatAPIClient.jsonDecoder.decode(WitlyCreationList.self, from: Data(json.utf8))
    }
    
    /// As a server without memes sends it, with `extra` after it.
    private static func json(id: String, kind: String, status: String = "done", extra: String = "") -> String {
        #"{"id":"\#(id)","kind":"\#(kind)","status":"\#(status)","reason":null,"prompt":"A gym bag","photo_ids":[],"created_at":"2026-12-28T10:00:00"\#(extra)}"#
    }
    
    private func jpeg(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: .init(width: width, height: height), format: format).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }
}

/// Finishes everything on the second look.
private actor FakeCreationService: WitlyCreationServiceProtocol {
    private(set) var uploads = 0
    private var made: [WitlyCreation] = []
    private var refusal: AGChatAPIError?
    private var listError: AGChatAPIError?
    private var isListHeld = false
    private let file: Data
    private let goneFiles: Set<String>
    
    init(file: Data = Data(), made: [WitlyCreation] = [], goneFiles: Set<String> = []) {
        self.file = file
        self.goneFiles = goneFiles
        self.made = made
    }
    
    func refuse(with error: AGChatAPIError) {
        refusal = error
    }
    
    func failList(with error: AGChatAPIError?) {
        listError = error
    }
    
    func holdList() {
        isListHeld = true
    }
    
    func releaseList() {
        isListHeld = false
    }
    
    func creations() async throws -> WitlyCreationList {
        while isListHeld {
            try await Task.sleep(for: .milliseconds(5))
        }
        if let listError {
            throw listError
        }
        return .init(creations: made)
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        guard var creation = made.first(where: { $0.id == id }) else { throw AGChatAPIError(status: 404, detail: "") }
        creation.status = .done
        creation.result = .init(fileID: "file-\(id)", mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(3600))
        return creation
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        uploads += 1
        return .init(photoID: "photo-\(uploads)", expiresAt: .now.addingTimeInterval(3600))
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        if let refusal {
            throw refusal
        }
        let creation = WitlyCreation(id: UUID().uuidString, kind: order.kind, status: .queued, prompt: order.prompt, createdAt: .now)
        made.append(creation)
        return creation
    }
    
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "", code: "idea_gone")
    }
    
    func cancel(id: String) async throws -> WitlyCreation {
        try await creation(id: id)
    }
    
    func delete(id: String) async throws {
        made.removeAll { $0.id == id }
    }
    
    func file(id: String) async throws -> Data {
        guard !goneFiles.contains(id) else { throw AGChatAPIError(status: 404, detail: "") }
        return file
    }
}
