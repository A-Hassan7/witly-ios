//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyEmptyInboxA11yIdentifiers {
    static let connectFirst = "witly-inbox-connect_app"
    static let openConnectedApps = "witly-inbox-open_connected_apps"
    static let connectAnother = "witly-inbox-connect_another_app"
    static let tryAgain = "witly-inbox-try_again"
}

struct WitlyEmptyInboxView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let state: WitlyEmptyInboxState
    var isRetrying = false
    var onAction: (WitlyEmptyInboxState.Action) -> Void = { _ in }
    
    var body: some View {
        VStack(spacing: 0) {
            if !state.logos.isEmpty {
                logos
                    .padding(.bottom, 20)
            }
            
            VStack(spacing: 8) {
                title
                Text(state.message)
                    .font(.compound.bodyLG)
                    .foregroundStyle(.compound.textSecondary)
            }
            // Large text would be cut off otherwise.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            
            if let action = state.action {
                button(for: action)
                    .frame(maxWidth: 360)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 24 : 32)
        .padding(.vertical, 16)
    }
    
    private var logos: some View {
        HStack(spacing: 18) {
            ForEach(state.logos) { platform in
                Image(platform.markAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
            }
        }
        .accessibilityHidden(true)
    }
    
    private var title: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            if state.isInProgress {
                ProgressView()
                    .accessibilityHidden(true)
            }
            Text(state.title)
                .font(.compound.headingSMSemibold)
                .foregroundStyle(.compound.textPrimary)
        }
    }
    
    @ViewBuilder
    private func button(for action: WitlyEmptyInboxState.Action) -> some View {
        switch action {
        case .connectFirst:
            primaryButton(UntranslatedL10n.screenWitlyInboxConnectApp, action, identifier: WitlyEmptyInboxA11yIdentifiers.connectFirst)
        case .openConnectedApps:
            primaryButton(UntranslatedL10n.screenWitlyInboxOpenConnectedApps, action, identifier: WitlyEmptyInboxA11yIdentifiers.openConnectedApps)
        case .tryAgain:
            primaryButton(L10n.actionTryAgain, action, identifier: WitlyEmptyInboxA11yIdentifiers.tryAgain)
                .disabled(isRetrying)
        case .connectAnother:
            Button { onAction(action) } label: {
                Text(UntranslatedL10n.screenWitlyInboxConnectAnother)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.compound(.textLink))
            .accessibilityIdentifier(WitlyEmptyInboxA11yIdentifiers.connectAnother)
            // The words are 24 below the text. The rest of the space can be tapped.
            .padding(.top, 13)
        }
    }
    
    private func primaryButton(_ title: String, _ action: WitlyEmptyInboxState.Action, identifier: String) -> some View {
        WitlyPrimaryButton(title: title, isBusy: isRetrying) { onAction(action) }
            .accessibilityIdentifier(identifier)
            .padding(.top, 24)
    }
}

// MARK: - Previews

struct WitlyEmptyInboxView_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        view([:]).previewDisplayName("Connect your first app")
        view([:]).dynamicTypeSize(.accessibility5).previewDisplayName("Connect your first app, largest text")
        view([.whatsapp: .connectedImportingHistory]).previewDisplayName("Bringing in")
        view([.whatsapp: .connectedImportingHistory]).dynamicTypeSize(.accessibility5).previewDisplayName("Bringing in, largest text")
        view([.whatsapp: .connectedImportingHistory, .instagram: .connectedImportingHistory]).previewDisplayName("Bringing in, two apps")
        view([.instagram: .needsAttention]).previewDisplayName("Setup unfinished")
        view([.whatsapp: .disconnected]).previewDisplayName("Disconnected")
        view([.whatsapp: .interrupted]).previewDisplayName("Reconnecting")
        view([.whatsapp: .connected]).previewDisplayName("Connected")
        view([.whatsapp: .connected, .instagram: .connected, .slack: .connected]).previewDisplayName("Connected, none left")
        view([.whatsapp: .unknown, .instagram: .unknown, .slack: .unknown]).previewDisplayName("Unknown")
    }
    
    /// The apps that aren't named were never connected.
    static func state(_ statuses: [WitlyPlatform: WitlyPlatformStatus]) -> WitlyEmptyInboxState {
        let others = WitlyPlatform.allCases.map { ($0, WitlyPlatformStatus.notConfigured) }
        return .init(statuses: statuses.merging(others) { status, _ in status }, connectable: Set(WitlyPlatform.allCases))
    }
    
    private static func view(_ statuses: [WitlyPlatform: WitlyPlatformStatus]) -> some View {
        WitlyEmptyInboxView(state: state(statuses))
    }
}

extension WitlyEmptyInbox {
    /// Asks nobody. As every load fails, it keeps the state it is given.
    static func inert(_ state: WitlyEmptyInboxState? = nil, report: WitlyAppsReport? = nil) -> WitlyEmptyInbox {
        .init(service: WitlyInertPlatformsService(), state: state, report: report)
    }
}

private nonisolated struct WitlyInertPlatformsService: WitlyPlatformsService {
    func bridgeList() async throws -> WitlyBridgeList {
        throw URLError(.notConnectedToInternet)
    }
    
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome {
        throw URLError(.notConnectedToInternet)
    }
    
    func bridgeLogins(service: BridgeService) async throws -> WitlyBridgeLogins {
        throw URLError(.notConnectedToInternet)
    }
}
