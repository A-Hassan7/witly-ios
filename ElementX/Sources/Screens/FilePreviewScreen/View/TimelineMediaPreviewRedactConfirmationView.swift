//
// Copyright 2025 Element Creations Ltd.
// Copyright 2024, 2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI
import UniformTypeIdentifiers

struct TimelineMediaPreviewRedactConfirmationView: View {
    @Environment(\.dismiss) private var dismiss
    
    let item: TimelineMediaPreviewItem.Media
    @ObservedObject var context: TimelineMediaPreviewViewModel.Context
    var preferredColorScheme: ColorScheme? = .dark
    
    @State private var reason = ""
    @FocusState private var witlyIsTyping: Bool // WITLY SEAM (sheet height)
    @State private var sheetHeight: CGFloat = .zero
    private let topPadding: CGFloat = 19
    
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                preview
                TextField(L10n.screenRoomConfirmRemovalReasonPlaceholder, text: $reason)
                    .textFieldStyle(.compound(labelText: L10n.screenRoomConfirmRemovalReasonLabel))
                    .focused($witlyIsTyping) // WITLY SEAM (sheet height)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                buttons
            }
            .witlySteadyButtons() // WITLY SEAM (slow scroll): or a slow pull at the sheet presses a button.
            .readHeight($sheetHeight)
        }
        .witlyFadesWhereCut(height: 40, isOff: witlyIsTyping) // WITLY SEAM (sheet height): or the text fades right above the keyboard.
        .padding(.top, topPadding) // For the drag indicator
        .witlySheetHeight(sheetHeight + topPadding) // WITLY SEAM (sheet height)
        .presentationDragIndicator(.visible)
        .presentationBackground(.compound.bgCanvasDefault)
        .presentationColorScheme(preferredColorScheme)
    }
    
    private var header: some View {
        VStack(spacing: 16) {
            BigIcon(icon: \.delete, style: .alertSolid)
            
            VStack(spacing: 8) {
                Text(L10n.screenMediaBrowserDeleteConfirmationTitle)
                    .font(.compound.headingMDBold)
                    .foregroundStyle(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                
                Text(L10n.screenMediaBrowserDeleteConfirmationSubtitle)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.top, 24)
        .padding(.bottom, 32)
        .padding(.horizontal, 24)
    }
    
    private var preview: some View {
        HStack(spacing: 12) {
            if let mediaSource = item.thumbnailMediaSource {
                Color.clear
                    .scaledFrame(size: 40)
                    .background {
                        LoadableImage(mediaSource: mediaSource,
                                      mediaType: .generic,
                                      blurhash: item.blurhash,
                                      mediaProvider: context.mediaProvider) {
                            Color.compound.bgSubtleSecondary
                        }
                        .scaledToFill()
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(item.filename ?? "")
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textPrimary)
                
                if let contentType = item.contentType {
                    Group {
                        if let fileSize = item.fileSize {
                            Text(contentType) + Text(" – ") + Text(UInt(fileSize).formatted(.byteCount(style: .file)))
                        } else {
                            Text(contentType)
                        }
                    }
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }
    
    private var buttons: some View {
        VStack(spacing: 16) {
            WitlySteadyButton(L10n.actionRemove, role: .destructive) { // WITLY SEAM (slow scroll)
                context.send(viewAction: .redactConfirmation(item: item, reason: reason))
            }
            .buttonStyle(.compound(.primary))
            
            WitlySteadyButton(L10n.actionCancel) { // WITLY SEAM (slow scroll)
                dismiss()
            }
            .buttonStyle(.compound(.tertiary))
        }
        .padding(.bottom, 16)
        .padding(.horizontal, 16)
    }
}

// MARK: - Previews

struct TimelineMediaPreviewRedactConfirmationView_Previews: PreviewProvider, TestablePreview {
    static let viewModel = makeViewModel(contentType: .jpeg)
    
    static var previews: some View {
        if case let .media(mediaItem) = viewModel.state.currentItem {
            TimelineMediaPreviewRedactConfirmationView(item: mediaItem, context: viewModel.context)
        }
    }
    
    static func makeViewModel(contentType: UTType? = nil) -> TimelineMediaPreviewViewModel {
        let item = ImageRoomTimelineItem(id: .randomEvent,
                                         timestamp: .mock,
                                         isOutgoing: false,
                                         isEditable: true,
                                         canBeRepliedTo: true,
                                         sender: .init(id: "@alice:matrix.org",
                                                       displayName: "Alice",
                                                       avatarURL: .mockMXCUserAvatar),
                                         content: .init(filename: "Amazing Image.jpeg",
                                                        source: .mockImage,
                                                        imageInfo: .mockImage(),
                                                        contentType: contentType))
        
        let timelineController = TimelineControllerMock(.init(timelineKind: .media(.mediaFilesScreen), timelineItems: [item]))
        return TimelineMediaPreviewViewModel(initialItem: item,
                                             timelineViewModel: TimelineViewModel.mock(timelineKind: timelineController.timelineKind,
                                                                                       timelineController: timelineController),
                                             mediaProvider: MediaProviderMock(.init()),
                                             photoLibraryManager: PhotoLibraryManagerMock(.init()),
                                             userIndicatorController: UserIndicatorControllerMock(),
                                             appMediator: AppMediatorMock())
    }
}
