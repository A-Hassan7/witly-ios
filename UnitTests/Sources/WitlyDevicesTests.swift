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
        let viewModel = WitlyDevicesViewModel(service: FakeDevicesService(lists: [.success([thisPhone, otherPhone])]))
        #expect(viewModel.context.viewState.list == .loading)
        
        await viewModel.load()
        
        #expect(viewModel.context.viewState.list == .loaded([thisPhone, otherPhone]))
    }
    
    @Test
    func aFailedFirstLoadSaysWhetherThePhoneIsOffline() async {
        let offline = WitlyDevicesViewModel(service: FakeDevicesService(lists: [.failure(URLError(.notConnectedToInternet))]))
        let broken = WitlyDevicesViewModel(service: FakeDevicesService(lists: [.failure(apiError(500))]))
        
        await offline.load()
        await broken.load()
        
        #expect(offline.context.viewState.list == .failed(.offline))
        #expect(broken.context.viewState.list == .failed(.other))
    }
    
    @Test
    func aFailedRefreshKeepsTheList() async {
        let viewModel = WitlyDevicesViewModel(service: FakeDevicesService(lists: [.success([thisPhone]),
                                                                                  .failure(URLError(.notConnectedToInternet))]))
        await viewModel.load()
        await viewModel.load()
        
        #expect(viewModel.context.viewState.list == .loaded([thisPhone]))
        #expect(viewModel.context.viewState.notice == UntranslatedL10n.screenWitlyDevicesOffline)
    }
    
    @Test(arguments: ["sign_in_required", "device_signed_out"])
    func beingSignedOutElsewhereGoesToSignIn(code: String) async {
        let viewModel = WitlyDevicesViewModel(service: FakeDevicesService(lists: [.failure(apiError(403, code))]))
        var actions: [WitlyDevicesViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        
        await viewModel.load()
        
        #expect(actions == [.signedOutElsewhere])
        cancellable.cancel()
    }
    
    // MARK: - Confirmation
    
    @Test
    func nothingIsSignedOutUntilConfirmed() async {
        let service = FakeDevicesService(lists: [.success([thisPhone, otherPhone])])
        let viewModel = WitlyDevicesViewModel(service: service)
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
        let viewModel = WitlyDevicesViewModel(service: service)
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
        let viewModel = WitlyDevicesViewModel(service: service)
        
        viewModel.context.send(viewAction: .requestSignOut(.allOthers))
        await viewModel.signOut()
        
        #expect(await service.signedOut == ["others"])
    }
    
    // MARK: - Sign-out errors
    
    @Test
    func anUnconfirmedSignOutStaysOnThePageAndCanBeRetried() async {
        let service = FakeDevicesService(lists: [.success([thisPhone])],
                                         signOuts: [.failure(apiError(502, "sign_out_unconfirmed")), .success(())])
        let viewModel = WitlyDevicesViewModel(service: service)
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
            let viewModel = WitlyDevicesViewModel(service: FakeDevicesService(lists: [.success([])], signOuts: [.failure(error)]))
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
        let viewModel = WitlyDevicesViewModel(service: service)
        await viewModel.load()
        viewModel.context.send(viewAction: .requestSignOut(.one(otherPhone)))
        
        await viewModel.signOut()
        
        #expect(viewModel.context.pendingSignOut == nil)
        #expect(viewModel.context.viewState.list == .loaded([thisPhone]))
        #expect(viewModel.context.viewState.notice == UntranslatedL10n.screenWitlyDevicesAlreadyGone)
    }
    
    @Test(arguments: ["sign_in_required", "device_signed_out"])
    func aRefusedSignOutOnASignedOutPhoneGoesToSignIn(code: String) async {
        let viewModel = WitlyDevicesViewModel(service: FakeDevicesService(lists: [.success([])],
                                                                          signOuts: [.failure(apiError(403, code))]))
        var actions: [WitlyDevicesViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        viewModel.context.send(viewAction: .requestSignOut(.allOthers))
        
        await viewModel.signOut()
        
        #expect(actions == [.signedOutElsewhere])
        #expect(viewModel.context.pendingSignOut == nil)
        cancellable.cancel()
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
