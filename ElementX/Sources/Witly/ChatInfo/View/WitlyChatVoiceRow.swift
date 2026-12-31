//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Element's player among the files of a chat. As `VoiceMessageMediaEventsTimelineView`, only that a finger can rest anywhere on it for
/// the details, and none of its buttons is pressed then.
struct WitlyChatVoiceRow: View {
    @Environment(\.timelineContext) private var context
    
    let voice: VoiceMessageRoomTimelineItem
    let playerState: AudioPlayerState
    let finger: WitlyFinger
    let onHold: () -> Void
    
    @State private var scanningFailure: ContentScanningFailure?
    @State private var playsAfterScrubbing = false
    
    var body: some View {
        ContentScanningView(contentScannerService: context?.contentScannerService, mediaSource: voice.content.source) {
            VoiceMessageRoomPlaybackView(playerState: playerState,
                                         onPlayPause: finger.pressing { send(.playPause(itemID: voice.id)) },
                                         onSeek: seek,
                                         onScrubbing: scrub,
                                         onPlaybackSpeedChange: finger.pressing { send(.changePlaybackSpeed(itemID: voice.id)) })
                .fixedSize(horizontal: false, vertical: true)
        } scanningContent: {
            VoiceMessageRoomPlaybackView(playerState: playerState,
                                         isScanning: true,
                                         onPlayPause: { },
                                         onSeek: { _ in },
                                         onScrubbing: { _ in },
                                         onPlaybackSpeedChange: { })
                .fixedSize(horizontal: false, vertical: true)
        } unsafeContent: { failure in
            ContentScanningFailureView(failure: failure)
        }
        .accessibilityLabel(L10n.commonVoiceMessage)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bubbleBackground(isOutgoing: voice.isOutgoing,
                          color: scanningFailure == nil ? .compound.bgSubtleSecondary : .compound.bgCriticalSubtle,
                          borderColor: scanningFailure == nil ? nil : .compound.borderCriticalSubtle)
        .onPreferenceChange(ContentScanningFailurePreferenceKey.self) { scanningFailure = $0 }
        .padding(10)
        .background { WitlyHoldArea(finger: finger, onHold: onHold) }
        .accessibilityAction(named: L10n.actionOpenContextMenu, onHold)
    }
    
    private func send(_ action: TimelineAudioPlayerAction) {
        context?.send(viewAction: .handleAudioPlayerAction(action))
    }
    
    /// A tap on the wave, or a finger that pulls its mark, which may also go up or down.
    private func seek(to progress: Double) {
        guard !finger.isHolding() else { return }
        send(.seek(itemID: voice.id, progress: progress))
    }
    
    /// It is silent while the finger pulls the mark.
    private func scrub(_ isScrubbing: Bool) {
        if isScrubbing {
            guard playerState.playbackState == .playing, !finger.isHolding() else { return }
            playsAfterScrubbing = true
            send(.playPause(itemID: voice.id))
        } else if playsAfterScrubbing {
            playsAfterScrubbing = false
            send(.playPause(itemID: voice.id))
        }
    }
}
