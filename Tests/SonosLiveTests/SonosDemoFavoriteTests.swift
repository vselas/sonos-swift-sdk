//
//  SonosDemoFavoriteTests.swift
//  SonosLiveTests
//
//  The demo household names each favorite's content with the ID its playback
//  metadata reports for the container, so apps can recognise what plays.
//

import XCTest
import SonosDemo
@testable import SonosSDK

@MainActor
final class SonosDemoFavoriteTests: XCTestCase {

    func testAFavoritesIDIsTheContainerThePlayerReports() async throws {
        let backend = DemoSonosBackend()
        let bath = "RINCON_DEMO_BATH"
        let groups = try await backend.getGroups(householdId: DemoSonosBackend.householdId, useCache: false).0
        let group = try XCTUnwrap(groups.first { $0.coordinatorId == bath })
        let favorites = try await backend.getFavorites(householdId: DemoSonosBackend.householdId)
        XCTAssertFalse(favorites.isEmpty)

        for favorite in favorites {
            try await backend.loadFavorite(groupId: group.id, favoriteId: favorite.id, play: false, queueAction: .replace)
            let container = try await backend.getGroupPlaybackMetadata(groupId: group.id, useCache: false).container?.id
            let id = favorite.resource?.id

            XCTAssertNotNil(id?.objectId, favorite.name)
            XCTAssertEqual(id?.objectId, container?.objectId, favorite.name)
            XCTAssertEqual(id?.serviceId, container?.serviceId, favorite.name)
            XCTAssertEqual(id?.accountId, container?.accountId, favorite.name)
        }
    }
}
