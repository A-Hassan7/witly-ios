//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// Synthetic backend: scripted device lists and sign-out answers. No real service or account is involved.
private actor FakeDevicesService: WitlyDevicesService {
    private var lists: [Result<[WitlyDevice], Error>]
    private var signOuts: [Result<Void, Error>]
    private(set) var loadCount = 0
    private(set) var signedOut: [String] = []
    
    init(lists: [Result<[WitlyDevice], Error>], signOuts: [Result<Void, Error>] = []) {
        self.lists = lists
        self.signOuts = signOuts
    }
    
    func devices() async throws -> [WitlyDevice] {
        loadCount += 1
        return try (lists.count > 1 ? lists.removeFirst() : lists[0]).get()
    }
    
    func signOut(deviceID: String) async throws {
        signedOut.append(deviceID)
        try signOuts.removeFirst().get()
    }
    
    func signOutOtherDevices() async throws {
        signedOut.append("others")
        try signOuts.removeFirst().get()
    }
}

private let thisPhone = WitlyDevice(id: "inst-this", name: "iPhone 17", lastActiveAt: nil, isThisDevice: true)
private let otherPhone = WitlyDevice(id: "inst-other", name: "iPhone 13", lastActiveAt: nil, isThisDevice: false)

private func apiError(_ status: Int, _ code: String? = nil) -> AGChatAPIError {
    AGChatAPIError(status: status, detail: "synthetic", code: code)
}

@MainActor
struct WitlyDevicesTests {
    // MARK: - The list
    
    @Test(arguments: [("iPad Air", true), ("iPad Pro (11-inch) (M4)", true), ("iPhone 17", false), (nil, false)] as [(String?, Bool)])
    func anIPadIsATablet(name: String?, isTablet: Bool) {
        #expect(WitlyDevice(id: "made-up", name: name, lastActiveAt: nil, isThisDevice: false).isTablet == isTablet)
    }
    
    @Test
    func theServerAnswerDecodes() throws {
        let json = """
        {"devices": [{"device_id": "inst-a", "name": "iPhone 17", "last_active_at": "2026-12-01T10:00:00.123000Z", "this_device": true},
                     {"device_id": "inst-b", "name": null, "last_active_at": null, "this_device": false}]}
        """
        let devices = try AGChatAPIClient.jsonDecoder.decode(WitlyDeviceList.self, from: Data(json.utf8)).devices
        
        #expect(devices.map(\.id) == ["inst-a", "inst-b"])
        #expect(devices[0].isThisDevice)
        #expect(devices[0].lastActiveAt != nil)
        #expect(devices[1].name == nil)
    }
    
    @Test
    func loadingShowsTheDevices() async {
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([thisPhone, otherPhone])]))
        #expect(viewModel.context.viewState.list == .loading)
        
        await viewModel.load()
        
        #expect(viewModel.context.viewState.list == .loaded([thisPhone, otherPhone]))
    }
    
    @Test
    func aFailedFirstLoadSaysWhetherThePhoneIsOffline() async {
        let offline = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.failure(URLError(.notConnectedToInternet))]))
        let broken = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.failure(apiError(500))]))
        
        await offline.load()
        await broken.load()
        
        #expect(offline.context.viewState.list == .failed(.offline))
        #expect(broken.context.viewState.list == .failed(.other))
    }
    
    @Test
    func aFailedRefreshKeepsTheList() async {
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([thisPhone]),
                                                                                                             .failure(URLError(.notConnectedToInternet))]))
        await viewModel.load()
        await viewModel.load()
        
        #expect(viewModel.context.viewState.list == .loaded([thisPhone]))
        #expect(viewModel.context.viewState.notice == UntranslatedL10n.screenWitlyDevicesOffline)
    }
    
    @Test
    func beingSignedOutElsewhereGoesToSignIn() async {
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.failure(apiError(403, "device_signed_out"))]))
        var actions: [WitlyDevicesViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        
        await viewModel.load()
        
        #expect(actions == [.signedOutElsewhere])
        cancellable.cancel()
    }
    
    @Test("A list that the server only gives after a new sign-in logs nobody out")
    func listNeedsSignIn() async {
        let service = FakeDevicesService(lists: [.failure(apiError(403, "sign_in_required"))])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        var actions: [WitlyDevicesViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        
        await viewModel.load()
        
        #expect(actions.isEmpty)
        #expect(viewModel.context.viewState.list == .failed(.signInRequired))
        cancellable.cancel()
    }
    
    // MARK: - Not confirmed
    
    private func marked(_ viewModel: WitlyDevicesViewModel, _ device: WitlyDevice) -> Bool {
        viewModel.context.viewState.notConfirmedText(for: device) != nil
    }
    
    @Test
    func theMarkComesWithANewPhoneAndGoesOnceItIsConfirmed() async {
        let service = FakeDevicesService(lists: [.success([thisPhone]), .success([thisPhone, otherPhone])])
        var confirmed = WitlyConfirmedDevices.known([thisPhone.id])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service) { confirmed }
        await viewModel.load()
        #expect(viewModel.context.viewState.list == .loaded([thisPhone]))
        
        // The phone signs in while the page is open. It has no keys yet, so the homeserver doesn't name it.
        await viewModel.refresh()
        #expect(viewModel.context.viewState.list == .loaded([thisPhone, otherPhone]))
        #expect(viewModel.context.viewState.notConfirmedText(for: otherPhone, isPhone: true) == UntranslatedL10n.screenWitlyDevicesNotConfirmedIphone)
        #expect(viewModel.context.viewState.notConfirmedText(for: otherPhone, isPhone: false) == UntranslatedL10n.screenWitlyDevicesNotConfirmedIpad)
        #expect(!marked(viewModel, thisPhone))
        
        confirmed = .known([thisPhone.id, otherPhone.id])
        await viewModel.refresh()
        #expect(!marked(viewModel, otherPhone))
    }
    
    /// It would look as if somebody had just confirmed it.
    @Test
    func aFailedLookKeepsTheMark() async {
        var answers: [WitlyConfirmedDevices] = [.known([thisPhone.id]), .noAnswer, .unclear]
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([thisPhone, otherPhone])])) { answers.removeFirst() }
        await viewModel.load()
        #expect(marked(viewModel, otherPhone))
        await viewModel.refresh()
        #expect(marked(viewModel, otherPhone))
        // Another identity by now, so what was known is over.
        await viewModel.refresh()
        #expect(!marked(viewModel, otherPhone))
        #expect(viewModel.context.viewState.textAboveOthers() == nil)
    }
    
    @Test
    func aPhoneThatIsNotConfirmedItselfMarksNoOther() async {
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([thisPhone, otherPhone]), .success([thisPhone])])) { .notThisOne }
        await viewModel.load()
        #expect(!marked(viewModel, otherPhone))
        #expect(!marked(viewModel, thisPhone))
        #expect(viewModel.context.viewState.textAboveOthers(isPhone: true) == UntranslatedL10n.screenWitlyDevicesThisNotConfirmedIphone)
        #expect(viewModel.context.viewState.textAboveOthers(isPhone: false) == UntranslatedL10n.screenWitlyDevicesThisNotConfirmedIpad)
        // There is nothing to say without another device.
        await viewModel.refresh()
        #expect(viewModel.context.viewState.textAboveOthers() == nil)
    }
    
    @Test
    func theListWaitsForItsMarksButNotForLong() async throws {
        let (answers, sender) = AsyncStream<WitlyConfirmedDevices>.makeStream()
        func viewModel(patience: Duration) -> WitlyDevicesViewModel {
            .init(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([thisPhone, otherPhone])]),
                  confirmedDevices: {
                      for await answer in answers {
                          return answer
                      }
                      return .noAnswer
                  }, checkDelay: patience)
        }
        let patient = viewModel(patience: .seconds(60))
        let load = Task { await patient.load() }
        try await Task.sleep(for: .milliseconds(100))
        #expect(patient.context.viewState.list == .loading)
        sender.yield(.known([thisPhone.id]))
        await load.value
        #expect(marked(patient, otherPhone))
        #expect(patient.context.viewState.list == .loaded([thisPhone, otherPhone]))
        
        let impatient = viewModel(patience: .milliseconds(10))
        let secondLoad = Task { await impatient.load() }
        for _ in 0..<200 where impatient.context.viewState.list == .loading {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(impatient.context.viewState.list == .loaded([thisPhone, otherPhone]))
        #expect(!marked(impatient, otherPhone))
        sender.yield(.known([thisPhone.id]))
        await secondLoad.value
        #expect(marked(impatient, otherPhone))
    }
    
    /// Our server sorts by the last activity. A row that moves could take the tap that was meant for another.
    @Test
    func theRowsKeepTheirOrderWhileThePageIsOpen() async {
        let tablet = WitlyDevice(id: "inst-tablet", name: "iPad Air", lastActiveAt: nil, isThisDevice: false)
        let newPhone = WitlyDevice(id: "inst-new", name: "iPhone 17", lastActiveAt: nil, isThisDevice: false)
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([thisPhone, otherPhone, tablet]),
                                                                                                             .success([thisPhone, newPhone, tablet, otherPhone]),
                                                                                                             .success([thisPhone, newPhone, tablet])]))
        await viewModel.load()
        await viewModel.refresh()
        #expect(viewModel.context.viewState.list == .loaded([thisPhone, otherPhone, tablet, newPhone]))
        await viewModel.load()
        #expect(viewModel.context.viewState.list == .loaded([thisPhone, tablet, newPhone]))
    }
    
    @Test
    func theQuestionSaysWhichDeviceItIs() {
        let phone = WitlyDevice(id: "inst-a", name: "iPhone 17", lastActiveAt: .now, isThisDevice: false)
        var state = WitlyDevicesViewState(list: .loaded([thisPhone, phone]))
        #expect(state.signOutFacts(for: .one(phone)) == ["Last active today"])
        #expect(state.signOutFacts(for: .allOthers).isEmpty)
        state.confirmedDevices = [thisPhone.id]
        #expect(state.signOutFacts(for: .one(phone)) == ["Not confirmed", "Last active today"])
        #expect(WitlyBoardModel.joined(state.signOutFacts(for: .one(phone))) == "Not confirmed · Last active today")
    }
    
    @Test
    func twoThatLookTheSameShowTheTimeToo() throws {
        let noon = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 12)))
        func phone(_ id: String, name: String = "iPhone 17", _ date: Date?) -> WitlyDevice {
            .init(id: id, name: name, lastActiveAt: date, isThisDevice: false)
        }
        let (first, second) = (phone("a", noon), phone("b", noon.addingTimeInterval(-7200)))
        var state = WitlyDevicesViewState(list: .loaded([thisPhone, first, second]))
        #expect(state.activity(of: first) == WitlyDeviceActivity.label(first.activity, at: noon))
        #expect(state.activity(of: first) != state.activity(of: second))
        #expect(state.signOutFacts(for: .one(second)) == [state.activity(of: second)])
        
        // The mark tells them apart already.
        state.confirmedDevices = ["a"]
        #expect(state.activity(of: first) == first.activity)
        // So does the name, or another day.
        state = .init(list: .loaded([thisPhone, first, phone("c", name: "iPhone 16", noon), phone("d", noon.addingTimeInterval(-86400 * 3))]))
        #expect(state.activity(of: first) == first.activity)
        // Nobody knows a time.
        state = .init(list: .loaded([phone("e", nil), phone("f", nil)]))
        #expect(state.activity(of: phone("e", nil)) == "Signed in")
    }
    
    @Test
    func theTimeIsThatOfTheDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 14, minute: 32)))
        #expect(WitlyDeviceActivity.label("Last active today", at: date, calendar: calendar, locale: .init(identifier: "en_GB")) == "Last active today at 14:32")
    }
    
    @Test
    func voiceOverReadsTheNameTheMarkAndThenTheLine() {
        let text = otherPhone.spokenText(notConfirmed: "Nobody has confirmed it.", activity: otherPhone.activity)
        #expect(text == "iPhone 13, Not confirmed. Nobody has confirmed it. Signed in")
        #expect(otherPhone.spokenText(notConfirmed: nil, activity: otherPhone.activity) == "iPhone 13, Signed in")
    }
    
    @Test
    func aLookThatNobodyAskedForFailsQuietly() async {
        let service = FakeDevicesService(lists: [.success([thisPhone]), .failure(URLError(.notConnectedToInternet))])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        await viewModel.load()
        await viewModel.refresh()
        #expect(await service.loadCount == 2)
        #expect(viewModel.context.viewState.list == .loaded([thisPhone]))
        #expect(viewModel.context.viewState.notice == nil)
        
        // Nor does it change the page under a question.
        viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
        await viewModel.refresh()
        #expect(await service.loadCount == 2)
    }
    
    private func wait(for text: String?, in viewModel: WitlyDevicesViewModel) async throws {
        for _ in 0..<200 where viewModel.context.viewState.textAboveOthers() != text {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(viewModel.context.viewState.textAboveOthers() == text)
    }
    
    @Test
    func thePageSaysWhenItCanNotTell() async throws {
        var answer = WitlyConfirmedDevices.known([thisPhone.id])
        let service = FakeDevicesService(lists: [.success([thisPhone, otherPhone])])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service, confirmedDevices: { answer },
                                              checkDelay: .milliseconds(50), checkLimit: .milliseconds(400))
        await viewModel.load()
        #expect(viewModel.context.viewState.textAboveOthers() == nil)
        
        answer = .noAnswer
        await viewModel.refresh()
        #expect(viewModel.context.viewState.textAboveOthers() == nil)
        try await wait(for: "Checking which devices are confirmed…", in: viewModel)
        #expect(marked(viewModel, otherPhone))
        // Looking once more doesn't start over.
        await viewModel.refresh()
        try await wait(for: "Witly can’t check right now which devices are confirmed.", in: viewModel)
        #expect(marked(viewModel, otherPhone))
        
        // One that doesn't fit says nothing about the others.
        answer = .unclear
        await viewModel.refresh()
        #expect(!marked(viewModel, otherPhone))
        #expect(viewModel.context.viewState.textAboveOthers() != nil)
        
        answer = .known([thisPhone.id, otherPhone.id])
        await viewModel.refresh()
        #expect(viewModel.context.viewState.textAboveOthers() == nil)
        try await Task.sleep(for: .milliseconds(500))
        #expect(viewModel.context.viewState.textAboveOthers() == nil)
    }
    
    @Test
    func onlyOneLineStandsAboveTheOthers() {
        var state = WitlyDevicesViewState(list: .loaded([thisPhone, otherPhone]), isThisDeviceUnconfirmed: true, check: .failing)
        #expect(state.textAboveOthers(isPhone: true) == UntranslatedL10n.screenWitlyDevicesThisNotConfirmedIphone)
        state.isThisDeviceUnconfirmed = false
        #expect(state.textAboveOthers() == UntranslatedL10n.screenWitlyDevicesCannotCheckConfirmed)
        state.list = .loaded([thisPhone])
        #expect(state.textAboveOthers() == nil)
    }
    
    // MARK: - This device
    
    /// The app goes by its own device ID.
    @Test
    func anotherDeviceIsNeverThisOne() async {
        let own = WitlyDevice(id: thisPhone.id, name: "iPhone 17", lastActiveAt: .now, isThisDevice: false)
        let other = WitlyDevice(id: otherPhone.id, name: "iPhone 13", lastActiveAt: .now, isThisDevice: true)
        let service = FakeDevicesService(lists: [.success([other, own]), .success([own])], signOuts: [.success(())])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service) { .known([thisPhone.id]) }
        await viewModel.load()
        
        guard case .loaded(let devices) = viewModel.context.viewState.list else {
            Issue.record("It has loaded")
            return
        }
        #expect(devices.filter(\.isThisDevice).map(\.id) == [thisPhone.id])
        #expect(devices.first { $0.id == otherPhone.id }?.activity == "Last active today")
        #expect(devices.first { $0.id == otherPhone.id }.map { marked(viewModel, $0) } == true)
        
        // What the page lists as others is what is signed out.
        viewModel.context.send(viewAction: .requestSignOut(.allOthers))
        await viewModel.signOut()
        #expect(await service.signedOut == [otherPhone.id])
        #expect(viewModel.context.pendingSignOut == nil)
    }
    
    @Test
    func withoutThisPhoneInTheListNothingIsCalledThisDevice() async {
        let flagged = WitlyDevice(id: otherPhone.id, name: "iPhone 13", lastActiveAt: nil, isThisDevice: true)
        for own in [thisPhone.id, nil] {
            let viewModel = WitlyDevicesViewModel(ownDeviceID: own, service: FakeDevicesService(lists: [.success([flagged])]))
            await viewModel.load()
            #expect(viewModel.context.viewState.list == .loaded([otherPhone]))
        }
    }
    
    /// One that fails doesn't keep the rest signed in.
    @Test
    func theOthersAreSignedOutThoughOneFails() async {
        let flagged = WitlyDevice(id: otherPhone.id, name: "iPhone 13", lastActiveAt: nil, isThisDevice: true)
        let tablet = WitlyDevice(id: "inst-tablet", name: "iPad Air", lastActiveAt: nil, isThisDevice: false)
        let own = WitlyDevice(id: thisPhone.id, name: "iPhone 17", lastActiveAt: nil, isThisDevice: false)
        let service = FakeDevicesService(lists: [.success([flagged, tablet, own]), .success([flagged, own])],
                                         signOuts: [.failure(apiError(404)), .success(())])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        await viewModel.load()
        viewModel.context.send(viewAction: .requestSignOut(.allOthers))
        await viewModel.signOut()
        #expect(await service.signedOut == [otherPhone.id, tablet.id])
        #expect(viewModel.context.pendingSignOut == .allOthers)
        #expect(viewModel.context.viewState.signOutError == UntranslatedL10n.screenWitlyDevicesUnconfirmed)
        #expect(viewModel.context.viewState.list == .loaded([otherPhone, thisPhone]))
    }
    
    /// Without an answer a new phone would look confirmed.
    @Test
    func aNewPhoneHasTheMarkAlsoWithoutAnAnswer() async {
        var answers: [WitlyConfirmedDevices] = [.known([thisPhone.id]), .noAnswer]
        let service = FakeDevicesService(lists: [.success([thisPhone]), .success([thisPhone, otherPhone])])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service) { answers.removeFirst() }
        await viewModel.load()
        await viewModel.refresh()
        #expect(marked(viewModel, otherPhone))
    }
    
    @Test
    func afterASignOutTheHomeserverIsAskedAgain() async {
        var answers: [WitlyConfirmedDevices] = [.noAnswer, .known([thisPhone.id])]
        let tablet = WitlyDevice(id: "inst-tablet", name: "iPad Air", lastActiveAt: nil, isThisDevice: false)
        let service = FakeDevicesService(lists: [.success([thisPhone, otherPhone, tablet]), .success([thisPhone, tablet])], signOuts: [.success(())])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service) { answers.removeFirst() }
        await viewModel.load()
        #expect(!marked(viewModel, tablet))
        viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
        await viewModel.signOut()
        #expect(marked(viewModel, tablet))
        #expect(!viewModel.context.viewState.isSigningOut)
    }
    
    // MARK: - Confirmation
    
    @Test
    func nothingIsSignedOutUntilConfirmed() async {
        let service = FakeDevicesService(lists: [.success([thisPhone, otherPhone])])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        await viewModel.load()
        
        viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
        #expect(viewModel.context.pendingSignOut == .one(otherPhone))
        viewModel.context.send(viewAction: .cancelSignOut)
        #expect(viewModel.context.pendingSignOut == nil)
        await viewModel.signOut()
        
        #expect(await service.signedOut.isEmpty)
    }
    
    @Test
    func confirmingSignsOutThatDeviceAndReloads() async {
        let service = FakeDevicesService(lists: [.success([thisPhone, otherPhone]), .success([thisPhone])],
                                         signOuts: [.success(())])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        await viewModel.load()
        
        viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
        await viewModel.signOut()
        
        #expect(await service.signedOut == ["inst-other"])
        #expect(viewModel.context.pendingSignOut == nil)
        #expect(viewModel.context.viewState.list == .loaded([thisPhone]))
    }
    
    @Test
    func allOtherDevicesUsesItsOwnRequest() async {
        let service = FakeDevicesService(lists: [.success([thisPhone])], signOuts: [.success(())])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        
        viewModel.context.send(viewAction: .requestSignOut(.allOthers))
        await viewModel.signOut()
        
        #expect(await service.signedOut == ["others"])
    }
    
    // MARK: - Sign-out errors
    
    @Test
    func anUnconfirmedSignOutStaysOnThePageAndCanBeRetried() async {
        let service = FakeDevicesService(lists: [.success([thisPhone])],
                                         signOuts: [.failure(apiError(502, "sign_out_unconfirmed")), .success(())])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
        
        await viewModel.signOut()
        #expect(viewModel.context.pendingSignOut == .one(otherPhone))
        #expect(viewModel.context.viewState.signOutError == UntranslatedL10n.screenWitlyDevicesUnconfirmed)
        
        await viewModel.signOut()
        #expect(viewModel.context.pendingSignOut == nil)
        #expect(await service.signedOut == ["inst-other", "inst-other"])
    }
    
    @Test
    func otherFailuresAreSaidInPlainWords() async {
        let cases: [(Error, String)] = [(apiError(409, "caller_device_unknown"), UntranslatedL10n.screenWitlyDevicesThisUnknown),
                                        (URLError(.notConnectedToInternet), UntranslatedL10n.screenWitlyDevicesOffline),
                                        (apiError(500), UntranslatedL10n.screenWitlyDevicesSignOutFailed)]
        for (error, message) in cases {
            let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([])], signOuts: [.failure(error)]))
            viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
            
            await viewModel.signOut()
            
            #expect(viewModel.context.viewState.signOutError == message)
            #expect(viewModel.context.pendingSignOut != nil)
            #expect(!viewModel.context.viewState.isSigningOut)
        }
    }
    
    @Test
    func aDeviceThatIsAlreadyGoneRefreshesTheList() async {
        let service = FakeDevicesService(lists: [.success([thisPhone, otherPhone]), .success([thisPhone])],
                                         signOuts: [.failure(apiError(404))])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        await viewModel.load()
        viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
        
        await viewModel.signOut()
        
        #expect(viewModel.context.pendingSignOut == nil)
        #expect(viewModel.context.viewState.list == .loaded([thisPhone]))
        #expect(viewModel.context.viewState.notice == UntranslatedL10n.screenWitlyDevicesAlreadyGone)
    }
    
    @Test
    func aDeviceThatIsStillListedIsNotCalledGone() async {
        let lists: [[Result<[WitlyDevice], Error>]] = [[.success([thisPhone, otherPhone])],
                                                       // Nor when nobody can tell.
                                                       [.success([thisPhone, otherPhone]), .failure(URLError(.notConnectedToInternet))]]
        for lists in lists {
            let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: lists, signOuts: [.failure(apiError(404))]))
            await viewModel.load()
            viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
            await viewModel.signOut()
            #expect(viewModel.context.pendingSignOut == .one(otherPhone))
            #expect(viewModel.context.viewState.signOutError == UntranslatedL10n.screenWitlyDevicesUnconfirmed)
            #expect(viewModel.context.viewState.notice == nil)
            #expect(viewModel.context.viewState.list == .loaded([thisPhone, otherPhone]))
        }
    }
    
    @Test
    func aRefusedSignOutOnASignedOutPhoneGoesToSignIn() async {
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([])],
                                                                                                     signOuts: [.failure(apiError(403, "device_signed_out"))]))
        var actions: [WitlyDevicesViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        viewModel.context.send(viewAction: .requestSignOut(.allOthers))
        
        await viewModel.signOut()
        
        #expect(actions == [.signedOutElsewhere])
        #expect(viewModel.context.pendingSignOut == nil)
        cancellable.cancel()
    }
    
    // MARK: - Sign in again first
    
    @Test("A sign-out that needs a new sign-in asks once its page is gone, and only \"Log out here\" logs out", arguments: [false, true])
    func signOutNeedsSignIn(isAllOthers: Bool) async {
        let request = isAllOthers ? WitlyDeviceSignOut.allOthers : .one(otherPhone)
        let service = FakeDevicesService(lists: [.success([thisPhone, otherPhone])], signOuts: [.failure(apiError(403, "sign_in_required"))])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        var actions: [WitlyDevicesViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        await viewModel.load()
        viewModel.context.send(viewAction: .requestSignOut(request))
        
        await viewModel.signOut()
        #expect(viewModel.context.pendingSignOut == nil)
        #expect(viewModel.context.signInRequiredFor == nil, "The page is still closing")
        viewModel.context.send(viewAction: .signOutPageClosed)
        #expect(viewModel.context.signInRequiredFor == request)
        #expect(actions.isEmpty)
        
        // The page doesn't change under the question.
        await viewModel.refresh()
        #expect(await service.loadCount == 1)
        
        // "Not now"
        viewModel.context.signInRequiredFor = nil
        viewModel.context.send(viewAction: .signOutPageClosed)
        #expect(viewModel.context.signInRequiredFor == nil)
        #expect(actions.isEmpty)
        #expect(viewModel.context.viewState.list == .loaded([thisPhone, otherPhone]))
        #expect(viewModel.context.viewState.notice == nil)
        
        viewModel.context.send(viewAction: .logOutHere)
        #expect(actions == [.logOut])
        cancellable.cancel()
    }
    
    @Test("A confirmation page that closes by itself asks nothing")
    func signOutPageCloses() {
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: FakeDevicesService(lists: [.success([])]))
        viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
        viewModel.context.send(viewAction: .cancelSignOut)
        viewModel.context.send(viewAction: .signOutPageClosed)
        #expect(viewModel.context.signInRequiredFor == nil)
    }
    
    /// The server doesn't know which device this is, so each one is asked for by itself.
    @Test("All others one by one: the first answer that needs a new sign-in asks, also after another failure")
    func othersOneByOneNeedSignIn() async {
        let tablet = WitlyDevice(id: "inst-tablet", name: "iPad Air", lastActiveAt: nil, isThisDevice: false)
        let third = WitlyDevice(id: "inst-third", name: "iPhone 12", lastActiveAt: nil, isThisDevice: false)
        let own = WitlyDevice(id: thisPhone.id, name: "iPhone 17", lastActiveAt: nil, isThisDevice: false)
        let service = FakeDevicesService(lists: [.success([otherPhone, tablet, third, own])],
                                         signOuts: [.failure(apiError(404)), .failure(apiError(403, "sign_in_required"))])
        let viewModel = WitlyDevicesViewModel(ownDeviceID: thisPhone.id, service: service)
        await viewModel.load()
        viewModel.context.send(viewAction: .requestSignOut(.allOthers))
        await viewModel.signOut()
        viewModel.context.send(viewAction: .signOutPageClosed)
        #expect(await service.signedOut == [otherPhone.id, tablet.id])
        #expect(viewModel.context.signInRequiredFor == .allOthers)
    }
    
    /// Approved by UX, word for word.
    @Test("What \"Sign in again first\" says")
    func signInAgainWords() {
        var loggedOut = 0
        func question(_ request: WitlyDeviceSignOut, isPhone: Bool) -> WitlyQuestion {
            .signInAgain(toSignOut: request, isPhone: isPhone) { loggedOut += 1 }
        }
        let one = question(.one(otherPhone), isPhone: true)
        #expect(one.title == "Sign in again first")
        #expect(one.message == "To sign out iPhone 13, log out on this iPhone and sign in again. Then you can sign it out. Nothing has changed on iPhone 13 yet.")
        #expect(question(.allOthers, isPhone: true).message
            == "To sign out your other devices, log out on this iPhone and sign in again. Then you can sign them out. Nothing has changed on them yet.")
        #expect(question(.allOthers, isPhone: false).message
            == "To sign out your other devices, log out on this iPad and sign in again. Then you can sign them out. Nothing has changed on them yet.")
        let unnamed = WitlyDevice(id: "inst-unnamed", name: nil, lastActiveAt: nil, isThisDevice: false)
        #expect(question(.one(unnamed), isPhone: false).message
            == "To sign out that device, log out on this iPad and sign in again. Then you can sign it out. Nothing has changed on that device yet.")
        
        #expect(one.answers.map(\.title) == ["Log out here"])
        #expect(one.answers.first?.isDanger == true)
        #expect(one.wayOut.title == "Not now")
        one.wayOut.action()
        #expect(loggedOut == 0)
        one.answers.first?.action()
        #expect(loggedOut == 1)
    }
    
    // MARK: - Words and names
    
    @Test
    func activityIsAWeekdayThenADate() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let locale = Locale(identifier: "en_GB")
        func day(_ month: Int, _ day: Int, year: Int = 2026) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
        }
        let now = try day(12, 18)
        func label(_ date: Date?) -> String {
            WitlyDeviceActivity.label(isThisDevice: false, lastActiveAt: date, now: now, calendar: calendar, locale: locale)
        }
        
        #expect(try label(day(12, 18)) == UntranslatedL10n.screenWitlyDevicesActiveToday)
        #expect(try label(day(12, 17)) == UntranslatedL10n.screenWitlyDevicesActiveYesterday)
        #expect(try label(day(12, 15)) == "Last active Tuesday")
        #expect(try label(day(12, 2)) == "Last active 2 December")
        #expect(try label(day(12, 2, year: 2025)) == "Last active 2 December 2025")
        #expect(label(nil) == UntranslatedL10n.screenWitlyDevicesSignedIn)
        #expect(WitlyDeviceActivity.label(isThisDevice: true, lastActiveAt: nil) == UntranslatedL10n.screenWitlyDevicesActiveNow)
    }
    
    @Test
    func theInstallationSessionSendsTheModelName() throws {
        let secret = try WitlyInstallationCredentialStore().secret(forSupabaseUserID: "synthetic-devices-test")
        defer { WitlyInstallationCredentialStore().clear(forSupabaseUserID: "synthetic-devices-test") }
        
        let body = AGChatAPIClient.installationSessionBody(installationSecret: secret, deviceName: "iPhone 17")
        
        #expect(body["device_name"] as? String == "iPhone 17")
        #expect(body["installation_secret"] != nil)
        #expect(!WitlyDeviceName.current.isEmpty)
        #expect(WitlyDeviceName.trimmed(String(repeating: "a", count: 100)).count == WitlyDeviceName.maximumLength)
    }
}
