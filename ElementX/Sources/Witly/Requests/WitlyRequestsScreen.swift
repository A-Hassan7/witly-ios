//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyRequestsA11yIdentifiers {
    static let tryAgain = "witly-requests-try_again"
    static let accept = "witly-requests-accept"
    static let decline = "witly-requests-decline"
    static let declineAndBlock = "witly-requests-decline_and_block"
    static let report = "witly-requests-report"
    static let reason = "witly-requests-reason"
    static let blockPerson = "witly-requests-block_person"
    static let reportAndDecline = "witly-requests-report_and_decline"
    static let failure = "witly-requests-failure"
}

final class WitlyRequestsCoordinator: CoordinatorProtocol {
    private let requests: WitlyRequests
    private let context: HomeScreenViewModel.Context
    private let makeAnswer: WitlyInvitationAnswer.Maker?
    private let onDeclineAndBlock: (_ userID: String, _ roomID: String) -> Void
    
    init(requests: WitlyRequests, context: HomeScreenViewModel.Context, makeAnswer: WitlyInvitationAnswer.Maker?,
         onDeclineAndBlock: @escaping (_ userID: String, _ roomID: String) -> Void) {
        self.requests = requests
        self.context = context
        self.makeAnswer = makeAnswer
        self.onDeclineAndBlock = onDeclineAndBlock
    }
    
    func start() {
        requests.isPageOpen = true
    }
    
    func stop() {
        requests.isPageOpen = false
    }
    
    func toPresentable() -> AnyView {
        AnyView(WitlyRequestsScreen(requests: requests, context: context, makeAnswer: makeAnswer, onDeclineAndBlock: onDeclineAndBlock))
    }
}

/// Message requests and invitations. What the buttons do is that of Element's `HomeScreenViewModel`.
struct WitlyRequestsScreen: View {
    /// What to ask before anything happens.
    enum Question: Identifiable {
        case answer(HomeScreenRoom)
        case join(HomeScreenRoom)
        /// The page that reports an invitation, before anything is sent.
        case report(userID: String, roomID: String)
        
        var id: String {
            switch self {
            case .answer(let room), .join(let room): room.id
            case .report(_, let roomID): "report-\(roomID)"
            }
        }
        
        var roomID: String {
            switch self {
            case .answer(let room), .join(let room): room.id
            case .report(_, let roomID): roomID
            }
        }
    }
    
    @Environment(\.witlyAccent) private var accent
    
    @ObservedObject var requests: WitlyRequests
    @ObservedObject var context: HomeScreenViewModel.Context
    @State var question: Question?
    /// Nil while `WITLY_BLOCK` is off. Then `onDeclineAndBlock` opens Element's page.
    var makeAnswer: WitlyInvitationAnswer.Maker?
    var onDeclineAndBlock: (_ userID: String, _ roomID: String) -> Void = { _, _ in }
    
    /// Runs once the question is gone, as it can bring up the next one.
    @State private var choice: (() -> Void)?
    
    /// Requests are only known from there.
    private let app = WitlyPlatformIdentity.instagram.displayName ?? ""
    
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                if requests.count > 0 {
                    groups
                } else {
                    nothing
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
            }
            .scrollBounceBehavior(.basedOnSize) // swiftlint:disable:this witly_sheet_bounce
        }
        // The server can take longer than the sheet, and the rows below move up only then.
        .witlyRestsWhenRowsGo((requests.requests + requests.invitations).map(\.id), isPaused: question != nil)
        .background(WitlyTokens.paper, ignoresSafeAreaEdges: .all)
        .navigationTitle(UntranslatedL10n.screenWitlyRequestsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(UntranslatedL10n.screenWitlyRequestsTitle)
                    .font(WitlyTokens.Fonts.barTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    // The bar doesn't grow with the text.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .tint(accent.text)
        .sheet(item: $question, onDismiss: choiceMade) { question in
            switch question {
            case .answer(let room): answerSheet(room)
            case .join(let room): joinSheet(room)
            case .report(let userID, let roomID):
                if let makeAnswer {
                    WitlyReportInvitationPage(answer: makeAnswer(userID, roomID))
                }
            }
        }
        .witlyRestsAroundQuestion(question)
        .alert(item: $context.alertInfo)
        // Also on the way back from a chat.
        .onAppear { requests.lookAgain() }
    }
    
    private var groups: some View {
        VStack(alignment: .leading, spacing: WitlyTokens.Space.betweenGroups) {
            if !requests.requests.isEmpty {
                WitlyRequestsGroup(heading: app, footnote: UntranslatedL10n.screenWitlyRequestsFootnote(app), rooms: requests.requests) { room in
                    WitlyRequestRow(name: room.name, message: room.displayedLastMessage.map { String($0.characters) }, avatar: room.avatar,
                                    button: UntranslatedL10n.screenWitlyRequestsAnswer, mediaProvider: context.mediaProvider) { question = .answer(room) }
                }
            }
            if !requests.invitations.isEmpty {
                WitlyRequestsGroup(heading: WitlyInvitation.heading(count: requests.invitations.count), rooms: requests.invitations) { room in
                    let invitation = WitlyInvitation(room: room)
                    WitlyRequestRow(name: invitation.name, message: invitation.message,
                                    avatar: room.witlyInvitationAvatar(isHidden: context.viewState.hideInviteAvatars),
                                    button: UntranslatedL10n.screenWitlyRequestsReview, mediaProvider: context.mediaProvider) { question = .join(room) }
                }
            }
            if requests.isIncomplete {
                VStack(alignment: .leading, spacing: 0) {
                    Text(UntranslatedL10n.screenWitlyRequestsIncomplete)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                    WitlyTextButton(title: L10n.actionTryAgain, isSmall: true) { requests.lookAgain() }
                        .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.tryAgain)
                }
                .padding(.horizontal, 12)
            }
        }
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        .padding(.vertical, WitlyTokens.Space.screenEdge)
    }
    
    @ViewBuilder
    private var nothing: some View {
        if requests.isLooking {
            ProgressView()
                .accessibilityLabel(L10n.commonLoading)
        } else if requests.isIncomplete {
            VStack(spacing: 10) {
                WitlyMascotView(.off, size: 98, isAnimated: true)
                Text(UntranslatedL10n.screenWitlyRequestsUnknownTitle)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                WitlyMainButton(title: L10n.actionTryAgain, isCompact: true) { requests.lookAgain() }
                    .padding(.top, 12)
                    .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.tryAgain)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 30)
        } else {
            VStack(spacing: 10) {
                WitlyMascotView(.read, size: 98, isAnimated: true)
                Text(UntranslatedL10n.screenWitlyRequestsEmptyTitle)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(UntranslatedL10n.screenWitlyRequestsEmptyMessage)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 30)
        }
    }
    
    private func answerSheet(_ room: HomeScreenRoom) -> some View {
        WitlyQuestionSheet(title: UntranslatedL10n.screenWitlyRequestsAnswerTitle, message: UntranslatedL10n.screenWitlyRequestsAnswerMessage(app)) {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyRequestsAnswer) {
                choose { context.send(viewAction: .selectRoom(roomIdentifier: room.id)) }
            }
        }
    }
    
    private func joinSheet(_ room: HomeScreenRoom) -> some View {
        WitlyInvitationSheet(room: room, answer: room.inviter.flatMap { makeAnswer?($0.id, room.id) }, canReport: context.viewState.reportRoomEnabled) { choice in
            choose {
                switch choice {
                case .accept: context.send(viewAction: .acceptInvite(roomIdentifier: room.id))
                case .decline: context.send(viewAction: .witlyDeclineInviteAtOnce(roomIdentifier: room.id))
                case .declineAndBlock(let userID): onDeclineAndBlock(userID, room.id)
                case .report(let userID): question = .report(userID: userID, roomID: room.id)
                }
            }
        }
    }
    
    private func choose(_ action: @escaping () -> Void) {
        choice = action
        question = nil
    }
    
    private func choiceMade() {
        choice?()
        choice = nil
    }
}

extension View {
    /// For a page that asks with these sheets. The second of two taps would answer what nobody has read yet when a sheet opens, and open the
    /// next row when it closes. So for a moment no tap counts, both times. The answers rest
    /// until the sheet has stood for that long, and Cancel doesn't wait.
    func witlyRestsAroundQuestion(_ question: WitlyRequestsScreen.Question?) -> some View {
        onChange(of: question?.id) { _, id in
            if id == nil {
                WitlyLateTaps.shared.stop(for: WitlyRestTime.question)
            } else {
                WitlyLateTaps.shared.stopForSheet(for: WitlyRestTime.question)
            }
        }
    }
}

extension HomeScreenRoom {
    /// As in Element's cell for an invitation: that of a direct chat has no picture of its own yet.
    func witlyInvitationAvatar(isHidden: Bool) -> RoomAvatar {
        let avatar = if isDirect, let inviter {
            RoomAvatar.heroes([.init(userID: inviter.id, displayName: inviter.displayName, avatarURL: inviter.avatarURL)])
        } else {
            avatar
        }
        return isHidden ? avatar.removingAvatar : avatar
    }
}

private struct WitlyRequestsGroup<Row: View>: View {
    let heading: String
    var footnote: String?
    let rooms: [HomeScreenRoom]
    @ViewBuilder let row: (HomeScreenRoom) -> Row
    
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(heading)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.muted)
                .padding(.horizontal, 12)
                .accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(rooms) { room in
                    row(room)
                        .overlay(alignment: .top) {
                            if room.id != rooms.first?.id {
                                WitlyRequestLine()
                            }
                        }
                }
            }
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
            if let footnote {
                Text(footnote)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.horizontal, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The line between two rows. It starts where the words of a row do, at every text size.
struct WitlyRequestLine: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// It grows as the picture of a row does.
    @ScaledMetric(relativeTo: .body) private var pictureSize = WitlyRequestRow.pictureSize
    
    var body: some View {
        WitlyTokens.edge
            .frame(height: 1)
            .padding(.leading, dynamicTypeSize.isAccessibilitySize
                ? WitlyRequestRow.largeNameInset
                : WitlyTokens.Space.insideRowHorizontal + pictureSize + WitlyRequestRow.spacing)
            .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
    }
}

/// The whole row is one button.
struct WitlyRequestRow: View {
    /// The picture at the usual text size.
    static let pictureSize: CGFloat = 34
    /// Between the picture, the words and the button, below the accessibility text sizes.
    static let spacing: CGFloat = 11
    /// Where the name starts at the accessibility text sizes.
    static let largeNameInset = WitlyTokens.Space.insideRowHorizontal + WitlyRowPicture.largeSize + WitlyRowPicture.largeSpacing
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let name: String
    let message: String?
    let avatar: RoomAvatar
    let button: String
    let mediaProvider: MediaProviderProtocol?
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center,
                   spacing: dynamicTypeSize.isAccessibilitySize ? WitlyRowPicture.largeSpacing : Self.spacing) {
                WitlyRowPicture(avatar: avatar, size: Self.pictureSize, grows: true, mediaProvider: mediaProvider)
                // With large text the button goes below the words.
                let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: Self.spacing))
                layout {
                    words
                    Text(button)
                        .font(WitlyTokens.Fonts.heading)
                        .foregroundStyle(accent.onFill)
                        .padding(.horizontal, 14)
                        .frame(minWidth: 84, minHeight: WitlyTokens.tapSize)
                        .background(accent.fill, in: .capsule)
                        .fixedSize()
                }
            }
            .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
            .padding(.vertical, WitlyTokens.Space.insideRowVertical)
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
    
    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    WitlyWholeWords(text: name)
                } else {
                    Text(name)
                }
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            if let message {
                Text(message)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
        }
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Join Park run?", with every answer to the invitation.
struct WitlyInvitationSheet: View {
    enum Choice {
        case accept
        case decline
        /// Opens Element's page. Only without an answer.
        case declineAndBlock(userID: String)
        case report(userID: String)
    }
    
    let room: HomeScreenRoom
    /// Nil while `WITLY_BLOCK` is off.
    @State var answer: WitlyInvitationAnswer?
    /// Whether the homeserver takes reports.
    let canReport: Bool
    /// For what goes on once the sheet is closed.
    let onChoice: (Choice) -> Void
    
    var body: some View {
        let invitation = WitlyInvitation(room: room)
        WitlyQuestionSheet(title: invitation.question, message: invitation.inviter, isWorking: answer?.isWorking == true) {
            WitlyMainButton(title: L10n.actionAccept) { onChoice(.accept) }
                .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.accept)
            WitlyTextButton(title: L10n.actionDecline) { onChoice(.decline) }
                .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.decline)
            if let answer {
                if answer.canBlock {
                    WitlyDeclineAndBlockButton(answer: answer)
                }
                if canReport {
                    WitlyTextButton(title: UntranslatedL10n.screenWitlyRequestsReport) { onChoice(.report(userID: answer.userID)) }
                        .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.report)
                }
            } else if canReport, let inviter = room.inviter {
                // As in Element's own question: only where the homeserver takes reports, as they are on that page too.
                WitlyTextButton(title: UntranslatedL10n.screenWitlyRequestsDeclineAndBlock) { onChoice(.declineAndBlock(userID: inviter.id)) }
                    .accessibilityIdentifier(WitlyRequestsA11yIdentifiers.declineAndBlock)
            }
        }
    }
}

/// A question from below: what it is about, the ways to answer it, and Cancel.
private struct WitlyQuestionSheet<Answers: View>: View {
    @Environment(\.dismiss) private var dismiss
    
    let title: String
    let message: String?
    /// Nothing else can be tapped meanwhile.
    var isWorking = false
    @ViewBuilder let answers: Answers
    
    @State private var height: CGFloat = 260
    
    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                Text(title)
                    .font(WitlyTokens.Fonts.dialogTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                if let message {
                    Text(message)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .padding(.top, 4)
                }
                VStack(spacing: 4) {
                    VStack(spacing: 4) {
                        answers
                    }
                    .witlySheetPart(.answers)
                    WitlyTextButton(title: L10n.actionCancel) { dismiss() }
                        .witlySheetPart(.wayOut)
                }
                .disabled(isWorking)
                .padding(.top, 12)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, 28)
            .padding(.bottom, 4)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .witlyRestsAgainOnceSheetStands()
        .witlySheetHeight(height)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.paper)
    }
}
