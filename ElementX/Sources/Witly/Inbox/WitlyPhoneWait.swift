//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What a bridge says about bringing in chats, in the user's account data. What is missing or can't be read counts as not said.
nonisolated struct WitlyHistoryImport: Decodable, Equatable {
    static let whatsAppEventType = "com.witly.history_import.whatsapp"
    
    /// Nil for an app whose bridge never says it.
    static func eventType(of platform: WitlyPlatformIdentity) -> String? {
        switch platform {
        case .whatsapp: whatsAppEventType
        case .instagram: "com.witly.history_import.instagram"
        case .slack, .unknown: nil
        }
    }
    
    let isImporting: Bool
    /// Everything that came is in, and the phone has more to send but doesn't.
    let waitsForPhone: Bool
    /// From 0 to 100. Nil until the first large package.
    let phoneProgress: Double?
    
    private enum CodingKeys: String, CodingKey {
        case state
        case waitingForPhone = "waiting_for_phone"
        case phoneProgress = "phone_progress"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isImporting = try container.decode(String.self, forKey: .state) == "importing"
        waitsForPhone = isImporting && (try? container.decode(Bool.self, forKey: .waitingForPhone)) == true
        phoneProgress = try? container.decode(Double.self, forKey: .phoneProgress)
    }
    
    init?(json: String?) {
        guard let json, let new = try? JSONDecoder().decode(Self.self, from: Data(json.utf8)) else { return nil }
        self = new
    }
}

/// Whether Chats says that the import from WhatsApp waits for the phone. Once that can be seen it stays for a few seconds, and VoiceOver
/// says it once per import.
@Observable final class WitlyPhoneWait {
    static var text: String {
        UntranslatedL10n.screenWitlyInboxWaitingForPhone
    }
    
    private(set) var isWaiting = false
    /// Whether the bridge says that chats are being brought in, also while that waits for the phone.
    private(set) var isImporting = false
    /// What is wrong with the connection. The line in the list makes way for it.
    private(set) var trouble: WitlyConnectionTrouble?
    
    @ObservationIgnored private let minimum: Duration
    @ObservationIgnored private let interval: Duration
    @ObservationIgnored private let calmInterval: Duration
    @ObservationIgnored private let announce: @MainActor (String) -> Void
    @ObservationIgnored private let read: @MainActor () async -> String?
    @ObservationIgnored private var following: AnyCancellable?
    
    @ObservationIgnored private var latest: WitlyHistoryImport?
    /// Whether `latest` is from now, and not from before Chats was left.
    @ObservationIgnored private var isCurrent = false
    /// The inboxes on which it can be seen. While the phone turns there are two.
    @ObservationIgnored private var seenIn: Set<UUID> = []
    @ObservationIgnored private var seenSince: ContinuousClock.Instant?
    @ObservationIgnored private var ending: Task<Void, Never>?
    
    @ObservationIgnored private var hasSpoken = false
    @ObservationIgnored private var isImportOver = false
    @ObservationIgnored private var progress: Double?
    
    /// - Parameters:
    ///   - trouble: on the main thread.
    ///   - minimum: how long it stays once it can be seen.
    ///   - interval: between two looks while chats are being brought in.
    ///   - calmInterval: the same at any other time.
    ///   - read: gets the content of the event.
    ///   - announce: tells VoiceOver.
    init(trouble: AnyPublisher<WitlyConnectionTrouble?, Never> = Just<WitlyConnectionTrouble?>(nil).eraseToAnyPublisher(),
         minimum: Duration = .seconds(5),
         interval: Duration = .seconds(3),
         calmInterval: Duration = .seconds(15),
         read: @escaping @MainActor () async -> String?,
         announce: @escaping @MainActor (String) -> Void = { AccessibilityNotification.Announcement($0).post() }) {
        self.minimum = minimum
        self.interval = interval
        self.calmInterval = calmInterval
        self.announce = announce
        self.read = read
        following = trouble.sink { [weak self] new in
            guard let self, new != self.trouble else { return }
            self.trouble = new
        }
    }
    
    convenience init(clientProxy: ClientProxyProtocol, network: CurrentValuePublisher<NetworkMonitorReachability, Never>) {
        let trouble = network.combineLatest(clientProxy.homeserverReachabilityPublisher, clientProxy.loadingStatePublisher)
            .receive(on: DispatchQueue.main)
            .map { WitlyConnectionTrouble(network: $0, server: $1, loading: $2) }
            .eraseToAnyPublisher()
        self.init(trouble: trouble) {
            // From the phone's own store, which every sync fills. It asks the server nothing.
            guard case .success(let json) = await clientProxy.witlyAccountDataEvent(eventType: WitlyHistoryImport.whatsAppEventType) else { return nil }
            return json
        }
    }
    
    /// Looks from time to time, until the task is cancelled. The SDK only tells about changes of account data that it knows itself.
    func watch() async {
        defer { isCurrent = false }
        while !Task.isCancelled {
            let new = await WitlyHistoryImport(json: read())
            guard !Task.isCancelled else { return }
            update(new)
            try? await Task.sleep(for: new?.isImporting == true ? interval : calmInterval)
        }
    }
    
    /// Whether the user can see it on this inbox right now.
    func setSeen(_ isSeen: Bool, in inboxID: UUID) {
        if isSeen {
            seenIn.insert(inboxID)
            startCounting()
        } else {
            seenIn.remove(inboxID)
            guard seenIn.isEmpty else { return }
            seenSince = nil
            if latest?.waitsForPhone != true {
                end()
            }
        }
    }
    
    // MARK: - Private
    
    private func update(_ new: WitlyHistoryImport?) {
        noticeNewImport(new)
        latest = new
        isCurrent = true
        let isImportingNow = new?.isImporting == true
        if isImporting != isImportingNow {
            isImporting = isImportingNow
        }
        if new?.waitsForPhone == true {
            ending?.cancel()
            ending = nil
            if !isWaiting {
                isWaiting = true
            }
            startCounting()
        } else {
            endInTime()
        }
    }
    
    /// An import that stopped before the phone had sent everything can go on later, and is still the same one.
    private func noticeNewImport(_ new: WitlyHistoryImport?) {
        guard let new else { return }
        if new.isImporting {
            if isImportOver || (progress != nil && new.phoneProgress == nil) {
                hasSpoken = false
            }
            isImportOver = false
            progress = new.phoneProgress
        } else if let progress = new.phoneProgress, progress >= 100 {
            isImportOver = true
        }
    }
    
    private func startCounting() {
        guard isWaiting, isCurrent, !seenIn.isEmpty, seenSince == nil else { return }
        seenSince = .now
        if !hasSpoken {
            hasSpoken = true
            announce(Self.text)
        }
    }
    
    private func endInTime() {
        guard isWaiting, ending == nil else { return }
        let left = seenSince.map { minimum - $0.duration(to: .now) } ?? .zero
        guard left > .zero else { return end() }
        ending = Task { [weak self] in
            try? await Task.sleep(for: left)
            guard !Task.isCancelled else { return }
            self?.end()
        }
    }
    
    private func end() {
        ending?.cancel()
        ending = nil
        // The next wait has its own time, also if the inbox never stopped saying it.
        seenSince = nil
        if isWaiting {
            isWaiting = false
        }
    }
}

/// The line under the title of Chats, which looks as "Syncing" does in You.
struct WitlyPhoneWaitLine: View {
    /// The import goes on, and doesn't wait for the phone.
    var isImporting = false
    
    var body: some View {
        Text(isImporting ? UntranslatedL10n.screenWitlyPlatformsDescriptionConnectedImporting : WitlyPhoneWait.text)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier(isImporting ? WitlyInboxA11yIdentifiers.importing : WitlyInboxA11yIdentifiers.phoneWait)
    }
}

/// Keeps `phoneWait` current for as long as this inbox shows and the app is in front.
struct WitlyPhoneWaitUpdates: ViewModifier {
    let phoneWait: WitlyPhoneWait
    let inboxID: UUID
    /// Whether the inbox says it, and nothing covers it.
    let isSaid: Bool
    
    @State private var isOnScreen = false
    @State private var isInBackground = false
    
    private let backgrounds = NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
    private let returns = NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
    
    init(phoneWait: WitlyPhoneWait, inboxID: UUID, isSaid: Bool) {
        self.phoneWait = phoneWait
        self.inboxID = inboxID
        self.isSaid = isSaid
    }
    
    func body(content: Content) -> some View {
        content
            .task(id: isInBackground) {
                guard !isInBackground else { return }
                await phoneWait.watch()
            }
            .onReceive(backgrounds) { _ in isInBackground = true }
            .onReceive(returns) { _ in isInBackground = false }
            .onAppear {
                isOnScreen = true
                phoneWait.setSeen(isSaid, in: inboxID)
            }
            .onDisappear {
                isOnScreen = false
                phoneWait.setSeen(false, in: inboxID)
            }
            .onChange(of: isSaid) {
                if isOnScreen {
                    phoneWait.setSeen(isSaid, in: inboxID)
                }
            }
    }
}
