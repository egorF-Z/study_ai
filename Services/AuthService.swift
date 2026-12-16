import AuthenticationServices
import SwiftUI

// MARK: - User Profile

struct UserProfile: Codable, Equatable {
    let id:          String
    var email:       String?
    var displayName: String?
    let createdAt:   Date
    var isGuest:     Bool

    init(id: String, email: String? = nil, displayName: String? = nil, isGuest: Bool = false) {
        self.id          = id
        self.email       = email
        self.displayName = displayName
        self.createdAt   = Date()
        self.isGuest     = isGuest
    }

    /// Two-letter initials used for the avatar.
    var initials: String {
        let source = displayName ?? email ?? "?"
        let parts  = source.split(separator: " ")
        if parts.count >= 2 {
            return (parts[0].prefix(1) + parts[1].prefix(1)).uppercased()
        }
        return String(source.prefix(2)).uppercased()
    }
}

// MARK: - Auth Service

@MainActor
final class AuthService: ObservableObject {
    static let shared = AuthService()

    @Published private(set) var currentUser:             UserProfile?
    @Published private(set) var isAuthenticated:         Bool = false
    @Published private(set) var hasCompletedOnboarding:  Bool = false

    private let profileKey    = "studyai.userProfile"
    private let onboardingKey = "studyai.onboardingComplete"

    private init() {
        hasCompletedOnboarding = UserDefaults.standard.bool(forKey: onboardingKey)
        loadPersistedProfile()
    }

    // MARK: - Sign In with Apple

    func handleAppleSignIn(_ credential: ASAuthorizationAppleIDCredential) {
        let userId = credential.user

        // Apple only returns name/email on the very first sign-in.
        // Preserve any previously stored display name.
        let existingName: String? = {
            if let existing = currentUser, existing.id == userId {
                return existing.displayName
            }
            return nil
        }()

        let freshName: String? = {
            let parts = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }.filter { !$0.isEmpty }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }()

        var profile = UserProfile(
            id:          userId,
            email:       credential.email ?? currentUser?.email,
            displayName: freshName ?? existingName,
            isGuest:     false
        )
        // Preserve original creation date if we already had a profile for this user.
        if let existing = currentUser, existing.id == userId {
            profile = UserProfile(
                id:          existing.id,
                email:       profile.email ?? existing.email,
                displayName: profile.displayName ?? existing.displayName,
                isGuest:     false
            )
        }

        KeychainService.save(userId, for: "studyai.appleUserId")
        persist(profile)
        isAuthenticated = true
    }

    // MARK: - Guest

    func continueAsGuest() {
        let guestId = "guest_\(UUID().uuidString)"
        persist(UserProfile(id: guestId, displayName: "Guest", isGuest: true))
        isAuthenticated = true
    }

    // MARK: - Sign Out

    func signOut() {
        UserDefaults.standard.removeObject(forKey: profileKey)
        UserDefaults.standard.removeObject(forKey: onboardingKey)
        KeychainService.delete("studyai.appleUserId")
        currentUser            = nil
        isAuthenticated        = false
        hasCompletedOnboarding = false
    }

    // MARK: - Onboarding

    func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: onboardingKey)
        hasCompletedOnboarding = true
    }

    // MARK: - Private

    private func persist(_ profile: UserProfile) {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: profileKey)
        }
        currentUser = profile
    }

    private func loadPersistedProfile() {
        guard
            let data    = UserDefaults.standard.data(forKey: profileKey),
            let profile = try? JSONDecoder().decode(UserProfile.self, from: data)
        else { return }
        currentUser     = profile
        isAuthenticated = true
    }
}
