//
//  Account.swift
//  silicon
//
//  Sign in with Apple, kept on this Mac. Silicon has no server, so the account
//  is the Apple user identifier in the Keychain plus the name Apple shares once.
//

import SwiftUI
import Observation
import AuthenticationServices

@Observable
final class Account {
    private static let userKey = "account.user"
    private static let nameKey = "account.name"
    private static let hiddenKey = "account.emailHidden"

    private(set) var userID: String?
    private(set) var name: String
    private(set) var emailHidden: Bool

    var isSignedIn: Bool { userID != nil }

    /// The letter on the avatar in Settings › Account.
    var initial: String { String(name.first ?? "S").uppercased() }

    init() {
        userID = Keychain.get(Self.userKey)
        name = UserDefaults.standard.string(forKey: Self.nameKey) ?? ""
        emailHidden = UserDefaults.standard.bool(forKey: Self.hiddenKey)
    }

    /// The request for SignInWithAppleButton: Silicon asks for the name only, to greet the user.
    func configure(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName, .email]
    }

    /// Handles SignInWithAppleButton's result. Returns true when signed in.
    @discardableResult
    func complete(_ result: Result<ASAuthorization, Error>) -> Bool {
        guard case let .success(authorization) = result,
              let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            return false
        }
        Keychain.set(credential.user, for: Self.userKey)
        userID = credential.user
        // Apple shares the name and email only on the first sign-in.
        if let given = credential.fullName?.givenName, !given.isEmpty {
            let full = [given, credential.fullName?.familyName].compactMap { $0 }.joined(separator: " ")
            name = full
            UserDefaults.standard.set(full, forKey: Self.nameKey)
        }
        if let email = credential.email {
            emailHidden = email.hasSuffix("@privaterelay.appleid.com")
            UserDefaults.standard.set(emailHidden, forKey: Self.hiddenKey)
        }
        return true
    }

    /// Asks Apple whether the user is still signed in (they can stop it in System Settings).
    func refresh() async {
        guard let userID else { return }
        let state = try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: userID)
        if state == .revoked || state == .notFound { signOut() }
    }

    func signOut() {
        Keychain.remove(Self.userKey)
        userID = nil
    }

    /// Settings › Account › Delete Account. Folders stay on this Mac, keys stay in the Keychain.
    func delete() {
        signOut()
        name = ""
        emailHidden = false
        UserDefaults.standard.removeObject(forKey: Self.nameKey)
        UserDefaults.standard.removeObject(forKey: Self.hiddenKey)
        UserDefaults.standard.removeObject(forKey: "onboarding.done")
    }
}
