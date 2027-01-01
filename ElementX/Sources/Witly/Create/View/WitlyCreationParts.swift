//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

// What the card, the page Make and the page of a creation share.

/// Sends, saves and reopens a creation, for one view that shows it.
@Observable
final class WitlyCreationHandler {
    enum Note: Equatable {
        case error(String)
        /// What came of Cancel, in the words of the Make sheet.
        case cancel(WitlyMakeForm.Notice)
    }
    
    /// What can fail with one that is finished. Change can't: it leaves out what it doesn't get.
    enum Action {
        case send
        case save
        case delete
        case makeVideo
    }
    
    /// What there is to say, and about which creation.
    private struct Said {
        let note: Note
        let id: WitlyCreation.ID
        /// Whether that was still being made.
        let isInProgress: Bool
        /// What failed, if it is about that.
        var failed: Action?
    }
    
    /// The chat picker is open for this one.
    var choosingID: WitlyCreation.ID?
    private(set) var isBusy = false
    /// For longer than `WitlyPause.patience`. Only from then on anything looks busy.
    private(set) var takesLong = false
    /// The chat that the user picked for one, in place of its own.
    private var chosen: (chat: WitlyAssistant.Destination, id: WitlyCreation.ID)?
    private(set) var savedID: WitlyCreation.ID?
    /// Save was tapped for this one while iOS still had to ask for the photos, and isn't over yet.
    private var askingToSaveID: WitlyCreation.ID?
    private var said: Said?
    /// How often something failed, as the same words can come again.
    private(set) var failures = 0
    /// What VoiceOver has read "No longer here" about, as both a button and the page can find out.
    @ObservationIgnored private(set) var toldGoneID: WitlyCreation.ID?
    
    /// Whether what it is for is on the screen. Nothing opens for one that was closed while a file was loading.
    @ObservationIgnored var isShown = true
    @ObservationIgnored private let assistant: WitlyAssistant
    @ObservationIgnored private let patience: Duration
    @ObservationIgnored private let photosQuestion: WitlyAddPhotosQuestion
    @ObservationIgnored private var waiting: Task<Void, Never>?
    
    /// - Parameter cancelNotice: what the Make sheet found out about this one when it was closed, which stands where Cancel would have said it.
    init(assistant: WitlyAssistant, cancelNotice: WitlyMakeForm.Notice? = nil, about id: WitlyCreation.ID = "", patience: Duration = WitlyPause.patience,
         photosQuestion: WitlyAddPhotosQuestion = .device) {
        self.assistant = assistant
        self.patience = patience
        self.photosQuestion = photosQuestion
        if let cancelNotice {
            said = .init(note: .cancel(cancelNotice), id: id, isInProgress: cancelNotice == .notCancelled)
        }
    }
    
    /// Sends it at once if the button names the chat. Otherwise the user picks one first, and the button then names that one.
    func send(_ creation: WitlyCreation, to destination: WitlyAssistant.Destination) {
        if let roomID = destination.namedRoomID {
            send(creation, to: roomID)
        } else {
            choosingID = creation.id
        }
    }
    
    /// Closes what it was sent from, and opens the chat. It counts as sent once it is there.
    func send(_ creation: WitlyCreation, to roomID: String) {
        let store = assistant.creations
        guard !isBusy(with: creation) else { return }
        store.sendingIDs.insert(creation.id)
        withMarkedCopy(of: creation, to: .send) { true } action: { [weak self, assistant] file in
            guard self?.isShown == true else { return }
            WitlySentFiles.whenInItsChat(file) { [weak store = assistant.creations, id = creation.id] in
                guard let store, let creation = store.creation(id: id) else { return }
                store.sent(creation)
            }
            await WitlySendAtOnce.send(file, to: roomID, through: assistant.actions)
        } finally: {
            store.sendingIDs.remove(creation.id)
        }
    }
    
    /// Also while another screen sends it.
    func isBusy(with creation: WitlyCreation) -> Bool {
        isBusy || assistant.creations.sendingIDs.contains(creation.id)
    }
    
    /// Whether it has to look so. While another screen sends it that is from the start, as nobody has tapped here.
    func looksBusy(with creation: WitlyCreation) -> Bool {
        takesLong || !isBusy && isBusy(with: creation)
    }
    
    /// Send was tapped here and isn't over yet.
    func isSending(_ creation: WitlyCreation) -> Bool {
        isBusy && assistant.creations.sendingIDs.contains(creation.id)
    }
    
    func choose(_ chat: WitlyAssistant.Destination, for id: WitlyCreation.ID) {
        chosen = (chat, id)
    }
    
    /// Where Send goes: to the chat that the user has picked, else to its own.
    func goal(of creation: WitlyCreation, insteadOf destination: WitlyAssistant.Destination) -> WitlyAssistant.Destination {
        chosen?.id == creation.id ? chosen?.chat ?? destination : destination
    }
    
    /// The first time iOS asks for the photos. The page stays as it is meanwhile, and only Save looks pressed.
    func save(_ creation: WitlyCreation) {
        guard !isBusy else { return }
        askingToSaveID = photosQuestion.isAhead() ? creation.id : nil
        withMarkedCopy(of: creation, to: .save) { [weak self] in
            await self?.mayAddToPhotos(creation) ?? false
        } action: { [weak self, assistant] file in
            switch await assistant.photoLibrary.addResource(creation.kind.medium == .image ? .photo : .video, at: file) {
            case .success:
                self?.savedID = creation.id
                AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyCreateSaved).post()
            case .failure(.notAuthorized):
                self?.say(.error(UntranslatedL10n.screenWitlyCreateSaveNotAllowed), about: creation, failed: .save)
            case .failure(.unknown):
                self?.say(.error(UntranslatedL10n.screenWitlyInboxActionFailed), about: creation, failed: .save)
            }
        }
    }
    
    /// Save looks pressed until this is over, or until all of the page looks busy.
    func isAskingToSave(_ creation: WitlyCreation) -> Bool {
        askingToSaveID == creation.id
    }
    
    /// Everything it was made with, filled in again.
    func change(_ creation: WitlyCreation, in scope: WitlyAskScope, open: @escaping (WitlyCreationDraft) -> Void) {
        fillIn(open) { [assistant] in await assistant.creations.draft(toChange: creation, scope: scope) }
    }
    
    /// The description of a picture doesn't fit a video of it, which is about how it moves. Without the picture nothing opens, as it would
    /// be a video of something else.
    func makeVideo(of creation: WitlyCreation, in scope: WitlyAskScope, open: @escaping (WitlyCreationDraft) -> Void) {
        run { [weak self, assistant] in
            do {
                let photo = try await assistant.creations.loadPhoto(from: creation)
                guard self?.isShown == true else { return }
                open(.init(scope: scope, kind: .video, photos: [photo]))
            } catch {
                await self?.couldNotLoad(creation, for: .makeVideo, error)
            }
        }
    }
    
    /// One that wasn't made, filled in again except for a photo that can't be used.
    func edit(_ creation: WitlyCreation, prompt: String? = nil, in scope: WitlyAskScope, open: @escaping (WitlyCreationDraft) -> Void) {
        fillIn(open) { [assistant] in
            let store = assistant.creations
            let origin = store.origin(of: creation.id)
            var photos: [WitlyCreationPhoto] = []
            var missing: WitlyCreationDraft.MissingPhotos?
            if creation.problem?.isAboutPhoto != true {
                (photos, missing) = await store.ownPhotos(of: creation)
            }
            return .init(scope: scope, kind: creation.kind, prompt: prompt ?? creation.prompt ?? "", lettering: creation.lettering ?? "",
                         photos: photos, aspectRatio: origin?.aspectRatio ?? creation.aspectRatio,
                         seconds: origin?.seconds ?? creation.seconds, missingPhotos: missing, requestID: creation.requestID ?? origin?.requestID)
        }
    }
    
    /// Stops one that is being made. One that was done by then has been paid for, so it stays and shows as ready.
    /// - Parameter onStopped: not called once the page was closed, as it would close what was opened meanwhile.
    func cancel(_ creation: WitlyCreation, onStopped: @escaping () -> Void = { }) {
        run { [weak self, assistant] in
            do {
                if let made = try await assistant.creations.stop(creation) {
                    await assistant.creations.refresh()
                    self?.say(.cancel(.alreadyMade(isCharged: made.credits ?? 0 > 0)), about: made)
                } else if self?.isShown == true {
                    onStopped()
                }
            } catch {
                self?.say(.cancel(.notCancelled), about: creation)
            }
        }
    }
    
    /// Deletes it for good. One that is already gone counts as deleted.
    /// - Parameter onDeleted: not called once the page was closed, as for `cancel`.
    func delete(_ creation: WitlyCreation, onDeleted: @escaping () -> Void = { }) {
        run { [weak self, assistant] in
            do {
                try await assistant.creations.remove(id: creation.id)
                if self?.isShown == true {
                    onDeleted()
                }
            } catch {
                self?.say(.error(Self.words(about: error)), about: creation, failed: .delete)
            }
        }
    }
    
    /// Its view says so now, in place of its buttons, and VoiceOver reads it once.
    func tellGone(_ id: WitlyCreation.ID) {
        guard isShown, toldGoneID != id else { return }
        toldGoneID = id
        let texts = WitlyCreationProblem.expired.newTexts
        AccessibilityNotification.Announcement([texts.title, texts.message].compactMap(\.self).joined(separator: ". ")).post()
    }
    
    /// Until the next action, or until it got ready: then what was said about it before isn't true any more.
    func note(about creation: WitlyCreation) -> Note? {
        guard let said, said.id == creation.id, said.isInProgress == creation.isInProgress else { return nil }
        return said.note
    }
    
    /// What that note says didn't work.
    func failedAction(with creation: WitlyCreation) -> Action? {
        note(about: creation) == nil ? nil : said?.failed
    }
    
    // MARK: - Private
    
    /// - Parameter isAllowed: asked once its file is there, so nobody is asked about one that can't be loaded.
    private func withMarkedCopy(of creation: WitlyCreation, to purpose: Action, isAllowed: @escaping () async -> Bool,
                                action: @escaping (URL) async -> Void, finally: @escaping () -> Void = { }) {
        run { [weak self, assistant] in
            defer { finally() }
            do {
                let file = try await assistant.creations.file(for: creation)
                guard await isAllowed() else { return }
                try await action(WitlyCreationMedia.markedCopy(of: file, kind: creation.kind, label: UntranslatedL10n.screenWitlyCreateMadeWithAi))
            } catch {
                await self?.couldNotLoad(creation, for: purpose, error)
            }
        }
    }
    
    /// However long the user thinks about it, the page doesn't look busy. That counts from the answer.
    private func mayAddToPhotos(_ creation: WitlyCreation) async -> Bool {
        guard photosQuestion.isAhead() else { return true }
        stopWaiting()
        guard await photosQuestion.ask() else {
            say(.error(UntranslatedL10n.screenWitlyCreateSaveNotAllowed), about: creation, failed: .save)
            return false
        }
        startWaiting()
        return true
    }
    
    private func couldNotLoad(_ creation: WitlyCreation, for purpose: Action, _ error: Error) async {
        guard WitlyCreationStore.isGone(error) else {
            WitlyLog.warning("create: couldn't prepare the file: \(type(of: error))")
            say(.error(Self.words(about: error)), about: creation, failed: purpose)
            return
        }
        WitlyLog.warning("create: the file is gone")
        await assistant.creations.forget(id: creation.id)
        tellGone(creation.id)
    }
    
    private static func words(about error: Error) -> String {
        WitlyCreationStore.hasNoConnection(error) ? UntranslatedL10n.screenWitlyCreateNoSignal : UntranslatedL10n.screenWitlyInboxActionFailed
    }
    
    private func fillIn(_ open: @escaping (WitlyCreationDraft) -> Void, with makeDraft: @escaping () async -> WitlyCreationDraft) {
        run { [weak self] in
            let draft = await makeDraft()
            guard self?.isShown == true else { return }
            open(draft)
        }
    }
    
    private func say(_ note: Note, about creation: WitlyCreation, failed: Action? = nil) {
        said = .init(note: note, id: creation.id, isInProgress: creation.isInProgress, failed: failed)
        if failed != nil {
            failures += 1
        }
        let text = switch note {
        case .error(let message): message
        case .cancel(let notice):
            [WitlyMakeNotice.texts(of: notice).title, WitlyMakeNotice.texts(of: notice).message].compactMap(\.self).joined(separator: ". ")
        }
        AccessibilityNotification.Announcement(text).post()
    }
    
    private func run(_ action: @escaping () async -> Void) {
        guard !isBusy else { return }
        isBusy = true
        said = nil
        startWaiting()
        Task {
            await action()
            stopWaiting()
            isBusy = false
            askingToSaveID = nil
        }
    }
    
    private func startWaiting() {
        waiting = Task { [weak self, patience] in
            // precheck:ignore own-tap-rest: no rest against taps, only when the page looks busy
            try? await Task.sleep(for: patience)
            guard !Task.isCancelled else { return }
            self?.takesLong = true
        }
    }
    
    private func stopWaiting() {
        waiting?.cancel()
        takesLong = false
    }
}

extension View {
    /// The chat picker for "Send to a chat" and "Send to another chat".
    func witlyChoosesChat(for handler: WitlyCreationHandler, assistant: WitlyAssistant) -> some View {
        let id = handler.choosingID
        return witlyChoosesChat(isPresented: .init { id != nil } set: { handler.choosingID = $0 ? id : nil }, assistant: assistant) { chat in
            if let id {
                handler.choose(chat, for: id)
            }
        }
    }
}

extension View {
    /// Starts the rest of the buttons that come up once a creation isn't being made any more. Another creation starts none.
    /// - Parameter isCovered: something lies over them. The second counts from when they can be seen.
    func witlyRestsFromTaps(_ rest: WitlyTapRest, onceMade id: WitlyCreation.ID, isInProgress: Bool?, isCovered: Bool) -> some View {
        modifier(WitlyRestOnceMade(rest: rest, making: .init(id: id, isInProgress: isInProgress), isCovered: isCovered))
    }
}

private struct WitlyRestOnceMade: ViewModifier {
    struct Making: Equatable {
        let id: WitlyCreation.ID
        let isInProgress: Bool?
    }
    
    private struct Look: Equatable {
        let changes: Int
        let isSeen: Bool
    }
    
    let rest: WitlyTapRest
    let making: Making
    let isCovered: Bool
    
    @State private var changes = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.witlyTapRestTime) private var time
    
    func body(content: Content) -> some View {
        let look = Look(changes: changes, isSeen: !isCovered && scenePhase == .active)
        content
            .onChange(of: making) { old, new in
                guard old.id == new.id, old.isInProgress == true, new.isInProgress != true else { return }
                rest.began()
                changes += 1
            }
            .task(id: look) {
                guard look.changes > 0, look.isSeen else { return }
                // Until it is drawn.
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
                rest.shown(for: time)
            }
    }
}

extension WitlyAssistant.Destination {
    var scope: WitlyAskScope {
        roomID.map { .room(id: $0) } ?? .inbox
    }
    
    /// Where Send goes. Never to a chat that the button can't name: then the user picks one. A chat without a name has its ID
    /// for one.
    var namedRoomID: String? {
        name == nil || name == roomID ? nil : roomID
    }
    
    /// "Send to another chat" is beside it. Without a name Send asks for the chat by itself.
    var offersAnotherChat: Bool {
        namedRoomID != nil
    }
    
    /// "Send to Priya", or "Send to a chat".
    var sendTitle: String {
        guard namedRoomID != nil, let name else { return UntranslatedL10n.screenWitlyCreationsSendToAChat }
        return UntranslatedL10n.screenWitlyCreateSendTo(name)
    }
}

/// A small picture of it, cut to the shape it is given.
struct WitlyCreationThumbnail: View {
    let creation: WitlyCreation
    let store: WitlyCreationStore
    let cornerRadius: CGFloat
    
    @State private var image: UIImage?
    
    var body: some View {
        WitlyTokens.field
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .overlay {
                if creation.kind == .video {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .padding(7)
                        .background(.black.opacity(0.55), in: .circle)
                }
            }
            .clipShape(.rect(cornerRadius: cornerRadius))
            .contentShape(.rect(cornerRadius: cornerRadius))
            .accessibilityHidden(true)
            .task(id: creation) {
                guard creation.status == .done else { return }
                image = await store.image(for: creation)
            }
    }
}

/// Keeps a picture whole and in its own shape, no higher than this. What is left of the width stays empty.
///
/// In a scroll view no height is proposed, so `.frame(maxHeight:)` alone could cut it.
nonisolated struct WitlyPictureLayout: Layout {
    let maxHeight: CGFloat
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = pictureSize(width: proposal.width, subviews)
        return .init(width: proposal.width ?? size.width, height: size.height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = pictureSize(width: bounds.width, subviews)
        subviews.first?.place(at: .init(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .init(size))
    }
    
    private func pictureSize(width: CGFloat?, _ subviews: Subviews) -> CGSize {
        subviews.first?.sizeThatFits(.init(width: width, height: maxHeight)) ?? .zero
    }
}

/// What it cost. A tap shows what for, and the credits left.
struct WitlyCreationPriceView: View {
    let creation: WitlyCreation
    let assistant: WitlyAssistant
    
    @State private var showsSum = false
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        if let credits = creation.credits, credits > 0 {
            VStack(spacing: 6) {
                WitlySteadyButton { showsSum.toggle() } label: {
                    VStack(spacing: 2) {
                        HStack(spacing: 5) {
                            WitlyNumberText(text: UntranslatedL10n.screenWitlyCreationsUsed(credits.formatted()))
                                .font(WitlyTokens.Fonts.bodyStrong)
                                .foregroundStyle(WitlyTokens.ink)
                            Image(systemName: "info.circle")
                                .font(WitlyTokens.Fonts.preview)
                                .foregroundStyle(accent.text)
                                .accessibilityHidden(true)
                        }
                        if let left = assistant.credits.remaining {
                            WitlyNumberText(text: UntranslatedL10n.screenWitlyCreationsLeft(left.formatted()))
                                .font(WitlyTokens.Fonts.preview)
                                .foregroundStyle(WitlyTokens.muted)
                        }
                    }
                    .frame(minHeight: WitlyTokens.tapSize)
                    .contentShape(.rect)
                }
                .buttonStyle(WitlyRestingButtonStyle())
                .accessibilityIdentifier("witly-creation-price")
                if showsSum {
                    WitlyNumberText(text: sum(credits).witlyParts(at: dynamicTypeSize))
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        }
    }
    
    private func sum(_ credits: Int) -> String {
        let cost = cost(credits)
        guard let left = assistant.credits.remaining else { return cost }
        return cost + "\n" + UntranslatedL10n.screenWitlyCreationsLeftNow(left.formatted())
    }
    
    private func cost(_ credits: Int) -> String {
        if creation.kind == .video, let seconds = creation.seconds, seconds > 0, credits.isMultiple(of: seconds) {
            UntranslatedL10n.screenWitlyCreateSheetSumSeconds(seconds.formatted(), (credits / seconds).formatted())
        } else {
            UntranslatedL10n.screenWitlyCreateSheetSum(assistant.creations.name(of: creation.kind), credits.formatted())
        }
    }
}

/// "Good" and "Not funny". The same again takes it back.
struct WitlyCreationRatingView: View {
    let creation: WitlyCreation
    let store: WitlyCreationStore
    /// Smaller, and without a fill until one is chosen, as on the page Make.
    var isQuiet = false
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        // Below each other when large text needs the room.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: isQuiet ? 12 : 8) { chips }
            VStack(spacing: isQuiet ? 0 : 8) { chips }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyCreationsRating)
    }
    
    @ViewBuilder
    private var chips: some View {
        chip(.good, UntranslatedL10n.screenWitlyCreationsRatingGood)
        chip(.notFunny, UntranslatedL10n.screenWitlyCreationsRatingNotFunny)
    }
    
    private func chip(_ rating: WitlyCreationMemory.Rating, _ title: String) -> some View {
        let isSelected = store.memory.rating(of: creation.id) == rating
        return WitlySteadyButton { store.rate(rating, creation) } label: {
            HStack(spacing: isQuiet ? 6 : 7) {
                WitlyRatingFace(rating: rating)
                Text(title)
                    .font(isQuiet ? WitlyTokens.Fonts.note.weight(.medium) : WitlyTokens.Fonts.heading)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(isSelected ? accent.text : WitlyTokens.muted)
            .padding(.vertical, 8)
            .padding(.horizontal, isQuiet ? 8 : 14)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(isSelected ? accent.tint : isQuiet ? .clear : WitlyTokens.soft, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(WitlyRestingButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("witly-creation-\(rating.rawValue)")
    }
}

/// The drawing's faces, on 24 units.
private struct WitlyRatingFace: View {
    let rating: WitlyCreationMemory.Rating
    
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 19
    
    private var mouth: [WitlyPathStep] {
        switch rating {
        case .good: [.move(7, 14), .quad(12, 20, 17, 14)]
        case .notFunny: [.move(8, 15), .line(16, 15)]
        }
    }
    
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            var lines = Path(ellipseIn: CGRect(x: 2, y: 2, width: 20, height: 20))
            lines.addPath(Path(mouth))
            context.stroke(lines, with: .foreground, style: .witlyRound(1.9))
            for x in [8.0, 16.0] {
                context.fill(Path(ellipseIn: CGRect(x: x - 1.2, y: 7.8, width: 2.4, height: 2.4)), with: .foreground)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// "Made with AI · Gone in 3 days".
struct WitlyCreationFoot: View {
    let expiresAt: Date
    var font = WitlyTokens.Fonts.note
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Text("\(UntranslatedL10n.screenWitlyCreateMadeWithAi) · \(Self.gone(expiresAt))".witlyParts(at: dynamicTypeSize))
            .font(font)
            .foregroundStyle(WitlyTokens.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
    
    /// By the calendar, as "Your creations" sorts them.
    static func gone(_ expiresAt: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: expiresAt)).day ?? 0
        return switch days {
        case ...0: UntranslatedL10n.screenWitlyCreationsGoneToday
        case 1: UntranslatedL10n.screenWitlyCreationsGoneTomorrow
        default: UntranslatedL10n.screenWitlyCreationsGoneDays(days)
        }
    }
}

extension String {
    /// Texts of today's app that the new screens show too: these write ’, today's screens keep '.
    nonisolated var withCurlyApostrophes: String {
        replacing("'", with: "’")
    }
    
    /// The same for the quote marks around someone's words. Those inside of them stay as they are.
    nonisolated var withCurlyQuoteMarks: String {
        guard let first = firstIndex(of: "\""), let last = lastIndex(of: "\""), first < last else { return self }
        return "\(self[..<first])“\(self[index(after: first)..<last])”\(self[index(after: last)...])"
    }
}

/// What went wrong with the last action, or what came of Cancel.
struct WitlyCreationNote: View {
    let creation: WitlyCreation
    let handler: WitlyCreationHandler
    /// Opens "Your creations", which the words about Cancel name.
    let onCreations: () -> Void
    
    var body: some View {
        switch handler.note(about: creation) {
        case .error(let message):
            Text(message.withCurlyApostrophes)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.danger)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        case .cancel(let notice):
            WitlyMakeNotice(notice: notice, kind: creation.kind, onCreations: onCreations)
        case nil:
            EmptyView()
        }
    }
}

extension WitlyCreationProblem {
    /// What the new screens say about one that wasn't made. Today's have words of their own.
    var newTexts: (title: String, message: String?) {
        switch self {
        case .failed, .modelError: (UntranslatedL10n.screenWitlyCreateSheetFailedTitle, UntranslatedL10n.screenWitlyCreateSheetFailedMessage)
        case .ideaGone: (UntranslatedL10n.screenWitlyCreateSheetFailedTitle, nil)
        case .tookTooLong: (UntranslatedL10n.screenWitlyCreateSheetFailedTitle, message)
        default: (title.withCurlyApostrophes, message.withCurlyApostrophes)
        }
    }
    
    /// Nil where it would only ask the user to try again, with no button for that.
    func newMessage(canEdit: Bool) -> String? {
        switch self {
        case .failed, .modelError, .tookTooLong: canEdit ? newTexts.message : nil
        default: newTexts.message
        }
    }
}

/// The mascot over a title and a line, with what can be done below.
struct WitlyCreationMessage<Actions: View>: View {
    let mascot: WitlyMascotState
    var isAnimated = false
    let title: String
    let message: String?
    @ViewBuilder var actions: () -> Actions
    
    var body: some View {
        VStack(spacing: 0) {
            WitlyMascotView(mascot, size: 98, isAnimated: isAnimated)
            VStack(spacing: 6) {
                Text(title)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                if let message {
                    Text(message)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 18)
            actions()
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

/// Why there is nothing to see, and the way to try again.
struct WitlyCreationFailedView: View {
    let problem: WitlyCreationProblem
    /// Whether it was made from photos.
    var hasPhotos = false
    /// Opens it filled in, with this description or with what the user wrote. Nil if it can't be filled in again.
    var onEdit: ((String?) -> Void)?
    
    private var editTitle: String {
        problem.isAboutPhoto && hasPhotos ? UntranslatedL10n.screenWitlyCreateChangePhoto : UntranslatedL10n.screenWitlyCreationsEdit
    }
    
    var body: some View {
        WitlyCreationMessage(mascot: .none, title: problem.newTexts.title, message: problem.newMessage(canEdit: onEdit != nil)) {
            VStack(spacing: 14) {
                if case .refusedByModel(let refusal) = problem {
                    // What may work instead, and the company's own words.
                    let suggestion = onEdit == nil ? nil : refusal.tryInstead.flatMap { $0.isEmpty ? nil : $0 }
                    if let suggestion {
                        self.suggestion(suggestion)
                    }
                    Text(UntranslatedL10n.screenWitlyCreateRefusedByModelSaid(refusal.maker ?? UntranslatedL10n.screenWitlyCreateRefusedByModelMaker, refusal.said)
                        .withCurlyQuoteMarks)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                    if let onEdit {
                        WitlyMainButton(title: suggestion == nil ? editTitle : UntranslatedL10n.screenWitlyCreateRefusedByModelUse) { onEdit(suggestion) }
                    }
                } else if let onEdit, problem != .expired, problem != .ideaGone {
                    WitlyMainButton(title: editTitle) { onEdit(nil) }
                }
            }
        }
    }
    
    private func suggestion(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(UntranslatedL10n.screenWitlyCreateRefusedByModelTry)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.ink)
            Text(text)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
    }
}
