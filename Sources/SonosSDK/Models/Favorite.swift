//
//  Favorite.swift
//  SonosSDK
//
//  Created by James Hickman on 2/24/21.
//

import Foundation

public struct Favorite: Codable, Identifiable, Sendable {

    public let id: String
    public let name: String
    public let description: String?
    public let imageUrl: String?
    public let imageCompilation: [String]?
    public let service: FavoriteServiceInfo?
    /// What the favorite plays; missing in older answers.
    public let resource: FavoriteResource?

    /// A radio station or other stream: it plays instead of the queue and
    /// can't be added to it (loading it with APPEND switches to the stream).
    public var isStream: Bool {
        resource?.type == FavoriteResource.stream
    }
}

/// The content behind a favorite, e.g. `STREAM`, `PLAYLIST`, `ALBUM` or `TRACK`.
public struct FavoriteResource: Codable, Sendable {
    public static let stream = "STREAM"

    public let type: String?
    /// Which content it is: the ID the players report for the container while
    /// they play it. Each part can be missing.
    public let id: IdMetadata?

    private enum CodingKeys: String, CodingKey {
        case type, id
    }

    private enum IdKeys: String, CodingKey {
        case serviceId, objectId, accountId
    }

    /// Takes what it can read: an odd answer here must not keep the favorite,
    /// and with it the whole list, from loading.
    public init(from decoder: Decoder) throws {
        let container = try? decoder.container(keyedBy: CodingKeys.self)
        type = try? container?.decode(String.self, forKey: .type)
        let parts = try? container?.nestedContainer(keyedBy: IdKeys.self, forKey: .id)
        id = parts.map { parts in
            IdMetadata(serviceId: try? parts.decode(String.self, forKey: .serviceId),
                       objectId: try? parts.decode(String.self, forKey: .objectId),
                       accountId: try? parts.decode(String.self, forKey: .accountId))
        }
    }
}

/// Favorites response wrapper
struct FavoritesResponse: Codable {
    let items: [Favorite]
    let version: String?
}

/// Service info attached to a favorite (named to avoid conflict with FavoriteService class)
public struct FavoriteServiceInfo: Codable, Sendable {
    public let id: String?
    public let name: String?
    public let imageUrl: String?
}
