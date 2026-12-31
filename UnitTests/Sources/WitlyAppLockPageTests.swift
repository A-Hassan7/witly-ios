//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
@testable import ElementX
import SwiftUI
import Testing

/// What the app shows while it is locked or about to be. When it locks is Element's, see `AppLockUITests`.
@MainActor
struct WitlyAppLockPageTests {
    @Test(arguments: [false, true])
    func untilThePINIsAskedForThePageIsEmpty(hasFaceID: Bool) async throws {
        let service = AppLockServiceMock.mock()
        service.isEnabledPublisher = Just(true).eraseToAnyPublisher()
        service.biometricUnlockTrusted = hasFaceID
        service.computeNeedsUnlockDidBecomeActiveAtReturnValue = true
        service.unlockWithBiometricsReturnValue = .failed
        
        let center = NotificationCenter()
        let navigation = NavigationRootCoordinator()
        let flow = AppLockFlowCoordinator(initialState: .unlocked, appLockService: service, navigationCoordinator: navigation,
                                          notificationCenter: center, appSettings: .volatile())
        // The page has to be there before the window with the chats and sheets goes behind it.
        var pages = [(any CoordinatorProtocol)?]()
        let cancellable = flow.actions.sink { action in
            #expect(action == .lockApp)
            pages.append(navigation.rootCoordinator)
        }
        defer { cancellable.cancel() }
        
        for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                     UIApplication.willEnterForegroundNotification] {
            center.post(name: name, object: nil)
        }
        #expect(pages.count == 3)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(pages.count == 4)
        
        if hasFaceID {
            // Behind the question of Face ID too, which failed here.
            #expect(pages.allSatisfy { $0 is SplashScreenCoordinator })
            try await waitUntil { service.unlockWithBiometricsCallsCount == 1 }
            try await waitUntil {
                center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
                return pages.count == 5
            }
        } else {
            #expect(pages.dropLast().allSatisfy { $0 is SplashScreenCoordinator })
        }
        #expect(pages.last is AppLockScreenCoordinator)
    }
    
    /// The app gives the appearance to its windows, see `AppCoordinator`. In today's look and in the redesign's.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark], [nil, .coral] as [WitlyAccent?])
    func theEmptyPageIsLightOrDarkLikeTheApp(style: UIUserInterfaceStyle, accent: WitlyAccent?) throws {
        WitlyCompoundHook.apply(accent.map { WitlyColorScheme($0) } ?? .violet, colors: Color.compound, uiColors: UIColor.compound)
        defer { WitlyCompoundHook.apply(WitlyBrand.colorScheme, colors: Color.compound, uiColors: UIColor.compound) }
        
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.overrideUserInterfaceStyle = style
        window.rootViewController = UIHostingController(rootView: SplashScreenCoordinator().toPresentable())
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let page = UIColor.compound.bgCanvasDefault.resolvedColor(with: .init(userInterfaceStyle: style))
        let expected = try pixel(of: UIGraphicsImageRenderer(size: .init(width: 1, height: 1), format: format).image { context in
            page.setFill()
            context.fill(.init(x: 0, y: 0, width: 1, height: 1))
        }, at: .zero)
        #expect(expected.prefix(3).allSatisfy { style == .dark ? $0 < 40 : $0 > 240 })
        
        // Up to the edges, and nothing in the middle.
        let size = window.bounds.size
        for point in [CGPoint(x: size.width / 2, y: 1), .init(x: size.width / 2, y: size.height / 2), .init(x: size.width / 2, y: size.height - 2)] {
            let drawn = try pixel(of: picture, at: point)
            #expect(zip(drawn, expected).allSatisfy { abs(Int($0) - Int($1)) <= 2 }, "\(drawn) at \(point), not \(expected)")
        }
    }
    
    /// Red, green, blue and alpha.
    private func pixel(of image: UIImage, at point: CGPoint) throws -> [UInt8] {
        let picture = try #require(image.cgImage?.cropping(to: CGRect(x: point.x.rounded(), y: point.y.rounded(), width: 1, height: 1)))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(picture, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel
    }
}
