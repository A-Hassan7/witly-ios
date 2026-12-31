//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The pages an answer rests on, below the messages.
struct WitlyAskWebSourcesView: View {
    let searches: [String]
    let sources: [WitlyAskWebSource]
    
    @Environment(\.openURL) private var openURL
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !searches.isEmpty {
                Text(UntranslatedL10n.screenWitlyAskSearchedFor(searches.joined(separator: ", ")))
                    .font(.compound.bodyXS)
                    .foregroundStyle(.compound.textSecondary)
            }
            ForEach(sources) { source in
                WitlySteadyButton { openURL(source.url) } label: { row(source) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityRemoveTraits(.isButton)
                    .accessibilityAddTraits(.isLink)
            }
        }
    }
    
    private func row(_ source: WitlyAskWebSource) -> some View {
        HStack(spacing: 10) {
            CompoundIcon(\.popOut, size: .small, relativeTo: .compound.bodyMD)
                .foregroundStyle(.compound.iconSecondary)
            VStack(alignment: .leading, spacing: 0) {
                if !source.title.isEmpty {
                    Text(source.title)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textPrimary)
                        .lineLimit(2)
                }
                Text(source.site)
                    .font(source.title.isEmpty ? .compound.bodyMD : .compound.bodyXS)
                    .foregroundStyle(source.title.isEmpty ? .compound.textPrimary : .compound.textSecondary)
                    .lineLimit(1)
            }
            .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A row of small pictures. A tap opens the page the picture is on.
struct WitlyAskImagesView: View {
    let images: [WitlyAskImage]
    let loader: WitlyAskThumbnailLoaderProtocol
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(images) { image in
                    WitlyAskThumbnailView(image: image, loader: loader)
                }
            }
        }
    }
}

private struct WitlyAskThumbnailView: View {
    let image: WitlyAskImage
    let loader: WitlyAskThumbnailLoaderProtocol
    
    @State private var thumbnail: UIImage?
    @Environment(\.openURL) private var openURL
    
    var body: some View {
        WitlySteadyButton { openURL(image.url) } label: {
            Color.compound.bgCanvasDefault
                .frame(width: 84, height: 84)
                .overlay {
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                    } else {
                        CompoundIcon(\.image)
                            .foregroundStyle(.compound.iconTertiary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([image.title, image.site].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityRemoveTraits(.isButton)
        .accessibilityAddTraits(.isLink)
        .task(id: image.thumbnailURL) {
            thumbnail = await loader.thumbnail(at: image.thumbnailURL)
        }
    }
}

/// Under an answer that would be better near the user: whether to use their general area.
struct WitlyAskAreaPrompt: View {
    /// The iPhone doesn't allow it, so only its settings can.
    let isRefused: Bool
    let onUse: () -> Void
    let onDecline: () -> Void
    let onOpenSettings: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isRefused ? UntranslatedL10n.screenWitlyAskAreaRefused : UntranslatedL10n.screenWitlyAskAreaQuestion)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            // Side by side, unless the text is too large for that.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { buttons }
                VStack(alignment: .leading, spacing: 12) { buttons }
            }
        }
        .padding(.horizontal, 4)
    }
    
    @ViewBuilder
    private var buttons: some View {
        if isRefused {
            WitlyPillButton(title: L10n.commonSettings, action: onOpenSettings)
        } else {
            WitlyPillButton(title: UntranslatedL10n.screenWitlyAskAreaUse, action: onUse)
        }
        WitlySteadyButton(action: onDecline) {
            Text(UntranslatedL10n.screenWitlyAskAreaNotNow)
                .font(.compound.bodySMSemibold)
                .foregroundStyle(.compound.textSecondary)
                .padding(.vertical, 9)
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.plain)
    }
}
