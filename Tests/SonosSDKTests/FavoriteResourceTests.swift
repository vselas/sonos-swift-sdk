//
//  FavoriteResourceTests.swift
//  SonosSDKTests
//
//  A favorite names the content behind it (`resource.id`). Whatever is missing
//  or odd there, the favorite itself still loads.
//

import XCTest
@testable import SonosSDK

final class FavoriteResourceTests: XCTestCase {

    private func favorite(resource: String?) throws -> Favorite {
        let resource = resource.map { #", "resource": \#($0)"# } ?? ""
        let json = #"{"id": "1", "name": "Songs"\#(resource)}"#
        return try JSONDecoder().decode(Favorite.self, from: Data(json.utf8))
    }

    func testDecodesTheContentsID() throws {
        let favorite = try favorite(resource: """
            {"type": "PLAYLIST", "name": "Songs",
             "id": {"_objectType": "universalMusicObjectId", "serviceId": "9",
                    "objectId": "spotify:playlist:abc", "accountId": "sn_5"}}
            """)

        XCTAssertEqual(favorite.resource?.type, "PLAYLIST")
        XCTAssertEqual(favorite.resource?.id?.serviceId, "9")
        XCTAssertEqual(favorite.resource?.id?.objectId, "spotify:playlist:abc")
        XCTAssertEqual(favorite.resource?.id?.accountId, "sn_5")
    }

    func testEveryPartOfTheIDIsOptional() throws {
        XCTAssertNil(try favorite(resource: nil).resource)
        XCTAssertNil(try favorite(resource: "null").resource)
        XCTAssertNil(try favorite(resource: #"{"type": "STREAM"}"#).resource?.id)
        XCTAssertNil(try favorite(resource: #"{"id": null}"#).resource?.id)

        let partial = try favorite(resource: #"{"id": {"objectId": "album:1"}}"#).resource?.id
        XCTAssertEqual(partial?.objectId, "album:1")
        XCTAssertNil(partial?.serviceId)
        XCTAssertNil(partial?.accountId)
    }

    func testOddFieldsNeverKeepAFavoriteFromLoading() throws {
        for odd in [#""STREAM""#, "7", "[]", #"{"id": "album:1"}"#, #"{"id": 7}"#, #"{"id": []}"#] {
            XCTAssertNil(try favorite(resource: odd).resource?.id, odd)
        }

        let mixed = try favorite(resource: #"{"type": 3, "id": {"serviceId": 204, "objectId": "album:1", "accountId": {}}}"#)
        XCTAssertNil(mixed.resource?.type)
        XCTAssertNil(mixed.resource?.id?.serviceId)
        XCTAssertEqual(mixed.resource?.id?.objectId, "album:1")
        XCTAssertNil(mixed.resource?.id?.accountId)
    }

    func testEncodingKeepsTheID() throws {
        let original = try favorite(resource: #"{"type": "ALBUM", "id": {"serviceId": "204", "objectId": "album:1"}}"#)
        let copy = try JSONDecoder().decode(Favorite.self, from: JSONEncoder().encode(original))

        XCTAssertEqual(copy.resource?.type, "ALBUM")
        XCTAssertEqual(copy.resource?.id?.objectId, "album:1")
    }
}
