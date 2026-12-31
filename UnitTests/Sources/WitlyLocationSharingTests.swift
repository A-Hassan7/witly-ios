//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import CoreLocation
@testable import ElementX
import Foundation
import Testing

/// Nobody can send a location, and the app can't ask for the location in the background.
struct WitlyLocationSharingTests {
    @Test
    func noChatOffersALocationWhateverTheMapKeySays() {
        let userSettings = UserSettings.mock()
        userSettings.account.mapTilerConfiguration.applyRemoteValue(.init(baseURL: "https://maps.example.com", apiKey: "made-up", lightStyleID: "light", darkStyleID: "dark"))
        #expect(userSettings.account.mapTilerConfiguration.publisher.value.isEnabled)
        
        let composer = ComposerToolbarViewModel(roomProxy: JoinedRoomProxyMock(.init()),
                                                wysiwygViewModel: .init(),
                                                completionSuggestionService: CompletionSuggestionServiceMock(configuration: .init()),
                                                mediaProvider: MediaProviderMock(.init()),
                                                mentionDisplayHelper: ComposerMentionDisplayHelper.mock,
                                                userSettings: userSettings,
                                                analyticsService: AnalyticsServiceMock(.init()),
                                                composerDraftService: ComposerDraftServiceMock(.init()))
        
        #expect(!composer.state.isLocationSharingEnabled)
    }
    
    /// Element's map asks for the user's location, for which iOS shows a sentence that is only about Ask Witly.
    @Test(arguments: ["made-up", "", nil] as [String?])
    func aReceivedLocationNeverLeadsToElementsMap(key: String?) {
        let configuration = MapTilerConfiguration(baseURL: "https://maps.example.com", apiKey: key, lightStyleID: "light", darkStyleID: "dark").witlyInChats
        
        #expect(!configuration.isEnabled)
        #expect(configuration.interactiveMapURL(for: .light) == nil)
        #expect(configuration.staticMapTileImageURL(for: .light, coordinates: .init(latitude: 1, longitude: 2), zoomLevel: 15,
                                                    size: .init(width: 300, height: 200), attribution: .bottomLeft) == nil)
    }
    
    @Test
    func theAppDoesNotDeclareTheBackground() throws {
        let modes = try #require(Bundle.app.infoDictionary?["UIBackgroundModes"] as? [String])
        #expect(modes.contains("audio"))
        #expect(!modes.contains("location"))
        #expect(!modes.contains("voip"), "Only Witly Dev has calls, see WitlyDevOnly.")
    }
    
    @Test
    func noLanguageHasTheQuestionForAlways() throws {
        let key = "NSLocationAlwaysAndWhenInUseUsageDescription"
        #expect(Bundle.app.infoDictionary?[key] == nil)
        #expect(Bundle.app.infoDictionary?["NSLocationWhenInUseUsageDescription"] != nil)
        
        let files = Bundle.app.paths(forResourcesOfType: "lproj", inDirectory: nil).map { $0 + "/InfoPlist.strings" }.filter { FileManager.default.fileExists(atPath: $0) }
        #expect(files.count > 30)
        for file in files {
            let strings = try #require(NSDictionary(contentsOfFile: file))
            #expect(strings[key] == nil, "\(file)")
        }
    }
    
    /// As after an update from a version that offered it. The first chat's server is slow, and a position arrives meanwhile.
    @Test
    func sharesFromBeforeAreAllStoppedWithoutAPosition() async throws {
        let userSettings = UserSettings.mock()
        let clientProxy = ClientProxyMock(.init())
        var rooms: [String: JoinedRoomProxyMock] = [:]
        for roomID in ["!one:example.com", "!two:example.com", "!three:example.com"] {
            let room = JoinedRoomProxyMock(.init(id: roomID))
            room.sendLiveLocationGeoURIReturnValue = .success(())
            rooms[roomID] = room
            userSettings.account.liveLocationSharingSessionsByRoomID[roomID] = .init(eventID: "$\(roomID)", expirationDate: .now.addingTimeInterval(3600))
        }
        clientProxy.roomForIdentifierClosure = { [rooms] roomID in rooms[roomID].map { .joined($0) } }
        
        let locationManager = CLLocationManagerMock(.init(authorizationStatus: .authorizedAlways, accuracyAuthorization: .fullAccuracy))
        let manager = LiveLocationManager(appSettings: AppSettings.volatile(), locationManager: locationManager)
        #expect(!locationManager.allowsBackgroundLocationUpdates)
        for room in rooms.values {
            room.stopLiveLocationShareClosure = {
                manager.locationManager(CLLocationManager(), didUpdateLocations: [CLLocation(latitude: 51.5, longitude: -0.1)])
                try? await Task.sleep(for: .milliseconds(50))
                return .success(())
            }
        }
        
        let service = LiveLocationService(clientProxy: clientProxy, userSettings: userSettings)
        #expect(service.isSharingPublisher.value)
        let stopped = deferFulfillment(service.isSharingPublisher) { !$0 }
        manager.add(service)
        try await stopped.fulfill()
        // The last chat is forgotten before its server is told.
        try await Task.sleep(for: .milliseconds(200))
        
        for (roomID, room) in rooms {
            #expect(room.stopLiveLocationShareCallsCount == 1, "\(roomID)")
            #expect(!room.sendLiveLocationGeoURICalled, "\(roomID)")
        }
        #expect(userSettings.account.liveLocationSharingSessionsByRoomID.isEmpty)
        #expect(!locationManager.startUpdatingLocationCalled)
    }
    
    @Test
    func alwaysIsNeverAskedFor() {
        let locationManager = CLLocationManagerMock(.init(authorizationStatus: .authorizedWhenInUse, accuracyAuthorization: .fullAccuracy))
        let manager = LiveLocationManager(appSettings: AppSettings.volatile(), locationManager: locationManager)
        let actions = PassthroughSubject<LiveLocationServiceAction, Never>()
        let service = LiveLocationServiceMock(.init(userID: "@priya:example.com"))
        service.actionsPublisher = actions.eraseToAnyPublisher()
        manager.add(service)
        
        actions.send(.requestAlwaysAuthorization)
        #expect(!locationManager.requestAlwaysAuthorizationCalled)
    }
}
