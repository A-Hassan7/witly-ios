//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import SwiftUI
import Testing

/// What stands beside the title of Chats while something waits. Every person is invented.
@MainActor
struct WitlyWaitingRequestsTests {
    @Test
    func nothingShowsWhileNothingWaits() {
        #expect(WitlyWaitingRequests([]) == nil)
    }
    
    @Test
    func itSaysHowManyAndFromWhom() throws {
        let one = try waiting(Array(WitlyMadeUp.waiting.prefix(1)))
        #expect(one.title == "1 request")
        #expect(one.accessibilityLabel == "1 request, from Ines")
        #expect(one.faces.map(\.name) == ["Ines"])
        
        let two = try waiting(Array(WitlyMadeUp.waiting.prefix(2)))
        #expect(two.title == "2 requests")
        #expect(two.accessibilityLabel == "2 requests, from Ines and Theo")
        #expect(two.faces.map(\.name) == ["Ines", "Theo"])
        
        // Only the newest two have a picture, and the names would be too many.
        let three = try waiting(WitlyMadeUp.waiting)
        #expect(three.title == "3 requests")
        #expect(three.accessibilityLabel == "3 requests")
        #expect(three.faces.map(\.name) == ["Ines", "Theo"])
    }
    
    @Test
    func anInvitationToAGroupShowsTheGroupAndIsFromAPerson() throws {
        let group = try waiting([WitlyMadeUp.invitation(to: "Park run", from: WitlyMadeUp.nina)])
        #expect(group.faces.map(\.name) == ["Park run"])
        #expect(group.accessibilityLabel == "1 request, from Nina")
        
        let chat = try waiting([WitlyMadeUp.invitation(to: "Empty room", from: WitlyMadeUp.nina, isDirect: true)])
        #expect(chat.faces.map(\.name) == ["Nina"])
        #expect(chat.faces.map(\.colorID) == [WitlyMadeUp.nina.id])
    }
    
    @Test
    func neitherAnIDNorANumberIsShownOrSaid() throws {
        let unknown = try waiting(WitlyMadeUp.waitingWithoutNames)
        #expect(unknown.faces.map(\.name) == [nil])
        #expect(unknown.accessibilityLabel == "2 requests")
        
        // Naming only one of the two would sound as if both were from Ines.
        #expect(try waiting([WitlyMadeUp.waiting[0], WitlyMadeUp.waitingWithoutNames[0]]).accessibilityLabel == "2 requests")
        
        for name in ["@somebody:example.com", "!group:example.com", "07700 900123", "+44 7700 900123", " "] {
            #expect(try waiting([WitlyMadeUp.request(from: name, saying: "Hi", at: "18:50")]).faces.map(\.name) == [nil], "\(name)")
        }
        #expect(try waiting([WitlyMadeUp.request(from: "3 Musketeers", saying: "Hi", at: "18:50")]).faces.map(\.name) == ["3 Musketeers"])
    }
    
    @Test("The sign for a person shows once if both would be it, and beside a letter or a photo it stays")
    func theSignShowsOnce() throws {
        let nameless = WitlyMadeUp.waitingWithoutNames
        let both = try waiting(nameless)
        #expect(both.faces.map(\.id) == [nameless[0].id], "The newest")
        #expect(both.title == "2 requests")
        #expect(try waiting(nameless + [WitlyMadeUp.waiting[0]]).faces.count == 1, "The third has no picture there anyway")
        
        #expect(try waiting([nameless[0], WitlyMadeUp.waiting[0]]).faces.map(\.name) == [nil, "Ines"])
        #expect(try waiting([WitlyMadeUp.waiting[0], nameless[0]]).faces.map(\.name) == ["Ines", nil])
        
        let photo = try #require(URL(string: "mxc://example.com/photo"))
        #expect(!WitlyWaitingRequests.Face(id: "1", colorID: "1", name: nil, avatarURL: photo).isSign)
    }
    
    @Test
    func whatABridgeCallsSomebodyWithoutANameIsNoName() throws {
        let nameless = WitlyMadeUp.Person(name: "Unknown user", id: "@instagram_1001:example.com")
        let request = try waiting([chat(with: nameless).summary])
        #expect(request.faces.map(\.name) == [nil])
        #expect(request.faces.map(\.colorID) == [nameless.id])
        #expect(request.accessibilityLabel == "1 request")
        #expect(try waiting([WitlyMadeUp.waiting[0], chat(with: nameless).summary]).accessibilityLabel == "2 requests")
        
        let invitation = try waiting([WitlyMadeUp.invitation(to: "Unknown user", from: nameless, isDirect: true)])
        #expect(invitation.faces.map(\.name) == [nil])
        #expect(invitation.accessibilityLabel == "1 request")
        
        let group = try waiting([WitlyMadeUp.invitation(to: "Park run", from: nameless)])
        #expect(group.faces.map(\.name) == ["Park run"])
        #expect(group.accessibilityLabel == "1 request")
        
        // Somebody elsewhere may have chosen it, and the bridge may learn the name later.
        for person in [WitlyMadeUp.Person(name: "Unknown user", id: "@slack_t01-u1234:example.com"), .init(name: "Nina", id: nameless.id)] {
            let known = try waiting([chat(with: person).summary])
            #expect(known.faces.map(\.name) == [person.name])
            #expect(known.accessibilityLabel == "1 request, from \(person.name)")
        }
    }
    
    @Test("A chat with a photo comes without its people, and its own ID doesn't say which app it is from, so its title stays")
    func aRequestWithAPhotoKeepsTheTitleOfTheChat() throws {
        let url = try #require(URL(string: "mxc://example.com/photo"))
        let room = HomeScreenRoom(summary: chat(with: .init(name: "Unknown user", id: "@instagram_1001:example.com")).summary)
        let withPhoto = HomeScreenRoom(id: room.id, roomID: room.roomID, type: .room, badges: room.badges, name: room.name, isDirect: true,
                                       isHighlighted: false, isFavourite: false, timestamp: nil, lastMessage: nil, lastMessageState: nil,
                                       avatar: .room(id: room.id, name: room.name, avatarURL: url), statusEmoji: nil, canonicalAlias: nil,
                                       isTombstoned: false, platform: room.platform)
        let waiting = try #require(WitlyWaitingRequests([withPhoto]))
        #expect(waiting.faces == [.init(id: room.id, colorID: room.id, name: "Unknown user", avatarURL: url)])
        #expect(waiting.accessibilityLabel == "1 request, from Unknown user")
    }
    
    @Test
    func aHiddenPictureOfAnInvitationStaysHidden() throws {
        let url = try #require(URL(string: "mxc://example.com/nina"))
        let nina = HomeScreenRoom(summary: WitlyMadeUp.invitation(to: "Nina", from: WitlyMadeUp.nina, isDirect: true))
        let inviter = RoomMemberProxyMock(with: .init(userID: WitlyMadeUp.nina.id, displayName: "Nina", avatarURL: url, membership: .join))
        let room = HomeScreenRoom(id: nina.id, roomID: nina.roomID, type: .invite(inviterDetails: .init(member: inviter)), badges: nina.badges,
                                  name: nina.name, isDirect: true, isHighlighted: false, isFavourite: false, timestamp: nil, lastMessage: nil,
                                  lastMessageState: nil, avatar: nina.avatar, statusEmoji: nil, canonicalAlias: nil, isTombstoned: false,
                                  platform: nina.platform)
        #expect(WitlyWaitingRequests([room])?.faces.map(\.avatarURL) == [url])
        #expect(WitlyWaitingRequests([room], hidesInviteAvatars: true)?.faces.map(\.avatarURL) == [nil])
    }
    
    private func chat(with person: WitlyMadeUp.Person) -> WitlyMadeUp.Chat {
        .init(id: "!request-1001:example.com", name: person.name, platform: .instagram, people: [person],
              messages: [.init(id: "$request-1001", sender: person, text: "Hi", time: "18:50")], unread: 1)
    }
    
    private func waiting(_ summaries: [RoomSummary]) throws -> WitlyWaitingRequests {
        try #require(WitlyWaitingRequests(summaries.map { HomeScreenRoom(summary: $0) }))
    }
}

/// How the title, what waits and "No signal" share the room.
@MainActor
struct WitlyInboxTopLayoutTests {
    private let two = WitlyWaitingRequests(WitlyMadeUp.waiting.prefix(2).map { HomeScreenRoom(summary: $0) })
    
    @Test("At the usual text sizes nothing moves when requests come", arguments: ["Chats", "Instagram", "WhatsApp"], [DynamicTypeSize.xSmall, .large])
    func besideTheTitle(title: String, textSize: DynamicTypeSize) {
        #expect(height(title, two, width: 375, textSize: textSize) == height(title, nil, width: 375, textSize: textSize))
    }
    
    @Test("With no signal there is never a line of its own, however little room there is", arguments: [DynamicTypeSize.large, .xxxLarge])
    func withoutASignal(textSize: DynamicTypeSize) {
        for width in [320, 375, 430] as [CGFloat] {
            #expect(height("WhatsApp", two, .shown, width: width, textSize: textSize) == height("WhatsApp", nil, .shown, width: width, textSize: textSize))
        }
        // The list keeps the same place for it as the top that lies over it.
        for textSize in [textSize, .accessibility5] {
            #expect(height("Chats", two, .shown, width: 375, textSize: textSize) == height("Chats", two, .place, width: 375, textSize: textSize))
        }
    }
    
    @Test("If the words don't fit beside the title they have a line of their own")
    func noRoomBesideTheTitle() {
        let alone = height("A long name of an app", nil, width: 320, textSize: .large)
        #expect(height("A long name of an app", two, width: 320, textSize: .large) >= alone + 44)
    }
    
    @Test("At the accessibility sizes they always have", arguments: [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5])
    func ownLine(textSize: DynamicTypeSize) {
        // Also on an iPad, where there is room beside the title.
        for width in [375, 1000] as [CGFloat] {
            let alone = height("Chats", nil, width: width, textSize: textSize)
            #expect(height("Chats", two, width: width, textSize: textSize) >= alone + 44)
            // "No signal" has that line first.
            #expect(height("Chats", two, .shown, width: width, textSize: textSize) == height("Chats", nil, .shown, width: width, textSize: textSize))
        }
    }
    
    @Test("Beside the buttons of an iPad window the title and what waits start further right, on the same line, and what is below doesn't",
          arguments: [0, 90] as [CGFloat])
    func besideTheWindowButtons(offset: CGFloat) throws {
        let row = try starts([.title, .beside], offset: offset)
        #expect(row == [.title: .init(x: offset, y: 0), .beside: .init(x: offset + 60 + WitlyInboxTopLayout.besideTitle, y: 0)])
        // "No signal" stays at the right.
        let offline = try starts([.title, .noSignal], offset: offset)
        #expect(offline == [.title: .init(x: offset, y: 0), .noSignal: .init(x: 240, y: 0)])
        // No room beside the title any more.
        let large = try starts([.title, .line], offset: offset, isStacked: true)
        #expect(large == [.title: .init(x: offset, y: 0), .line: .init(x: 0, y: 44 + WitlyInboxTopLayout.betweenLines)])
    }
    
    @Test
    func theTitleOnlyMovesForButtonsThatReachIntoThePage() {
        #expect(WitlyWindowButtons.titleOffset(buttons: 0, margin: 18) == 0)
        #expect(WitlyWindowButtons.titleOffset(buttons: 90, margin: 18) == 72 + WitlyWindowButtons.beforeTitle)
        #expect(WitlyWindowButtons.titleOffset(buttons: 5, margin: 18) == 0)
        
        #expect(WitlyWindowButtons.reach(overlap: .zero, pageTop: 0) == 0)
        #expect(WitlyWindowButtons.reach(overlap: .init(width: 90, height: 40), pageTop: 0) == 90)
        // The round corner of a sheet.
        #expect(WitlyWindowButtons.reach(overlap: .init(width: 20, height: 20), pageTop: 0) == 0)
        // A wide window, where the page starts below them.
        #expect(WitlyWindowButtons.reach(overlap: .init(width: 90, height: 40), pageTop: 60) == 0)
    }
    
    /// The slim bar works out itself how far the title has shrunk.
    @Test(arguments: [0, 0.5, 1] as [CGFloat])
    func theFrameOfTheTitleIsTheOneAtTheTopOfTheList(shrunk: CGFloat) throws {
        let (frame, atTheTop) = try (titleFrame(shrunk: shrunk), titleFrame(shrunk: 0))
        #expect(frame.width > 60)
        #expect(frame == atTheTop)
    }
    
    private func titleFrame(shrunk: CGFloat) throws -> CGRect {
        var frame = CGRect.zero
        let top = WitlyInboxTop(title: "Chats", waiting: nil, mediaProvider: nil, shrunk: shrunk, onTitleFrame: { frame = $0 }, onShowRequests: { })
            .frame(width: 390, height: 200, alignment: .topLeading)
            .coordinateSpace(.named(WitlyInboxBarSpace.name))
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = .init(x: 0, y: 0, width: 390, height: 200)
        window.rootViewController = UIHostingController(rootView: top)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        return frame
    }
    
    /// Where the parts are in a top 300 points wide. Each is 60 wide and 44 high.
    private func starts(_ parts: [WitlyInboxTopPart], offset: CGFloat, isStacked: Bool = false) throws -> [WitlyInboxTopPart: CGPoint] {
        let views = Dictionary(uniqueKeysWithValues: parts.map { ($0, UIView()) })
        let top = WitlyInboxTopLayout(isStacked: isStacked, titleOffset: offset) {
            ForEach(parts, id: \.self) { part in
                PlainView(view: views[part] ?? UIView())
                    .frame(width: 60, height: 44)
                    .layoutValue(key: WitlyInboxTopPart.self, value: part)
            }
        }
        .frame(width: 300, height: 200, alignment: .topLeading)
        .ignoresSafeArea()
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = .init(x: 0, y: 0, width: 300, height: 200)
        let controller = UIHostingController(rootView: top)
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        return views.mapValues { $0.convert(CGPoint.zero, to: controller.view) }
    }
    
    private struct PlainView: UIViewRepresentable {
        let view: UIView
        
        func makeUIView(context: Context) -> UIView {
            view
        }
        
        func updateUIView(_ view: UIView, context: Context) { }
    }
    
    private func height(_ title: String, _ waiting: WitlyWaitingRequests?, _ noSignal: WitlyInboxTop.NoSignal = .none, width: CGFloat,
                        textSize: DynamicTypeSize) -> CGFloat {
        let top = WitlyInboxTop(title: title, waiting: waiting, noSignal: noSignal, mediaProvider: nil) { }
        return UIHostingController(rootView: top.dynamicTypeSize(textSize)).sizeThatFits(in: .init(width: width, height: 1000)).height
    }
}

/// When a line may come and go under the title, and what the list does then.
@MainActor
struct WitlyInboxTopPaceTests {
    private static let pause = Duration.milliseconds(50)
    /// Of the top without a line, and with one.
    private static let low: CGFloat = 80
    private static let high: CGFloat = 140
    
    private let pace = WitlyInboxTopPace(pause: Self.pause)
    private let scrollView = MovingScrollView(frame: .init(x: 0, y: 0, width: 390, height: 800))
    private let nothing = WitlyInboxTopPace.Content()
    private let two = WitlyInboxTopPace.Content(waiting: WitlyWaitingRequests(WitlyMadeUp.waiting.prefix(2).map { HomeScreenRoom(summary: $0) }))
    
    init() {
        scrollView.contentSize = .init(width: 390, height: 8000)
        pace.scrollView = scrollView
        pace.titleHeight = Self.low - WitlyInboxTop.paddingTop - WitlyInboxTop.paddingBottom
    }
    
    @Test
    func whatIsThereFromTheStartShowsAtOnce() {
        pace.want(two)
        #expect(pace.content == two)
    }
    
    @Test
    func nothingComesOrGoesUnderAFinger() async throws {
        start(nothing)
        pace.isTouched = true
        pace.want(two)
        try await settle()
        #expect(pace.content == nothing)
        pace.isTouched = false
        try await expect(two)
        
        pace.isTouched = true
        pace.want(nothing)
        try await settle()
        #expect(pace.content == two)
        pace.isTouched = false
        try await expect(nothing)
    }
    
    @Test("The line about the phone comes and goes in the same way. The pill about what is being made floats, and moves nothing")
    func thePhoneLineWaitsForTheFingerToo() async throws {
        let line = WitlyInboxTopPace.Content(isWaitingForPhone: true)
        start(nothing)
        pace.isTouched = true
        pace.want(line)
        try await settle()
        #expect(pace.content == nothing)
        pace.isTouched = false
        try await expect(line)
    }
    
    @Test
    func nothingComesWhileTheListIsMoving() async throws {
        start(nothing)
        scrollView.isMoving = true
        pace.want(two)
        try await settle()
        #expect(pace.content == nothing)
        scrollView.isMoving = false
        try await expect(two)
    }
    
    /// VoiceOver, a keyboard or a tap on the clock moves it without a finger.
    @Test
    func nothingComesWhileTheListMovesByItself() async throws {
        let pace = WitlyInboxTopPace(pause: .milliseconds(400))
        pace.scrollView = scrollView
        pace.want(nothing)
        pace.want(two)
        for _ in 0..<10 {
            try await Task.sleep(for: .milliseconds(60))
            pace.listMoved()
        }
        // Longer than the pause since it was wanted, but not since the last move.
        #expect(pace.content == nothing)
        for _ in 0..<200 where pace.content != two {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(pace.content == two)
    }
    
    @Test
    func whatIsOverBeforeTheFingerIsGoneNeverShows() async throws {
        start(nothing)
        pace.isTouched = true
        pace.want(two)
        pace.want(nothing)
        pace.isTouched = false
        try await settle()
        #expect(pace.content == nothing)
    }
    
    @Test
    func theChatsInViewStayWhereTheyAreInAListThatIsScrolledDown() async throws {
        start(nothing)
        scrollView.contentOffset.y = 900
        pace.want(two)
        try await expect(two)
        pace.heightChanged(to: Self.high)
        #expect(scrollView.contentOffset.y == 900 + Self.high - Self.low)
        
        pace.want(nothing)
        try await expect(nothing)
        pace.heightChanged(to: Self.low)
        #expect(scrollView.contentOffset.y == 900)
    }
    
    /// Its place is counted from before the change, so it can't be moved twice.
    @Test
    func theListIsMovedOnlyOnceIfSwiftUIMovesItToo() async throws {
        start(nothing)
        scrollView.contentOffset.y = 900
        pace.want(two)
        try await expect(two)
        scrollView.contentOffset.y = 960
        pace.heightChanged(to: Self.high)
        #expect(scrollView.contentOffset.y == 960)
    }
    
    @Test
    func atTheTopTheListMovesDownAndNothingIsScrolled() async throws {
        start(nothing)
        pace.want(two)
        try await expect(two)
        pace.heightChanged(to: Self.high)
        #expect(scrollView.contentOffset.y == 0)
        
        pace.want(nothing)
        try await expect(nothing)
        pace.heightChanged(to: Self.low)
        #expect(scrollView.contentOffset.y == 0)
    }
    
    /// Less is scrolled than the line is high, so the list would have to end below its top.
    @Test
    func aLineThatGoesNeverPullsTheListBelowItsTop() async throws {
        start(two, height: Self.high)
        scrollView.contentOffset.y = 20
        pace.want(nothing)
        try await expect(nothing)
        pace.heightChanged(to: Self.low)
        #expect(scrollView.contentOffset.y == 20)
    }
    
    /// Nobody sees it move, so it is in place when they come back.
    @Test
    func behindAnOpenChatAListAtItsTopChangesAtOnce() {
        start(nothing)
        pace.isShown = false
        pace.want(two)
        #expect(pace.content == two)
        pace.heightChanged(to: Self.high)
        #expect(scrollView.contentOffset.y == 0)
    }
    
    @Test("The slim bar follows the list, and nothing is drawn again far down or while it is pulled")
    func howFarItIsScrolled() {
        start(nothing)
        for (offset, scrolled) in [(20, 20), (-40, 0), (300, 300), (900, 600), (5000, 600), (0, 0)] as [(CGFloat, CGFloat)] {
            scrollView.contentOffset.y = offset
            pace.listMoved()
            #expect(pace.scrolled == scrolled)
        }
    }
    
    @Test("A fraction of a point that is left over still counts as the top, so VoiceOver reads the bar first")
    func aLeftoverFractionIsTheTop() {
        start(nothing)
        for (offset, isScrolled) in [(0, false), (0.33, false), (1, true), (300, true), (0.33, false)] as [(CGFloat, Bool)] {
            scrollView.contentOffset.y = offset
            pace.listMoved()
            #expect(pace.isScrolled == isScrolled, "\(offset) points")
        }
    }
    
    /// Not through the scroll view, which rounds the offset it is given.
    @Test(arguments: [(0, false), (0.5, false), (0.51, true), (1, true)] as [(CGFloat, Bool)])
    func fromWhereItIsScrolled(distance: CGFloat, isScrolled: Bool) {
        #expect(WitlyInboxTopPace.isScrolled(distance) == isScrolled)
    }
    
    @Test
    func aTapOnTheTitleGoesToTheTop() {
        start(nothing)
        scrollView.contentInset.top = 50
        scrollView.contentOffset.y = 900
        pace.goToTop(isAnimated: false)
        #expect(scrollView.contentOffset.y == -scrollView.adjustedContentInset.top)
        pace.listMoved()
        #expect(pace.scrolled == 0)
    }
    
    /// It may not be laid out before that, however long the chat is open.
    @Test
    func behindAnOpenChatAListThatIsScrolledDownWaits() async throws {
        start(nothing)
        scrollView.contentOffset.y = 900
        pace.isShown = false
        pace.want(two)
        try await settle()
        #expect(pace.content == nothing)
        
        // Not while the finger that swiped back is still there.
        pace.isTouched = true
        pace.isShown = true
        try await settle()
        #expect(pace.content == nothing)
        pace.isTouched = false
        try await expect(two)
        pace.heightChanged(to: Self.high)
        #expect(scrollView.contentOffset.y == 900 + Self.high - Self.low)
    }
    
    /// It was wanted just before the chat was opened.
    @Test
    func openingAChatEndsTheWait() async throws {
        start(nothing)
        scrollView.contentOffset.y = 900
        pace.want(two)
        pace.isShown = false
        try await settle()
        #expect(pace.content == nothing)
        pace.isShown = true
        try await expect(two)
    }
    
    /// Such as after another text size was chosen.
    @Test
    func anotherChangeOfTheHeightMovesNothing() {
        start(nothing)
        scrollView.contentOffset.y = 900
        pace.heightChanged(to: Self.high)
        #expect(scrollView.contentOffset.y == 900)
    }
    
    // MARK: - Fingers
    
    @Test
    func aFingerCountsUntilTheLastOneIsGone() {
        let recognizer = WitlyFingerWatch.Recognizer(target: nil, action: nil)
        var changes: [Bool] = []
        recognizer.onChange = { changes.append($0) }
        let (first, second) = (UITouch(), UITouch())
        
        recognizer.touchesBegan([first], with: UIEvent())
        recognizer.touchesBegan([second], with: UIEvent())
        recognizer.touchesEnded([first], with: UIEvent())
        #expect(changes == [true])
        recognizer.touchesCancelled([second], with: UIEvent())
        #expect(changes == [true, false])
    }
    
    @Test
    func watchingTakesNoTouchFromAnythingElse() {
        let recognizer = WitlyFingerWatch.Recognizer(target: nil, action: nil)
        let other = UIPanGestureRecognizer()
        #expect(!recognizer.canPrevent(other))
        #expect(!recognizer.canBePrevented(by: other))
        
        let window = UIWindow()
        let view = WitlyFingerWatch.WindowView()
        var shown: [Bool] = []
        view.onShown = { shown.append($0) }
        window.addSubview(view)
        #expect(window.gestureRecognizers?.contains(view.recognizer) == true)
        #expect(!view.recognizer.cancelsTouchesInView && !view.recognizer.delaysTouchesBegan && !view.recognizer.delaysTouchesEnded)
        view.removeFromSuperview()
        #expect(window.gestureRecognizers?.contains(view.recognizer) != true)
        #expect(shown == [true, false])
    }
    
    // MARK: - Helpers
    
    private func start(_ content: WitlyInboxTopPace.Content, height: CGFloat = Self.low) {
        pace.want(content)
        pace.heightChanged(to: height)
    }
    
    private func settle() async throws {
        try await Task.sleep(for: Self.pause * 5)
    }
    
    private func expect(_ content: WitlyInboxTopPace.Content) async throws {
        for _ in 0..<200 where pace.content != content {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(pace.content == content)
    }
}

private final class MovingScrollView: UIScrollView {
    var isMoving = false
    
    override var isDecelerating: Bool {
        isMoving
    }
}
#endif
