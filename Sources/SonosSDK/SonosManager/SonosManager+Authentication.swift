//
//  SonosManager+Authentication.swift
//  SonosSDK
//

import Foundation

extension SonosManager {

    /// Authenticate using a cached token (auto-refreshes if expired)
    public func authenticate() async throws {
        if await tokenManager.hasToken {
            _ = try await tokenManager.validToken()
        } else {
            throw SonosError.notAuthenticated
        }
    }

    /// Exchange an OAuth authorization code for tokens
    public func exchangeAuthCode(_ code: String) async throws {
        _ = try await tokenManager.exchangeCode(code)
    }

    /// Create an OAuth authorization URL with a fresh random `state` token and remember it
    /// for validation when `handleAuthRedirect(url:expectedState:)` is called.
    public func makeAuthorizationRequest() async -> AuthorizationRequest? {
        await tokenManager.makeAuthorizationRequest()
    }

    /// Handle the OAuth redirect URL, validate its `state` parameter, and exchange the code for tokens.
    public func handleAuthRedirect(url: URL, expectedState: String? = nil) async throws {
        guard let authorization = Authorization(fromURL: url) else {
            throw SonosError.invalidResponse
        }
        try await tokenManager.validateAuthorizationState(authorization.state, expectedState: expectedState)
        _ = try await tokenManager.exchangeCode(authorization.code)
    }

    /// Logout, clear all tokens and close local connections
    public func logout() async {
        await tokenManager.clearTokens()
        stateCache.invalidateAll()
        await stopLiveUpdates()
    }
}
