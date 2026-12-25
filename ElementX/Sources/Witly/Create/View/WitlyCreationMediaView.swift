//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import AVKit
import Compound
import SwiftUI

/// A finished image or video with its "Made with AI" mark.
struct WitlyCreationMediaView: View {
    let creation: WitlyCreation
    let store: WitlyCreationStore
    var cornerRadius: CGFloat = 18
    
    @State private var image: UIImage?
    @State private var duration: Duration?
    @State private var hasFailed = false
    @State private var player: AVPlayer?
    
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
            .overlay(alignment: .bottomLeading) {
                if player == nil {
                    badge(UntranslatedL10n.screenWitlyCreateMadeWithAi)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if player == nil, let duration {
                    badge(duration.formatted(.time(pattern: .minuteSecond)))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .task(id: creation.id) { await load() }
            .onDisappear {
                player?.pause()
                player = nil
            }
    }
    
    @ViewBuilder
    private var content: some View {
        if let player {
            VideoPlayer(player: player)
        } else if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .accessibilityLabel("\(creation.kind == .image ? L10n.commonImage : L10n.commonVideo), \(creation.prompt ?? "")")
                .overlay {
                    if creation.kind == .video {
                        playButton
                    }
                }
        } else if hasFailed {
            Button(L10n.actionTryAgain) { Task { await load() } }
                .font(.compound.bodySMSemibold)
                .foregroundStyle(WitlyBrand.colorScheme.accentText)
        } else {
            ProgressView()
        }
    }
    
    private var playButton: some View {
        Button(action: play) {
            Image(systemName: "play.fill")
                .font(.system(size: 22))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(.black.opacity(0.55), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.a11yPlay)
    }
    
    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodyXSSemibold)
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.55), in: Capsule())
            .padding(10)
    }
    
    private func load() async {
        hasFailed = false
        image = await store.image(for: creation)
        hasFailed = image == nil && !Task.isCancelled
        if creation.kind == .video, let file = try? await store.file(for: creation) {
            duration = await WitlyCreationMedia.duration(ofVideoAt: file)
        }
    }
    
    private func play() {
        Task {
            guard let file = try? await store.file(for: creation) else { return }
            // The user pressed play, so it is heard with the ring switch off too.
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            let player = AVPlayer(url: file)
            self.player = player
            player.play()
        }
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
                    Button(action: send) {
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
                    
                    WitlyPillButton(title: isSaved ? UntranslatedL10n.screenWitlyCreateSaved : L10n.actionSave,
                                    icon: isSaved ? \.check : \.downloadIos, action: save)
                        .disabled(isSaved)
                    if assistant.creations.kinds.contains(creation.kind) {
                        WitlyPillButton(title: UntranslatedL10n.screenWitlyCreateChange, icon: \.edit) { openTool(for: creation.kind) }
                    }
                    if creation.kind == .image, assistant.creations.kinds.contains(.video) {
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
    
    private func send() {
        withMarkedCopy { file in
            assistant.actions.send(.send(file: file, roomID: roomID))
        }
    }
    
    private func save() {
        withMarkedCopy { file in
            switch await assistant.photoLibrary.addResource(creation.kind == .image ? .photo : .video, at: file) {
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
            // A video of an image is about how it moves, so the image's description doesn't fit.
            let keepsPrompt = kind == creation.kind
            let photos = if creation.kind == .video {
                assistant.creations.origin(of: creation.id)?.photos ?? []
            } else {
                await assistant.creations.photos(for: kind, from: creation.id)
            }
            onOpenTool(.init(scope: scope, kind: kind, prompt: keepsPrompt ? creation.prompt ?? "" : "", photos: photos))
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
            if creation.isInProgress {
                progress
            } else if let problem = creation.problem {
                problemCard(problem, creation: creation)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    WitlyCreationMediaView(creation: creation, store: assistant.creations)
                        .frame(maxWidth: 320, maxHeight: 420, alignment: .leading)
                    WitlyCreationActions(creation: creation, assistant: assistant, roomID: roomID,
                                         recipientName: recipientName, onOpenTool: onOpenTool)
                }
            }
        } else if assistant.creations.hasLoaded {
            WitlyNoticeCard(title: WitlyCreationProblem.expired.title, message: WitlyCreationProblem.expired.message)
        } else {
            ProgressView()
        }
    }
    
    // MARK: - Private
    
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
                        Text(kind == .image ? UntranslatedL10n.screenWitlyCreateMakingImage : UntranslatedL10n.screenWitlyCreateMakingVideo)
                            .font(.compound.bodyMDSemibold)
                            .foregroundStyle(photo == nil ? .compound.textPrimary : .white)
                    }
                    .padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .frame(maxWidth: 240, maxHeight: 320, alignment: .leading)
                .accessibilityElement(children: .combine)
            Text(kind == .image ? UntranslatedL10n.screenWitlyCreateMakingImageHint : UntranslatedL10n.screenWitlyCreateMakingVideoHint)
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
    
    private func problemCard(_ problem: WitlyCreationProblem, creation: WitlyCreation) -> some View {
        let title: String? = if problem.isAboutPhoto {
            UntranslatedL10n.screenWitlyCreateChangePhoto
        } else if problem.canTryAgain {
            L10n.actionTryAgain
        } else {
            nil
        }
        return WitlyNoticeCard(title: problem.title, message: problem.message, actionTitle: title) {
            let origin = assistant.creations.origin(of: id)
            // Everything is filled in again, except a photo that can't be used.
            onOpenTool(.init(scope: roomID.map { .room(id: $0) } ?? .inbox, kind: kind, prompt: creation.prompt ?? "",
                             photos: problem.isAboutPhoto ? [] : origin?.photos ?? [],
                             aspectRatio: origin?.aspectRatio, seconds: origin?.seconds))
        }
    }
}
