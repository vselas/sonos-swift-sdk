//
//  AuthorizationView.swift
//  SonosSDK
//

import AuthenticationServices
import os
import SwiftUI

struct AuthorizationView: ViewModifier {
    private static let logger = Logger(subsystem: "com.sonossdk", category: "AuthorizationView")

    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Binding var isPresented: Bool
    var url: URL
    var callbackURLScheme: String
    var sonosManager: SonosManager

    func body(content: Content) -> some View {
        content
            .task(id: isPresented) {
                guard isPresented else { return }
                defer { isPresented = false }

                let expectedState = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?
                    .first(where: { $0.name == "state" })?
                    .value

                do {
                    let callbackURL = try await webAuthenticationSession.authenticate(
                        using: url,
                        callbackURLScheme: callbackURLScheme,
                        preferredBrowserSession: .shared
                    )
                    try await sonosManager.handleAuthRedirect(url: callbackURL, expectedState: expectedState)
                } catch is CancellationError {
                    return
                } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                    return
                } catch {
                    Self.logger.error("Authentication failed: \(String(describing: error), privacy: .public)")
                }
            }
    }
}

public extension View {

    func sonosAuthorizationView(
        url: URL,
        isPresented: Binding<Bool>,
        callbackURLScheme: String = "sonos-sdk-example",
        sonosManager: SonosManager
    ) -> some View {
        self.modifier(
            AuthorizationView(
                isPresented: isPresented,
                url: url,
                callbackURLScheme: callbackURLScheme,
                sonosManager: sonosManager
            )
        )
    }
}
