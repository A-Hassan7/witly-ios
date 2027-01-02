//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// A message as it was when it was held. The pictures stay on this iPhone, and go with the menu.
struct WitlyHeldMessage {
    let frame: CGRect
    /// Of a very long message only its end, as high as the window.
    let picture: UIImage
    /// The screen behind the menu.
    let background: UIImage?
    /// The chat without the message, where it was. It lies over `background` once the message moves, or it would show twice.
    let ground: (picture: UIImage, frame: CGRect)?
    let window: WitlyHeldMessagePlace.Window
    
    /// Whether something of it isn't where it was.
    func moves(to place: WitlyHeldMessagePlace) -> Bool {
        place.isMessageCut || abs(place.message.minY - frame.minY) > 0.5
    }
    
    /// - Parameters:
    ///   - cardHeight: with all its rows.
    ///   - moreHeight: the same for the rows behind "More", while they show. The card keeps its upper edge for them if they have room there.
    func place(cardHeight: CGFloat, moreHeight: CGFloat? = nil, hasReactions: Bool, isOutgoing: Bool, isRightToLeft: Bool, isLargestText: Bool) -> WitlyHeldMessagePlace? {
        let metrics = WitlyHeldMessageCardMetrics(windowWidth: window.size.width)
        if let moreHeight {
            let main = place(cardHeight: cardHeight, hasReactions: hasReactions, isOutgoing: isOutgoing, isRightToLeft: isRightToLeft, isLargestText: isLargestText)
            guard let main, main.card.minY + moreHeight > window.size.height - window.bottom - metrics.measures.endMargin else { return main }
            return place(cardHeight: moreHeight, hasReactions: hasReactions, isOutgoing: isOutgoing, isRightToLeft: isRightToLeft, isLargestText: isLargestText) ?? main
        }
        return .init(message: frame, reactionsWidth: hasReactions ? metrics.reactionsWidth : nil,
                     card: .init(width: WitlyHeldMessageCardMetrics.width, height: cardHeight, leastHeight: metrics.leastHeight),
                     isOutgoing: isOutgoing, isRightToLeft: isRightToLeft, isLargestText: isLargestText, measures: metrics.measures, window: window)
    }
}

/// The held message over the blurred chat, with its reactions above it and the card below.
struct WitlyHeldMessageLayer: View {
    let item: EventBasedTimelineItemProtocol
    let actions: TimelineItemMenuActions
    let held: WitlyHeldMessage
    let hasPopular: Bool
    let slide: WitlyMenuSlide
    let onChoose: (WitlyHeldMessageChoice) -> Void
    let onClose: () -> Void
    
    @EnvironmentObject private var context: TimelineViewModel.Context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    
    @State private var openedAt = Date.now
    @State private var isShown = false
    /// Nil until they are counted.
    @State private var editCount: Int?
    /// Nil until it is measured.
    @State private var cardHeight: CGFloat?
    @State private var moreHeight: CGFloat?
    @State private var page = WitlyHeldMessageCard.Page.main
    
    private var metrics: WitlyHeldMessageCardMetrics {
        .init(windowWidth: held.window.size.width)
    }
    
    private var platform: WitlyPlatformIdentity {
        context.viewState.witlyMessageChat?.platform() ?? .unknown
    }
    
    /// Towards which the reactions and the card are smaller before they have grown.
    private var side: HorizontalAlignment {
        item.isOutgoing == (layoutDirection == .leftToRight) ? .trailing : .leading
    }
    
    var body: some View {
        GeometryReader { geometry in
            // The minutes go down while it is open. The clock of who sent it can be ahead.
            SwiftUI.TimelineView(.periodic(from: min(item.timestamp, openedAt), by: 60)) { time in
                layers(at: max(time.date, openedAt))
            }
            // Turned, or in another window: nothing is where it was.
            .onChange(of: geometry.size) { onClose() }
        }
        .ignoresSafeArea()
        // Everything has its place from the left. What is in it goes by the language again.
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { isShown = true }
        .accessibilityAction(.escape, onClose)
        .onChange(of: WitlyOpenedPages.shared.count) { onClose() }
        .presentationBackground(.clear)
        .task {
            guard WitlyMessageMenu.needsEditCount(for: item, actions: actions, on: platform, at: .now), let eventID = item.id.eventID else { return }
            editCount = await context.viewState.witlyMessageChat?.editCount(eventID)
        }
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private func layers(at date: Date) -> some View {
        let limit: WitlyEditLimit? = item.isOutgoing && item.isRemoteMessage ? .init(platform: platform) : nil
        let left = limit?.left(sentAt: item.timestamp, now: date, editCount: item.properties.isEdited ? editCount : 0)
        let plan = WitlyHeldMessagePlan(actions: actions, item: item, canEdit: limit == nil || left != nil,
                                        canDelete: WitlyDeleteLimit.allowsDeleting(item, on: platform, at: date), hasPopular: hasPopular)
        let rows = cardRows(of: plan, left: left)
        let place = held.place(cardHeight: cardHeight ?? metrics.height(tiles: plan.tiles.count, rows: rows.count),
                               moreHeight: page == .more ? moreHeight ?? metrics.height(tiles: 0, rows: plan.more.count + 1) : nil,
                               hasReactions: !actions.reactions.isEmpty,
                               isOutgoing: item.isOutgoing, isRightToLeft: layoutDirection == .rightToLeft, isLargestText: false)
        
        ZStack(alignment: .topLeading) {
            background(hidesMessage: place.map(held.moves) ?? false)
            backdrop
            if let place {
                if let reactions = place.reactions {
                    WitlyHeldMessageReactions(item: item, hasShadow: !place.isMessageCut, onChoose: onChoose)
                        .frame(width: reactions.width, height: reactions.height)
                        .environment(\.layoutDirection, layoutDirection)
                        .modifier(growing(from: .init(horizontal: side, vertical: .bottom)))
                        .offset(x: reactions.minX, y: reactions.minY)
                }
                message(place)
                WitlyHeldMessageCard(plan: plan, rows: rows, more: plan.more.map { row($0, left: left) }, metrics: metrics, slide: slide,
                                     maxHeight: { maxHeight(of: $0, at: place) }, page: $page, height: $cardHeight, moreHeight: $moreHeight, onChoose: onChoose)
                    .environment(\.layoutDirection, layoutDirection)
                    .modifier(growing(from: .init(horizontal: side, vertical: .top)))
                    .offset(x: place.card.minX, y: place.card.minY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    
    private func background(hidesMessage: Bool) -> some View {
        ZStack {
            if let picture = held.background {
                Image(uiImage: picture)
                    .resizable()
                    .overlay(alignment: .topLeading) {
                        if hidesMessage, let ground = held.ground {
                            Image(uiImage: ground.picture)
                                .offset(x: ground.frame.minX, y: ground.frame.minY)
                        }
                    }
                    .blur(radius: 3, opaque: true)
            } else {
                Rectangle().fill(.ultraThinMaterial)
            }
            WitlyTokens.heldMessageScrim
        }
        .opacity(isShown ? 1 : 0)
        .animation(WitlyTokens.Motion.menu, value: isShown)
        .accessibilityHidden(true)
    }
    
    private var backdrop: some View {
        Button(action: onClose) { Color.clear.contentShape(.rect) }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            // It is as large as the screen, and must not lie over the rows for VoiceOver. The message has "Close" as an action.
            .accessibilityHidden(true)
    }
    
    /// Held by its end, which stays beside the card where the message is cut.
    private func message(_ place: WitlyHeldMessagePlace) -> some View {
        let isInPlace = isShown || reduceMotion
        let height = isInPlace ? place.message.height : held.picture.size.height
        let end = isInPlace ? place.message.maxY : held.frame.maxY
        return picture
            .frame(height: height, alignment: .bottom)
            .clipped()
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: place.isMessageCut ? metrics.measures.fadeHeight : 0)
                    Color.black
                }
            }
            .accessibilityHidden(true)
            .overlay {
                // For VoiceOver a picture is as large as all of it, also where it is cut, and would lie over the reactions.
                Color.clear
                    .accessibilityElement()
                    .accessibilityLabel(WitlyMessageMenu.spokenQuote(of: item))
                    .accessibilityAction(named: L10n.actionClose, onClose)
                    .accessibilityIdentifier("witly-held_message")
            }
            .opacity(isShown || !reduceMotion ? 1 : 0)
            .offset(x: place.message.minX, y: end - height)
            .animation(WitlyTokens.Motion.cardRoom, value: isShown)
            .allowsHitTesting(false)
    }
    
    /// A photo or a map reaches to the edge, so what is left of the sender's picture stays there.
    private var fillsBubble: Bool {
        switch item {
        case is ImageRoomTimelineItem, is VideoRoomTimelineItem, is StickerRoomTimelineItem, is LocationRoomTimelineItem, is LiveLocationRoomTimelineItem: true
        default: false
        }
    }
    
    /// In the shape of its bubble. In a group the picture of who wrote it reaches over a corner.
    @ViewBuilder
    private var picture: some View {
        let picture = Image(uiImage: held.picture)
        if let bubble = WitlyBubble(isOutgoing: item.isOutgoing) {
            picture
                .overlay(alignment: .topLeading) {
                    // As much as is free above the words.
                    if !item.isOutgoing, !fillsBubble {
                        Color.compound._bgBubbleIncoming.frame(width: 20, height: 10)
                    }
                }
                .clipShape(bubble.shape)
                .environment(\.layoutDirection, layoutDirection)
        } else {
            picture
        }
    }
    
    private func growing(from anchor: Alignment) -> some ViewModifier {
        WitlyHeldMessageGrowth(isShown: isShown, anchor: .init(x: anchor.horizontal == .leading ? 0 : 1, y: anchor.vertical == .top ? 0 : 1),
                               reduceMotion: reduceMotion)
    }
    
    /// The card keeps its upper edge when the rows behind "More" need more room, or has moved up for them.
    private func maxHeight(of page: WitlyHeldMessageCard.Page, at place: WitlyHeldMessagePlace) -> CGFloat {
        switch page {
        case .main: place.card.height
        case .more: held.window.size.height - held.window.bottom - metrics.measures.endMargin - place.card.minY
        }
    }
    
    // MARK: - Rows
    
    /// Beside Edit: the last edit that Instagram takes, else the minutes. Never both.
    static func note(_ left: WitlyEditLimit.Left) -> String {
        left.edits == 1 ? UntranslatedL10n.screenWitlyMessageEditCountOne : UntranslatedL10n.screenWitlyMessageMinutes(left.minutes)
    }
    
    private func cardRows(of plan: WitlyHeldMessagePlan, left: WitlyEditLimit.Left?) -> [WitlyHeldMessageRow] {
        var rows = plan.rows.map { row($0, left: left) }
        if !plan.more.isEmpty {
            // What deletes stays the last.
            let end = rows.firstIndex(where: \.isDanger) ?? rows.count
            rows.insert(.init(id: .more, icon: \.overflowHorizontal, title: UntranslatedL10n.screenWitlyDubMore), at: end)
        }
        if case .sendingFailed(.verifiedUser(let failure)) = item.properties.deliveryStatus {
            rows.insert(.init(id: .sendInfo, icon: \.errorSolid, title: WitlyMessageMenu.title(of: failure, in: context.viewState), isDanger: true), at: 0)
        } else if WitlyMessageMenu.canTryAgain(item), context.viewState.witlyMessageChat?.retry(item.id) != nil {
            rows.insert(.init(id: .tryAgain, icon: \.restart, title: L10n.actionTryAgain), at: 0)
        }
        return rows
    }
    
    private func row(_ action: TimelineItemMenuAction, left: WitlyEditLimit.Left?) -> WitlyHeldMessageRow {
        let entry = WitlyMessageMenuEntry(action, item: item)
        let note = action.witlyIsEdit && action != .removeCaption ? left.map(Self.note) : nil
        return .init(id: .action(action), icon: entry.icon, title: entry.title, note: note, hint: entry.note, isDanger: entry.isDanger)
    }
}

/// Out of the side of the message. With Reduce Motion it only fades.
private struct WitlyHeldMessageGrowth: ViewModifier {
    let isShown: Bool
    let anchor: UnitPoint
    let reduceMotion: Bool
    
    func body(content: Content) -> some View {
        content
            .scaleEffect(isShown || reduceMotion ? 1 : 0.6, anchor: anchor)
            .opacity(isShown ? 1 : 0)
            .animation(WitlyTokens.Motion.menu, value: isShown)
    }
}

/// The reactions of the drawing and "+", in a row as high as the drawing's with any text size.
private struct WitlyHeldMessageReactions: View {
    @Environment(\.witlyAccent) private var accent
    
    let item: EventBasedTimelineItemProtocol
    /// A cut message fades out right below it, and the shadow would show through as a dark band.
    let hasShadow: Bool
    let onChoose: (WitlyHeldMessageChoice) -> Void
    
    var body: some View {
        HStack(spacing: 0) {
            ForEach(WitlyMessageMenu.reactions, id: \.self) { emoji in
                let mine = WitlyMessageMenu.ownReaction(emoji, in: item.properties.reactions)
                button(mine == nil ? L10n.a11yAddReaction(emoji) : L10n.a11yRemoveReaction(emoji), ground: mine == nil ? .clear : accent.tint) {
                    onChoose(.reaction(mine ?? emoji))
                } label: {
                    Text(emoji).font(.system(size: 26))
                }
            }
            button(UntranslatedL10n.screenWitlyMessageReactMore, ground: WitlyTokens.soft) {
                onChoose(.moreReactions)
            } label: {
                CompoundIcon(\.plus, size: .custom(22), relativeTo: WitlyTokens.Fonts.body)
                    .foregroundStyle(accent.text)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxHeight: .infinity)
        .dynamicTypeSize(.large)
        .background { WitlyMenuSurface(radius: 25, hasShadow: hasShadow) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("witly-held_message-reactions")
    }
    
    private func button(_ name: String, ground: Color, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            label()
                .frame(width: 40, height: 40)
                .background(ground, in: .circle)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(name)
    }
}
