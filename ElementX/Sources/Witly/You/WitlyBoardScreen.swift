//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SFSafeSymbols
import SwiftUI

enum WitlyBoardA11yIdentifiers {
    static let find = "witly-board-find"
    static let needs = "witly-board-needs"
    static let searchField = "witly-board-search"
    static let saveRules = "witly-board-save_rules"
    static let rulesText = "witly-board-rules_text"
    
    static func setting(_ setting: WitlySetting) -> String {
        "witly-board-\(setting.rawValue)"
    }
}

/// "You": the account first, then the user's rules and what needs them, then what they change most as tiles, then the rest as rows.
struct WitlyBoardScreen: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyMascot) private var mascot
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let model: WitlyBoardModel
    /// For the pill about what is being made.
    var assistant: WitlyAssistant?
    let onOpen: (WitlySetting) -> Void
    let onOpenNeed: (WitlyBoardModel.Need) -> Void
    let onFind: () -> Void
    
    @State private var areNeedsPresented = false
    @State private var pillPlace = WitlyPillPlace()
    /// Of the title, with the line about the connection.
    @State private var topHeight: CGFloat = 0
    @State private var isTopGone = false
    @State private var refreshes = 0
    
    private static let paddingVertical: CGFloat = 6
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                top
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }
                VStack(spacing: WitlyTokens.Space.betweenTiles) {
                    accountTile
                    rulesTile
                    if !model.needs.isEmpty {
                        needsButton
                    }
                    tiles
                }
                rows
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.vertical, Self.paddingVertical)
            .witlySteadyButtons()
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, scrolled in
            isTopGone = topHeight > 0 && scrolled >= Self.paddingVertical + topHeight
        }
        .overlay(alignment: .top) { pill }
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .witlyFindsWindowButtons()
        .witlySaysConnection(WitlyPageSignal.you)
        .sheet(isPresented: $areNeedsPresented) {
            WitlyBoardNeedsSheet(needs: model.needs) { need in
                areNeedsPresented = false
                onOpenNeed(need)
            }
        }
        // One was done on another device meanwhile, so there is nothing left to choose from.
        .onChange(of: model.needs.count) { _, count in
            if count < 2 {
                areNeedsPresented = false
            }
        }
        // Again each time, as the user may come back from changing something.
        .task(id: refreshes) { await model.keepCurrent() }
        // Notifications may have been switched off in the iPhone's settings.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refreshes += 1 }
    }
    
    // MARK: - Top
    
    /// It stays there while the page scrolls below it, and goes up once the title has gone.
    @ViewBuilder
    private var pill: some View {
        // Not before its place is known, or it would move there.
        if let assistant, WitlyRedesign.showsCreations, topHeight > 0 {
            WitlyMakingPillContainer(assistant: assistant, pillPlace: pillPlace,
                                     paddingTop: isTopGone ? WitlyMakingPillContainer.paddingVertical : Self.paddingVertical + topHeight + 4)
        }
    }
    
    private var top: some View {
        titleRow
            .witlyConnectionLine(WitlyPageSignal.you)
    }
    
    private var titleRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                title.lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    small
                    findButton()
                }
            }
            .witlyClearsWindowButtons(margin: WitlyTokens.Space.screenEdge + 2)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 2) {
                    title
                        .frame(maxWidth: .infinity, alignment: .leading)
                    small
                }
                .witlyClearsWindowButtons(margin: WitlyTokens.Space.screenEdge + 2)
                findButton(isWide: true)
            }
        }
        // Part of the margin above.
        .padding(.horizontal, 2)
    }
    
    @ViewBuilder
    private var small: some View {
        if let assistant {
            WitlyMakingSmall(assistant: assistant, pillPlace: pillPlace)
        }
    }
    
    private var title: some View {
        Text(UntranslatedL10n.screenWitlySettingsYou)
            .font(WitlyTokens.Fonts.pageTitle)
            .foregroundStyle(WitlyTokens.ink)
            .accessibilityAddTraits(.isHeader)
    }
    
    /// On a line of its own it is as wide as the page, and its text can go on in a second line.
    private func findButton(isWide: Bool = false) -> some View {
        WitlySteadyButton(action: onFind) {
            HStack(spacing: 8) {
                CompoundIcon(\.search, size: .small, relativeTo: WitlyTokens.Fonts.preview)
                    .accessibilityHidden(true)
                Text(UntranslatedL10n.screenWitlySettingsFind)
                    .font(WitlyTokens.Fonts.preview)
                    .lineLimit(isWide ? nil : 1)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(WitlyTokens.muted)
            .padding(.horizontal, 14)
            .frame(maxWidth: isWide ? .infinity : nil, alignment: .leading)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(WitlyTokens.field, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier(WitlyBoardA11yIdentifiers.find)
    }
    
    // MARK: - Account and rules
    
    private var accountTile: some View {
        WitlySteadyButton { onOpen(.account) } label: {
            HStack(spacing: 13) {
                LoadableAvatarImage(url: model.profile.avatarURL, name: model.profile.displayName, contentID: model.profile.id,
                                    avatarSize: .custom(56), mediaProvider: model.mediaProvider)
                    // It would grow with the text and take its room.
                    .dynamicTypeSize(.large)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    WitlyWholeWords(text: model.accountTexts[0])
                        .font(WitlyTokens.Fonts.tileTitle)
                        .foregroundStyle(WitlyTokens.ink)
                    if model.accountTexts.count > 1 {
                        facts(WitlyBoardModel.joined(model.accountTexts.dropFirst()))
                            .foregroundStyle(WitlyTokens.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                WitlyBoardChevron()
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 15)
            .frame(minHeight: 81)
            .background(WitlyTokens.soft, in: RoundedRectangle(cornerRadius: WitlyTokens.Radius.tile))
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(model.accountTexts.joined(separator: ", "))
        .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(.account))
    }
    
    // MARK: - What needs the user
    
    /// The one thing itself, or how many there are, with the first two by name.
    private var needsButton: some View {
        let needs = model.needs
        let isList = needs.count > 1
        // With the largest text sizes the words go under the icons, and the arrow beside those, as in the rows.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 11))
        return WitlySteadyButton {
            if isList {
                areNeedsPresented = true
            } else {
                onOpenNeed(needs[0])
            }
        } label: {
            HStack(spacing: 11) {
                layout {
                    HStack(spacing: 7) {
                        ForEach(needs.prefix(2)) { need in
                            WitlyBoardIconView(icon: need.setting.icon)
                        }
                        if dynamicTypeSize.isAccessibilitySize {
                            Spacer(minLength: 0)
                            WitlyBoardChevron()
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(isList ? UntranslatedL10n.screenWitlySettingsNeedsCount(needs.count) : needs[0].title)
                            .font(WitlyTokens.Fonts.bodyStrong)
                            .foregroundStyle(accent.text)
                        if isList {
                            Text(WitlyBoardModel.Need.names(needs))
                                .font(WitlyTokens.Fonts.note)
                                .foregroundStyle(WitlyTokens.ink)
                        } else if needs[0] == .saveUnseenCode {
                            // The code from before no longer works, so this can't wait for the next page.
                            Text(needs[0].note)
                                .font(WitlyTokens.Fonts.note)
                                .foregroundStyle(WitlyTokens.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    WitlyBoardChevron()
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .frame(minHeight: 54)
            .background(accent.tint, in: RoundedRectangle(cornerRadius: 19))
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier(WitlyBoardA11yIdentifiers.needs)
    }
    
    // MARK: - Tiles
    
    @ViewBuilder
    private var tiles: some View {
        if dynamicTypeSize.isAccessibilitySize {
            appsTile
            notificationsTile
            lookTile
            privacyTile
        } else {
            Grid(horizontalSpacing: WitlyTokens.Space.betweenTiles, verticalSpacing: WitlyTokens.Space.betweenTiles) {
                GridRow {
                    appsTile
                    notificationsTile
                }
                GridRow {
                    lookTile
                    privacyTile
                }
            }
        }
    }
    
    private var rulesTile: some View {
        // As in the rows: with the largest text sizes the words go under the mascot, with the arrow at its right.
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 13))
        return WitlySteadyButton { onOpen(.rules) } label: {
            layout {
                HStack(alignment: .top, spacing: 12) {
                    WitlyMascotView(.idea, size: 59, isAnimated: true)
                    if isLarge {
                        Spacer(minLength: 0)
                        WitlyBoardChevron()
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(WitlySetting.rules.title)
                        .font(WitlyTokens.Fonts.tileTitle)
                        .foregroundStyle(accent.text)
                    Text(UntranslatedL10n.screenWitlySettingsRulesSubtitle)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.ink)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !isLarge {
                    WitlyBoardChevron()
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, WitlyTokens.Space.insideTile)
            .frame(minHeight: 101)
            .background(accent.tint, in: RoundedRectangle(cornerRadius: WitlyTokens.Radius.tile))
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(.rules))
    }
    
    private var appsTile: some View {
        tile(.connectedApps, text: model.appsText) {
            WitlyBoardAppLogos(apps: model.hasNoApps ? WitlyPlatform.allCases : model.shownApps, isGrey: model.hasNoApps)
        }
    }
    
    private var notificationsTile: some View {
        tile(.notifications, text: model.notificationsText) {
            WitlyBoardIconView(icon: model.notifications == .off ? .compound(\.notificationsOff) : WitlySetting.notifications.icon)
        }
    }
    
    private var lookTile: some View {
        tile(.look, text: WitlyBoardModel.joined(accent.name, mascot.name)) {
            ForEach(WitlyAccent.allCases) { accent in
                Circle()
                    .fill(accent.fill)
                    .frame(width: 20, height: 20)
            }
        }
    }
    
    private var privacyTile: some View {
        tile(.privacy, text: model.privacyText) {
            WitlyBoardIconView(icon: WitlySetting.privacy.icon)
        }
    }
    
    private func tile(_ setting: WitlySetting, text: String, @ViewBuilder art: () -> some View) -> some View {
        WitlySteadyButton { onOpen(setting) } label: {
            let picture = HStack(spacing: 4, content: art)
                .frame(minHeight: 30)
                .accessibilityHidden(true)
            let words = VStack(alignment: .leading, spacing: 2) {
                Text(setting.title)
                    .font(WitlyTokens.Fonts.bodyStrong)
                    .foregroundStyle(WitlyTokens.ink)
                facts(text)
                    .foregroundStyle(WitlyTokens.muted)
            }
            .multilineTextAlignment(.leading)
            let isLarge = dynamicTypeSize.isAccessibilitySize
            Group {
                if isLarge {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            picture
                            WitlyWidestWordLayout {
                                words
                                widths(of: setting.title, text)
                            }
                        }
                        // A word would break beside the picture.
                        VStack(alignment: .leading, spacing: 10) {
                            picture
                            words
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        picture
                        words
                    }
                }
            }
            .padding(WitlyTokens.Space.insideTile)
            .frame(maxWidth: .infinity, minHeight: isLarge ? 72 : 111, maxHeight: .infinity, alignment: isLarge ? .leading : .topLeading)
            .background(WitlyTokens.soft, in: RoundedRectangle(cornerRadius: WitlyTokens.Radius.tile))
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(setting))
    }
    
    /// Where two facts don't fit in one line, each has its own, so that none ends with the dot.
    private func facts(_ text: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(text)
                .lineLimit(1)
            Text(text.replacing(WitlyBoardModel.separator, with: "\n"))
        }
        .font(WitlyTokens.Fonts.note)
    }
    
    /// Every word of a tile by itself, to find the widest.
    private func widths(of title: String, _ text: String) -> some View {
        VStack(spacing: 0) {
            Text(WitlyWholeWords.words(in: title).joined(separator: "\n"))
                .font(WitlyTokens.Fonts.bodyStrong)
            Text(WitlyWholeWords.words(in: text).joined(separator: "\n"))
                .font(WitlyTokens.Fonts.note)
        }
        .fixedSize()
        .hidden()
    }
    
    // MARK: - Rows
    
    private var rows: some View {
        WitlyBoardGroup {
            // The padlock says it to those who see it.
            row(.knows)
                .accessibilityLabel([WitlySetting.knows.title, UntranslatedL10n.screenWitlySettingsLocked].joined(separator: ", "))
            row(.credits, note: model.creditsNote, value: model.creditsText)
            row(.help)
        }
    }
    
    private func row(_ setting: WitlySetting, note: String? = nil, value: String? = nil) -> some View {
        WitlyBoardRow(icon: setting.icon, title: setting.title, note: note, value: value) { onOpen(setting) }
            .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(setting))
    }
}

/// The logos on the tile of the connected apps, each a little over the one before.
private struct WitlyBoardAppLogos: View {
    let apps: [WitlyPlatform]
    /// None of them is connected.
    let isGrey: Bool
    var iconWidth = WitlyBoardIconWidth()
    
    /// With large text as large as the logo in a row, see `WitlyBoardIconView`.
    private var size: CGFloat {
        max(30, iconWidth.value + 1)
    }
    
    var body: some View {
        HStack(spacing: -size / 5) {
            ForEach(apps, id: \.self) { app in
                WitlyAppLogo(platform: app.identity, size: size, isGrey: isGrey)
                    .background { Circle().fill(WitlyTokens.input).padding(-2) }
            }
        }
    }
}

/// When several things need the user: all of them, to choose from.
struct WitlyBoardNeedsSheet: View {
    let needs: [WitlyBoardModel.Need]
    let onChoose: (WitlyBoardModel.Need) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 300
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                Text(UntranslatedL10n.screenWitlySettingsNeedsCount(needs.count))
                    .font(WitlyTokens.Fonts.dialogTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                WitlyBoardGroup {
                    ForEach(needs) { need in
                        WitlyBoardRow(icon: need.setting.icon, title: need.title, note: need.note) { onChoose(need) }
                    }
                }
                WitlyTextButton(title: L10n.actionCancel) { dismiss() }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, 28)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .witlySheetHeight(height)
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Words

extension WitlyBoardModel.Need {
    var setting: WitlySetting {
        switch self {
        case .reconnect(let app), .finishSetup(let app): app.setting
        case .saveCode, .enterCode, .checkCode, .newCode, .startBackup, .saveUnseenCode: .recovery
        }
    }
    
    /// What opens on top of Connected apps. Also when several apps stopped, as each has a row here that names it.
    var step: WitlyConnectedAppsStep? {
        guard case .reconnect(let app) = self else { return nil }
        return .reconnect(app)
    }
    
    var title: String {
        switch self {
        case .reconnect(let app): UntranslatedL10n.screenWitlySettingsNeedsReconnect(app.name)
        case .finishSetup(let app): UntranslatedL10n.screenWitlySettingsNeedsSetup(app.name)
        case .saveCode: UntranslatedL10n.screenWitlySettingsNeedsCode
        case .enterCode: UntranslatedL10n.screenWitlySettingsNeedsEnterCode
        case .checkCode: UntranslatedL10n.screenWitlySettingsNeedsCheckCode
        case .newCode: UntranslatedL10n.screenWitlySettingsNeedsNewCode
        case .startBackup: UntranslatedL10n.screenWitlySettingsNeedsStartBackup
        case .saveUnseenCode: UntranslatedL10n.screenWitlySettingsNeedsUnseenCode
        }
    }
    
    var note: String {
        switch self {
        case .reconnect(let app): UntranslatedL10n.screenWitlySettingsNeedsReconnectNote(app.name)
        case .finishSetup: UntranslatedL10n.screenWitlySettingsNeedsSetupNote
        case .saveCode: UntranslatedL10n.screenWitlySettingsNeedsCodeNote
        case .enterCode: UntranslatedL10n.screenWitlySettingsNeedsEnterCodeNote
        case .checkCode: UntranslatedL10n.screenWitlySettingsNeedsCheckCodeNote
        case .newCode, .startBackup: UntranslatedL10n.screenWitlySettingsNeedsNewCodeNote
        case .saveUnseenCode: UntranslatedL10n.screenWitlySettingsNeedsUnseenCodeNote
        }
    }
    
    /// "Slack and WhatsApp", or the first two and how many more. For two or more.
    static func names(_ needs: [Self]) -> String {
        let (first, second) = (needs[0].shortName, needs[1].shortName)
        return needs.count == 2
            ? UntranslatedL10n.screenWitlySettingsNeedsBoth(first, second)
            : UntranslatedL10n.screenWitlySettingsNeedsMore(first, second, needs.count - 2)
    }
    
    var shortName: String {
        switch self {
        case .reconnect(let app), .finishSetup(let app): app.name
        case .saveCode, .enterCode, .checkCode, .newCode, .startBackup, .saveUnseenCode: UntranslatedL10n.screenWitlySettingsNeedsYourCode
        }
    }
}

extension WitlyPlatform {
    var setting: WitlySetting {
        switch self {
        case .whatsapp: .whatsapp
        case .instagram: .instagram
        case .slack: .slack
        }
    }
}

// MARK: - Previews

#if DEBUG
/// Without snapshots, as the made-up data is not for the release build's previews.
struct WitlyBoardScreen_Previews: PreviewProvider {
    static let calm = WitlyBoardCoordinator(parameters: WitlyMadeUp.boardParameters())
    static let needy = WitlyBoardCoordinator(parameters: WitlyMadeUp.boardParameters(recoveryState: .disabled, hasLock: false))
    
    static var previews: some View {
        calm.toPresentable()
            .previewDisplayName("Board")
        needy.toPresentable()
            .previewDisplayName("Needs the user")
    }
}
#endif
