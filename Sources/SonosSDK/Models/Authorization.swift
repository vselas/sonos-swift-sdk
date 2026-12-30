//
//  Authorization.swift
//  SonosSDK
//
//  Created by James Hickman on 2/7/21.
//

import Foundation

/// An OAuth authorization URL paired with the random `state` token embedded in it.
public struct AuthorizationRequest: Sendable, Equatable {
    public let url: URL
    public let state: String

    public init(url: URL, state: String) {
        self.url = url
        self.state = state
    }
}

struct Authorization: Codable, Sendable {

    let state: String
    let code: String

    init?(fromURL url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems,
              !items.contains(where: { $0.name == "error" }) else {
            return nil
        }

        let states = items.filter { $0.name == "state" }.compactMap(\.value).filter { !$0.isEmpty }
        let codes = items.filter { $0.name == "code" }.compactMap(\.value).filter { !$0.isEmpty }
        guard states.count == 1, codes.count == 1 else {
            return nil
        }

        self.state = states[0]
        self.code = codes[0]
    }
}
