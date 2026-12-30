//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Who has read a message, with the time.
struct WitlySeenBySheet: View {
    let receipts: [ReadReceipt]
    
    @EnvironmentObject private var context: TimelineViewModel.Context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var picture: WitlyMessagePicture {
        .init(dynamicTypeSize: dynamicTypeSize)
    }
    
    private var foot: String? {
        context.viewState.witlyMessageChat?.platform().displayName.map { UntranslatedL10n.screenWitlyMessageSeenFoot($0) }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.commonSeenBy)
                .font(WitlyTokens.Fonts.dialogTitle)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.top, 28)
                .padding(.bottom, 12)
            ScrollView {
                WitlyRowGroup(heading: UntranslatedL10n.screenWitlyMessageSeenRead, footer: foot, lines: .from(picture.nameInset)) {
                    ForEach(receipts) { receipt in
                        row(receipt)
                    }
                }
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.bottom, WitlyTokens.Space.screenEdge)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.paper)
    }
    
    private func row(_ receipt: ReadReceipt) -> some View {
        let member = context.viewState.members[receipt.userID]
        let name = Self.name(of: receipt.userID, in: context.viewState.members)
        // With large text the time goes below the name.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) : AnyLayout(HStackLayout(spacing: 8))
        return HStack(alignment: picture.alignment, spacing: picture.spacing) {
            LoadableAvatarImage(url: member?.avatarURL, name: name, contentID: receipt.userID,
                                avatarSize: .custom(picture.size), mediaProvider: context.mediaProvider)
                // The size is the one above, which leaves the room to the names.
                .dynamicTypeSize(.large)
                .accessibilityHidden(true)
            layout {
                WitlyRowText(title: name)
                    .foregroundStyle(WitlyTokens.ink)
                if let time = receipt.formattedTimestamp {
                    Text(time)
                        .font(WitlyTokens.Fonts.preview)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
        }
        .modifier(WitlyRowFrame())
        .accessibilityElement(children: .combine)
    }
    
    /// The name, else the phone number, else "Unknown person": never an ID.
    static func name(of userID: String, in members: [String: RoomMemberState]) -> String {
        WitlyBlockedPeopleScreen.name(of: .init(userID: userID, displayName: members[userID]?.displayName)) ?? UntranslatedL10n.screenWitlySettingsBlockedUnknown
    }
}

/// The round picture of a person or a chat in a row. At the accessibility text sizes it is as large as in Chats, and level with the name.
struct WitlyMessagePicture {
    let size: CGFloat
    let logoSize: CGFloat
    let spacing: CGFloat
    let alignment: VerticalAlignment
    
    /// Where the name starts in a row, and so the line above it.
    var nameInset: CGFloat {
        WitlyTokens.Space.insideRowHorizontal + size + spacing
    }
    
    init(dynamicTypeSize: DynamicTypeSize) {
        if dynamicTypeSize.isAccessibilitySize {
            (size, logoSize, spacing, alignment) = (54, 20, 14, .top)
        } else {
            (size, logoSize, spacing, alignment) = (WitlyFlirtingScreen.pictureSize, 14, WitlyFlirtingScreen.pictureSpacing, .center)
        }
    }
}
