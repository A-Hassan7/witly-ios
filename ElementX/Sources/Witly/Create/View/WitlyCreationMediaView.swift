//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// A finished image or video with its "Made with AI" mark. Tapping it shows it on the full screen.
struct WitlyCreationMediaView: View {
    let creation: WitlyCreation
    let store: WitlyCreationStore
    var cornerRadius: CGFloat = 18
    /// Off where the words are below it. The copy that is saved or sent always has the mark in it.
    var showsMark = true
    
    @State private var image: UIImage?
    @State private var duration: Duration?
    @State private var hasFailed = false
    @State private var isFullScreen = false
    @Namespace private var transition
    
    private var aspectRatio: CGFloat {
        if let image {
            return image.size.width / max(image.size.height, 1)
        }
        guard let result = creation.result, let width = result.width, let height = result.height, height > 0 else { return 0.75 }
        return CGFloat(width) / CGFloat(height)
    }
    
    var body: some View {
        Color.compound.bgSubtleSecondary
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay { content }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .matchedTransitionSource(id: creation.id, in: transition)
            .task(id: creation.id) { await load() }
            .fullScreenCover(isPresented: $isFullScreen) {
                WitlyCreationFullScreenView(creation: creation, store: store, image: image)
                    .navigationTransition(.zoom(sourceID: creation.id, in: transition))
            }
    }
    
    @ViewBuilder
    private var content: some View {
        if let image {
            WitlySteadyButton { isFullScreen = true } label: {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .overlay {
                        if creation.kind == .video {
                            playIcon
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if showsMark {
                            WitlyCreationBadge(text: UntranslatedL10n.screenWitlyCreateMadeWithAi)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if let duration {
                            WitlyCreationBadge(text: duration.formatted(.time(pattern: .minuteSecond)))
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(WitlyRestingButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(creation.kind.medium == .image ? UntranslatedL10n.screenWitlyCreateKindImage : L10n.commonVideo), \(UntranslatedL10n.screenWitlyCreateMadeWithAi), \(creation.prompt ?? "")")
            .accessibilityHint(UntranslatedL10n.screenWitlyCreateFullScreen)
            .accessibilityAddTraits(.isButton)
            .witlyIsOffInPause()
        } else if hasFailed {
            WitlySteadyButton(L10n.actionTryAgain) { Task { await load() } }
                .font(.compound.bodySMSemibold)
                .foregroundStyle(WitlyBrand.colorScheme.accentText)
        } else {
            ProgressView()
        }
    }
    
    private var playIcon: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 22))
            .foregroundStyle(.white)
            .frame(width: 56, height: 56)
            .background(.black.opacity(0.55), in: Circle())
    }
    
    private func load() async {
        hasFailed = false
        image = await store.image(for: creation)
        hasFailed = image == nil && !Task.isCancelled
        if creation.kind == .video, let file = try? await store.file(for: creation) {
            duration = await WitlyCreationMedia.duration(ofVideoAt: file)
        }
    }
}

/// White words on a dark capsule, over an image or video.
struct WitlyCreationBadge: View {
    let text: String
    
    var body: some View {
        Text(text)
            .font(.compound.bodyXSSemibold)
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.55), in: Capsule())
            .padding(10)
    }
}

/// What the user asked for, what it cost and how long it took, small below the result.
struct WitlyCreationCaption: View {
    let creation: WitlyCreation
    
    @State private var isExpanded = false
    @State private var shownHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0
    
    private var isCut: Bool {
        fullHeight > shownHeight + 1
    }
    
    /// "1,000 credits · Made in 40 sec", without what isn't known.
    private var details: String {
        var parts: [String] = []
        if creation.kind == .video, let seconds = creation.seconds {
            parts.append(UntranslatedL10n.screenWitlyCreateLengthSeconds(seconds))
        }
        if let credits = creation.credits, credits > 0 {
            parts.append(UntranslatedL10n.screenWitlyCreateCredits(credits.formatted()))
        }
        if let finishedAt = creation.finishedAt, finishedAt > creation.createdAt {
            let time = Duration.seconds(Int(finishedAt.timeIntervalSince(creation.createdAt).rounded()))
            parts.append(UntranslatedL10n.screenWitlyCreateMadeIn(time.formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated))))
        }
        return parts.joined(separator: " · ")
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let prompt = creation.prompt, !prompt.isEmpty {
                description(prompt)
            }
            if !details.isEmpty {
                Text(details)
                    .font(.compound.bodyXS)
                    .foregroundStyle(.compound.textSecondary)
            }
        }
    }
    
    private func description(_ prompt: String) -> some View {
        WitlySteadyButton {
            withAnimation { isExpanded.toggle() }
        } label: {
            HStack(alignment: .bottom, spacing: 4) {
                Text(prompt)
                    .lineLimit(isExpanded ? nil : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
                    .background(alignment: .top) {
                        // As tall as all of it, to know whether some is cut off.
                        Text(prompt)
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                            .hidden()
                    }
                if isCut || isExpanded {
                    CompoundIcon(isExpanded ? \.chevronUp : \.chevronDown, size: .xSmall, relativeTo: .compound.bodySM)
                }
            }
            .font(.compound.bodySM)
            .foregroundStyle(.compound.textSecondary)
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Disabling it would dim the text.
        .allowsHitTesting(isCut || isExpanded)
        .accessibilityLabel(prompt)
    }
}

/// What can be done with something finished.
struct WitlyCreationActions: View {
    let creation: WitlyCreation
    let assistant: WitlyAssistant
    /// The chat it goes to. Without one the user picks a chat.
    var roomID: String?
    var recipientName: String?
    /// Opens the tool to change it, or to make a video of it.
    let onOpenTool: (WitlyCreationDraft) -> Void
    
    @State private var isBusy = false
    @State private var isSaved = false
    @State private var errorMessage: String?
    
    private var scope: WitlyAskScope {
        roomID.map { .room(id: $0) } ?? .inbox
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    WitlySteadyButton { send(to: roomID) } label: {
                        HStack(spacing: 6) {
                            CompoundIcon(\.sendSolid, size: .xSmall, relativeTo: .compound.bodySMSemibold)
                            Text(recipientName.map { UntranslatedL10n.screenWitlyCreateSendTo($0) } ?? L10n.actionSend)
                                .font(.compound.bodySMSemibold)
                                .lineLimit(1)
                        }
                        .foregroundStyle(WitlyBrand.colorScheme.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(WitlyBrand.colorScheme.accent, in: Capsule())
                        .witlyTouchArea()
                    }
                    .buttonStyle(.plain)
                    
                    if assistant.offersAnotherChat(for: creation, shownIn: .init(roomID: roomID, name: recipientName)) {
                        WitlyPillButton(title: UntranslatedL10n.screenWitlyCreateSendToAnotherChat, icon: \.forward) { send(to: nil) }
                    }
                    WitlyPillButton(title: isSaved ? UntranslatedL10n.screenWitlyCreateSaved : L10n.actionSave,
                                    icon: isSaved ? \.check : \.downloadIos, action: save)
                        .disabled(isSaved)
                    if assistant.creations.kinds.contains(creation.kind) {
                        WitlyPillButton(title: UntranslatedL10n.screenWitlyCreateChange, icon: \.edit) { openTool(for: creation.kind) }
                    }
                    if creation.kind.medium == .image, assistant.creations.kinds.contains(.video) {
                        WitlyPillButton(title: L10n.commonVideo, icon: \.videoCall) { openTool(for: .video) }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .disabled(isBusy)
            
            if let errorMessage {
                Text(errorMessage)
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textCriticalPrimary)
            }
        }
    }
    
    // MARK: - Private
    
    /// Without a chat the user picks one.
    private func send(to roomID: String?) {
        withMarkedCopy { file in
            assistant.actions.send(.send(file: file, roomID: roomID))
        }
    }
    
    private func save() {
        withMarkedCopy { file in
            switch await assistant.photoLibrary.addResource(creation.kind.medium == .image ? .photo : .video, at: file) {
            case .success:
                isSaved = true
                AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyCreateSaved).post()
            case .failure(.notAuthorized):
                errorMessage = UntranslatedL10n.screenWitlyCreateSaveNotAllowed
            case .failure(.unknown):
                errorMessage = L10n.commonSomethingWentWrong
            }
        }
    }
    
    private func withMarkedCopy(_ action: @escaping (URL) async -> Void) {
        isBusy = true
        errorMessage = nil
        Task {
            defer { isBusy = false }
            do {
                let file = try await assistant.creations.file(for: creation)
                try await action(WitlyCreationMedia.markedCopy(of: file, kind: creation.kind, label: UntranslatedL10n.screenWitlyCreateMadeWithAi))
            } catch {
                WitlyLog.warning("create: couldn't prepare the file: \(type(of: error))")
                errorMessage = L10n.commonSomethingWentWrong
            }
        }
    }
    
    private func openTool(for kind: WitlyCreationKind) {
        isBusy = true
        Task {
            defer { isBusy = false }
            if kind == creation.kind {
                await onOpenTool(assistant.creations.draft(toChange: creation, scope: scope))
            } else {
                // A video of an image is about how it moves, so the image's description doesn't fit.
                let (photos, missing) = await assistant.creations.photos(for: kind, from: creation.id)
                onOpenTool(.init(scope: scope, kind: kind, photos: photos, missingPhotos: missing))
            }
        }
    }
}

/// Something being made, or what became of it, in a conversation and on its own page.
struct WitlyCreationStatusView: View {
    let id: WitlyCreation.ID
    let kind: WitlyCreationKind
    let assistant: WitlyAssistant
    var roomID: String?
    var recipientName: String?
    let onOpenTool: (WitlyCreationDraft) -> Void
    /// It was cancelled.
    var onRemoved: () -> Void = { }
    
    var body: some View {
        if let creation = assistant.creations.creation(id: id) {
            if WitlyRedesign.showsCreations {
                WitlyInlineCreation(creation: creation, assistant: assistant, destination: destination(of: creation),
                                    onOpenTool: onOpenTool, onRemoved: onRemoved)
            } else if creation.isInProgress {
                progress
            } else if case let .refusedByModel(refusal) = creation.problem {
                WitlyModelRefusalCard(refusal: refusal, canChange: canOpenTool) { prompt in
                    openTool(for: creation, prompt: prompt)
                }
            } else if let problem = creation.problem {
                problemCard(problem, creation: creation)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    WitlyCreationMediaView(creation: creation, store: assistant.creations)
                        .frame(maxWidth: 320, maxHeight: 420, alignment: .leading)
                    WitlyCreationCaption(creation: creation)
                    let destination = destination(of: creation)
                    WitlyCreationActions(creation: creation, assistant: assistant, roomID: destination.roomID,
                                         recipientName: destination.name, onOpenTool: onOpenTool)
                }
            }
        } else if assistant.creations.hasLoaded {
            WitlyNoticeCard(title: WitlyCreationProblem.expired.title, message: WitlyCreationProblem.expired.message)
        } else {
            ProgressView()
        }
    }
    
    // MARK: - Private
    
    private func destination(of creation: WitlyCreation) -> WitlyAssistant.Destination {
        assistant.destination(of: creation, shownIn: .init(roomID: roomID, name: recipientName))
    }
    
    private var photo: UIImage? {
        assistant.creations.origin(of: id)?.photos.first?.image
    }
    
    private var progress: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.compound.bgSubtleSecondary
                .aspectRatio(photo.map { $0.size.width / max($0.size.height, 1) } ?? 0.75, contentMode: .fit)
                .overlay {
                    if let photo {
                        Image(uiImage: photo)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 24, opaque: true)
                            .overlay(.black.opacity(0.35))
                    }
                }
                .overlay {
                    VStack(spacing: 8) {
                        ProgressView()
                            .tint(photo == nil ? .compound.iconPrimary : .white)
                        Text(kind.medium == .image ? UntranslatedL10n.screenWitlyCreateMakingImage : UntranslatedL10n.screenWitlyCreateMakingVideo)
                            .font(.compound.bodyMDSemibold)
                            .foregroundStyle(photo == nil ? .compound.textPrimary : .white)
                    }
                    .padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .frame(maxWidth: 240, maxHeight: 320, alignment: .leading)
                .accessibilityElement(children: .combine)
            Text(kind.medium == .image ? UntranslatedL10n.screenWitlyCreateMakingImageHint : UntranslatedL10n.screenWitlyCreateMakingVideoHint)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
            WitlyPillButton(title: L10n.actionCancel) {
                Task {
                    if await assistant.creations.delete(id: id) {
                        onRemoved()
                    }
                }
            }
        }
    }
    
    /// The tool can't fill in every kind again.
    private var canOpenTool: Bool {
        WitlyCreationKind.askable.contains(kind)
    }
    
    private func problemCard(_ problem: WitlyCreationProblem, creation: WitlyCreation) -> some View {
        let title: String? = if !canOpenTool {
            nil
        } else if problem.isAboutPhoto {
            UntranslatedL10n.screenWitlyCreateChangePhoto
        } else if problem.canTryAgain {
            L10n.actionTryAgain
        } else {
            nil
        }
        return WitlyNoticeCard(title: problem.title, message: problem.message(for: creation.kind), actionTitle: title) {
            openTool(for: creation, withPhotos: !problem.isAboutPhoto)
        }
    }
    
    /// Everything is filled in again, except a photo that can't be used.
    private func openTool(for creation: WitlyCreation, prompt: String? = nil, withPhotos: Bool = true) {
        Task {
            let photos = withPhotos ? await assistant.creations.originalPhotos(of: id) : []
            let origin = assistant.creations.origin(of: id)
            onOpenTool(.init(scope: destination(of: creation).roomID.map { .room(id: $0) } ?? .inbox, kind: kind, prompt: prompt ?? creation.prompt ?? "",
                             photos: photos, aspectRatio: origin?.aspectRatio ?? creation.aspectRatio,
                             seconds: origin?.seconds ?? creation.seconds, requestID: creation.requestID ?? origin?.requestID))
        }
    }
}

/// Says why the company behind the model didn't make it, and offers a description that may work.
struct WitlyModelRefusalCard: View {
    let refusal: WitlyCreation.ModelRefusal
    var canChange = true
    /// Opens the tool with this description, or with what the user wrote.
    let onChange: (String?) -> Void
    
    private var problem: WitlyCreationProblem {
        .refusedByModel(refusal)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(problem.title)
                    .font(.compound.bodyMDSemibold)
                    .foregroundStyle(.compound.textPrimary)
                Text(problem.message)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textSecondary)
            }
            if !canChange {
                EmptyView()
            } else if let suggestion = refusal.tryInstead, !suggestion.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(UntranslatedL10n.screenWitlyCreateRefusedByModelTry)
                        .font(.compound.bodySMSemibold)
                        .foregroundStyle(.compound.textPrimary)
                    Text(suggestion)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textSecondary)
                        .lineLimit(6)
                }
                WitlyPillButton(title: UntranslatedL10n.screenWitlyCreateRefusedByModelUse) { onChange(suggestion) }
            } else {
                WitlyPillButton(title: UntranslatedL10n.screenWitlyCreateChange, icon: \.edit) { onChange(nil) }
            }
            Text(UntranslatedL10n.screenWitlyCreateRefusedByModelSaid(refusal.maker ?? UntranslatedL10n.screenWitlyCreateRefusedByModelMaker, refusal.said))
                .font(.compound.bodyXS)
                .foregroundStyle(.compound.textSecondary)
        }
        // Large text would be cut off otherwise.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(Color.compound.bgSubtleSecondary, in: RoundedRectangle(cornerRadius: 14))
    }
}
