//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// All, Unread, Groups, the apps, and a star for Favourites. Several can be on at once.
struct WitlyInboxFilterBar: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    @Binding var selection: WitlyInboxSelection
    let apps: [WitlyInboxApp]
    /// The apps by their newest chat.
    let newestPlatforms: [WitlyPlatformIdentity]
    let onShowApps: () -> Void
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    chip(UntranslatedL10n.screenWitlyInboxFilterAll, isOn: selection.isAll) { selection = .init() }
                        .id(WitlyInboxChip.all)
                    chip(L10n.screenRoomlistFilterUnreads, isOn: selection.filters.contains(.unreads)) { selection.toggle(.unreads) }
                        .id(WitlyInboxChip.filter(.unreads))
                    chip(RoomListFilter.rooms.localizedName, isOn: selection.filters.contains(.rooms)) { selection.toggle(.rooms) }
                        .id(WitlyInboxChip.filter(.rooms))
                    appsButton
                        .id(WitlyInboxChip.apps)
                    favourites
                        .id(WitlyInboxChip.filter(.favourites))
                }
            }
            .contentMargins(.horizontal, WitlyTokens.Space.screenEdge, for: .scrollContent)
            .scrollIndicators(.hidden)
            // Larger, hardly one of them would fit.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .onAppear {
                // The row isn't laid out yet.
                DispatchQueue.main.async { proxy.scrollTo(WitlyInboxChip.toShow(selection)) }
            }
            .onChange(of: selection) { old, new in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { proxy.scrollTo(WitlyInboxChip.toShow(new, after: old)) }
            }
        }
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
        let isOn = selection.app != nil
        return Button(action: onShowApps) {
            HStack(spacing: 4) {
                HStack(spacing: -6) {
                    ForEach(WitlyInboxApp.onButton(apps, chosen: selection.app, newest: newestPlatforms)) { app in
                        WitlyAppLogo(platform: app.platform, size: 24)
                            .background { Circle().fill(isOn ? accent.tint : WitlyTokens.soft).padding(-2) }
                    }
                }
                CompoundIcon(\.plus, size: .custom(15), relativeTo: WitlyTokens.Fonts.heading)
            }
            .padding(.horizontal, 10)
            .witlyInboxChip(isOn: isOn, accent: accent)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyInboxAppsAccessibilityLabel)
        .accessibilityValue(selection.app?.displayName ?? "")
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    @Binding var app: WitlyPlatformIdentity?
    let apps: [WitlyInboxApp]
    let onAddApp: () -> Void
    
    @State private var titleHeight: CGFloat = 54
    @State private var choicesHeight: CGFloat = 290
    @State private var cancelHeight: CGFloat = 56
    @State private var hasMoreBelow = false
    
    var body: some View {
        VStack(spacing: 0) {
            title
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
            ScrollView {
                choices
                    .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { choicesHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height + geometry.contentInsets.bottom - 1
            } action: { _, isMoreBelow in
                withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreBelow = isMoreBelow }
            }
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(maxHeight: hasMoreBelow ? fadeHeight : 0)
                }
            }
            cancel
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cancelHeight = $0 }
        }
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        // With many apps the sheet goes up to the top of the screen, and only the apps scroll.
        .presentationDetents([.height(titleHeight + choicesHeight + cancelHeight)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.paper)
    }
    
    /// One and a half rows, so that wherever the list is cut the fade lies over a row and not only over the gap between two.
    private var fadeHeight: CGFloat {
        choicesHeight / CGFloat(apps.count + 2) * 1.5
    }
    
    private var title: some View {
        Text(UntranslatedL10n.screenWitlyInboxAppsTitle)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.muted)
            .multilineTextAlignment(.center)
            .padding(.top, 28)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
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
    
    private var cancel: some View {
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
