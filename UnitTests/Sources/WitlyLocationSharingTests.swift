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
    
    @Test
    func aShareFromBeforeIsStoppedAndNothingRunsInTheBackground() async {
        let locationManager = CLLocationManagerMock(.init(authorizationStatus: .authorizedAlways, accuracyAuthorization: .fullAccuracy))
        let manager = LiveLocationManager(appSettings: AppSettings.volatile(), locationManager: locationManager)
        #expect(!locationManager.allowsBackgroundLocationUpdates)
        
        let actions = PassthroughSubject<LiveLocationServiceAction, Never>()
        let service = LiveLocationServiceMock(.init(userID: "@priya:example.com"))
        service.isSharingPublisher = CurrentValueSubject<Bool, Never>(false).asCurrentValuePublisher()
        service.actionsPublisher = actions.eraseToAnyPublisher()
        
        await waitForConfirmation { confirm in
            service.stopAllLiveLocationsClosure = { confirm() }
            manager.add(service)
        }
        
        actions.send(.requestAlwaysAuthorization)
        #expect(!locationManager.requestAlwaysAuthorizationCalled)
    }
}
