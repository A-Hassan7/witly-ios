//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// All, Unread, Groups, the apps, and a star for Favourites. Several can be on at once.
struct WitlyInboxFilterBar: View {
    @Environment(\.witlyAccent) private var accent
    
    @Binding var selection: WitlyInboxSelection
    let apps: [WitlyInboxApp]
    let onShowApps: () -> Void
    
    /// More logos would push the star off the screen. The menu has them all.
    private var shownApps: ArraySlice<WitlyInboxApp> {
        apps.prefix(3)
    }
    
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                chip(UntranslatedL10n.screenWitlyInboxFilterAll, isOn: selection.isAll) { selection = .init() }
                chip(L10n.screenRoomlistFilterUnreads, isOn: selection.filters.contains(.unreads)) { selection.toggle(.unreads) }
                chip(RoomListFilter.rooms.localizedName, isOn: selection.filters.contains(.rooms)) { selection.toggle(.rooms) }
                appsButton
                favourites
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
        }
        .scrollIndicators(.hidden)
    }
    
    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.heading)
                .lineLimit(1)
                .padding(.horizontal, 11)
                .witlyInboxChip(isOn: isOn, accent: accent)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
    
    private var appsButton: some View {
        Button(action: onShowApps) {
            HStack(spacing: 4) {
                HStack(spacing: -6) {
                    ForEach(shownApps) { app in
                        WitlyAppLogo(platform: app.platform, size: 24)
                            .background { Circle().fill(WitlyTokens.soft).padding(-2) }
                    }
                }
                CompoundIcon(\.plus, size: .custom(15), relativeTo: WitlyTokens.Fonts.heading)
            }
            .padding(.horizontal, 10)
            .witlyInboxChip(isOn: false, accent: accent)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyInboxAppsAccessibilityLabel)
        .accessibilityValue(selection.app?.displayName ?? "")
        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.apps)
    }
    
    private var favourites: some View {
        let isOn = selection.filters.contains(.favourites)
        return Button { selection.toggle(.favourites) } label: {
            CompoundIcon(\.favourite, size: .small, relativeTo: WitlyTokens.Fonts.heading)
                .padding(.horizontal, 8)
                .witlyInboxChip(isOn: isOn, accent: accent)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.screenRoomlistFilterFavourites)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private extension View {
    func witlyInboxChip(isOn: Bool, accent: WitlyAccent) -> some View {
        foregroundStyle(isOn ? accent.text : WitlyTokens.muted)
            .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
            .background(isOn ? accent.tint : WitlyTokens.soft, in: .capsule)
            .contentShape(.capsule)
    }
}

/// "Show chats from": all apps or one of them, and the way to one more.
struct WitlyInboxAppsSheet: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dismiss) private var dismiss
    
    @Binding var app: WitlyPlatformIdentity?
    let apps: [WitlyInboxApp]
    let onAddApp: () -> Void
    
    @State private var height: CGFloat = 400
    
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text(UntranslatedL10n.screenWitlyInboxAppsTitle)
                    .font(WitlyTokens.Fonts.heading)
                    .foregroundStyle(WitlyTokens.muted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 28)
                    .padding(.bottom, 8)
                    .accessibilityAddTraits(.isHeader)
                
                choices
                    .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
                
                Button { dismiss() } label: {
                    Text(L10n.actionCancel)
                        .font(WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(accent.text)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.vertical, 4)
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // With many apps it goes up to the top of the screen, and scrolls.
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.paper)
    }
    
    private var choices: some View {
        VStack(spacing: 0) {
            row(UntranslatedL10n.screenWitlyInboxAppsAll, isOn: app == nil) { choose(nil) }
            
            ForEach(apps) { item in
                divider
                row(item.name, isOn: app == item.platform, action: { choose(item.platform) }, icon: {
                    WitlyAppLogo(platform: item.platform, size: 34)
                })
            }
            
            divider
            row(UntranslatedL10n.screenWitlyInboxAppsAdd, action: onAddApp, icon: {
                CompoundIcon(\.plus)
                    .foregroundStyle(accent.text)
                    .frame(width: 34)
            })
            .accessibilityIdentifier(WitlyInboxA11yIdentifiers.addApp)
        }
    }
    
    private var divider: some View {
        WitlyTokens.edge
            .frame(height: 1)
            .padding(.leading, 50)
            .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
    }
    
    private func row(_ title: String,
                     isOn: Bool = false,
                     action: @escaping () -> Void,
                     @ViewBuilder icon: () -> some View = { EmptyView() }) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                icon()
                Text(title)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(isOn ? accent.text : WitlyTokens.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isOn {
                    CompoundIcon(\.check)
                        .foregroundStyle(accent.text)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, WitlyTokens.Space.insideRowVertical)
            .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
            .frame(minHeight: WitlyTokens.rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
    
    private func choose(_ platform: WitlyPlatformIdentity?) {
        app = platform
        dismiss()
    }
}
