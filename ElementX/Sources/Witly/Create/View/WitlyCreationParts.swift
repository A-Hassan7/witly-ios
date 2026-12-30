//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

// What the card, the sheet and the page of a creation share.

/// Sends, saves and reopens a creation, for one view that shows it.
@Observable
final class WitlyCreationHandler {
    private(set) var isBusy = false
    private(set) var savedID: WitlyCreation.ID?
    private(set) var errorMessage: String?
    
    @ObservationIgnored private let assistant: WitlyAssistant
    
    init(assistant: WitlyAssistant) {
        self.assistant = assistant
    }
    
    /// Opens the media preview of the chat, or asks which chat first. It counts as sent once the user presses send there.
    func send(_ creation: WitlyCreation, to roomID: String?) {
        withMarkedCopy(of: creation) { [assistant] file in
            WitlySentFiles.whenSent(file) { [weak store = assistant.creations] in store?.sent(creation) }
            assistant.actions.send(.send(file: file, roomID: roomID))
        }
    }
    
    func save(_ creation: WitlyCreation) {
        withMarkedCopy(of: creation) { [weak self, assistant] file in
            switch await assistant.photoLibrary.addResource(creation.kind.medium == .image ? .photo : .video, at: file) {
            case .success:
                self?.savedID = creation.id
                AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyCreateSaved).post()
            case .failure(.notAuthorized):
                self?.errorMessage = UntranslatedL10n.screenWitlyCreateSaveNotAllowed
            case .failure(.unknown):
                self?.errorMessage = L10n.commonSomethingWentWrong
            }
        }
    }
    
    /// Everything it was made with, filled in again.
    func change(_ creation: WitlyCreation, in scope: WitlyAskScope, open: @escaping (WitlyCreationDraft) -> Void) {
        run { [assistant] in await open(assistant.creations.draft(toChange: creation, scope: scope)) }
    }
    
    /// The description of a picture doesn't fit a video of it, which is about how it moves.
    func makeVideo(of creation: WitlyCreation, in scope: WitlyAskScope, open: @escaping (WitlyCreationDraft) -> Void) {
        run { [assistant] in
            await open(.init(scope: scope, kind: .video, photos: assistant.creations.photos(for: .video, from: creation.id)))
        }
    }
    
    /// One that wasn't made, filled in again except for a photo that can't be used.
    func edit(_ creation: WitlyCreation, prompt: String? = nil, in scope: WitlyAskScope, open: @escaping (WitlyCreationDraft) -> Void) {
        run { [assistant] in
            let store = assistant.creations
            let origin = store.origin(of: creation.id)
            let photos = creation.problem?.isAboutPhoto == true ? [] : await store.originalPhotos(of: creation.id)
            open(.init(scope: scope, kind: creation.kind, prompt: prompt ?? creation.prompt ?? "", lettering: creation.lettering ?? "",
                       photos: photos, aspectRatio: origin?.aspectRatio ?? creation.aspectRatio,
                       seconds: origin?.seconds ?? creation.seconds, requestID: creation.requestID ?? origin?.requestID))
        }
    }
    
    /// Stops one that is being made. One that was done by then has been paid for, so it stays and shows as ready.
    func cancel(_ creation: WitlyCreation, onStopped: @escaping () -> Void = { }) {
        run { [weak self, assistant] in
            do {
                if try await assistant.creations.stop(creation) == nil {
                    onStopped()
                } else {
                    await assistant.creations.refresh()
                }
            } catch {
                self?.errorMessage = L10n.commonSomethingWentWrong
            }
        }
    }
    
    /// Deletes it for good.
    func delete(_ id: WitlyCreation.ID, onDeleted: @escaping () -> Void = { }) {
        run { [weak self, assistant] in
            if await assistant.creations.delete(id: id) {
                onDeleted()
            } else {
                self?.errorMessage = L10n.commonSomethingWentWrong
            }
        }
    }
    
    // MARK: - Private
    
    private func withMarkedCopy(of creation: WitlyCreation, _ action: @escaping (URL) async -> Void) {
        run { [weak self, assistant] in
            do {
                let file = try await assistant.creations.file(for: creation)
                try await action(WitlyCreationMedia.markedCopy(of: file, kind: creation.kind, label: UntranslatedL10n.screenWitlyCreateMadeWithAi))
            } catch {
                WitlyLog.warning("create: couldn't prepare the file: \(type(of: error))")
                self?.errorMessage = L10n.commonSomethingWentWrong
            }
        }
    }
    
    private func run(_ action: @escaping () async -> Void) {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        Task {
            await action()
            isBusy = false
        }
    }
}

extension WitlyAssistant.Destination {
    var scope: WitlyAskScope {
        roomID.map { .room(id: $0) } ?? .inbox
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
                Button { showsSum.toggle() } label: {
                    VStack(spacing: 2) {
                        HStack(spacing: 5) {
                            Text(UntranslatedL10n.screenWitlyCreationsUsed(credits.formatted()))
                                .font(WitlyTokens.Fonts.bodyStrong)
                                .foregroundStyle(WitlyTokens.ink)
                            Image(systemName: "info.circle")
                                .font(WitlyTokens.Fonts.preview)
                                .foregroundStyle(accent.text)
                                .accessibilityHidden(true)
                        }
                        if let left = assistant.credits.remaining {
                            Text(UntranslatedL10n.screenWitlyCreationsLeft(left.formatted()))
                                .font(WitlyTokens.Fonts.preview)
                                .foregroundStyle(WitlyTokens.muted)
                        }
                    }
                    .frame(minHeight: WitlyTokens.tapSize)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("witly-creation-price")
                if showsSum {
                    Text(sum(credits).witlyParts(at: dynamicTypeSize))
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
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        // Below each other when large text needs the room.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { chips }
            VStack(spacing: 8) { chips }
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
        return Button { store.rate(rating, creation) } label: {
            HStack(spacing: 7) {
                WitlyRatingFace(rating: rating)
                Text(title)
                    .font(WitlyTokens.Fonts.heading)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(isSelected ? accent.tint : WitlyTokens.soft, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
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
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Text("\(UntranslatedL10n.screenWitlyCreateMadeWithAi) · \(Self.gone(expiresAt))".witlyParts(at: dynamicTypeSize))
            .font(WitlyTokens.Fonts.note)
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
    var withCurlyApostrophes: String {
        replacing("'", with: "’")
    }
}

struct WitlyCreationErrorText: View {
    let message: String?
    
    var body: some View {
        if let message {
            Text(message.withCurlyApostrophes)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.danger)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }
}

/// The mascot over a title and a line, with what can be done below.
struct WitlyCreationMessage<Actions: View>: View {
    let mascot: WitlyMascotState
    var isAnimated = false
    let title: String
    let message: String
    @ViewBuilder var actions: () -> Actions
    
    var body: some View {
        VStack(spacing: 0) {
            WitlyMascotView(mascot, size: 98, isAnimated: isAnimated)
            Text(title)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
            Text(message)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .padding(.top, 6)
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
    /// Opens the Make sheet with this description, or with what the user wrote.
    let onEdit: (String?) -> Void
    
    var body: some View {
        switch problem {
        case .refusedByModel(let refusal):
            // It has the company's own words, and a description that may work.
            VStack(spacing: 18) {
                WitlyMascotView(.none, size: 98)
                WitlyModelRefusalCard(refusal: refusal, onChange: onEdit)
            }
        case .failed, .modelError:
            message(UntranslatedL10n.screenWitlyCreateSheetFailedTitle, UntranslatedL10n.screenWitlyCreateSheetFailedMessage)
        default:
            message(problem.title.withCurlyApostrophes, problem.message.withCurlyApostrophes)
        }
    }
    
    private func message(_ title: String, _ message: String) -> some View {
        WitlyCreationMessage(mascot: .none, title: title, message: message) {
            if problem != .expired {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyCreationsEdit) { onEdit(nil) }
            }
        }
    }
}
