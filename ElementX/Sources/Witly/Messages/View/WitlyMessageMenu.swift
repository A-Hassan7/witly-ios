//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What a held message opens at the bottom, near the thumb: reactions, the message, the usual actions as buttons, and the rest
/// as rows. What it does is Element's: every action goes to the timeline as `TimelineItemMenu` sends it.
struct WitlyMessageMenu: View {
    /// Those of the drawing. The key of the thumb and of the heart is the one that Element sends.
    static let reactions = ["😂", "❤️", "😭", "👍️", "🔥"]
    
    let item: EventBasedTimelineItemProtocol
    let actions: TimelineItemMenuActions
    
    @EnvironmentObject private var context: TimelineViewModel.Context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyHeldMessageChat) private var chat
    
    @State private var openedAt = Date.now
    /// Nil until they are counted.
    @State private var editCount: Int?
    @State private var isChosen = false
    @State private var finger = WitlyFinger()
    @State private var height: CGFloat = 560
    /// That of the icons in the buttons, which grow with their words.
    @ScaledMetric(relativeTo: .footnote) private var iconSize: CGFloat = CompoundIcon.Size.medium.value
    
    /// More than the gap between two buttons, so that the fade always lies over one. It grows with them up to `WitlyFadedEdges.maxHeight`.
    @ScaledMetric(relativeTo: .footnote) private var fadeHeight: CGFloat = WitlyTokens.tapSize
    
    private var isLargeText: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
    
    /// An icon has space around it and the mascot has none. Below each other, both look equally large.
    private var mascotSize: CGFloat {
        isLargeText ? iconSize * 5 / 6 : iconSize * 13 / 12
    }
    
    private var platform: WitlyPlatformIdentity {
        context.viewState.witlyMessageChat?.platform() ?? .unknown
    }
    
    private var editLimit: WitlyEditLimit? {
        // What never left the phone can always be changed.
        item.isOutgoing && item.isRemoteMessage ? .init(platform: platform) : nil
    }
    
    var body: some View {
        ScrollView {
            // The minutes go down while it is open. The clock of who sent it can be ahead.
            SwiftUI.TimelineView(.periodic(from: min(item.timestamp, openedAt), by: 60)) { time in
                content(at: max(time.date, openedAt))
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, 10)
            .padding(.bottom, 8)
            // For a fault of SwiftUI since iOS 18, Apple's FB18927179: in a sheet, a scroll that starts on a button also presses it
            // when the finger lifts over it. A tap gesture around the buttons is what others use against that, though Apple doesn't
            // say why it helps. After half a second of rest it doesn't, so every button also asks `finger`. VoiceOver
            // and others that need no finger don't: they have an action of their own.
            // `WitlyMessageMenuUITests` shows whether both are still needed.
            .simultaneousGesture(TapGesture())
            .background { WitlyFingerMoveWatch(finger: finger) }
            // The rows ask it by themselves, as in other sheets.
            .environment(\.witlyFinger, finger)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + WitlyGrabberStrip.height }
        }
        // An iPad's sheet is lower than the menu with large text, and can end right between two buttons.
        .witlyFadesWhereCut(height: fadeHeight)
        .witlyScrollsBelowGrabber()
        .background(WitlyTokens.paper)
        .accessibilityIdentifier(A11yIdentifiers.roomScreen.timelineItemActionMenu)
        .witlySheetHeight(height)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.paper)
        .task {
            guard Self.needsEditCount(for: item, actions: actions, on: platform, at: .now), let eventID = item.id.eventID else { return }
            editCount = await context.viewState.witlyMessageChat?.editCount(eventID)
        }
    }
    
    // MARK: - Private
    
    private func content(at date: Date) -> some View {
        let left = editLimit?.left(sentAt: item.timestamp, now: date, editCount: item.properties.isEdited ? editCount : 0)
        let plan = WitlyMessageMenuPlan(actions: actions, hasFailedToSend: item.hasFailedToSend, canEdit: editLimit == nil || left != nil,
                                        canDelete: WitlyDeleteLimit.allowsDeleting(item, on: platform, at: date))
        let hasPopular = chat?.canOpenPopular(replyingTo: item) == true
        let buttons = isLargeText ? plan.largestTextButtons(hasPopular: hasPopular, canTryAgain: retry != nil) : plan.quick.map(WitlyMessageMenuPlan.Button.action)
        let rule = Self.rule(for: item, on: platform, isEditOver: plan.isEditOver)
        return VStack(alignment: .leading, spacing: WitlyTokens.Space.betweenGroups) {
            if !actions.reactions.isEmpty {
                reactionButtons
            }
            WitlyMakeQuote(text: item.witlyQuote, lineLimit: isLargeText ? 2 : 5)
                .accessibilityLabel(Self.spokenQuote(of: item))
            problem
            // With the largest text the button itself says it.
            if !isLargeText, let left, let line = Self.editLine(left, for: plan) {
                WitlyBoardFoot(text: line)
            }
            if !buttons.isEmpty {
                quickButtons(buttons, left: left)
            }
            if isLargeText {
                if let rule {
                    WitlyBoardFoot(text: rule)
                }
            } else if !plan.rows.isEmpty || hasPopular {
                WitlyBoardGroup(foot: rule) {
                    if let retry {
                        let press = { tryAgain(retry) }
                        WitlyBoardRow(icon: .compound(\.restart), title: L10n.actionTryAgain, leads: false, action: press)
                    }
                    let around = plan.rowsAroundPopular
                    ForEach(hasPopular ? around.above : plan.rows) { action in
                        row(action, left: left)
                    }
                    if hasPopular {
                        popularRow
                        ForEach(around.below) { action in
                            row(action, left: left)
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Reactions
    
    private var reactionButtons: some View {
        // In two lines when large ones don't fit beside each other.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ForEach(Self.reactions, id: \.self) { emoji in
                    reactionButton(emoji)
                    Spacer(minLength: 0)
                }
                moreReactionsButton
            }
            Grid(horizontalSpacing: 0, verticalSpacing: 4) {
                GridRow {
                    ForEach(Self.reactions.prefix(3), id: \.self) { reactionButton($0).frame(maxWidth: .infinity) }
                }
                GridRow {
                    ForEach(Self.reactions.dropFirst(3), id: \.self) { reactionButton($0).frame(maxWidth: .infinity) }
                    moreReactionsButton.frame(maxWidth: .infinity)
                }
            }
        }
    }
    
    private func reactionButton(_ emoji: String) -> some View {
        let mine = Self.ownReaction(emoji, in: item.properties.reactions)
        let press = {
            guard !isChosen else { return }
            isChosen = true
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            dismiss()
            context.send(viewAction: .toggleReaction(key: mine ?? emoji, itemID: item.id))
        }
        return Button(action: finger.pressing(press)) {
            Text(emoji)
                .font(.compound.headingLG)
                .padding(6)
                .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                .background(mine == nil ? .clear : accent.tint, in: .circle)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAction(.default, press)
        .accessibilityLabel(mine == nil ? L10n.a11yAddReaction(emoji) : L10n.a11yRemoveReaction(emoji))
    }
    
    private var moreReactionsButton: some View {
        let press = { choose(.displayExpressionPicker(itemID: item.id)) }
        return Button(action: finger.pressing(press)) {
            CompoundIcon(\.plus, size: .medium, relativeTo: .compound.headingLG)
                .foregroundStyle(accent.text)
                .padding(8)
                .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                .background(WitlyTokens.soft, in: .circle)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAction(.default, press)
        .accessibilityLabel(UntranslatedL10n.screenWitlyMessageReactMore)
    }
    
    // MARK: - What is wrong with it
    
    /// Sends again what failed.
    private var retry: (() -> Void)? {
        Self.canTryAgain(item) ? context.viewState.witlyMessageChat?.retry(item.id) : nil
    }
    
    private func tryAgain(_ retry: () -> Void) {
        guard !isChosen else { return }
        isChosen = true
        dismiss()
        retry()
    }
    
    /// What Element says about the message in the same place.
    @ViewBuilder
    private var problem: some View {
        if case .sendingFailed(.verifiedUser(let failure)) = item.properties.deliveryStatus {
            let press = { choose(.itemSendInfoTapped(itemID: item.id)) }
            WitlyBoardGroup {
                WitlyBoardRow(icon: .compound(\.errorSolid), title: Self.title(of: failure, in: context.viewState), isDanger: true, action: press)
            }
        } else if let authenticity = item.witlyVisibleEncryptionAuthenticity(ownUserID: context.viewState.ownUserID,
                                                                             isBridgedRoom: WitlyBridgeIdentity.isBridgedRoom(memberIDs: context.viewState.members.keys)) {
            Label(authenticity.message, icon: authenticity.icon, iconSize: .small, relativeTo: WitlyTokens.Fonts.note)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(authenticity.color == .red ? WitlyTokens.danger : WitlyTokens.muted)
                .padding(.horizontal, 12)
        }
    }
    
    // MARK: - Actions
    
    /// Beside each other, in two lines where a word wouldn't fit. With the largest text below each other, each as wide as the menu.
    private func quickButtons(_ buttons: [WitlyMessageMenuPlan.Button], left: WitlyEditLimit.Left?) -> some View {
        let layout = isLargeText
            ? AnyLayout(VStackLayout(spacing: WitlyTokens.Space.betweenQuickButtons))
            : AnyLayout(WitlyQuickButtonsLayout(spacing: WitlyTokens.Space.betweenQuickButtons))
        return layout {
            ForEach(buttons, id: \.self) { button in
                quickButton(button, left: left)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
    
    private func quickButton(_ button: WitlyMessageMenuPlan.Button, left: WitlyEditLimit.Left?) -> some View {
        let layout = isLargeText ? AnyLayout(HStackLayout(spacing: WitlyBoardRow.iconSpacing)) : AnyLayout(VStackLayout(spacing: 6))
        let witlys: [WitlyMessageMenuPlan.Button] = [.popular, .action(.suggestReply), .action(.makeSomething)]
        let isWitlys = witlys.contains(button)
        let isEdit = button == .action(.edit)
        let isDanger = entry(of: button)?.isDanger == true
        // precheck:ignore red-button-rest: as the red row, it takes no tap before its title can be read.
        return WitlySteadyButton(role: isDanger ? .destructive : nil) { press(button) } label: {
            layout {
                quickIcon(button)
                    // The same for all: the words start in one line, and the buttons are equally high.
                    .frame(width: max(iconSize, mascotSize), height: max(iconSize, mascotSize))
                    .accessibilityHidden(true)
                Group {
                    if isLargeText {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title(of: button))
                                .witlyTitleOfButton()
                            if let note = note(of: button, left: left) {
                                Text(note)
                                    .fontWeight(.regular)
                                    .foregroundStyle(WitlyTokens.muted)
                            }
                        }
                        .multilineTextAlignment(.leading)
                    } else {
                        WitlyWidestWord(text: title(of: button), alignment: .center)
                    }
                }
                .font(WitlyTokens.Fonts.note.weight(.semibold))
                .foregroundStyle(isDanger ? WitlyTokens.danger : isWitlys ? accent.text : WitlyTokens.ink)
            }
            .padding(.vertical, 9)
            .padding(.horizontal, isLargeText ? WitlyTokens.Space.insideTile : 3)
            .frame(maxWidth: .infinity, minHeight: isLargeText ? WitlyTokens.rowHeight : 76, maxHeight: .infinity, alignment: isLargeText ? .leading : .center)
            .background(isWitlys ? accent.tint : WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.quickButton))
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(Text(UntranslatedL10n.screenWitlyDubPopular), isEnabled: button == .popular)
        .accessibilityIdentifier(isEdit ? A11yIdentifiers.roomScreen.timelineItemActionMenuAction.edit : "")
    }
    
    @ViewBuilder
    private func quickIcon(_ button: WitlyMessageMenuPlan.Button) -> some View {
        switch button {
        case .action(.suggestReply):
            WitlyMascotView(.idea, size: mascotSize)
        case .popular:
            // As wide as the other icons.
            WitlyPopularTiles(tileHeight: iconSize / WitlyPopularTiles.width(tileHeight: 1), edge: accent.tint)
        case .action, .tryAgain:
            let entry = entry(of: button)
            CompoundIcon(entry?.icon ?? \.restart, size: .medium, relativeTo: WitlyTokens.Fonts.note)
                .foregroundStyle(entry?.isDanger == true ? WitlyTokens.danger : accent.text)
        }
    }
    
    /// Nil for what isn't one of Element's actions.
    private func entry(of button: WitlyMessageMenuPlan.Button) -> WitlyMessageMenuEntry? {
        if case .action(let action) = button {
            WitlyMessageMenuEntry(action, item: item)
        } else {
            nil
        }
    }
    
    /// Under the title, with the largest text.
    private func note(of button: WitlyMessageMenuPlan.Button, left: WitlyEditLimit.Left?) -> String? {
        guard case .action(let action) = button else { return nil }
        return entry(of: button)?.note ?? left.flatMap { Self.editNote($0, for: action) }?.witlyParts(at: dynamicTypeSize)
    }
    
    private func title(of button: WitlyMessageMenuPlan.Button) -> String {
        switch button {
        case .action(.makeSomething): UntranslatedL10n.screenWitlyCreateSheetMake
        case .action(let action): WitlyMessageMenuEntry(action, item: item).title
        case .popular: UntranslatedL10n.screenWitlyMessagePopular
        case .tryAgain: L10n.actionTryAgain
        }
    }
    
    private func press(_ button: WitlyMessageMenuPlan.Button) {
        switch button {
        case .action(let action): choose(action)
        case .popular: openPopular()
        case .tryAgain: retry.map(tryAgain)
        }
    }
    
    private func row(_ action: TimelineItemMenuAction, left: WitlyEditLimit.Left?) -> some View {
        let entry = WitlyMessageMenuEntry(action, item: item)
        let note = entry.note ?? left.flatMap { Self.editNote($0, for: action) }?.witlyParts(at: dynamicTypeSize)
        let press = { choose(action) }
        return WitlyBoardRow(icon: .compound(entry.icon), title: entry.title, note: note, isDanger: entry.isDanger, leads: false, action: press)
            .accessibilityIdentifier(action == .edit ? A11yIdentifiers.roomScreen.timelineItemActionMenuAction.edit : "")
    }
    
    /// As the tile of the card over the chat.
    private var popularRow: some View {
        WitlyBoardRow(icon: .compound(\.sticker), title: UntranslatedL10n.screenWitlyMessagePopular, spokenTitle: UntranslatedL10n.screenWitlyDubPopular,
                      leads: false, action: openPopular)
    }
    
    private func openPopular() {
        // Read now: the menu is on its way out when it is needed.
        choose { [chat] in chat?.openPopular(replyingTo: item) }
    }
    
    private func choose(_ action: TimelineItemMenuAction) {
        choose(Self.viewAction(for: action, on: item))
    }
    
    private func choose(_ action: TimelineViewAction) {
        choose { context.send(viewAction: action) }
    }
    
    /// Only the first tap counts: a second one would open a page twice.
    private func choose(_ act: @escaping @MainActor () -> Void) {
        guard !isChosen else { return }
        isChosen = true
        dismiss()
        // Otherwise we might get errors that a sheet is already presented
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            act()
        }
    }
}

/// Buttons of the same width beside each other. If one of them needs more than its share, they stand in two lines: five as three and two,
/// as in the drawing.
struct WitlyQuickButtonsLayout: Layout {
    let spacing: CGFloat
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        grid(of: subviews, in: proposal.width).sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        grid(of: subviews, in: bounds.width).placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
    
    /// - Parameter widest: what the widest button needs.
    func columns(for count: Int, widest: CGFloat, in width: CGFloat) -> Int {
        let choices = [count, (count + 1) / 2].filter { $0 > 0 }
        return choices.first { CGFloat($0) * (widest + spacing) - spacing <= width } ?? 1
    }
    
    private func grid(of subviews: Subviews, in width: CGFloat?) -> WitlyPlusGrid {
        let widest: CGFloat = subviews.map { $0.sizeThatFits(.unspecified).width.rounded(.up) }.max() ?? 0
        return .init(columns: columns(for: subviews.count, widest: widest, in: width ?? .infinity), spacing: spacing)
    }
}

extension WitlyMessageMenu {
    /// What Element's own menu sends for the same action.
    static func viewAction(for action: TimelineItemMenuAction, on item: EventBasedTimelineItemProtocol) -> TimelineViewAction {
        .handleTimelineItemMenuAction(itemID: item.id, action: action)
    }
    
    /// Not if somebody has to be verified first: the row above the others leads to that.
    static func canTryAgain(_ item: EventBasedTimelineItemProtocol) -> Bool {
        if case .sendingFailed(.unknown) = item.properties.deliveryStatus {
            true
        } else {
            false
        }
    }
    
    /// Whether it matters how many edits are left and has to be asked, which can go to the homeserver. One that wasn't edited has all
    /// of them left, most apps don't count, and once the time is over there is no edit anyway.
    static func needsEditCount(for item: EventBasedTimelineItemProtocol, actions: TimelineItemMenuActions, on platform: WitlyPlatformIdentity, at date: Date) -> Bool {
        guard item.isOutgoing, item.isRemoteMessage, item.properties.isEdited, (actions.actions + actions.secondaryActions).contains(where: \.witlyIsEdit),
              let limit = WitlyEditLimit(platform: platform), limit.edits != nil else { return false }
        return limit.left(sentAt: item.timestamp, now: date, editCount: nil) != nil
    }
    
    // MARK: - Words
    
    /// Who has to be verified before the message is sent.
    static func title(of failure: TimelineItemSendFailure.VerifiedUser, in viewState: TimelineViewState) -> String {
        let userID = failure.affectedUserIDs.first
        let name = userID.map { WitlySeenBySheet.name(of: $0, in: viewState.members) } ?? UntranslatedL10n.screenWitlySettingsBlockedUnknown
        return switch failure {
        case .hasUnsignedDevice where userID == viewState.ownUserID: L10n.screenTimelineItemMenuSendFailureYouUnsignedDevice
        case .hasUnsignedDevice: L10n.screenTimelineItemMenuSendFailureUnsignedDevice(name)
        case .changedIdentity: L10n.screenTimelineItemMenuSendFailureChangedIdentity(name)
        }
    }
    
    /// What VoiceOver says for the message: who wrote it and when as well, which the eye finds in the chat behind the menu.
    static func spokenQuote(of item: EventBasedTimelineItemProtocol) -> String {
        let name = WitlyPersonName.known(item.sender.displayName, of: item.sender.id) ?? (item.isOutgoing ? L10n.commonYou : UntranslatedL10n.screenWitlySettingsBlockedUnknown)
        return [item.sender.witlyIsBot ? nil : name, item.witlyQuote, item.timestamp.formattedTime()].compactMap(\.self)
            .joined(separator: ", ")
    }
    
    /// The line above the button Edit. Without that button, such as for a photo's caption, the row that edits says it.
    static func editLine(_ left: WitlyEditLimit.Left, for plan: WitlyMessageMenuPlan) -> String? {
        plan.quick.contains(.edit) ? text(of: left) : nil
    }
    
    /// The second line of a row that edits, such as "12 min left · 5 edits left" for "Add caption".
    static func editNote(_ left: WitlyEditLimit.Left, for action: TimelineItemMenuAction) -> String? {
        guard action.witlyIsEdit, action != .removeCaption else { return nil }
        return joined(UntranslatedL10n.screenWitlyMessageMinutes(left.minutes), left)
    }
    
    /// Such as "Edit · 12 min left · 4 edits left".
    static func text(of left: WitlyEditLimit.Left) -> String {
        joined(UntranslatedL10n.screenWitlyMessageEditMinutes(left.minutes), left)
    }
    
    private static func joined(_ minutes: String, _ left: WitlyEditLimit.Left) -> String {
        let edits = left.edits.map { $0 == 1 ? UntranslatedL10n.screenWitlyMessageEditCountOne : UntranslatedL10n.screenWitlyMessageEditCountMany($0) }
        return [minutes, edits].compactMap(\.self).joined(separator: " · ")
    }
    
    /// What the app allows, under the rows: why there is no Edit, and in Slack always. Nil if there is nothing to say.
    static func rule(for item: EventBasedTimelineItemProtocol, on platform: WitlyPlatformIdentity, isEditOver: Bool) -> String? {
        guard item.isRemoteMessage, !item.isRedacted else { return nil }
        if platform == .slack {
            return UntranslatedL10n.screenWitlyMessageEditRuleSlack
        }
        guard isEditOver, let limit = WitlyEditLimit(platform: platform) else { return nil }
        return [UntranslatedL10n.screenWitlyMessageEditRule(limit.minutes), limit.edits == 5 ? UntranslatedL10n.screenWitlyMessageEditRuleFive : nil]
            .compactMap(\.self).joined(separator: " ")
    }
    
    /// The key of the user's own reaction with this emoji. Apps differ in the sign after it that asks for its coloured form.
    static func ownReaction(_ emoji: String, in reactions: [AggregatedReaction]) -> String? {
        reactions.first { $0.isHighlighted && WitlyKeptReaction.isSame($0.key, emoji) }?.key
    }
}
