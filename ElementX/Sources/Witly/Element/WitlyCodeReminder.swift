//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import UIKit

/// Says once, calmly, that there is a recovery code to keep. Witly makes the code by itself and saves it on the phone, so until now
/// nobody heard of it before they needed it.
///
/// **Done** is when the person says so, or makes or enters a code by hand. That is remembered for the account, in its own account data
/// on the homeserver, so that it counts on every phone. What stands there is the ID of the key that the code opens, which the
/// homeserver has given out anyway (`m.secret_storage.default_key`). Nothing about the code itself is in it. A later code has another
/// ID, so it starts over.
///
/// The phone remembers it too: for the time without a connection, and until the homeserver has it.
final class WitlyCodeReminder {
    nonisolated struct Status: Equatable {
        /// Nil while nobody can tell, and while there is no code in use, such as with the backup switched off.
        var isKept: Bool?
        /// There are chats, and the app was opened on another day than the first one.
        var isDue = false
        /// The card in Chats was tapped or closed.
        var isCardOver = false
        /// Nobody has seen the code yet, and the one from before no longer works.
        var endsOldCode = false
        /// Nobody has seen the code yet, as the answer about it got lost. One that Witly has made by itself doesn't count as such.
        var isUnseen = false
        
        /// Also where nothing can be said about it.
        static let kept = Status(isKept: true)
        
        var showsRow: Bool {
            isKept == false && isDue
        }
        
        var showsCard: Bool {
            showsRow && !isCardOver
        }
    }
    
    /// What the homeserver says about a part of the account data.
    nonisolated enum Answer {
        case content(Data)
        case missing
        case unclear
    }
    
    struct Source {
        /// Whether recovery works with a code, and nothing about that is in doubt.
        let isCodeInUse: @MainActor () -> Bool
        /// Whether this phone could show the code.
        let hasWorkingCode: @MainActor () async -> Bool
        let read: @MainActor (_ type: String) async -> Answer
        let write: @MainActor (_ type: String, _ content: String) async -> Bool
    }
    
    /// What the phone remembers of one code.
    nonisolated struct Memory: Codable, Equatable {
        /// Nil for a code that was just made or entered by hand, until the homeserver says which key that is.
        var key: String?
        let firstSeen: Date
        var isDue = false
        var isKept = false
        var isCardOver = false
        /// The homeserver has said once whether the code is kept.
        var hasAnswer = false
        /// The homeserver has it that the code is kept.
        var isSent = false
        /// Nil as `false`, also for what an earlier version left.
        var endsOldCode: Bool?
    }
    
    /// What the account remembers. Each is the ID of a key.
    nonisolated struct Note: Codable, Equatable {
        var keptKey: String?
        var cardKey: String?
        
        enum CodingKeys: String, CodingKey {
            case keptKey = "kept_key"
            case cardKey = "card_key"
        }
    }
    
    static let eventType = "com.witly.recovery_code"
    
    /// Another code counts now, and what the phone remembers is about that one.
    private static let hasOtherCode = PassthroughSubject<String, Never>()
    
    private let source: Source
    private let userID: String
    private let defaults: UserDefaults?
    private let now: () -> Date
    private let calendar: Calendar
    private var memory: Memory?
    private var hasChats = false
    private var openedAt: Date
    /// An answer to an older look is left aside.
    private var looks = 0
    private var cancellables = Set<AnyCancellable>()
    
    private let statusSubject = CurrentValueSubject<Status, Never>(.init())
    var status: CurrentValuePublisher<Status, Never> {
        statusSubject.asCurrentValuePublisher()
    }
    
    /// - Parameters:
    ///   - hasChats: whether an app is connected and its chats are there.
    ///   - changes: something that `source` looks at may be different.
    ///   - defaults: where the phone remembers it, nil for nowhere.
    init(source: Source, hasChats: AnyPublisher<Bool, Never>, changes: AnyPublisher<Void, Never> = Empty().eraseToAnyPublisher(),
         userID: String, defaults: UserDefaults?, memory: Memory? = nil, now: @escaping () -> Date = { .now }, calendar: Calendar = .current) {
        self.source = source
        self.userID = userID
        self.defaults = defaults
        self.now = now
        self.calendar = calendar
        self.memory = memory ?? Self.load(userID: userID, from: defaults)
        openedAt = now()
        
        hasChats
            .removeDuplicates()
            .sink { [weak self] in
                self?.hasChats = $0
                self?.lookSoon()
            }
            .store(in: &cancellables)
        changes
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.lookSoon() }
            .store(in: &cancellables)
        Self.hasOtherCode
            .filter { $0 == userID }
            .sink { [weak self] _ in
                guard let self else { return }
                looks += 1
                self.memory = Self.load(userID: userID, from: defaults)
                if source.isCodeInUse() {
                    publish()
                }
                lookSoon()
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                self?.opened()
                self?.lookSoon()
            }
            .store(in: &cancellables)
    }
    
    /// Known at once, also while nobody can say whether the code is in use.
    var isCodeKept: Bool {
        memory?.isKept == true
    }
    
    /// A new code that counts and that nobody has seen, as the answer about it got lost. Known at once too.
    var unseenCode: WitlyUnclearCode? {
        guard let memory, !memory.isKept else { return nil }
        return memory.endsOldCode.map { $0 ? .replacesOld : .first }
    }
    
    // MARK: - What the person does
    
    /// "I've saved it".
    func codeWasKept() async {
        change {
            $0.isKept = true
            $0.isCardOver = true
            $0.isSent = false
        }
        await refresh()
    }
    
    /// Either tap on the card.
    func cardWasTapped() async {
        change { $0.isCardOver = true }
        await refresh()
    }
    
    /// The person has just made or entered a code, so they have it. Also before the app has a reminder, as during a sign-in.
    static func codeWasKeptByHand(userID: String, defaults: UserDefaults = .standard) async {
        save(.init(key: nil, firstSeen: .now, isKept: true, isCardOver: true), userID: userID, in: defaults)
        hasOtherCode.send(userID)
    }
    
    /// "Later" below a code that was just made. The row in You shows at once, the card in Chats from another day on.
    static func codeWasPutOff(userID: String, defaults: UserDefaults = .standard, now: Date = .now) {
        save(.init(key: nil, firstSeen: now, isDue: true, hasAnswer: true), userID: userID, in: defaults)
        hasOtherCode.send(userID)
    }
    
    /// A new code whose answer got lost turned out to count. This is said at once: one that somebody has on paper may have stopped working.
    static func codeIsUnseen(userID: String, endsOldCode: Bool, defaults: UserDefaults = .standard) {
        save(.init(key: nil, firstSeen: .now, isDue: true, hasAnswer: true, endsOldCode: endsOldCode), userID: userID, in: defaults)
        hasOtherCode.send(userID)
    }
    
    /// The account leaves this phone.
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: defaultsKey(userID))
    }
    
    // MARK: - Looking
    
    /// The app was opened. Past midnight alone doesn't count as another day.
    func opened() {
        openedAt = now()
    }
    
    func refresh() async {
        looks += 1
        let look = looks
        guard source.isCodeInUse() else { return send(.init()) }
        
        switch await source.read(WitlyRecoveryCodeCheck.defaultKeyType) {
        case .content(let content):
            guard look == looks else { return }
            guard let key = WitlyRecoveryCodeCheck.defaultKeyID(content) else { return send(.init()) }
            await refresh(key, look: look)
        case .missing:
            guard look == looks else { return }
            send(.init())
        case .unclear:
            guard look == looks else { return }
            publish()
        }
    }
    
    private func refresh(_ key: String, look: Int) async {
        var memory = memory ?? Memory(key: key, firstSeen: now())
        if memory.key == nil {
            memory.key = key
        } else if memory.key != key {
            memory = Memory(key: key, firstSeen: now())
        }
        remember(memory)
        guard !memory.isKept || !memory.isSent else { return publish() }
        
        let answer = await source.read(Self.eventType)
        guard look == looks else { return }
        let note: Note? = switch answer {
        case .content(let content): (try? JSONDecoder().decode(Note.self, from: content)) ?? Note()
        case .missing: Note()
        case .unclear: nil
        }
        guard let note else { return publish() }
        
        memory.hasAnswer = true
        memory.isKept = memory.isKept || note.keptKey == key
        memory.isCardOver = memory.isCardOver || note.cardKey == key
        if !memory.isKept, !memory.isDue, hasChats, isAnotherDay(than: memory.firstSeen) {
            memory.isDue = await source.hasWorkingCode()
            guard look == looks else { return }
        }
        remember(memory)
        publish()
        
        var ownNote = note
        ownNote.keptKey = memory.isKept ? key : note.keptKey
        ownNote.cardKey = memory.isCardOver ? key : note.cardKey
        if ownNote != note {
            guard let content = try? String(data: JSONEncoder().encode(ownNote), encoding: .utf8),
                  await source.write(Self.eventType, content), look == looks else { return }
        }
        memory.isSent = memory.isKept
        remember(memory)
    }
    
    private func isAnotherDay(than day: Date) -> Bool {
        openedAt > day && !calendar.isDate(openedAt, inSameDayAs: day)
    }
    
    private func lookSoon() {
        Task { [weak self] in await self?.refresh() }
    }
    
    private func change(_ change: (inout Memory) -> Void) {
        var memory = memory ?? Memory(key: nil, firstSeen: now())
        change(&memory)
        remember(memory)
        publish()
    }
    
    /// What the phone knows by itself.
    private func publish() {
        guard let memory else { return send(.init()) }
        // Before another day it is only due if the person put it off, or if nobody has seen the code.
        let waitsForCard = memory.isDue && memory.endsOldCode == nil && !isAnotherDay(than: memory.firstSeen)
        send(.init(isKept: memory.isKept ? true : memory.hasAnswer ? false : nil, isDue: memory.isDue, isCardOver: memory.isCardOver || waitsForCard,
                   endsOldCode: memory.endsOldCode == true && !memory.isKept, isUnseen: memory.endsOldCode != nil && !memory.isKept))
    }
    
    private func send(_ status: Status) {
        guard status != statusSubject.value else { return }
        statusSubject.send(status)
    }
    
    // MARK: - On the phone
    
    private func remember(_ memory: Memory) {
        guard memory != self.memory else { return }
        self.memory = memory
        Self.save(memory, userID: userID, in: defaults)
    }
    
    private static func save(_ memory: Memory, userID: String, in defaults: UserDefaults?) {
        guard let data = try? JSONEncoder().encode(memory) else { return }
        defaults?.set(data, forKey: defaultsKey(userID))
    }
    
    private static func load(userID: String, from defaults: UserDefaults?) -> Memory? {
        defaults?.data(forKey: defaultsKey(userID)).flatMap { try? JSONDecoder().decode(Memory.self, from: $0) }
    }
    
    private static func defaultsKey(_ userID: String) -> String {
        "witly.code_reminder.\(userID)"
    }
    
    #if DEBUG
    /// For made-up data, which has no `ClientProxy`.
    static var madeUp: WitlyCodeReminder?
    #endif
}

extension WitlyCodeReminder {
    convenience init(clientProxy: ClientProxy) {
        let controller = clientProxy.secureBackupController
        let changes = Publishers.Merge3(controller.recoveryState.map { _ in }, controller.keyBackupState.map { _ in },
                                        clientProxy.verificationStatePublisher.map { _ in }).eraseToAnyPublisher()
        self.init(source: .init(isCodeInUse: { [weak clientProxy] in
            guard let clientProxy else { return false }
            let controller = clientProxy.secureBackupController
            return clientProxy.verificationStatePublisher.value == .verified && controller.recoveryState.value == .enabled && controller.witlyUnclearCode == nil
                && controller.keyBackupState.value == .enabled && WitlyRecoverySaveCheck(clientProxy: clientProxy).state == .settled
        }, hasWorkingCode: { [weak clientProxy] in
            guard let clientProxy else { return false }
            return await WitlySavedRecoveryCode.copy(for: clientProxy) == .works
        }, read: { [weak clientProxy] type in
            await clientProxy?.witlyAccountDataNow(type) ?? .unclear
        }, write: { [weak clientProxy] type, content in
            guard case .success = await clientProxy?.setWitlyAccountDataEvent(eventType: type, content: content) else { return false }
            return true
        }), hasChats: clientProxy.witlyAppsWithChats.map { !$0.isEmpty }.eraseToAnyPublisher(), changes: changes,
        userID: clientProxy.userID, defaults: .standard)
    }
}

extension ClientProxyProtocol {
    /// Nil on made-up data and in tests. Then a code counts as kept.
    var witlyCodeReminder: WitlyCodeReminder? {
        #if DEBUG
        if let madeUp = WitlyCodeReminder.madeUp {
            return madeUp
        }
        #endif
        return (self as? ClientProxy)?.witlyReminder
    }
}

extension WitlyCodeReminder? {
    /// The current one first.
    var statuses: AnyPublisher<WitlyCodeReminder.Status, Never> {
        self?.status.eraseToAnyPublisher() ?? Just(.kept).eraseToAnyPublisher()
    }
}
