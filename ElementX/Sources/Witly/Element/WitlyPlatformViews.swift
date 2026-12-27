//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The approved platform mark shown on a room avatar. Draws nothing for `unknown`.
struct WitlyPlatformBadge: View {
    let platform: WitlyPlatformIdentity
    
    @ScaledMetric private var scaledSize = 18.0
    
    private var size: CGFloat {
        min(scaledSize, 28)
    }
    
    var body: some View {
        if let assetName = platform.assetName {
            Image(assetName)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .padding(2)
                .background(Color.compound.bgCanvasDefault, in: .circle)
                // The row announces the platform name as its value instead.
                .accessibilityHidden(true)
        }
    }
}

/// Chip in the inbox filter row that opens the platform multi-select sheet.
struct WitlyPlatformFilterChip: View {
    @Binding var selection: Set<WitlyPlatformIdentity>
    let status: WitlyPlatformIndexSnapshot.Status
    
    @State private var isSheetPresented = false
    
    private var selectedPlatforms: [WitlyPlatformIdentity] {
        WitlyPlatformIdentity.selectable.filter(selection.contains)
    }
    
    private var isActive: Bool {
        !selection.isEmpty
    }
    
    private var pillFill: Color {
        isActive ? .compound.bgActionPrimaryRest : .compound.bgCanvasDefault
    }
    
    var body: some View {
        Button {
            isSheetPresented = true
        } label: {
            HStack(spacing: 6) {
                // Overlapped so several selected platforms stay compact; the first sits on top.
                HStack(spacing: -6) {
                    ForEach(Array(selectedPlatforms.enumerated()), id: \.element) {
                        index, platform in
                        if let assetName = platform.assetName {
                            Image(assetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 16, height: 16)
                                .padding(1.5)
                                .background(pillFill, in: .circle)
                                .zIndex(Double(selectedPlatforms.count - index))
                                .accessibilityHidden(true)
                        }
                    }
                }
                Text(UntranslatedL10n.screenRoomlistFilterPlatforms)
                // Says that the pill opens a list, unlike its neighbours.
                CompoundIcon(\.chevronDown, size: .xSmall, relativeTo: .compound.bodyMD)
                    .accessibilityHidden(true)
            }
            .font(.compound.bodyMD)
            .foregroundColor(isActive ? .compound.textOnSolidPrimary : .compound.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 20).fill(pillFill))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .inset(by: 0.5)
                    .stroke(isActive
                        ? Color.compound.bgActionPrimaryRest
                        : Color.compound.borderInteractiveSecondary)
            }
            .contentShape(Rectangle().inset(by: -6))
        }
        .accessibilityValue(selectedPlatforms.compactMap(\.displayName).formatted(.list(type: .and)))
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .sheet(isPresented: $isSheetPresented) {
            WitlyPlatformFilterSheet(selection: $selection, status: status)
                .presentationDetents([.medium])
        }
    }
}

struct WitlyPlatformFilterSheet: View {
    @Binding var selection: Set<WitlyPlatformIdentity>
    let status: WitlyPlatformIndexSnapshot.Status
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ElementNavigationStack {
            VStack(spacing: 0) {
                ForEach(WitlyPlatformIdentity.selectable, id: \.self) { platform in
                    row(for: platform)
                }
                
                WitlyPlatformIndexStatusView(status: status)
                    .padding(16)
                
                Spacer()
            }
            .navigationTitle(UntranslatedL10n.screenRoomlistFilterPlatforms)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.actionDone) { dismiss() }
                }
            }
        }
    }
    
    private func row(for platform: WitlyPlatformIdentity) -> some View {
        let isSelected = selection.contains(platform)
        
        return Button {
            if isSelected {
                selection.remove(platform)
            } else {
                selection.insert(platform)
            }
        } label: {
            HStack(spacing: 16) {
                if let assetName = platform.assetName {
                    Image(assetName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 32, height: 32)
                        .accessibilityHidden(true)
                }
                
                Text(platform.displayName ?? "")
                    .font(.compound.bodyLG)
                    .foregroundColor(.compound.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                if isSelected {
                    CompoundIcon(\.check)
                        .foregroundColor(.compound.iconPrimary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A modest, truthful note about how complete the platform results are. Nothing is shown once indexing is done.
struct WitlyPlatformIndexStatusView: View {
    let status: WitlyPlatformIndexSnapshot.Status
    
    var body: some View {
        switch status {
        case .ready:
            EmptyView()
        case .indexing:
            Text(UntranslatedL10n.screenRoomlistPlatformsIndexing)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textSecondary)
        case .partial:
            Text(UntranslatedL10n.screenRoomlistPlatformsPartial)
                .font(.compound.bodySM)
                .foregroundColor(.compound.textSecondary)
        }
    }
}

// MARK: - Previews

struct WitlyPlatformViews_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        HStack {
            WitlyPlatformBadge(platform: .whatsapp)
            WitlyPlatformBadge(platform: .instagram)
            WitlyPlatformBadge(platform: .slack)
            WitlyPlatformBadge(platform: .unknown)
        }
        
        HStack {
            WitlyPlatformFilterChip(selection: .constant([]), status: .ready)
            WitlyPlatformFilterChip(selection: .constant([.whatsapp]), status: .ready)
            WitlyPlatformFilterChip(selection: .constant([.whatsapp, .instagram]), status: .ready)
        }
        .padding(16)
        
        WitlyPlatformFilterSheet(selection: .constant([.whatsapp]), status: .indexing)
        WitlyPlatformFilterSheet(selection: .constant([.whatsapp, .instagram, .slack]), status: .partial(unresolvedRooms: 2))
    }
}
