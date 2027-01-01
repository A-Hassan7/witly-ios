//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// How an invitation that a search has found is answered. Only with `WITLY_BLOCK`; else a tap opens Element's page.
struct WitlyInvitationAnswers {
    let makeAnswer: WitlyInvitationAnswer.Maker
    /// Whether the homeserver takes reports.
    let canReport: () -> Bool
    var accept: (_ invitation: HomeScreenRoom) -> Void
    var decline: (_ invitation: HomeScreenRoom) -> Void
}

extension WitlyInvitationAnswers {
    /// Those of the page Requests. Chats has to be in front, as it opens the chat and says what failed.
    init(context: HomeScreenViewModel.Context, makeAnswer: @escaping WitlyInvitationAnswer.Maker) {
        self.init(makeAnswer: makeAnswer,
                  canReport: { context.viewState.reportRoomEnabled },
                  accept: { context.send(viewAction: .acceptInvite(roomIdentifier: $0.id)) },
                  decline: { context.send(viewAction: .witlyDeclineInviteAtOnce(roomIdentifier: $0.id)) })
    }
}

/// Asks about an invitation in a search with the sheet of the page Requests.
struct WitlyFoundInvitationSheet: ViewModifier {
    private struct Found: Equatable {
        let words: String
        /// Nil while there is none that was asked about.
        let isThere: Bool?
    }
    
    @Binding var question: WitlyRequestsScreen.Question?
    let answers: WitlyInvitationAnswers?
    /// What is searched for.
    let words: String
    /// Whether a chat is among those that were found.
    let isFound: (_ roomID: String) -> Bool
    
    /// Runs once the question is gone, as it can bring up the next one.
    @State private var choice: (() -> Void)?
    /// The invitation that was asked about last, until the user searches for something else or leaves.
    @State private var askedID: String?
    
    func body(content: Content) -> some View {
        content
            .sheet(item: $question, onDismiss: choiceMade) { question in
                if let answers {
                    Group {
                        switch question {
                        case .join(let room): sheet(room, answers: answers)
                        case .report(let userID, let roomID): WitlyReportInvitationPage(answer: answers.makeAnswer(userID, roomID))
                        case .answer: EmptyView() // Only on the page Requests.
                        }
                    }
                    .witlyRestsAgainOnceSheetStands()
                }
            }
            .witlyRestsAroundQuestion(question)
            .onChange(of: question?.roomID) { old, _ in askedID = old ?? askedID }
            // The server can take longer than the sheet, and the rows below move up only then. Other words move them too, but nobody taps twice then.
            .onChange(of: Found(words: words, isThere: askedID.map(isFound))) { old, new in
                if old.words != new.words {
                    askedID = nil
                } else if old.isThere == true, new.isThere == false, question == nil {
                    WitlyLateTaps.shared.stop(for: WitlyRestTime.question)
                }
            }
            .onDisappear { askedID = nil }
    }
    
    private func sheet(_ room: HomeScreenRoom, answers: WitlyInvitationAnswers) -> some View {
        WitlyInvitationSheet(room: room, answer: room.inviter.map { answers.makeAnswer($0.id, room.id) }, canReport: answers.canReport()) { answer in
            choice = {
                switch answer {
                case .accept: answers.accept(room)
                case .decline: answers.decline(room)
                case .report(let userID): question = .report(userID: userID, roomID: room.id)
                case .declineAndBlock: break // Only without an answer.
                }
            }
            question = nil
        }
    }
    
    private func choiceMade() {
        choice?()
        choice = nil
    }
}
