//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

struct WitlyPlatformsScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var context: WitlyPlatformsViewModelType.Context
    var onClose: (() -> Void)?
    
    var body: some View {
        Form {
            Section {
                ForEach(context.viewState.rows) { row in
                    WitlyPlatformRowView(row: row, context: context)
                }
            } header: {
                Text(UntranslatedL10n.screenWitlyPlatformsIntro)
                    .font(.compound.bodyLG)
                    .foregroundColor(.compound.textSecondary)
                    .textCase(nil)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 16, trailing: 4))
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyPlatformsTitle)
        // A large title is cut off at accessibility text sizes.
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close, action: onClose)
                        .accessibilityIdentifier("witly-connected_apps-close")
                }
            }
        }
        .refreshable { context.send(viewAction: .refresh) }
        .task { await context.pollWhileVisible() }
    }
}

/// What today's page of one app says under its status, which is never repeated here, and the button for what can be done.
struct WitlyPlatformPageSummary: Equatable {
    var title: String?
    var message: String?
    let action: WitlyPlatformPresentation.Action?
    
    /// Nil if there is nothing to add to the status.
    init?(row: WitlyPlatformRow, presentation: WitlyPlatformPresentation) {
        let newMessages = "New \(row.platform.name) messages appear in your inbox."
        action = presentation.action
        message = presentation.note
        if row.removal == .idle || row.removal == .removed {
            switch row.status {
            case .connected:
                title = "Your chats are up to date"
                message = newMessages
            case .connectedImportingHistory:
                // The status above already says what is happening.
                title = UntranslatedL10n.screenWitlySyncingDuration
                message = "\(UntranslatedL10n.screenWitlySyncingOlderChats) \(newMessages)"
            case .disconnected where action != nil:
                message = UntranslatedL10n.screenWitlyPlatformsDescriptionReconnect
            default:
                break
            }
        }
        if message == nil, action == nil {
            return nil
        }
    }
}

/// One app that is connected or stopped: who is logged in, what its chats are doing, and removal.
struct WitlyPlatformDetailScreen: View {
    let platform: WitlyPlatform
    @Bindable var context: WitlyPlatformsViewModelType.Context
    
    var body: some View {
        Form {
            Section {
                header
            }
            .listRowBackground(Color.clear)
            
            if !context.viewState.accounts.isEmpty {
                Section {
                    ForEach(context.viewState.accounts, id: \.self) { account in
                        accountRow(account)
                    }
                }
            }
            
            if let summary {
                Section {
                    summaryRow(summary)
                }
            }
            
            if canRemove {
                Section {
                    removeRow
                } footer: {
                    Text("Your \(platform.name) account stays as it is. Its older chats may disappear from Witly.")
                        .compoundListSectionFooter()
                }
            }
        }
        .compoundList()
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            context.send(viewAction: .refresh)
            context.send(viewAction: .loadAccounts)
        }
        .task { await context.pollWhileVisible() }
        .modifier(WitlyPlatformRemovalQuestion(platform: platform, context: context))
    }
    
    private var row: WitlyPlatformRow {
        context.viewState.rows.first { $0.platform == platform } ?? WitlyPlatformRow(platform: platform)
    }
    
    private var presentation: WitlyPlatformPresentation {
        WitlyPlatformPresentation(row: row, isConnectable: context.viewState.connectablePlatforms.contains(platform))
    }
    
    private var canRemove: Bool {
        row.status.allowsRemoval && !row.removal.isInFlight
    }
    
    private var header: some View {
        VStack(spacing: 8) {
            Image(platform.markAssetName)
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text(platform.name)
                .font(.compound.headingLGBold)
                .foregroundColor(.compound.textPrimary)
                .accessibilityAddTraits(.isHeader)
            WitlyPlatformStatusLabel(presentation: presentation)
                .accessibilityIdentifier("witlyPlatformStatus.\(platform.name)")
        }
        .frame(maxWidth: .infinity)
    }
    
    private var summary: WitlyPlatformPageSummary? {
        .init(row: row, presentation: presentation)
    }
    
    private func accountRow(_ account: String) -> some View {
        ListRow(kind: .custom {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(platform.accountLabel).foregroundColor(.compound.textPrimary)
                    Spacer(minLength: 16)
                    Text(account).foregroundColor(.compound.textSecondary).lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(platform.accountLabel).foregroundColor(.compound.textPrimary)
                    Text(account).foregroundColor(.compound.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.compound.bodyLG)
            .padding(.horizontal, ListRowPadding.horizontal)
            .padding(.vertical, 14)
            .accessibilityElement(children: .combine)
        })
    }
    
    private func summaryRow(_ summary: WitlyPlatformPageSummary) -> some View {
        ListRow(kind: .custom {
            VStack(alignment: .leading, spacing: 8) {
                if let message = summary.message {
                    VStack(alignment: .leading, spacing: 2) {
                        if let title = summary.title {
                            Text(title)
                                .font(.compound.bodyLGSemibold)
                                .foregroundColor(.compound.textPrimary)
                        }
                        Text(message)
                            .font(.compound.bodyMD)
                            .foregroundColor(.compound.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                
                if let action = summary.action {
                    Button(action.title) { context.send(viewAction: action.viewAction(for: platform)) }
                        .buttonStyle(WitlyPillButtonStyle())
                        .accessibilityLabel("\(action.title) \(platform.name)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ListRowPadding.horizontal)
            .padding(.vertical, 14)
        })
    }
    
    private var removeRow: some View {
        ListRow(kind: .custom {
            Button(role: .destructive) {
                context.send(viewAction: .requestRemoval(platform))
            } label: {
                Text("Remove \(platform.name) from Witly")
                    .font(.compound.bodyLG)
                    .foregroundColor(.compound.textCriticalPrimary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .padding(.horizontal, ListRowPadding.horizontal)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("witlyPlatformRemove.\(platform.name)")
        })
    }
}

/// What is asked before an app is removed. The app's page has it, today's and the redesign's.
struct WitlyPlatformRemovalQuestion: ViewModifier {
    let platform: WitlyPlatform
    @Bindable var context: WitlyPlatformsViewModelType.Context
    
    func body(content: Content) -> some View {
        content
            // Not a `confirmationDialog`, which iOS 26 shows without its Cancel.
            .alert(UntranslatedL10n.screenWitlyPlatformsRemoveQuestion(platform.name),
                   isPresented: isConfirmingRemoval,
                   presenting: context.platformPendingRemoval) { platform in
                Button(UntranslatedL10n.screenWitlyPlatformsRemoveConfirm(platform.name), role: .destructive) {
                    context.send(viewAction: .confirmRemoval(platform))
                }
                Button(L10n.actionCancel, role: .cancel) {
                    context.send(viewAction: .cancelRemoval)
                }
                .keyboardShortcut(.defaultAction)
            } message: { platform in
                Text("Removing \(platform.name) stops it syncing across your Witly devices, and previously synced history may be removed from Witly. Your \(platform.name) account itself and your other apps aren’t affected.")
            }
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

extension WitlyPlatformsViewModelType.Context {
    /// Keeps in-progress states moving while a screen is visible; the view model ignores it otherwise.
    func pollWhileVisible() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            send(viewAction: .poll)
        }
    }
}

private struct WitlyPlatformRowView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let row: WitlyPlatformRow
    let context: WitlyPlatformsViewModelType.Context
    
    private var presentation: WitlyPlatformPresentation {
        WitlyPlatformPresentation(row: row, isConnectable: context.viewState.connectablePlatforms.contains(row.platform))
    }
    
    /// Whether it has a page, which has the account and removal.
    private var opens: Bool {
        row.status.allowsRemoval && !row.removal.isInFlight
    }
    
    var body: some View {
        ListRow(kind: .custom {
            Group {
                if opens, presentation.action == nil {
                    Button(action: open) { content.contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Shows the account and removal")
                        .accessibilityIdentifier("witlyPlatformOpen.\(row.platform.name)")
                } else if opens {
                    // Not a button, as "Reconnect" in it is one.
                    content
                        .contentShape(Rectangle())
                        .onTapGesture(perform: open)
                } else {
                    content
                }
            }
        })
    }
    
    private func open() {
        context.send(viewAction: .openDetail(row.platform))
    }
    
    private var content: some View {
        WitlyAppRowLayout {
            Image(row.platform.markAssetName)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
        } content: {
            if opens, presentation.action != nil {
                words
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Shows the account and removal")
                    .accessibilityAction(.default, open)
            } else {
                words
            }
        } trailing: {
            if let action = presentation.action {
                Button(action.title) { context.send(viewAction: action.viewAction(for: row.platform)) }
                    .buttonStyle(WitlyPillButtonStyle())
                    .accessibilityLabel("\(action.title) \(row.platform.name)")
                    .accessibilityIdentifier("witlyPlatformAction.\(row.platform.name)")
            }
            if opens, !dynamicTypeSize.isAccessibilitySize {
                CompoundIcon(\.chevronRight, size: .small, relativeTo: .compound.bodyLG)
                    .foregroundColor(.compound.iconTertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, ListRowPadding.horizontal)
        .padding(.vertical, 14)
    }
    
    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.platform.name)
                .font(.compound.bodyLGSemibold)
                .foregroundColor(.compound.textPrimary)
            WitlyPlatformStatusLabel(presentation: presentation)
                .accessibilityIdentifier("witlyPlatformStatus.\(row.platform.name)")
            if let note = presentation.note {
                Text(note)
                    .font(.compound.bodySM)
                    .foregroundColor(.compound.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Logo, text, then the button, the chevron or both. At accessibility text sizes the button moves under the text.
struct WitlyAppRowLayout<Logo: View, Content: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    @ViewBuilder let logo: Logo
    @ViewBuilder let content: Content
    @ViewBuilder let trailing: Trailing
    
    var body: some View {
        HStack(spacing: 12) {
            logo
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    content
                    trailing
                }
                Spacer(minLength: 0)
            } else {
                content
                Spacer(minLength: 0)
                trailing
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The tinted capsule used for Connect, Reconnect and Try again.
struct WitlyPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.compound.bodyMDSemibold)
            .foregroundColor(WitlyBrand.colorScheme.accentText)
            .fixedSize()
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(Color.compound.bgAccentRest.opacity(configuration.isPressed ? 0.2 : 0.12), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// The coloured dot and status word. The word always carries the meaning; the dot only repeats it.
private struct WitlyPlatformStatusLabel: View {
    let presentation: WitlyPlatformPresentation
    /// Half the height of a lowercase letter, so the dot sits level with the first line.
    @ScaledMetric(relativeTo: .subheadline) private var dotOffset = 4.5
    
    var body: some View {
        HStack(alignment: presentation.tone == .progress ? .center : .firstTextBaseline, spacing: 6) {
            if presentation.tone == .progress {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                    .alignmentGuide(.firstTextBaseline) { [dotOffset] in $0[VerticalAlignment.center] + dotOffset }
                    .accessibilityHidden(true)
            }
            Text(presentation.status)
                .font(.compound.bodyMD)
                .foregroundColor(color)
        }
    }
    
    private var color: Color {
        switch presentation.tone {
        case .positive: .compound.textSuccessPrimary
        case .warning: .witlyWarningText
        case .critical: .compound.textCriticalPrimary
        case .neutral, .progress: .compound.textSecondary
        }
    }
}

extension Color {
    /// Compound has no warning text token; these are the design's amber for light and dark.
    static let witlyWarningText = Color(light: UIColor(red: 0.639, green: 0.294, blue: 0, alpha: 1),
                                        dark: UIColor(red: 0.965, green: 0.569, blue: 0.239, alpha: 1))
}

/// Settings → Connected apps, saying how many need the user. Says nothing when all is well or unknown.
struct WitlyConnectedAppsRow: View {
    var service: any WitlyPlatformsService = AGChatAPIClient(session: WitlySession())
    let action: () -> Void
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var needsYou = 0
    
    var body: some View {
        row
            .accessibilityIdentifier("witlyConnectedRow")
            // Runs on every appearance, so coming back from Connected apps updates it.
            .task { needsYou = await (try? service.bridgeList())?.needsYouCount ?? 0 }
    }
    
    @ViewBuilder
    private var row: some View {
        if dynamicTypeSize.isAccessibilitySize, needsYou > 0 {
            // Side by side, both texts would be squeezed into narrow columns.
            ListRow(kind: .custom {
                Button(action: action) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(UntranslatedL10n.screenWitlyPlatformsTitle, icon: \.grid)
                            .font(.compound.bodyLG)
                            .foregroundColor(.compound.textPrimary)
                        Text(Self.label(needsYou))
                            .font(.compound.bodyMDSemibold)
                            .foregroundColor(.witlyWarningText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, ListRowPadding.horizontal)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            })
        } else {
            ListRow(label: .default(title: UntranslatedL10n.screenWitlyPlatformsTitle, icon: \.grid),
                    details: details,
                    kind: .navigationLink(action: action))
        }
    }
    
    private var details: ListRowDetails<Text>? {
        guard needsYou > 0 else { return nil }
        return .icon(Text(Self.label(needsYou))
            .font(.compound.bodyMDSemibold)
            .foregroundColor(.witlyWarningText))
    }
    
    static func label(_ count: Int) -> String {
        count == 1 ? UntranslatedL10n.screenWitlySettingsNeedsYouOne
            : UntranslatedL10n.screenWitlySettingsNeedsYouMany(count)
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
    
    func bridgeLogins(service: BridgeService) async throws -> WitlyBridgeLogins {
        WitlyBridgeLogins(logins: [])
    }
}

struct WitlyPlatformsScreen_Previews: PreviewProvider, TestablePreview {
    static let mixedViewModel = makeViewModel([.init(platform: .whatsapp, status: .connectedImportingHistory),
                                               .init(platform: .instagram, status: .disconnected),
                                               .init(platform: .slack, status: .notConfigured)])
    static let problemsViewModel = makeViewModel([.init(platform: .whatsapp, status: .interrupted),
                                                  .init(platform: .instagram, status: .settingUp),
                                                  .init(platform: .slack, status: .needsAttention)])
    static let unavailableViewModel = makeViewModel([.init(platform: .whatsapp, status: .unknown),
                                                     .init(platform: .instagram, status: .needsAttention, canRetrySetup: true),
                                                     .init(platform: .slack, status: .connected, removal: .queued)])
    static let detailViewModel = makeViewModel([.init(platform: .whatsapp, status: .connected)],
                                               accounts: ["+447700900123"])
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyPlatformsScreen(context: mixedViewModel.context)
        }
        .previewDisplayName("Connected apps")
        
        ElementNavigationStack {
            WitlyPlatformsScreen(context: problemsViewModel.context)
        }
        .previewDisplayName("Problems")
        
        ElementNavigationStack {
            WitlyPlatformsScreen(context: unavailableViewModel.context)
        }
        .previewDisplayName("Unavailable, retry and removing")
        
        ElementNavigationStack {
            WitlyPlatformDetailScreen(platform: .whatsapp, context: detailViewModel.context)
        }
        .previewDisplayName("One app")
    }
    
    static func makeViewModel(_ rows: [WitlyPlatformRow], accounts: [String] = []) -> WitlyPlatformsViewModel {
        WitlyPlatformsViewModel(service: PreviewService(),
                                isSlackLoginEnabled: true,
                                initialState: .init(rows: rows, accounts: accounts))
    }
}
