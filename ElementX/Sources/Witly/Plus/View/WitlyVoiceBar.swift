//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import DSWaveformImage
import DSWaveformImageViews
import SwiftUI

extension View {
    /// Puts the new bar for a voice message in place of Element's. Element's stays below, unseen, as it keeps the keyboard open.
    func witlyVoiceBar(_ context: ComposerToolbarViewModel.Context) -> some View {
        modifier(WitlyVoiceBarModifier(context: context))
    }
}

private struct WitlyVoiceBarModifier: ViewModifier {
    @ObservedObject var context: ComposerToolbarViewModel.Context
    
    @Environment(\.witlyShowsPlusMenu) private var isNew
    
    func body(content: Content) -> some View {
        if isNew {
            let isShown = context.viewState.isVoiceMessageModeActivated
            ZStack(alignment: .bottom) {
                content
                    .opacity(isShown ? 0 : 1)
                    .allowsHitTesting(!isShown)
                    .accessibilityHidden(isShown)
                if isShown {
                    WitlyVoiceBar(context: context)
                }
            }
        } else {
            content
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

/// Bin, stop or play, wave, time, send.
struct WitlyVoiceBar: View {
    @ObservedObject var context: ComposerToolbarViewModel.Context
    
    @Environment(\.witlyAccent) private var accent
    @State private var sending = WitlyVoiceSending()
    
    private var isBusy: Bool {
        sending.isBusy || context.viewState.isUploading
    }
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            WitlyVoiceButton(icon: \.delete, title: UntranslatedL10n.screenWitlyChatVoiceDiscard, color: WitlyTokens.danger) {
                context.send(viewAction: sending.discard())
            }
            .accessibilityIdentifier(WitlyPlusA11yIdentifiers.discardVoice)
            .disabled(context.viewState.isUploading)
            
            VStack(alignment: .leading, spacing: 0) {
                if let reply = context.viewState.voiceMessageReply {
                    MessageComposerReplyHeader(replyDetails: reply.replyDetails) {
                        context.send(viewAction: .cancelReply)
                    }
                    .padding(.horizontal, 16)
                }
                track
            }
            .background(WitlyTokens.Chat.field, in: .rect(cornerRadius: 25))
            .disabled(isBusy)
            
            WitlyVoiceButton(icon: \.sendSolid, title: UntranslatedL10n.screenWitlyChatVoiceSend, color: accent.onFill, fill: accent.fill, isBusy: isBusy) {
                if let action = sending.send(in: context.viewState.composerMode) {
                    context.send(viewAction: action)
                }
            }
            .accessibilityIdentifier(WitlyPlusA11yIdentifiers.sendVoice)
            .disabled(isBusy)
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
    private var track: some View {
        switch context.viewState.composerMode {
        case .recordVoiceMessage(let state):
            WitlyVoiceRecordingTrack(recorder: state) {
                context.send(viewAction: .voiceMessage(.stopRecording))
            }
        case .previewVoiceMessage(let state, let waveform, _):
            WitlyVoiceReviewTrack(player: state, waveform: waveform) { action in
                context.send(viewAction: .voiceMessage(action))
            }
        default:
            EmptyView()
        }
    }
}

private struct WitlyVoiceRecordingTrack: View {
    @ObservedObject var recorder: AudioRecorderState
    let onStop: () -> Void
    
    var body: some View {
        WitlyVoiceTrack(seconds: recorder.duration) {
            WitlyVoiceButton(icon: \.stopSolid, title: UntranslatedL10n.screenWitlyChatVoiceStop, color: WitlyTokens.danger, action: onStop)
                .accessibilityIdentifier(WitlyPlusA11yIdentifiers.stopVoice)
        } wave: {
            WitlyVoiceWave(source: .data(recorder.waveformSamples), progress: 1, showsSilence: false)
        }
    }
}

private struct WitlyVoiceReviewTrack: View {
    @ObservedObject var player: AudioPlayerState
    let waveform: WaveformSource
    let onAction: (ComposerToolbarVoiceMessageAction) -> Void
    
    @GestureState private var isDragging = false
    
    private var isPlaying: Bool {
        player.playbackState == .playing
    }
    
    /// The whole length until it plays.
    private var seconds: TimeInterval {
        let isStarted = player.progress > 0
        return isStarted ? player.duration * player.progress : player.duration
    }
    
    var body: some View {
        WitlyVoiceTrack(seconds: seconds) {
            WitlyVoiceButton(icon: isPlaying ? \.pauseSolid : \.playSolid,
                             title: isPlaying ? UntranslatedL10n.screenWitlyChatVoicePause : UntranslatedL10n.screenWitlyChatVoicePlay,
                             color: WitlyTokens.ink,
                             isBusy: player.playerButtonPlaybackState == .loading) {
                onAction(isPlaying ? .pausePlayback : .startPlayback)
            }
            .accessibilityIdentifier(WitlyPlusA11yIdentifiers.playVoice)
        } wave: {
            WitlyVoiceWave(source: waveform, progress: player.progress, showsSilence: true)
                .waveformInteraction(isDragging: $isDragging, progress: player.progress, showCursor: player.showProgressIndicator) { progress in
                    onAction(.seekPlayback(progress: progress))
                }
        }
        .onChange(of: isDragging) { _, isDragging in
            onAction(.scrubPlayback(scrubbing: isDragging))
        }
    }
}

/// The wave gives way first when the text is large.
private struct WitlyVoiceTrack<Leading: View, Wave: View>: View {
    let seconds: TimeInterval
    @ViewBuilder let button: Leading
    @ViewBuilder let wave: Wave
    
    private var time: String {
        let pattern = Duration.TimeFormatStyle.Pattern.minuteSecond(padMinuteToLength: 2, fractionalSecondsLength: 0, roundFractionalSeconds: .down)
        return Duration.seconds(seconds).formatted(.time(pattern: pattern))
    }
    
    var body: some View {
        HStack(spacing: 4) {
            button
            wave
                .frame(height: 36)
                .frame(maxWidth: .infinity)
                .padding(.trailing, 6)
                .accessibilityHidden(true)
            Text(time)
                .font(WitlyTokens.Fonts.note.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(WitlyTokens.ink)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.trailing, 13)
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
private struct WitlyVoiceButton: View {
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
