//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import DeviceKit
import UIKit

/// One install of Witly signed in to the account, from `GET /devices`.
nonisolated struct WitlyDevice: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String?
    let lastActiveAt: Date?
    let isThisDevice: Bool
    
    /// The app goes by its own device ID.
    func seen(from ownDeviceID: String?) -> Self {
        .init(id: id, name: name, lastActiveAt: lastActiveAt, isThisDevice: id == ownDeviceID)
    }
    
    /// The name is the model, see `WitlyDeviceName`.
    var isTablet: Bool {
        name?.hasPrefix("iPad") == true
    }
    
    enum CodingKeys: String, CodingKey {
        case id = "device_id"
        case name
        case lastActiveAt = "last_active_at"
        case isThisDevice = "this_device"
    }
}

nonisolated struct WitlyDeviceList: Decodable, Sendable {
    let devices: [WitlyDevice]
}

/// The name this phone signs in with, so "Your devices" can tell phones apart (e.g. "iPhone 17").
/// The model rather than the phone's own name, which iOS no longer shares and which often holds a person's name.
nonisolated enum WitlyDeviceName {
    static let maximumLength = 64
    
    static var current: String {
        trimmed(Device.current.realDevice.safeDescription)
    }
    
    static func trimmed(_ name: String) -> String {
        String(name.prefix(maximumLength))
    }
}

/// The backend surface the devices page needs; injected so tests and previews use synthetic services.
nonisolated protocol WitlyDevicesService: Sendable {
    func devices() async throws -> [WitlyDevice]
    func signOut(deviceID: String) async throws
    func signOutOtherDevices() async throws
}

extension AGChatAPIClient: WitlyDevicesService { }

nonisolated enum WitlyDevicesFailure: Equatable, Sendable {
    case offline
    /// This phone was signed out from elsewhere.
    case signedOut
    /// This phone is still signed in, but can't sign out another device before it has signed in again.
    case signInRequired
    /// The device to sign out isn't signed in any more.
    case deviceGone
    case thisDeviceUnknown
    /// The server couldn't confirm it, so the other device may still be signed in.
    case unconfirmed
    case other
    
    init(_ error: Error) {
        if let error = error as? URLError {
            self = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) ? .offline : .other
            return
        }
        guard let error = error as? AGChatAPIError else {
            self = .other
            return
        }
        switch (error.status, error.code) {
        case (403, "device_signed_out"): self = .signedOut
        case (403, "sign_in_required"): self = .signInRequired
        case (404, _): self = .deviceGone
        case (409, "caller_device_unknown"): self = .thisDeviceUnknown
        case (502, "sign_out_unconfirmed"): self = .unconfirmed
        default: self = .other
        }
    }
}

/// What the homeserver says about which of the user's devices are confirmed.
nonisolated enum WitlyConfirmedDevices: Equatable, Sendable {
    /// By ID, always with this one. Any other device that is signed in isn't confirmed, also one that has no keys yet.
    case known(Set<String>)
    /// The device in the hand isn't confirmed itself, so it can't tell.
    case notThisOne
    /// The answer doesn't fit what this device knows, as after the identity was reset elsewhere. What was known before is over.
    case unclear
    /// As when offline. What was known before stays.
    case noAnswer
}

enum WitlyDeviceActivity {
    /// "Last active Tuesday" within a week, otherwise the date.
    static func label(isThisDevice: Bool,
                      lastActiveAt: Date?,
                      now: Date = .now,
                      calendar: Calendar = .current,
                      locale: Locale = .current) -> String {
        if isThisDevice {
            return UntranslatedL10n.screenWitlyDevicesActiveNow
        }
        guard let date = lastActiveAt else {
            return UntranslatedL10n.screenWitlyDevicesSignedIn
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        switch days {
        case ..<1:
            return UntranslatedL10n.screenWitlyDevicesActiveToday
        case 1:
            return UntranslatedL10n.screenWitlyDevicesActiveYesterday
        case 2..<7:
            style = style.weekday(.wide)
        default:
            style = style.day().month(.wide)
            if !calendar.isDate(date, equalTo: now, toGranularity: .year) {
                style = style.year()
            }
        }
        return UntranslatedL10n.screenWitlyDevicesActiveOn(date.formatted(style))
    }
    
    static func label(_ label: String, at date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let style = Date.FormatStyle(time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return UntranslatedL10n.screenWitlyDevicesActiveAt(label, date.formatted(style))
    }
}

/// What the person is about to sign out.
enum WitlyDeviceSignOut: Equatable, Identifiable {
    case one(WitlyDevice)
    case allOthers
    
    var id: String {
        switch self {
        case .one(let device): device.id
        case .allOthers: "all-others"
        }
    }
}

struct WitlyDevicesViewState: BindableState {
    enum List: Equatable {
        case loading
        case loaded([WitlyDevice])
        case failed(WitlyDevicesFailure)
    }
    
    enum Check {
        case running, failing
    }
    
    var list = List.loading
    /// The user came because of a device that may not be theirs.
    var asksWhatIsUnknown = false
    /// Something that happened, shown above a list that is still on screen.
    var notice: String?
    var isSigningOut = false
    var signOutError: String?
    /// By ID. Nil when it can't be told.
    var confirmedDevices: Set<String>?
    /// Then nothing can be said about the others.
    var isThisDeviceUnconfirmed = false
    /// The homeserver hasn't said for a while which devices are confirmed. The marks that are there stay.
    var check: Check?
    var bindings = WitlyDevicesViewStateBindings()
    
    /// What stands under the mark "Not confirmed". Nil for a device without the mark.
    func notConfirmedText(for device: WitlyDevice, isPhone: Bool = UIDevice.current.isPhone) -> String? {
        guard isMarked(device) else { return nil }
        return isPhone ? UntranslatedL10n.screenWitlyDevicesNotConfirmedIphone : UntranslatedL10n.screenWitlyDevicesNotConfirmedIpad
    }
    
    /// Above the other devices, if there are any.
    func textAboveOthers(isPhone: Bool = UIDevice.current.isPhone) -> String? {
        guard !otherDevices.isEmpty else { return nil }
        guard isThisDeviceUnconfirmed else {
            return switch check {
            case .running: UntranslatedL10n.screenWitlyDevicesCheckingConfirmed
            case .failing: UntranslatedL10n.screenWitlyDevicesCannotCheckConfirmed
            case nil: nil
            }
        }
        return isPhone ? UntranslatedL10n.screenWitlyDevicesThisNotConfirmedIphone : UntranslatedL10n.screenWitlyDevicesThisNotConfirmedIpad
    }
    
    /// "Last active today", with the time if another device has the same name and would say the same.
    func activity(of device: WitlyDevice) -> String {
        let hasTwin = otherDevices.contains {
            $0.id != device.id && $0.shownName == device.shownName && $0.activity == device.activity
                && isMarked($0) == isMarked(device)
        }
        guard hasTwin, !device.isThisDevice, let date = device.lastActiveAt else { return device.activity }
        return WitlyDeviceActivity.label(device.activity, at: date)
    }
    
    /// Under "Sign out iPhone 17?", so that it is clear which one. In its parts, as VoiceOver reads no dot.
    func signOutFacts(for request: WitlyDeviceSignOut) -> [String] {
        guard case .one(let device) = request else { return [] }
        return (notConfirmedText(for: device) == nil ? [] : [UntranslatedL10n.screenWitlyDevicesNotConfirmed]) + [activity(of: device)]
    }
    
    private func isMarked(_ device: WitlyDevice) -> Bool {
        guard let confirmedDevices, !device.isThisDevice else { return false }
        return !confirmedDevices.contains(device.id)
    }
    
    private var otherDevices: [WitlyDevice] {
        guard case .loaded(let devices) = list else { return [] }
        return devices.filter { !$0.isThisDevice }
    }
}

struct WitlyDevicesViewStateBindings {
    /// Non-nil while the confirmation page is up.
    var pendingSignOut: WitlyDeviceSignOut?
    /// What the server only does after a new sign-in, while "Sign in again first" is up.
    var signInRequiredFor: WitlyDeviceSignOut?
}

enum WitlyDevicesViewAction {
    case load
    /// Nobody asked for it, so nothing is said if it fails.
    case refresh
    case requestSignOut(WitlyDeviceSignOut)
    case confirmSignOut
    case cancelSignOut
    /// The confirmation page is gone, so that a question can open.
    case signOutPageClosed
    /// The answer to "Sign in again first".
    case logOutHere
}

enum WitlyDevicesViewModelAction: Equatable {
    case signedOutElsewhere
    /// The user has said yes to it. The usual checks of a log-out come next.
    case logOut
}
