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
                Text(UntranslatedL10n.screenWitlyPlatformsIntro)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .padding(.horizontal, ListRowPadding.horizontal)
            }
            
            ForEach(context.viewState.rows) { row in
                Section {
                    WitlyPlatformRowView(row: row, context: context)
                } header: {
                    if row.id == context.viewState.rows.first?.id {
                        Text(UntranslatedL10n.screenWitlyPlatformsSectionTitle)
                            .compoundListSectionHeader()
                    }
                } footer: {
                    if row.id == context.viewState.rows.last?.id {
                        Text(UntranslatedL10n.screenWitlyPlatformsFooter)
                            .compoundListSectionFooter()
                    }
                }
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
            Text("Removing \(platform.name) stops it syncing across your Witly devices, and previously synced history may be removed from Witly. Your \(platform.name) account itself and your other platforms aren't affected.")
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
            VStack(alignment: .leading, spacing: 12) {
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
                }
                
                Text(syncDescription)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ListRowPadding.horizontal)
            .padding(.vertical, 12)
            .accessibilityElement(children: .contain)
        })
    }
    
    @ViewBuilder
    private var trailing: some View {
        if row.removal == .removing || row.status == .checking || row.status == .removing {
            ProgressView()
        } else if row.removal == .queued {
            actionButton("Check again", action: .refresh)
        } else {
            switch row.status {
            case .notConfigured, .readyToLink:
                if isConnectable {
                    actionButton("Connect", action: .connect(row.platform))
                }
            case .disconnected:
                if isConnectable {
                    actionButton("Reconnect", action: .connect(row.platform))
                }
            case .connected, .connectedImportingHistory:
                Button("Remove platform", role: .destructive) {
                    context.send(viewAction: .requestRemoval(row.platform))
                }
                .buttonStyle(.compound(.tertiary, size: .medium))
                .accessibilityIdentifier("witlyPlatformRemove.\(row.platform.name)")
            case .unknown, .settingUp, .needsAttention, .interrupted:
                actionButton("Check again", action: .refresh)
            case .checking, .removing:
                EmptyView()
            }
        }
    }
    
    private var isConnectable: Bool {
        context.viewState.connectablePlatforms.contains(row.platform)
    }
    
    private func actionButton(_ title: String, action: WitlyPlatformsViewAction) -> some View {
        Button(title) { context.send(viewAction: action) }
            .buttonStyle(.compound(.secondary, size: .medium))
            .accessibilityIdentifier("witlyPlatformAction.\(row.platform.name)")
    }
    
    private var syncDescription: String {
        switch row.removal {
        case .removing: return UntranslatedL10n.screenWitlyPlatformsDescriptionRemoving
        case .queued: return UntranslatedL10n.screenWitlyPlatformsDescriptionRemovalQueued
        case .failed: return UntranslatedL10n.screenWitlyPlatformsDescriptionRemovalFailed
        case .removed, .idle:
            if !isConnectable, row.status.allowsConnect {
                return UntranslatedL10n.screenWitlyPlatformsDescriptionConnectUnavailable(row.platform.name)
            }
            switch row.status {
            case .checking: return UntranslatedL10n.screenWitlyPlatformsDescriptionChecking
            case .notConfigured, .readyToLink: return UntranslatedL10n.screenWitlyPlatformsDescriptionConnect(row.platform.name)
            case .settingUp: return UntranslatedL10n.screenWitlyPlatformsDescriptionSettingUp
            case .needsAttention: return UntranslatedL10n.screenWitlyPlatformsDescriptionNeedsAttention
            case .connected: return UntranslatedL10n.screenWitlyPlatformsDescriptionConnected
            case .connectedImportingHistory: return UntranslatedL10n.screenWitlyPlatformsDescriptionConnectedImporting
            case .disconnected: return UntranslatedL10n.screenWitlyPlatformsDescriptionReconnect(row.platform.name)
            case .interrupted: return UntranslatedL10n.screenWitlyPlatformsDescriptionInterrupted
            case .removing: return UntranslatedL10n.screenWitlyPlatformsDescriptionRemoving
            case .unknown: return UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown
            }
        }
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
            case .settingUp: return "Setting up…"
            case .needsAttention: return "Setup didn't finish. Try again later."
            case .connected: return "Connected"
            case .connectedImportingHistory: return UntranslatedL10n.screenWitlyPlatformsSubtitleConnectedImporting
            case .disconnected: return "Disconnected"
            case .interrupted: return "Connection interrupted. Reconnecting…"
            case .removing: return "Removing…"
            case .unknown: return "Status unavailable right now"
            }
        }
    }
    
    private var subtitleColor: Color {
        row.removal == .failed ? .compound.textCriticalPrimary : .compound.textSecondary
    }
}

// MARK: - Previews

private nonisolated struct PreviewService: WitlyPlatformsService {
    func bridgeList() async throws -> WitlyBridgeList {
        WitlyBridgeList(entries: [])
    }
    
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome {
        .completed
    }
}

struct WitlyPlatformsScreen_Previews: PreviewProvider, TestablePreview {
    static let mixedViewModel = WitlyPlatformsViewModel(service: PreviewService(),
                                                        initialState: .init(rows: [.init(platform: .whatsapp, status: .connected),
                                                                                   .init(platform: .instagram, status: .disconnected)]))
    static let unavailableViewModel = WitlyPlatformsViewModel(service: PreviewService(),
                                                              initialState: .init(rows: [.init(platform: .whatsapp, status: .unknown),
                                                                                         .init(platform: .instagram, status: .notConfigured)]))
    static let queuedViewModel = WitlyPlatformsViewModel(service: PreviewService(),
                                                         initialState: .init(rows: [.init(platform: .whatsapp, status: .connected, removal: .queued),
                                                                                    .init(platform: .instagram, status: .connected)]))
    static let slackImportingViewModel = WitlyPlatformsViewModel(service: PreviewService(),
                                                                 isSlackLoginEnabled: true,
                                                                 initialState: .init(rows: [.init(platform: .whatsapp, status: .connected),
                                                                                            .init(platform: .instagram, status: .notConfigured),
                                                                                            .init(platform: .slack, status: .connectedImportingHistory)]))
    static let slackFlagOffViewModel = WitlyPlatformsViewModel(service: PreviewService(),
                                                               isSlackLoginEnabled: false,
                                                               initialState: .init(rows: [.init(platform: .slack, status: .notConfigured)]))
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyPlatformsScreen(context: mixedViewModel.context)
        }
        .previewDisplayName("Connected and disconnected")
        
        ElementNavigationStack {
            WitlyPlatformsScreen(context: unavailableViewModel.context)
        }
        .previewDisplayName("Unavailable and not connected")
        
        ElementNavigationStack {
            WitlyPlatformsScreen(context: queuedViewModel.context)
        }
        .previewDisplayName("Removal queued")
        
        ElementNavigationStack {
            WitlyPlatformsScreen(context: slackImportingViewModel.context)
        }
        .previewDisplayName("Slack importing history")
        
        ElementNavigationStack {
            WitlyPlatformsScreen(context: slackFlagOffViewModel.context)
        }
        .previewDisplayName("Slack connect unavailable")
    }
}
