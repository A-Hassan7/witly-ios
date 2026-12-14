//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

struct WitlyPlatformsScreen: View {
    @Bindable var context: WitlyPlatformsViewModelType.Context
    
    var body: some View {
        Form {
            Section {
                ForEach(context.viewState.rows) { row in
                    WitlyPlatformRowView(row: row, context: context)
                }
            } footer: {
                Text("Your platforms stay separate: changing one never affects another.")
                    .compoundListSectionFooter()
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyPlatformsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { context.send(viewAction: .refresh) }
        .confirmationDialog(removalTitle,
                            isPresented: isConfirmingRemoval,
                            titleVisibility: .visible,
                            presenting: context.platformPendingRemoval) { platform in
            Button("Remove \(platform.name)", role: .destructive) {
                context.send(viewAction: .confirmRemoval(platform))
            }
            Button(L10n.actionCancel, role: .cancel) {
                context.send(viewAction: .cancelRemoval)
            }
        } message: { platform in
            Text("This permanently removes \(platform.name) from Witly. Your other platforms and your account aren't affected.")
        }
    }
    
    private var removalTitle: String {
        "Remove \(context.platformPendingRemoval?.name ?? "platform")?"
    }
    
    private var isConfirmingRemoval: Binding<Bool> {
        Binding(get: { context.platformPendingRemoval != nil },
                set: { isPresented in
                    if !isPresented, context.platformPendingRemoval != nil {
                        context.platformPendingRemoval = nil
                    }
                })
    }
}

private struct WitlyPlatformRowView: View {
    let row: WitlyPlatformRow
    let context: WitlyPlatformsViewModelType.Context
    
    var body: some View {
        ListRow(kind: .custom {
            HStack(spacing: 12) {
                Image(row.platform.markAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.platform.name)
                        .font(.compound.bodyLGSemibold)
                        .foregroundColor(.compound.textPrimary)
                    Text(subtitle)
                        .font(.compound.bodySM)
                        .foregroundColor(subtitleColor)
                        .accessibilityIdentifier("witlyPlatformStatus.\(row.platform.name)")
                }
                
                Spacer(minLength: 8)
                
                trailing
            }
            .padding(.horizontal, ListRowPadding.horizontal)
            .padding(.vertical, 8)
            .accessibilityElement(children: .contain)
        })
    }
    
    @ViewBuilder
    private var trailing: some View {
        if row.removal == .removing || row.status == .checking {
            ProgressView()
        } else {
            switch row.status {
            case .notConfigured, .readyToLink:
                actionButton("Connect", action: .connect(row.platform))
            case .loggedOut:
                actionButton("Reconnect", action: .connect(row.platform))
            case .connected:
                Button("Remove platform", role: .destructive) {
                    context.send(viewAction: .requestRemoval(row.platform))
                }
                .buttonStyle(.compound(.tertiary, size: .small))
                .accessibilityIdentifier("witlyPlatformRemove.\(row.platform.name)")
            case .unknown:
                actionButton("Check again", action: .refresh)
            case .checking:
                EmptyView()
            }
        }
    }
    
    private func actionButton(_ title: String, action: WitlyPlatformsViewAction) -> some View {
        Button(title) { context.send(viewAction: action) }
            .buttonStyle(.compound(.secondary, size: .small))
            .accessibilityIdentifier("witlyPlatformAction.\(row.platform.name)")
    }
    
    private var subtitle: String {
        switch row.removal {
        case .removing: return "Removing…"
        case .queued: return "Removal in progress. Check again soon."
        case .failed: return "Couldn't remove \(row.platform.name). Try again."
        case .removed: return "Removed"
        case .idle:
            switch row.status {
            case .checking: return "Checking…"
            case .notConfigured, .readyToLink: return "Not connected"
            case .connected: return "Connected"
            case .loggedOut: return "Signed out"
            case .unknown: return "Couldn't check just now"
            }
        }
    }
    
    private var subtitleColor: Color {
        row.removal == .failed ? .compound.textCriticalPrimary : .compound.textSecondary
    }
}

// MARK: - Previews

private nonisolated struct PreviewService: WitlyPlatformsService {
    func bridges() async throws -> [BridgeStatusResponse] {
        []
    }
    
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome {
        .completed
    }
}

struct WitlyPlatformsScreen_Previews: PreviewProvider, TestablePreview {
    static let mixedViewModel = WitlyPlatformsViewModel(service: PreviewService(),
                                                        initialState: .init(rows: [.init(platform: .whatsapp, status: .connected),
                                                                                   .init(platform: .instagram, status: .loggedOut)]))
    static let unavailableViewModel = WitlyPlatformsViewModel(service: PreviewService(),
                                                              initialState: .init(rows: [.init(platform: .whatsapp, status: .unknown),
                                                                                         .init(platform: .instagram, status: .notConfigured)]))
    static let queuedViewModel = WitlyPlatformsViewModel(service: PreviewService(),
                                                         initialState: .init(rows: [.init(platform: .whatsapp, status: .connected, removal: .queued),
                                                                                    .init(platform: .instagram, status: .connected)]))
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyPlatformsScreen(context: mixedViewModel.context)
        }
        .previewDisplayName("Connected and signed out")
        
        ElementNavigationStack {
            WitlyPlatformsScreen(context: unavailableViewModel.context)
        }
        .previewDisplayName("Unavailable and not connected")
        
        ElementNavigationStack {
            WitlyPlatformsScreen(context: queuedViewModel.context)
        }
        .previewDisplayName("Removal queued")
    }
}
