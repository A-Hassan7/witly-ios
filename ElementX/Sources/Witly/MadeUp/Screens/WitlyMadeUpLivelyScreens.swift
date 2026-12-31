//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Compound
import SwiftUI

/// Every pose of "Lively" with its time, and at the end of each line the still face that Reduce Motion has in its place. To compare with the
/// drawing. `WITLY_MASCOT` chooses the mascot, here and below. The names are ones that `scripts/cloud-pictures.py` of AGChat can take.
final class WitlyMadeUpLivelyPosesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "lively"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpLivelyPosesView())
    }
}

/// Priya's chat with the mascot in the middle of one movement, where it stays.
class WitlyMadeUpLivelyScreen: WitlyMadeUpScreen {
    override class var name: String {
        "livelyEntry"
    }
    
    /// Where the pose says the most, in milliseconds.
    var moment: (WitlyLivelyMoment, at: Double) {
        (.entry, 460)
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpLivelyView(moment: moment.0, time: moment.at / 1000))
    }
}

final class WitlyMadeUpLivelyArrivalScreen: WitlyMadeUpLivelyScreen {
    override class var name: String {
        "livelyArrival"
    }
    
    override var moment: (WitlyLivelyMoment, at: Double) {
        (.arrival, 250)
    }
}

final class WitlyMadeUpLivelyTypingScreen: WitlyMadeUpLivelyScreen {
    override class var name: String {
        "livelyTyping"
    }
    
    override var moment: (WitlyLivelyMoment, at: Double) {
        (.typing, 230)
    }
}

final class WitlyMadeUpLivelyReadyScreen: WitlyMadeUpLivelyScreen {
    override class var name: String {
        "livelyReady"
    }
    
    override var moment: (WitlyLivelyMoment, at: Double) {
        (.ready, 290)
    }
}

final class WitlyMadeUpLivelyThinkingScreen: WitlyMadeUpLivelyScreen {
    override class var name: String {
        "livelyThinking"
    }
    
    override var moment: (WitlyLivelyMoment, at: Double) {
        (.thinking, 390)
    }
}

final class WitlyMadeUpLivelyTapScreen: WitlyMadeUpLivelyScreen {
    override class var name: String {
        "livelyTap"
    }
    
    override var moment: (WitlyLivelyMoment, at: Double) {
        (.tap, 235)
    }
}

final class WitlyMadeUpLivelyHoldScreen: WitlyMadeUpLivelyScreen {
    override class var name: String {
        "livelyHold"
    }
    
    override var moment: (WitlyLivelyMoment, at: Double) {
        (.hold, 300)
    }
}

final class WitlyMadeUpLivelySentScreen: WitlyMadeUpLivelyScreen {
    override class var name: String {
        "livelySent"
    }
    
    override var moment: (WitlyLivelyMoment, at: Double) {
        (.sent, 270)
    }
}

final class WitlyMadeUpLivelyQuietScreen: WitlyMadeUpLivelyScreen {
    override class var name: String {
        "livelyQuiet"
    }
    
    override var moment: (WitlyLivelyMoment, at: Double) {
        (.quiet, 960)
    }
}

/// All movements one after the other, again and again, for films.
final class WitlyMadeUpLivelyFilmScreen: WitlyMadeUpScreen {
    override class var name: String {
        "livelyFilm"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpLivelyFilmView())
    }
}

private struct WitlyMadeUpLivelyView: View {
    let moment: WitlyLivelyMoment
    let time: TimeInterval
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], showsIdeaCard: true)
    
    var body: some View {
        chat.screen
            .task {
                await chat.waitUntilOpen()
                if moment == .typing {
                    chat.composer.context.plainComposerText = .init(string: "sounds good")
                }
                // The movement of the opening is over then.
                try? await Task.sleep(for: .seconds(1))
                chat.suggestions.ideaCard?.lively.freeze(moment, at: time)
            }
    }
}

private struct WitlyMadeUpLivelyFilmView: View {
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], showsIdeaCard: true)
    
    var body: some View {
        chat.screen
            .task {
                await chat.waitUntilOpen()
                while !Task.isCancelled {
                    for moment in WitlyLivelyMoment.allCases {
                        try? await Task.sleep(for: .seconds(2.5))
                        guard !Task.isCancelled else { return }
                        chat.suggestions.ideaCard?.lively.playForFilm(moment)
                    }
                }
            }
    }
}

private struct WitlyMadeUpLivelyPosesView: View {
    private static let size: CGFloat = 36
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyMascot) private var mascot
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(WitlyLivelyMoment.allCases, id: \.self) { moment in
                    line(moment.rawValue, poses: poses(of: moment))
                }
                line("dots", poses: jumpingDots)
            }
            .padding(WitlyTokens.Space.screenEdge)
        }
        .foregroundStyle(WitlyTokens.ink)
        .background(WitlyTokens.paper)
    }
    
    private var jumpingDots: [(String, WitlyLivelyPose)] {
        [0, 250, 430, 610, 860].map { (time: Int) -> (String, WitlyLivelyPose) in
            ("\(time)", WitlyLivelyDots.pose(at: Double(time) / 1000))
        }
    }
    
    private func poses(of moment: WitlyLivelyMoment) -> [(String, WitlyLivelyPose)] {
        var poses: [(String, WitlyLivelyPose)] = []
        for key in mascot.lively.scores[moment]?.keys ?? [] {
            poses.append(("\(Int(key.at))", key.pose))
        }
        poses.append(("still", WitlyLivelyPose(mascot.lively.stillFaces[moment] ?? .rest)))
        return poses
    }
    
    private func line(_ name: String, poses: [(String, WitlyLivelyPose)]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name)
            HStack(spacing: 0) {
                ForEach(poses.indices, id: \.self) { index in
                    VStack(spacing: 4) {
                        picture(poses[index].1)
                        Text(poses[index].0)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .font(.compound.bodyXS)
    }
    
    private func picture(_ pose: WitlyLivelyPose) -> some View {
        let drawing = WitlyLivelyDrawing(mascot: mascot, lively: mascot.lively, pose: pose, bodyColor: accent.fill, faceColor: accent.onFill, size: Self.size)
        return Canvas { drawing.draw(in: $0, canvas: $1) }
            .frame(width: Self.size * 2, height: Self.size * 2)
            .frame(width: Self.size, height: Self.size)
            .padding(.vertical, 6)
    }
}
#endif
