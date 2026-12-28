//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreLocation
import Foundation
import Observation

// Roughly where the user is, so that Ask Witly can search the web near them. Never stored and never logged.

/// What is sent along with a question. No town: looking one up would send the position to another service.
nonisolated struct WitlyArea: Equatable, Sendable {
    let latitude: Double
    let longitude: Double
    /// Two letters.
    let country: String?
    
    init(latitude: Double, longitude: Double, country: String?) {
        self.latitude = Self.rounded(latitude)
        self.longitude = Self.rounded(longitude)
        self.country = country.flatMap { $0.count == 2 && $0.allSatisfy { $0.isASCII && $0.isLetter } ? $0.uppercased() : nil }
    }
    
    /// Two decimals, about a kilometre.
    private static func rounded(_ degrees: Double) -> Double {
        (degrees * 100).rounded() / 100
    }
    
    var jsonObject: [String: Any] {
        // Decimals, so that 53.8 doesn't go out as 53.799999999999997.
        var object: [String: Any] = ["latitude": NSDecimalNumber(string: String(latitude)),
                                     "longitude": NSDecimalNumber(string: String(longitude))]
        if let country {
            object["country"] = country
        }
        return object
    }
}

nonisolated enum WitlyLocationAccess: Sendable {
    case notAsked
    case allowed
    case refused
}

/// The iPhone's location.
protocol WitlyLocating: AnyObject {
    var access: WitlyLocationAccess { get }
    /// Shows the iPhone's question, if it wasn't answered before.
    func requestAccess() async -> WitlyLocationAccess
    /// Nil when it can't be had.
    func coordinate() async -> CLLocationCoordinate2D?
}

/// Whether the user wants their general area used by Ask Witly, and the area itself. That the app may see the location
/// for sharing it in a chat is not a yes to this.
@Observable
final class WitlyAskArea {
    private(set) var isOn: Bool
    /// The iPhone doesn't allow it, which the user can change in its settings.
    private(set) var isRefused: Bool
    
    @ObservationIgnored private let locator: WitlyLocating
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let key: String
    @ObservationIgnored private let country: String?
    @ObservationIgnored private let timeout: Duration
    
    /// - Parameter defaults: where the choice is kept, nil for nowhere.
    init(userID: String, locator: WitlyLocating, defaults: UserDefaults? = .standard,
         country: String? = Locale.current.region?.identifier, timeout: Duration = .seconds(3)) {
        self.locator = locator
        self.defaults = defaults
        self.country = country
        self.timeout = timeout
        key = "witly.ask.generalArea.\(userID)"
        isOn = defaults?.bool(forKey: key) ?? false
        isRefused = locator.access == .refused
    }
    
    /// The choice may have been changed on another screen, or what the iPhone allows in its settings.
    func reload() {
        isRefused = locator.access == .refused
        guard let defaults else { return }
        isOn = defaults.bool(forKey: key)
    }
    
    /// Returns false when the iPhone doesn't allow it, which leaves it off.
    @discardableResult
    func turnOn() async -> Bool {
        var access = locator.access
        if access == .notAsked {
            access = await locator.requestAccess()
        }
        isRefused = access == .refused
        guard access == .allowed else { return false }
        set(true)
        return true
    }
    
    func turnOff() {
        set(false)
    }
    
    /// For a question that is being sent. Never asks the user anything, and gives up quickly.
    func current() async -> WitlyArea? {
        reload()
        guard isOn, locator.access == .allowed, let coordinate = await coordinateInTime() else { return nil }
        return .init(latitude: coordinate.latitude, longitude: coordinate.longitude, country: country)
    }
    
    private func set(_ value: Bool) {
        isOn = value
        defaults?.set(value, forKey: key)
    }
    
    private func coordinateInTime() async -> CLLocationCoordinate2D? {
        let (stream, continuation) = AsyncStream.makeStream(of: CLLocationCoordinate2D?.self)
        let request = Task { [locator] in await continuation.yield(locator.coordinate()) }
        let timer = Task { [timeout] in
            try await Task.sleep(for: timeout)
            continuation.yield(nil)
        }
        defer {
            request.cancel()
            timer.cancel()
        }
        for await coordinate in stream {
            return coordinate
        }
        return nil
    }
}

extension WitlyAskArea {
    /// One that is off and stays off, for tests and previews.
    static func inert() -> WitlyAskArea {
        WitlyAskArea(userID: "", locator: InertLocator(), defaults: nil)
    }
    
    private final class InertLocator: WitlyLocating {
        var access: WitlyLocationAccess {
            .refused
        }
        
        func requestAccess() async -> WitlyLocationAccess {
            .refused
        }
        
        func coordinate() async -> CLLocationCoordinate2D? {
            nil
        }
    }
}

/// Core Location, asked for reduced accuracy, once at a time and only while the app is in use.
final class WitlyCoreLocator: NSObject, WitlyLocating, CLLocationManagerDelegate {
    private lazy var manager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        manager.delegate = self
        return manager
    }()
    
    private var accessRequests: [CheckedContinuation<WitlyLocationAccess, Never>] = []
    private var coordinateRequests: [CheckedContinuation<CLLocationCoordinate2D?, Never>] = []
    
    var access: WitlyLocationAccess {
        switch manager.authorizationStatus {
        case .notDetermined: .notAsked
        case .authorizedAlways, .authorizedWhenInUse: .allowed
        default: .refused
        }
    }
    
    func requestAccess() async -> WitlyLocationAccess {
        guard access == .notAsked else { return access }
        return await withCheckedContinuation { continuation in
            accessRequests.append(continuation)
            manager.requestWhenInUseAuthorization()
        }
    }
    
    func coordinate() async -> CLLocationCoordinate2D? {
        guard access == .allowed else { return nil }
        return await withCheckedContinuation { continuation in
            coordinateRequests.append(continuation)
            manager.requestLocation()
        }
    }
    
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard access != .notAsked else { return }
            accessRequests.forEach { $0.resume(returning: access) }
            accessRequests = []
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let coordinate = locations.last?.coordinate
        Task { @MainActor in deliver(coordinate) }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in deliver(nil) }
    }
    
    private func deliver(_ coordinate: CLLocationCoordinate2D?) {
        coordinateRequests.forEach { $0.resume(returning: coordinate) }
        coordinateRequests = []
    }
}
