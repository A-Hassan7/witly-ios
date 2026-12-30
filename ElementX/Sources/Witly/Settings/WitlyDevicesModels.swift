//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import DeviceKit
import Foundation

/// One install of Witly signed in to the account, from `GET /devices`.
nonisolated struct WitlyDevice: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String?
    let lastActiveAt: Date?
    let isThisDevice: Bool
    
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
    /// This phone was signed out from elsewhere, or its sign-in is too old to act: sign in again.
    case signedOut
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
        case (403, "sign_in_required"), (403, "device_signed_out"): self = .signedOut
        case (404, _): self = .deviceGone
        case (409, "caller_device_unknown"): self = .thisDeviceUnknown
        case (502, "sign_out_unconfirmed"): self = .unconfirmed
        default: self = .other
        }
    }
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
    
    var list = List.loading
    /// Something that happened, shown above a list that is still on screen.
    var notice: String?
    var isSigningOut = false
    var signOutError: String?
    var bindings = WitlyDevicesViewStateBindings()
}

struct WitlyDevicesViewStateBindings {
    /// Non-nil while the confirmation page is up.
    var pendingSignOut: WitlyDeviceSignOut?
}

enum WitlyDevicesViewAction {
    case load
    case requestSignOut(WitlyDeviceSignOut)
    case confirmSignOut
    case cancelSignOut
}

enum WitlyDevicesViewModelAction: Equatable {
    case signedOutElsewhere
}
