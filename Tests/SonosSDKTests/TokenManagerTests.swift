//
//  TokenManagerTests.swift
//  SonosSDKTests
//

import XCTest
@testable import SonosSDK

final class TokenManagerTests: XCTestCase {

    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "TokenManagerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    // MARK: - Save, load, clear

    func testStoringATokenSavesItToTheStore() async throws {
        let store = InMemoryTokenStore()
        let manager = makeManager(store: store)

        await manager.storeToken(from: response(access: "A1", refresh: "R1"))

        let saved = try decodedToken(store.loadTokenData())
        XCTAssertEqual(saved.accessToken, "A1")
        XCTAssertEqual(saved.refreshToken, "R1")
        let token = try await manager.validToken()
        XCTAssertEqual(token, "A1")
    }

    func testANewManagerLoadsTheSavedToken() async throws {
        let store = InMemoryTokenStore()
        await makeManager(store: store).storeToken(from: response(access: "A1"))

        let relaunched = makeManager(store: store)

        let isAuthenticated = await relaunched.isAuthenticated
        XCTAssertTrue(isAuthenticated)
        let token = try await relaunched.validToken()
        XCTAssertEqual(token, "A1")
    }

    func testClearingTokensDeletesTheSavedToken() async {
        let store = InMemoryTokenStore()
        let manager = makeManager(store: store)
        await manager.storeToken(from: response())

        await manager.clearTokens()

        XCTAssertNil(store.loadTokenData())
        let hasToken = await makeManager(store: store).hasToken
        XCTAssertFalse(hasToken)
    }

    func testStartsSignedOutWithNothingStored() async {
        let manager = makeManager(store: InMemoryTokenStore())

        let hasToken = await manager.hasToken
        XCTAssertFalse(hasToken)
        do {
            _ = try await manager.validToken()
            XCTFail("expected notAuthenticated")
        } catch {
            guard case SonosError.notAuthenticated = error else {
                return XCTFail("unexpected error \(error)")
            }
        }
    }

    // MARK: - Migration from UserDefaults

    func testMovesALegacyTokenIntoTheStore() async throws {
        let legacy = try encodedToken(access: "legacy")
        defaults.set(legacy, forKey: TokenManager.legacyDefaultsKey)
        let store = InMemoryTokenStore()

        let manager = makeManager(store: store)

        XCTAssertEqual(store.loadTokenData(), legacy)
        XCTAssertNil(defaults.object(forKey: TokenManager.legacyDefaultsKey))
        let token = try await manager.validToken()
        XCTAssertEqual(token, "legacy")
    }

    func testKeepsTheStoredTokenOverALegacyOne() async throws {
        let stored = try encodedToken(access: "stored")
        let store = InMemoryTokenStore(tokenData: stored)
        defaults.set(try encodedToken(access: "legacy"), forKey: TokenManager.legacyDefaultsKey)

        let manager = makeManager(store: store)

        XCTAssertEqual(store.loadTokenData(), stored)
        XCTAssertNil(defaults.object(forKey: TokenManager.legacyDefaultsKey))
        let token = try await manager.validToken()
        XCTAssertEqual(token, "stored")
    }

    func testKeepsTheLegacyTokenWhenTheStoreCannotSave() async throws {
        let legacy = try encodedToken(access: "legacy")
        defaults.set(legacy, forKey: TokenManager.legacyDefaultsKey)

        let manager = makeManager(store: FailingTokenStore())

        XCTAssertEqual(defaults.data(forKey: TokenManager.legacyDefaultsKey), legacy)
        let token = try await manager.validToken()
        XCTAssertEqual(token, "legacy")
    }

    func testKeepsTheLegacyTokenWhenTheStoreCannotBeRead() async throws {
        let legacy = try encodedToken(access: "legacy")
        defaults.set(legacy, forKey: TokenManager.legacyDefaultsKey)

        let manager = makeManager(store: FailingTokenStore(failsLoading: true))

        XCTAssertEqual(defaults.data(forKey: TokenManager.legacyDefaultsKey), legacy)
        let token = try await manager.validToken()
        XCTAssertEqual(token, "legacy")
    }

    func testClearingTokensRemovesAnUnmigratedLegacyToken() async throws {
        defaults.set(try encodedToken(access: "legacy"), forKey: TokenManager.legacyDefaultsKey)
        let manager = makeManager(store: FailingTokenStore(failsLoading: true))

        await manager.clearTokens()

        XCTAssertNil(defaults.object(forKey: TokenManager.legacyDefaultsKey))
    }

    func testDropsAnUnreadableLegacyEntry() async {
        defaults.set(Data("not a token".utf8), forKey: TokenManager.legacyDefaultsKey)
        let store = InMemoryTokenStore()

        let manager = makeManager(store: store)

        XCTAssertNil(store.loadTokenData())
        XCTAssertNil(defaults.object(forKey: TokenManager.legacyDefaultsKey))
        let hasToken = await manager.hasToken
        XCTAssertFalse(hasToken)
    }

    // MARK: - OAuth state validation

    func testMakeAuthorizationRequestGeneratesUniqueRandomStates() async throws {
        let manager = makeManager(store: InMemoryTokenStore())

        let firstOpt = await manager.makeAuthorizationRequest()
        let secondOpt = await manager.makeAuthorizationRequest()
        let first = try XCTUnwrap(firstOpt)
        let second = try XCTUnwrap(secondOpt)

        XCTAssertFalse(first.state.isEmpty)
        XCTAssertNotEqual(first.state, second.state)
        let queryState = URLComponents(url: second.url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "state" })?
            .value
        XCTAssertEqual(queryState, second.state)
    }

    func testAuthorizationParsingRejectsMalformedDuplicateAndErrorCallbacks() throws {
        XCTAssertNotNil(Authorization(fromURL: try XCTUnwrap(URL(string: "app://cb?code=abc&state=xyz"))))
        XCTAssertNil(Authorization(fromURL: try XCTUnwrap(URL(string: "app://cb?code=abc"))))
        XCTAssertNil(Authorization(fromURL: try XCTUnwrap(URL(string: "app://cb?state=xyz"))))
        XCTAssertNil(Authorization(fromURL: try XCTUnwrap(URL(string: "app://cb?code=abc&state="))))
        XCTAssertNil(Authorization(fromURL: try XCTUnwrap(URL(string: "app://cb?code=abc&state=a&state=b"))))
        XCTAssertNil(Authorization(fromURL: try XCTUnwrap(URL(string: "app://cb?code=abc&state=xyz&error=access_denied"))))
    }

    func testValidateAuthorizationStateChecksPendingAndExpectedState() async throws {
        let manager = makeManager(store: InMemoryTokenStore())
        let requestOpt = await manager.makeAuthorizationRequest()
        let request = try XCTUnwrap(requestOpt)

        // Mismatched state is rejected and consumes the pending state
        do {
            try await manager.validateAuthorizationState("wrong-state")
            XCTFail("expected invalidAuthorizationState")
        } catch {
            guard case SonosError.invalidAuthorizationState = error else {
                return XCTFail("unexpected error \(error)")
            }
        }

        // Explicit expectedState rejects mismatches and accepts exact matches
        do {
            try await manager.validateAuthorizationState("other", expectedState: request.state)
            XCTFail("expected invalidAuthorizationState")
        } catch {
            guard case SonosError.invalidAuthorizationState = error else {
                return XCTFail("unexpected error \(error)")
            }
        }

        try await manager.validateAuthorizationState(request.state, expectedState: request.state)
    }

    func testHandleAuthRedirectRejectsMismatchedStateWithoutExchangingCode() async throws {
        let exchange = ControllableTokenExchange()
        let tokenManager = TokenManager(
            clientKey: "k",
            clientSecret: nil,
            redirectURI: "r://",
            exchange: exchange,
            tokenStore: InMemoryTokenStore(),
            legacyDefaults: defaults
        )
        let manager = SonosManager(
            client: Client(keyName: "n", key: "k", secret: "", redirectURI: "r://", callbackURL: ""),
            httpClient: SonosHTTPClient(tokenManager: tokenManager),
            tokenManager: tokenManager
        )
        let requestOpt = await manager.makeAuthorizationRequest()
        let request = try XCTUnwrap(requestOpt)
        let badCallback = try XCTUnwrap(URL(string: "r://callback?code=code123&state=forged"))

        do {
            try await manager.handleAuthRedirect(url: badCallback, expectedState: request.state)
            XCTFail("expected invalidAuthorizationState")
        } catch {
            guard case SonosError.invalidAuthorizationState = error else {
                return XCTFail("unexpected error \(error)")
            }
        }

        let exchangeCalls = await exchange.exchangeCallCount
        XCTAssertEqual(exchangeCalls, 0)
    }

    // MARK: - Logout generation guard

    func testLogoutDuringInFlightRefreshDoesNotReviveSession() async throws {
        let store = InMemoryTokenStore()
        let exchange = ControllableTokenExchange()
        let manager = TokenManager(
            clientKey: "k",
            clientSecret: nil,
            redirectURI: "r://",
            exchange: exchange,
            tokenStore: store,
            legacyDefaults: defaults
        )

        // Seed an already-expired token so validToken() triggers a refresh
        await manager.storeToken(from: TokenManager.TokenResponse(
            accessToken: "expired",
            refreshToken: "R1",
            tokenType: "Bearer",
            expiresIn: -10,
            scope: "playback-control-all"
        ))

        let authChanges = AuthChangeRecorder()
        await manager.setOnAuthenticationChanged { isAuth in
            Task { await authChanges.record(isAuth) }
        }

        let refreshTask1 = Task { try await manager.validToken() }
        let refreshTask2 = Task { try await manager.validToken() }

        // Wait until the single-flight refresh is actually in flight
        await exchange.waitForRefreshStart()

        // User signs out while refresh is in flight
        await manager.clearTokens()

        // Now the server responds to the stale refresh
        await exchange.completeRefresh(with: .success(response(access: "revived", refresh: "R2")))

        for task in [refreshTask1, refreshTask2] {
            do {
                _ = try await task.value
                XCTFail("expected notAuthenticated after logout")
            } catch {
                guard case SonosError.notAuthenticated = error else {
                    return XCTFail("unexpected error \(error)")
                }
            }
        }

        let hasToken = await manager.hasToken
        XCTAssertFalse(hasToken)
        XCTAssertNil(store.loadTokenData())
        let refreshCalls = await exchange.refreshCallCount
        XCTAssertEqual(refreshCalls, 1)
        // Give any auth-change notifications a turn to settle
        await Task.yield()
        let recorded = await authChanges.values
        XCTAssertFalse(recorded.contains(true))
    }

    func testRejectedStaleRefreshDoesNotClearNewerSession() async throws {
        let store = InMemoryTokenStore()
        let exchange = ControllableTokenExchange()
        let manager = TokenManager(
            clientKey: "k",
            clientSecret: nil,
            redirectURI: "r://",
            exchange: exchange,
            tokenStore: store,
            legacyDefaults: defaults
        )

        await manager.storeToken(from: TokenManager.TokenResponse(
            accessToken: "old-expired",
            refreshToken: "R-old",
            tokenType: "Bearer",
            expiresIn: -10,
            scope: "playback-control-all"
        ))

        let staleRefresh = Task { try await manager.validToken() }
        await exchange.waitForRefreshStart()

        // User logs out and signs back in with a fresh session before the old refresh fails with 401
        await manager.clearTokens()
        await manager.storeToken(from: response(access: "fresh-session", refresh: "R-new"))

        await exchange.completeRefresh(with: .failure(SonosError.httpError(statusCode: 401, body: nil)))
        _ = try? await staleRefresh.value

        let current = try await manager.validToken()
        XCTAssertEqual(current, "fresh-session")
    }

    // MARK: - Helpers

    private func makeManager(store: TokenStoring) -> TokenManager {
        TokenManager(clientKey: "k", clientSecret: "s", redirectURI: "r://", tokenStore: store, legacyDefaults: defaults)
    }

    private func response(access: String = "access", refresh: String = "refresh") -> TokenManager.TokenResponse {
        TokenManager.TokenResponse(accessToken: access, refreshToken: refresh, tokenType: "Bearer",
                                   expiresIn: 3600, scope: "playback-control-all")
    }

    private func encodedToken(access: String) throws -> Data {
        try JSONEncoder().encode(TokenManager.StoredToken(
            accessToken: access, refreshToken: "refresh", tokenType: "Bearer",
            scope: "playback-control-all", expiresAt: Date(timeIntervalSinceNow: 3600)))
    }

    private func decodedToken(_ data: Data?) throws -> TokenManager.StoredToken {
        try JSONDecoder().decode(TokenManager.StoredToken.self, from: XCTUnwrap(data))
    }
}

/// A store whose writes always fail, and optionally its reads too
private struct FailingTokenStore: TokenStoring {
    struct Failure: Error {}

    var failsLoading = false

    func loadTokenData() throws -> Data? {
        if failsLoading { throw Failure() }
        return nil
    }

    func saveTokenData(_ data: Data) throws { throw Failure() }

    func deleteTokenData() throws { throw Failure() }
}

/// Exercises the real Keychain under a throwaway service, so it never touches the SDK's own item
final class KeychainTokenStoreTests: XCTestCase {

    func testSavesReplacesAndDeletesTokenData() throws {
        let store = KeychainTokenStore(service: "com.sonossdk.tests.\(UUID().uuidString)")
        defer { try? store.deleteTokenData() }

        do {
            try store.saveTokenData(Data("first".utf8))
        } catch let error as KeychainTokenStore.KeychainError
                    where [errSecInteractionNotAllowed, errSecMissingEntitlement, errSecNotAvailable].contains(error.status) {
            throw XCTSkip("No usable keychain here: \(error)")
        }
        XCTAssertEqual(try store.loadTokenData(), Data("first".utf8))

        try store.saveTokenData(Data("second".utf8))
        XCTAssertEqual(try store.loadTokenData(), Data("second".utf8))

        try store.deleteTokenData()
        XCTAssertNil(try store.loadTokenData())
        XCTAssertNoThrow(try store.deleteTokenData())
    }
}

private actor ControllableTokenExchange: SonosTokenExchanging {
    private(set) var exchangeCallCount = 0
    private(set) var refreshCallCount = 0
    private var refreshStarted = false
    private var refreshStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var refreshContinuation: CheckedContinuation<TokenManager.TokenResponse, Error>?

    func exchange(code: String, redirectURI: String) async throws -> TokenManager.TokenResponse {
        exchangeCallCount += 1
        return TokenManager.TokenResponse(
            accessToken: "exchanged-\(code)",
            refreshToken: "refresh-\(code)",
            tokenType: "Bearer",
            expiresIn: 3600,
            scope: "playback-control-all"
        )
    }

    func refresh(refreshToken: String) async throws -> TokenManager.TokenResponse {
        refreshCallCount += 1
        refreshStarted = true
        for waiter in refreshStartWaiters {
            waiter.resume()
        }
        refreshStartWaiters.removeAll()

        return try await withCheckedThrowingContinuation { continuation in
            refreshContinuation = continuation
        }
    }

    func waitForRefreshStart() async {
        if refreshStarted { return }
        await withCheckedContinuation { continuation in
            refreshStartWaiters.append(continuation)
        }
    }

    func completeRefresh(with result: Result<TokenManager.TokenResponse, Error>) {
        refreshContinuation?.resume(with: result)
        refreshContinuation = nil
    }
}

private actor AuthChangeRecorder {
    private(set) var values: [Bool] = []
    func record(_ value: Bool) { values.append(value) }
}
