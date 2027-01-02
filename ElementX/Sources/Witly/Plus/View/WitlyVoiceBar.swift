//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import DSWaveformImage
import DSWaveformImageViews
import SwiftUI

extension EnvironmentValues {
    /// Whether this part of Element's message field lies under our bar for a voice message now.
    @Entry var witlyIsUnderVoiceBar = false
}

extension View {
    /// Puts the new bar for a voice message in place of Element's. Element's field is taken out meanwhile, and with it the
    /// keyboard. What was typed is in the view model, and it all comes back after the bar.
    func witlyVoiceBar(_ context: ComposerToolbarViewModel.Context) -> some View {
        modifier(WitlyVoiceBarModifier(context: context))
    }
    
    /// On each part beside Element's text: only its place is left under our bar, or VoiceOver could find it there.
    func witlyGivesWayToVoiceBar() -> some View {
        modifier(WitlyGivesWayToVoiceBar())
    }
    
    /// Gives the cursor, and so the keyboard, back to Element's field, which is a new one after our bar.
    /// - Parameters:
    ///   - cursor: Of the field.
    ///   - comesBack: Whether the field had the cursor before the bar, or needs it now for a reply or an edit.
    func witlyCursorAfterVoiceBar(_ cursor: FocusState<Bool>.Binding, comesBack: Bool) -> some View {
        modifier(WitlyCursorAfterVoiceBar(cursor: cursor, comesBack: comesBack))
    }
}

/// Where the cursor was before our bar took the place of the field.
nonisolated struct WitlyCursorBeforeVoiceBar: Equatable {
    let text: String
    let range: NSRange
    
    /// Nil for another text, such as that of a message that is edited now. The cursor belongs at its end.
    func range(in newText: String) -> NSRange? {
        newText == text && NSMaxRange(range) <= (newText as NSString).length ? range : nil
    }
}

private struct WitlyCursorAfterVoiceBar: ViewModifier {
    @Environment(\.witlyIsUnderVoiceBar) private var isUnderVoiceBar
    
    let cursor: FocusState<Bool>.Binding
    let comesBack: Bool
    
    func body(content: Content) -> some View {
        content.onChange(of: isUnderVoiceBar) {
            if isUnderVoiceBar {
                cursor.wrappedValue = false
            } else if comesBack {
                // The new field isn't on the screen yet.
                Task { cursor.wrappedValue = true }
            }
        }
    }
}

private struct WitlyGivesWayToVoiceBar: ViewModifier {
    @Environment(\.witlyIsUnderVoiceBar) private var isUnderVoiceBar
    
    func body(content: Content) -> some View {
        content.witlyKeepsPlace(when: isUnderVoiceBar)
    }
}

private struct WitlyVoiceBarModifier: ViewModifier {
    @ObservedObject var context: ComposerToolbarViewModel.Context
    
    @Environment(\.witlyShowsPlusMenu) private var isNew
    
    func body(content: Content) -> some View {
        if isNew {
            let isShown = context.viewState.isVoiceMessageModeActivated
            WitlyVoiceBarPlace {
                // Its parts take themselves out, or VoiceOver could find them.
                content
                    .environment(\.witlyIsUnderVoiceBar, isShown)
                    .opacity(isShown ? 0 : 1)
                    .allowsHitTesting(!isShown)
                if isShown {
                    WitlyVoiceBar(context: context)
                }
            }
        } else {
            content
        }
    }
}

/// As large as the bar while it shows, and both at the bottom. Element's isn't counted: with the largest text it is wider than the
/// screen, and would take the bar along.
private struct WitlyVoiceBarPlace: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.last?.sizeThatFits(proposal) ?? .zero
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let bottom = CGPoint(x: bounds.midX, y: bounds.maxY)
        for subview in subviews {
            subview.place(at: bottom, anchor: .bottom, proposal: proposal)
        }
    }
}

/// What the buttons of the bar do. Element sends only a recording that was stopped, so while it records, send stops it first.
@Observable
final class WitlyVoiceSending {
    private enum Step {
        case ready
        /// Send was tapped while it recorded.
        case waiting
        /// Element was told to send it. That takes a moment to show, and until then another tap would send it twice.
        case sent
        case uploading
    }
    
    private var step = Step.ready
    
    var isBusy: Bool {
        step != .ready
    }
    
    /// Element was told, but it doesn't show yet.
    var isSent: Bool {
        step == .sent
    }
    
    func send(in mode: ComposerMode) -> ComposerToolbarViewAction? {
        guard step == .ready else { return nil }
        switch mode {
        case .recordVoiceMessage:
            step = .waiting
            return .voiceMessage(.stopRecording)
        case .previewVoiceMessage(_, _, isUploading: false):
            step = .sent
            return .sendMessage
        default:
            return nil
        }
    }
    
    /// Also when recording or sending failed: nothing waits then, and it can be sent again by hand.
    func modeChanged(to mode: ComposerMode) -> ComposerToolbarViewAction? {
        switch (step, mode) {
        case (.waiting, .recordVoiceMessage), (.sent, .previewVoiceMessage(_, _, isUploading: false)):
            return nil
        case (.waiting, _):
            step = .ready
            return send(in: mode)
        case (_, .previewVoiceMessage(_, _, isUploading: true)):
            step = .uploading
            return nil
        default:
            step = .ready
            return nil
        }
    }
    
    /// So that it can be sent again if it failed without a change of mode. Element makes none if the recording is gone, and if it fails
    /// at once, "uploading" is over before SwiftUI has seen it.
    func openIfNothingHappens(after limit: Duration = .seconds(1), mode: () -> ComposerMode) async {
        while isSent {
            try? await Task.sleep(for: limit)
            guard !Task.isCancelled, isSent else { return }
            // It is being sent, and this bar only hasn't seen it yet.
            if case .previewVoiceMessage(_, _, isUploading: true) = mode() {
                continue
            }
            step = .ready
        }
    }
    
    func discard() -> ComposerToolbarViewAction {
        step = .ready
        return .voiceMessage(.deleteRecording)
    }
}

/// Bin, stop or play, wave, time, send. `WitlyVoiceBarLayout` places them.
struct WitlyVoiceBar: View {
    @ObservedObject var context: ComposerToolbarViewModel.Context
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var sending = WitlyVoiceSending()
    
    private var isBusy: Bool {
        sending.isBusy || context.viewState.isUploading
    }
    
    private var quoteStyle: WitlyVoiceQuoteStyle {
        .init(textSize: dynamicTypeSize, isOnItsSide: verticalSizeClass == .compact)
    }
    
    var body: some View {
        WitlyVoiceBarLayout(stacksWithReply: quoteStyle == .wideBox) {
            RoundedRectangle(cornerRadius: 25)
                .fill(WitlyTokens.Chat.field)
                .accessibilityHidden(true)
                .layoutValue(key: WitlyVoiceBarPart.self, value: .field)
            
            WitlyVoiceButton(icon: \.delete, title: UntranslatedL10n.screenWitlyChatVoiceDiscard, color: WitlyTokens.danger) {
                context.send(viewAction: sending.discard())
            }
            .accessibilityIdentifier(WitlyPlusA11yIdentifiers.discardVoice)
            .disabled(context.viewState.isUploading)
            .layoutValue(key: WitlyVoiceBarPart.self, value: .bin)
            
            if let reply = context.viewState.voiceMessageReply {
                quote(reply.replyDetails)
                    .disabled(isBusy)
                    .layoutValue(key: WitlyVoiceBarPart.self, value: .reply)
            }
            
            track
            
            // precheck:ignore steady-buttons: beside the message field and outside of the ScrollView, where a drag scrolls nothing (§13)
            WitlyVoiceButton(icon: \.sendSolid, title: UntranslatedL10n.screenWitlyChatVoiceSend, color: accent.onFill, fill: accent.fill, isBusy: isBusy) {
                if let action = sending.send(in: context.viewState.composerMode) {
                    context.send(viewAction: action)
                }
            }
            .accessibilityIdentifier(WitlyPlusA11yIdentifiers.sendVoice)
            .disabled(isBusy)
            .witlyEndOfFieldPlace(isInVoiceBar: true)
            .layoutValue(key: WitlyVoiceBarPart.self, value: .send)
        }
        .onChange(of: context.viewState.composerMode) { _, mode in
            if let action = sending.modeChanged(to: mode) {
                context.send(viewAction: action)
            }
        }
        .task(id: sending.isSent) {
            await sending.openIfNothingHappens { context.viewState.composerMode }
        }
    }
    
    @ViewBuilder
    private func quote(_ details: TimelineItemReplyDetails) -> some View {
        if quoteStyle == .line {
            WitlyVoiceQuote(details: details) {
                context.send(viewAction: .cancelReply)
            }
        } else {
            MessageComposerReplyHeader(replyDetails: details) {
                context.send(viewAction: .cancelReply)
            }
            .padding(.horizontal, 16)
        }
    }
    
    @ViewBuilder
    private var track: some View {
        switch context.viewState.composerMode {
        case .recordVoiceMessage(let state):
            WitlyVoiceRecordingTrack(recorder: state, isBusy: isBusy) {
                context.send(viewAction: .voiceMessage(.stopRecording))
            }
        case .previewVoiceMessage(let state, let waveform, _):
            WitlyVoiceReviewTrack(player: state, waveform: waveform, isBusy: isBusy) { action in
                context.send(viewAction: .voiceMessage(action))
            }
        default:
            EmptyView()
        }
    }
}

/// How the message that is answered stands in the bar.
enum WitlyVoiceQuoteStyle {
    /// Element's, with two lines of the message.
    case box
    /// The same over the whole width, as the text is so large that little of it would fit beside bin and send.
    case wideBox
    /// On one line: on its side, an iPhone has little room above the keyboard.
    case line
    
    init(textSize: DynamicTypeSize, isOnItsSide: Bool) {
        if isOnItsSide, textSize.isAccessibilitySize {
            self = .line
        } else if textSize >= .accessibility4 {
            self = .wideBox
        } else {
            self = .box
        }
    }
}

private struct WitlyVoiceQuote: View {
    let details: TimelineItemReplyDetails
    let onCancel: () -> Void
    
    @EnvironmentObject private var timeline: TimelineViewModel.Context
    
    var body: some View {
        if case .loaded(let sender, _, let content) = details {
            let words = WitlyVoiceQuoteLine.words(of: content)
            WitlyVoiceQuoteLine(name: sender.witlyIsBot ? nil : sender.disambiguatedDisplayName ?? sender.id,
                                text: timeline.viewState.buildMessagePreview(formattedBody: words.formatted, plainBody: words.plain),
                                onCancel: onCancel)
        } else {
            WitlyVoiceQuoteLine(name: nil, text: L10n.commonLoading, onCancel: onCancel)
        }
    }
}

/// The name in bold and then the message, as far as it fits.
struct WitlyVoiceQuoteLine: View {
    let name: String?
    let text: String
    let onCancel: () -> Void
    
    var body: some View {
        HStack(spacing: 4) {
            Text(line)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(spokenText)
            Button(action: onCancel) {
                CompoundIcon(\.close, size: .small, relativeTo: WitlyTokens.Fonts.note)
                    .foregroundStyle(.compound.iconTertiary)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.actionClose)
        }
        .padding(.leading, 12)
        .background(.compound.bgCanvasDefault, in: .rect(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(.compound.separatorPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }
    
    private var oneLineText: String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
    
    private var spokenText: String {
        guard let name else { return text }
        return L10n.commonInReplyTo(name) + ", " + text
    }
    
    private var line: AttributedString {
        var message = AttributedString(oneLineText)
        message.swiftUI.font = Font.compound.bodyMD
        message.swiftUI.foregroundColor = Color.compound.textSecondary
        guard let name else { return message }
        var bold = AttributedString(name + " ")
        bold.swiftUI.font = Font.compound.bodyMDSemibold
        bold.swiftUI.foregroundColor = Color.compound.textPrimary
        return bold + message
    }
    
    /// The same words as in Element's `TimelineReplyView`.
    static func words(of content: TimelineEventContent) -> (plain: String, formatted: AttributedString?) {
        switch content {
        case .message(let message): words(of: message)
        case .poll(let question): (question, nil)
        case .liveLocation: (L10n.commonSharedLiveLocation, nil)
        case .redacted: (L10n.commonMessageRemoved, nil)
        }
    }
    
    private static func words(of message: EventBasedMessageTimelineItemContentType) -> (plain: String, formatted: AttributedString?) {
        switch message {
        case .text(let content): return (content.body, content.formattedBody)
        case .emote(let content): return (content.body, content.formattedBody)
        case .notice(let content): return (content.body, content.formattedBody)
        case .audio(let content): return (content.caption ?? content.filename, content.formattedCaption)
        case .file(let content): return (content.caption ?? content.filename, content.formattedCaption)
        case .image(let content): return (content.caption ?? content.filename, content.formattedCaption)
        case .video(let content): return (content.caption ?? content.filename, content.formattedCaption)
        case .voice: return (L10n.commonVoiceMessage, nil)
        case .location: return (L10n.commonSharedLocation, nil)
        case .gallery(let content):
            if let caption = content.caption, !caption.isBlank {
                return (caption, content.formattedCaption)
            }
            let count = content.items.count
            let isMedia = content.items.allSatisfy { $0.isImage || $0.isVideo }
            return (isMedia ? L10n.commonGalleryReplyMediaItems(count) : L10n.commonGalleryReplyAttachments(count), nil)
        }
    }
}

// Each track is three parts of the bar, not one view: the bar places them on one line or on two.

private struct WitlyVoiceRecordingTrack: View {
    @ObservedObject var recorder: AudioRecorderState
    let isBusy: Bool
    let onStop: () -> Void
    
    var body: some View {
        WitlyVoiceButton(icon: \.stopSolid, title: UntranslatedL10n.screenWitlyChatVoiceStop, color: WitlyTokens.danger, action: onStop)
            .accessibilityIdentifier(WitlyPlusA11yIdentifiers.stopVoice)
            .disabled(isBusy)
            .layoutValue(key: WitlyVoiceBarPart.self, value: .button)
        WitlyVoiceWave(source: .data(recorder.waveformSamples), progress: 1, showsSilence: false)
            .accessibilityHidden(true)
            .layoutValue(key: WitlyVoiceBarPart.self, value: .wave)
        WitlyVoiceTime(seconds: recorder.duration)
            .layoutValue(key: WitlyVoiceBarPart.self, value: .time)
    }
}

struct WitlyVoiceReviewTrack: View {
    @ObservedObject var player: AudioPlayerState
    let waveform: WaveformSource
    let isBusy: Bool
    let onAction: (ComposerToolbarVoiceMessageAction) -> Void
    
    @Environment(\.witlyAccent) private var accent
    @GestureState private var isDragging = false
    
    private let lineWidth: CGFloat = 3
    
    private var isPlaying: Bool {
        player.playbackState == .playing
    }
    
    /// The whole length until it plays.
    private var seconds: TimeInterval {
        let isStarted = player.progress > 0
        return isStarted ? player.duration * player.progress : player.duration
    }
    
    var body: some View {
        WitlyVoiceButton(icon: isPlaying ? \.pauseSolid : \.playSolid,
                         title: isPlaying ? UntranslatedL10n.screenWitlyChatVoicePause : UntranslatedL10n.screenWitlyChatVoicePlay,
                         color: WitlyTokens.ink,
                         isBusy: player.playerButtonPlaybackState == .loading) {
            onAction(isPlaying ? .pausePlayback : .startPlayback)
        }
        .accessibilityIdentifier(WitlyPlusA11yIdentifiers.playVoice)
        .disabled(isBusy)
        .layoutValue(key: WitlyVoiceBarPart.self, value: .button)
        wave
            .onChange(of: isDragging) { _, isDragging in
                onAction(.scrubPlayback(scrubbing: isDragging))
            }
            .disabled(isBusy)
            .accessibilityHidden(true)
            .layoutValue(key: WitlyVoiceBarPart.self, value: .wave)
        WitlyVoiceTime(seconds: seconds)
            .layoutValue(key: WitlyVoiceBarPart.self, value: .time)
    }
    
    /// Element's `waveformInteraction` has a line of its own colour, which grows out of the bar with the text.
    private var wave: some View {
        GeometryReader { geometry in
            WitlyVoiceWave(source: waveform, progress: player.progress, showsSilence: true)
                .overlay(alignment: .leading) {
                    if player.showProgressIndicator {
                        accent.text
                            .frame(width: lineWidth)
                            .offset(x: lineOffset(in: geometry.size.width))
                    }
                }
                .contentShape(.rect)
                .gesture(DragGesture()
                    .updating($isDragging) { _, isDragging, _ in isDragging = true }
                    .onChanged { seek(to: $0.location.x, width: geometry.size.width) })
                .gesture(SpatialTapGesture()
                    .onEnded { seek(to: $0.location.x, width: geometry.size.width) })
        }
        .animation(nil, value: player.progress)
    }
    
    private func lineOffset(in width: CGFloat) -> CGFloat {
        let place: CGFloat = width * player.progress - lineWidth / 2
        return max(0, min(place, width - lineWidth))
    }
    
    private func seek(to x: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        onAction(.seekPlayback(progress: Self.progress(at: x, width: width)))
    }
    
    /// Never quite 0, as that means that it hasn't played: at the left end the line would go, and the time jump to the whole length.
    static func progress(at x: CGFloat, width: CGFloat) -> Double {
        let place = Double(x / width)
        return max(0.001, min(place, 1))
    }
}

struct WitlyVoiceTime: View {
    let seconds: TimeInterval
    
    private var time: String {
        let pattern = Duration.TimeFormatStyle.Pattern.minuteSecond(padMinuteToLength: 2, fractionalSecondsLength: 0, roundFractionalSeconds: .down)
        return Duration.seconds(seconds).formatted(.time(pattern: pattern))
    }
    
    var body: some View {
        Text(time)
            .font(WitlyTokens.Fonts.note.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(WitlyTokens.ink)
            .lineLimit(1)
            .fixedSize()
    }
}

/// What the bar is made of, for its layout.
nonisolated enum WitlyVoiceBarPart: LayoutValueKey {
    case field
    case reply
    case button
    case wave
    case time
    case bin
    case send
    
    static let defaultValue: WitlyVoiceBarPart? = nil
}

/// All on one line. If the wave would get too narrow there, the field takes the first line, and the bin, the time and send the second.
struct WitlyVoiceBarLayout: Layout {
    /// Two lines whenever a message is answered.
    var stacksWithReply = false
    
    static let narrowestWave: CGFloat = 64
    static let waveHeight: CGFloat = 36
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: .init(width: 320, height: 0)).width
        let bottoms: [CGFloat] = frames(of: subviews, width: width).values.map(\.maxY)
        return .init(width: width, height: bottoms.max() ?? 0)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = frames(of: subviews, width: bounds.width)
        for subview in subviews {
            guard let part = subview[WitlyVoiceBarPart.self], let frame = frames[part] else { continue }
            let origin = CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY)
            subview.place(at: origin, proposal: ProposedViewSize(frame.size))
        }
    }
    
    private func frames(of subviews: Subviews, width: CGFloat) -> [WitlyVoiceBarPart: CGRect] {
        var sizes = [WitlyVoiceBarPart: CGSize]()
        var reply: LayoutSubview?
        for subview in subviews {
            switch subview[WitlyVoiceBarPart.self] {
            case .reply: reply = subview
            case .button: sizes[.button] = subview.sizeThatFits(.unspecified)
            case .time: sizes[.time] = subview.sizeThatFits(.unspecified)
            case .bin: sizes[.bin] = subview.sizeThatFits(.unspecified)
            case .send: sizes[.send] = subview.sizeThatFits(.unspecified)
            case .field, .wave, nil: break
            }
        }
        return Self.frames(width: width, sizes: sizes, stacks: stacksWithReply && reply != nil) { fieldWidth in
            reply?.sizeThatFits(.init(width: fieldWidth, height: nil)).height ?? 0
        }
    }
    
    /// - Parameters:
    ///   - sizes: of the button, the time, the bin and send. The others take what is left.
    ///   - stacks: two lines, even if one is wide enough.
    ///   - replyHeight: of the message that is answered, for the width of the field. 0 without one.
    static func frames(width: CGFloat, sizes: [WitlyVoiceBarPart: CGSize], stacks: Bool = false,
                       replyHeight: (CGFloat) -> CGFloat) -> [WitlyVoiceBarPart: CGRect] {
        let button: CGSize = sizes[.button] ?? .zero
        let time: CGSize = sizes[.time] ?? .zero
        let buttons: CGFloat = (sizes[.bin] ?? .zero).width + (sizes[.send] ?? .zero).width
        // 4 beside each button. Between the wave and the time it is 10, and after the time 13.
        let field: CGFloat = width - buttons - 8
        let taken: CGFloat = button.width + time.width + 27
        let wave: CGFloat = field - taken
        if wave >= narrowestWave, !stacks {
            return oneLine(width: width, field: field, wave: wave, sizes: sizes, reply: replyHeight(field))
        }
        // The message field has 12 at the sides, and two lines have 16.
        let wideField: CGFloat = max(0, width - 8)
        return twoLines(width: width, field: wideField, sizes: sizes, reply: replyHeight(wideField))
    }
    
    /// Bin, the field with everything else, send.
    private static func oneLine(width: CGFloat, field: CGFloat, wave: CGFloat, sizes: [WitlyVoiceBarPart: CGSize], reply: CGFloat) -> [WitlyVoiceBarPart: CGRect] {
        let button: CGSize = sizes[.button] ?? .zero
        let time: CGSize = sizes[.time] ?? .zero
        let bin: CGSize = sizes[.bin] ?? .zero
        let send: CGSize = sizes[.send] ?? .zero
        let track: CGFloat = max(button.height, waveHeight, time.height)
        let fieldHeight: CGFloat = reply + track
        // The buttons stand at the bottom, beside the wave.
        let line: CGFloat = max(bin.height, send.height)
        let height: CGFloat = max(fieldHeight, line)
        let fieldX: CGFloat = bin.width + 4
        let fieldY: CGFloat = height - fieldHeight
        let trackMiddle: CGFloat = height - track / 2
        let lineMiddle: CGFloat = height - line / 2
        let waveX: CGFloat = fieldX + button.width + 4
        return [
            .field: CGRect(x: fieldX, y: fieldY, width: field, height: fieldHeight),
            .reply: CGRect(x: fieldX, y: fieldY, width: field, height: reply),
            .button: frame(x: fieldX, middle: trackMiddle, size: button),
            .wave: frame(x: waveX, middle: trackMiddle, size: CGSize(width: wave, height: waveHeight)),
            .time: frame(x: waveX + wave + 10, middle: trackMiddle, size: time),
            .bin: frame(x: 0, middle: lineMiddle, size: bin),
            .send: frame(x: width - send.width, middle: lineMiddle, size: send)
        ]
    }
    
    /// The field over the whole width, and below it bin, time and send.
    private static func twoLines(width: CGFloat, field: CGFloat, sizes: [WitlyVoiceBarPart: CGSize], reply: CGFloat) -> [WitlyVoiceBarPart: CGRect] {
        let button: CGSize = sizes[.button] ?? .zero
        let time: CGSize = sizes[.time] ?? .zero
        let bin: CGSize = sizes[.bin] ?? .zero
        let send: CGSize = sizes[.send] ?? .zero
        let inset: CGFloat = 4
        let track: CGFloat = max(button.height, waveHeight)
        let fieldHeight: CGFloat = reply + track
        let trackMiddle: CGFloat = reply + track / 2
        let line: CGFloat = max(bin.height, send.height, time.height)
        let lineMiddle: CGFloat = fieldHeight + 8 + line / 2
        let wave: CGFloat = max(0, field - button.width - 20)
        let timeX: CGFloat = (width - time.width) / 2
        return [
            .field: CGRect(x: inset, y: 0, width: field, height: fieldHeight),
            .reply: CGRect(x: inset, y: 0, width: field, height: reply),
            .button: frame(x: inset, middle: trackMiddle, size: button),
            .wave: frame(x: inset + button.width + 4, middle: trackMiddle, size: CGSize(width: wave, height: waveHeight)),
            .time: frame(x: timeX, middle: lineMiddle, size: time),
            .bin: frame(x: inset, middle: lineMiddle, size: bin),
            .send: frame(x: width - inset - send.width, middle: lineMiddle, size: send)
        ]
    }
    
    private static func frame(x: CGFloat, middle: CGFloat, size: CGSize) -> CGRect {
        CGRect(x: x, y: middle - size.height / 2, width: size.width, height: size.height)
    }
}

private struct WitlyVoiceWave: View {
    let source: WaveformSource
    let progress: Double
    let showsSilence: Bool
    
    @Environment(\.witlyAccent) private var accent
    
    /// Black, as only its shape is used.
    private let configuration = Waveform.Configuration(style: .striped(.init(color: .black, width: 2, spacing: 2)), verticalScalingFactor: 1)
    
    var body: some View {
        wave
            .progressMask(progress: progress, trackColor: accent.text, backgroundTrackColor: accent.text.opacity(0.3))
    }
    
    @ViewBuilder
    private var wave: some View {
        switch source {
        case .url(let url):
            WaveformView(audioURL: url, configuration: configuration)
        case .data(let samples):
            WaveformLiveCanvas(samples: samples, configuration: configuration, shouldDrawSilencePadding: showsSilence)
        }
    }
}

/// Round, and at least as large as a finger. It grows with the text, but not so far that the bar has no room left.
struct WitlyVoiceButton: View {
    let icon: KeyPath<CompoundIcons, Image>
    let title: String
    let color: Color
    var fill: Color?
    var isBusy = false
    let action: () -> Void
    
    @ScaledMetric private var scaledSize = WitlyTokens.tapSize
    
    var body: some View {
        let size = min(max(scaledSize, WitlyTokens.tapSize), 52)
        Button(action: action) {
            Group {
                if isBusy {
                    ProgressView()
                        .tint(color)
                } else {
                    CompoundIcon(icon, size: .medium, relativeTo: WitlyTokens.Fonts.body)
                }
            }
            .foregroundStyle(color)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: size, height: size)
            .background(fill ?? .clear, in: .circle)
            .contentShape(.circle)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(title)
    }
}
