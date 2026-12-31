//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Everything made in the last 7 days, by day.
struct WitlyCreationsGrid: View {
    let store: WitlyCreationStore
    /// The chat it was opened in.
    var roomID: String?
    var isBack = false
    let onClose: () -> Void
    let onOpen: (WitlyCreation.ID) -> Void
    let onMakeOne: () -> Void
    
    /// Refused and failed ones were explained where they were asked for.
    private var days: [(date: Date, creations: [WitlyCreation])] {
        Dictionary(grouping: store.creations(offeredIn: roomID).filter { $0.problem == nil }) { Calendar.current.startOfDay(for: $0.createdAt) }
            .sorted { $0.key > $1.key }
            .map { (date: $0.key, creations: $0.value) }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySheetHeader(title: UntranslatedL10n.screenWitlyCreationsTitle, isBack: isBack, onClose: onClose)
            // What was loaded before stays, also when loading again fails.
            if !days.isEmpty {
                grid
            } else {
                switch store.loadState {
                case .loading: loading
                case .failed: failed
                case .loaded: empty
                }
            }
        }
        .background(Color.compound.bgCanvasDefault)
        .toolbar(.hidden, for: .navigationBar)
        .task { await store.refresh() }
    }
    
    private var grid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                Text(UntranslatedL10n.screenWitlyCreationsMessage)
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textSecondary)
                ForEach(days, id: \.date) { day in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Self.title(of: day.date))
                            .font(.compound.bodyMDSemibold)
                            .foregroundStyle(.compound.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                            ForEach(day.creations) { creation in
                                WitlySteadyButton { onOpen(creation.id) } label: {
                                    WitlyCreationTile(creation: creation, store: store)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .witlySteadyButtons()
        }
    }
    
    private var loading: some View {
        ProgressView()
            .accessibilityLabel(L10n.commonLoading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var failed: some View {
        ScrollView {
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlyCreationsFailedTitle, actionTitle: L10n.actionTryAgain) {
                Task { await store.refresh() }
            }
            .padding(16)
            .witlySteadyButtons()
        }
    }
    
    private var empty: some View {
        VStack(spacing: 6) {
            Spacer()
            Text(UntranslatedL10n.screenWitlyCreationsEmptyTitle)
                .font(.compound.bodyLGSemibold)
                .foregroundStyle(.compound.textPrimary)
            Text(UntranslatedL10n.screenWitlyCreationsEmptyMessage)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textSecondary)
            WitlyPillButton(title: UntranslatedL10n.screenWitlyCreationsEmptyAction, action: onMakeOne)
                .padding(.top, 10)
            Spacer()
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
    }
    
    private static func title(of date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}

private struct WitlyCreationTile: View {
    let creation: WitlyCreation
    let store: WitlyCreationStore
    
    @State private var image: UIImage?
    
    var body: some View {
        Color.compound.bgSubtleSecondary
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else if creation.isInProgress {
                    VStack(spacing: 6) {
                        ProgressView()
                        Text(creation.kind.medium == .image ? UntranslatedL10n.screenWitlyCreationsMakingImage : UntranslatedL10n.screenWitlyCreationsMakingVideo)
                            .font(.compound.bodyXS)
                            .foregroundStyle(.compound.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(6)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if creation.kind == .video, image != nil {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(.black.opacity(0.55), in: Circle())
                        .padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(creation.kind.medium == .image ? UntranslatedL10n.screenWitlyCreateKindImage : L10n.commonVideo), \(creation.prompt ?? "")")
            .task(id: creation.status) {
                if creation.status == .done {
                    image = await store.image(for: creation)
                }
            }
    }
}

/// One image or video on its own page.
struct WitlyCreationDetailView: View {
    let id: WitlyCreation.ID
    let assistant: WitlyAssistant
    var roomID: String?
    var recipientName: String?
    let onClose: () -> Void
    let onOpenTool: (WitlyCreationDraft) -> Void
    
    @State private var isDeleteConfirmationPresented = false
    
    private var creation: WitlyCreation? {
        assistant.creations.creation(id: id)
    }
    
    private var title: String {
        creation?.kind == .video ? L10n.commonVideo : UntranslatedL10n.screenWitlyCreateKindImage
    }
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySheetHeader(title: title, isBack: true, onClose: onClose)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    WitlyCreationStatusView(id: id, kind: creation?.kind ?? .image, assistant: assistant, roomID: roomID,
                                            recipientName: recipientName, onOpenTool: onOpenTool, onRemoved: onClose)
                        .frame(maxWidth: .infinity)
                    if let creation, let result = creation.result {
                        deleteRow(expiresAt: result.expiresAt)
                    }
                }
                .padding(16)
                .witlySteadyButtons()
            }
        }
        .background(Color.compound.bgCanvasDefault)
        .toolbar(.hidden, for: .navigationBar)
    }
    
    private func deleteRow(expiresAt: Date) -> some View {
        HStack(spacing: 8) {
            Text(UntranslatedL10n.screenWitlyCreationsGone(expiresAt.formatted(.relative(presentation: .numeric, unitsStyle: .wide))))
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
            Spacer()
            WitlySteadyButton { isDeleteConfirmationPresented = true } label: {
                Text(L10n.actionDelete)
                    .font(.compound.bodyMDSemibold)
                    .foregroundStyle(.compound.textCriticalPrimary)
                    .witlyTouchArea()
            }
            .buttonStyle(.plain)
            // On the button, as the question points at the view it belongs to.
            .confirmationDialog(UntranslatedL10n.screenWitlyCreationsDeleteTitle, isPresented: $isDeleteConfirmationPresented, titleVisibility: .visible) {
                Button(L10n.actionDelete, role: .destructive) {
                    Task {
                        if await assistant.creations.delete(id: id) {
                            onClose()
                        }
                    }
                }
            }
        }
    }
}

/// What was made, on its own over the app.
struct WitlyCreationsScreen: View {
    private enum Page: Hashable {
        case creation(WitlyCreation.ID)
    }
    
    let assistant: WitlyAssistant
    /// The chat it was opened in.
    let roomID: String?
    /// The name of that chat, for Send in today's list. The new one looks it up.
    let recipientName: String?
    /// Also when that is about a chat, its messages aren't on the screen.
    let isFromAskWitly: Bool
    let onClose: () -> Void
    
    private let openedID: WitlyCreation.ID?
    @State private var path: [Page]
    @State private var draft: WitlyCreationDraft?
    
    init(assistant: WitlyAssistant, roomID: String? = nil, recipientName: String? = nil, isFromAskWitly: Bool = false,
         openedID: WitlyCreation.ID? = nil, onClose: @escaping () -> Void) {
        self.assistant = assistant
        self.roomID = roomID
        self.recipientName = recipientName
        self.isFromAskWitly = isFromAskWitly
        self.onClose = onClose
        self.openedID = openedID
        _path = State(initialValue: openedID.map { [.creation($0)] } ?? [])
    }
    
    var body: some View {
        if WitlyRedesign.showsCreations {
            WitlyYourCreationsScreen(assistant: assistant, roomID: roomID, isFromAskWitly: isFromAskWitly, openedID: openedID, onClose: onClose)
        } else {
            today
        }
    }
    
    private var today: some View {
        // swiftlint:disable:next prefer_element_navigation_stack
        NavigationStack(path: $path) {
            WitlyCreationsGrid(store: assistant.creations, roomID: roomID, onClose: onClose, onOpen: { path.append(.creation($0)) },
                               onMakeOne: { draft = .init(scope: roomID.map { .room(id: $0) } ?? .inbox) })
                .navigationDestination(for: Page.self) { page in
                    switch page {
                    case .creation(let id):
                        WitlyCreationDetailView(id: id, assistant: assistant, roomID: roomID, recipientName: recipientName,
                                                onClose: { path = [] }, onOpenTool: { draft = $0 })
                    }
                }
        }
        .sheet(item: $draft) { draft in
            WitlyCreateScreen(assistant: assistant, onMade: { creation in
                path = [.creation(creation.id)]
            }, draft: draft)
        }
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Previews

struct WitlyCreationsScreen_Previews: PreviewProvider, TestablePreview {
    static let assistant = WitlyAssistant.preview()
    
    static var previews: some View {
        WitlyCreationsGrid(store: .init(service: WitlyPreviewCreationService(creations: [])), onClose: { }, onOpen: { _ in }, onMakeOne: { })
            .previewDisplayName("Empty")
        WitlyCreationStatusView(id: "making", kind: .video, assistant: assistant, onOpenTool: { _ in })
            .padding(16)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Making")
        WitlyCreationStatusView(id: "refused", kind: .image, assistant: assistant, onOpenTool: { _ in })
            .padding(16)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Refused")
        WitlyCreationStatusView(id: "refused by the model", kind: .video, assistant: assistant, onOpenTool: { _ in })
            .padding(16)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Refused by the model")
        WitlyCreationStatusView(id: "done", kind: .image, assistant: assistant, onOpenTool: { _ in })
            .padding(16)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Done")
    }
}
