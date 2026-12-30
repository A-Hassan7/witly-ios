//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What the redesign says about one app, in its row and on its page. Where the drawing has no words, those of
/// `WitlyPlatformPresentation`, which also says what can be done.
struct WitlyAppSummary: Equatable {
    enum Target {
        case page, report, nothing
    }
    
    var value: String?
    var note: String?
    let title: String
    var message: String?
    let action: WitlyPlatformPresentation.Action?
    /// The setup failed and must not be started again, so all that is left is to report it.
    let isBeyondRetry: Bool
    /// Its page says more than the row, or has something to do.
    var opens = false
    let canRemove: Bool
    /// Not while it is being removed: the page closes when that is done, and a report that was opened from it would be in the way.
    let canReport: Bool
    /// Where its row in the list leads.
    let rowTarget: Target
    
    /// - Parameters:
    ///   - opensReport: whether "Report a problem" can be opened from here.
    ///   - reportsInSettings: whether that is in Settings instead. False where Witly can't take reports at all.
    init(row: WitlyPlatformRow, isConnectable: Bool, opensReport: Bool = false, reportsInSettings: Bool = false) {
        let name = row.platform.name
        let presentation = WitlyPlatformPresentation(row: row, isConnectable: isConnectable)
        let status = row.removal == .idle || row.removal == .removed ? row.status : nil
        action = presentation.action
        isBeyondRetry = status == .needsAttention && presentation.action == nil
        canRemove = row.status.isConnected && !row.removal.isInFlight
        canReport = !row.status.isConnected && !row.removal.isInFlight && row.status != .removing
        
        switch status {
        case .connected:
            value = UntranslatedL10n.screenWitlyPlatformsUpToDate
            title = UntranslatedL10n.screenWitlyPlatformsUpToDate
            message = UntranslatedL10n.screenWitlyPlatformsUpToDateMessage
        case .disconnected:
            value = UntranslatedL10n.screenWitlyPlatformsStopped
            title = UntranslatedL10n.screenWitlySettingsAppStopped(name)
            message = action == nil ? presentation.note : UntranslatedL10n.screenWitlyPlatformsStoppedMessage
        case .notConfigured, .readyToLink:
            value = action == nil ? nil : UntranslatedL10n.screenWitlyPlatformsConnect
            note = presentation.note
            title = UntranslatedL10n.screenWitlyPlatformsNotConnected
            message = action == nil ? presentation.note : UntranslatedL10n.screenWitlyPlatformsConnectMessage(name)
        case .needsAttention:
            // Without a retry its page has nothing but the report.
            value = isBeyondRetry && opensReport ? WitlySetting.report.title : action?.title
            note = UntranslatedL10n.screenWitlyPlatformsUnfinished
            title = UntranslatedL10n.screenWitlyPlatformsUnfinished
            message = if !isBeyondRetry {
                UntranslatedL10n.screenWitlyPlatformsUnfinishedMessage(name)
            } else if reportsInSettings, !opensReport {
                // Also says where to report it.
                presentation.note
            } else {
                UntranslatedL10n.screenWitlyPlatformsFailed(name)
            }
        default:
            // Something is under way, or isn't known.
            note = presentation.status
            title = presentation.status
            message = presentation.note
        }
        
        if !row.removal.isInFlight {
            opens = row.status.isConnected || row.status.allowsConnect || row.status == .needsAttention
        }
        rowTarget = isBeyondRetry && opensReport ? .report : opens ? .page : .nothing
    }
}

/// Connected apps.
struct WitlyAppsScreen: View {
    let context: WitlyPlatformsViewModelType.Context
    var onClose: (() -> Void)?
    /// Nil where problems can't be reported.
    var onReport: (() -> Void)?
    let onCheckAgain: () -> Void
    let onOpen: (WitlyPlatform) -> Void
    
    var body: some View {
        WitlyPage(title: UntranslatedL10n.screenWitlyPlatformsTitle) {
            WitlyBoardFoot(text: UntranslatedL10n.screenWitlyPlatformsIntro)
            WitlyBoardGroup {
                ForEach(context.viewState.rows) { appRow($0) }
            }
            WitlyBoardQuietButton(title: UntranslatedL10n.screenWitlyPlatformsCheckAgain, action: onCheckAgain)
        }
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
    
    private func appRow(_ row: WitlyPlatformRow) -> some View {
        let platform = row.platform
        let summary = WitlyAppSummary(row: row, isConnectable: context.viewState.connectablePlatforms.contains(platform), opensReport: onReport != nil)
        let open = { onOpen(platform) }
        let action: (() -> Void)? = switch summary.rowTarget {
        case .page: open
        case .report: onReport
        case .nothing: nil
        }
        return WitlyBoardRow(icon: .app(platform.identity), title: platform.name, note: summary.note, value: summary.value,
                             needsYou: !row.status.isConnected, action: action)
            .accessibilityIdentifier("witlyPlatformOpen.\(platform.name)")
    }
}

/// One app: how it is doing, who is logged in, and removal.
struct WitlyAppScreen: View {
    let platform: WitlyPlatform
    let context: WitlyPlatformsViewModelType.Context
    /// Nil where problems can't be reported.
    var onReport: (() -> Void)?
    /// Whether Settings has "Report a problem", and this page, over the inbox, doesn't.
    var reportsInSettings = false
    
    private var row: WitlyPlatformRow {
        context.viewState.rows.first { $0.platform == platform } ?? WitlyPlatformRow(platform: platform)
    }
    
    var body: some View {
        let summary = WitlyAppSummary(row: row, isConnectable: context.viewState.connectablePlatforms.contains(platform),
                                      opensReport: onReport != nil, reportsInSettings: reportsInSettings)
        WitlyPage(title: platform.name) {
            WitlyPageHero(title: summary.title, message: summary.message) {
                WitlyAppLogo(platform: platform.identity, size: 72)
            } action: {
                if let action = summary.action {
                    WitlyMainButton(title: action.title) { context.send(viewAction: action.viewAction(for: platform)) }
                }
            }
            if !context.viewState.accounts.isEmpty {
                WitlyBoardGroup {
                    ForEach(context.viewState.accounts, id: \.self) { account in
                        WitlyBoardRow(icon: .compound(\.user), title: platform.accountLabel,
                                      value: platform == .whatsapp ? WitlyContactText.phone(account) : account)
                    }
                }
            }
            if summary.canRemove {
                WitlyBoardGroup(foot: UntranslatedL10n.screenWitlyPlatformsRemoveFoot(platform.name)) {
                    WitlyBoardRow(icon: .compound(\.delete), title: UntranslatedL10n.screenWitlyPlatformsRemove, isDanger: true, leads: false) {
                        context.send(viewAction: .requestRemoval(platform))
                    }
                    .accessibilityIdentifier("witlyPlatformRemove.\(platform.name)")
                }
            } else if summary.canReport, let onReport {
                WitlyBoardGroup(foot: row.status == .disconnected ? UntranslatedL10n.screenWitlyPlatformsStoppedFoot(platform.name) : nil) {
                    WitlyBoardRow(icon: WitlySetting.report.icon, title: WitlySetting.report.title, action: onReport)
                }
            }
        }
        .refreshable {
            context.send(viewAction: .refresh)
            context.send(viewAction: .loadAccounts)
        }
        .task { await context.pollWhileVisible() }
        .modifier(WitlyPlatformRemovalQuestion(platform: platform, context: context))
    }
}
