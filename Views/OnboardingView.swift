import SwiftUI
import AuthenticationServices

struct OnboardingView: View {
    @ObservedObject private var auth = AuthService.shared
    @State private var currentPage = 0
    @State private var authError:   String?

    private struct Page {
        let icon:     String
        let gradient: [Color]
        let title:    String
        let subtitle: String
    }

    private let pages: [Page] = [
        Page(icon: "camera.viewfinder",
             gradient: [.studyAccent, .purple],
             title:    "Scan & Learn",
             subtitle: "Photograph any textbook or notes. AI instantly creates flashcards."),
        Page(icon: "lightbulb.fill",
             gradient: [Color(hex: "FF6B6B"), Color(hex: "FF8E53")],
             title:    "Explain Anything",
             subtitle: "Get clear explanations at your level — from simple to expert."),
        Page(icon: "pencil.and.list.clipboard",
             gradient: [Color(hex: "00C9FF"), Color(hex: "92FE9D")],
             title:    "Ace Your Exams",
             subtitle: "AI-generated practice exams with instant, detailed feedback."),
        Page(icon: "calendar.badge.checkmark",
             gradient: [Color(hex: "F7971E"), Color(hex: "FFD200")],
             title:    "Smart Study Plans",
             subtitle: "Personalised day-by-day schedules built around your exam date.")
    ]

    var body: some View {
        ZStack {
            Color.navyBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                // Page indicator dots
                HStack(spacing: 6) {
                    ForEach(0..<pages.count, id: \.self) { i in
                        Capsule()
                            .fill(i == currentPage ? Color.studyAccent : Color.white.opacity(0.25))
                            .frame(width: i == currentPage ? 22 : 7, height: 7)
                            .animation(.spring(duration: 0.3), value: currentPage)
                    }
                }
                .padding(.top, 56)
                .padding(.bottom, 32)

                // Paged content
                TabView(selection: $currentPage) {
                    ForEach(0..<pages.count, id: \.self) { i in
                        pageContent(pages[i]).tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(maxHeight: .infinity)

                // Bottom actions
                VStack(spacing: 14) {
                    if currentPage < pages.count - 1 {
                        Button("Next") {
                            withAnimation(.spring()) { currentPage += 1 }
                        }
                        .buttonStyle(AccentButtonStyle())
                        .padding(.horizontal)

                        Button("Skip to sign-in") {
                            withAnimation(.spring()) { currentPage = pages.count - 1 }
                        }
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    } else {
                        signInButtons
                    }
                }
                .padding(.bottom, 52)
            }
        }
    }

    // MARK: - Page

    private func pageContent(_ page: Page) -> some View {
        VStack(spacing: 28) {
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        colors: page.gradient,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 128, height: 128)
                    .shadow(color: page.gradient[0].opacity(0.45), radius: 24, y: 12)

                Image(systemName: page.icon)
                    .font(.system(size: 52))
                    .foregroundColor(.white)
            }

            VStack(spacing: 14) {
                Text(page.title)
                    .font(.largeTitle.bold())
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)

                Text(page.subtitle)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 36)
            }

            Spacer()
        }
        .padding(.top, 12)
    }

    // MARK: - Sign-in buttons

    @ViewBuilder
    private var signInButtons: some View {
        VStack(spacing: 12) {
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                handleAppleResult(result)
            }
            .signInWithAppleButtonStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .cornerRadius(14)
            .padding(.horizontal)

            if let err = authError {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Button("Continue as Guest") {
                auth.continueAsGuest()
                auth.completeOnboarding()
            }
            .font(.subheadline.weight(.medium))
            .foregroundColor(.secondary)

            Text("By continuing you agree to our Terms of Service and Privacy Policy.")
                .font(.caption2)
                .foregroundColor(.secondary.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }

    // MARK: - Apple Sign-In handler

    private func handleAppleResult(_ result: Result<ASAuthorization, Error>) {
        authError = nil
        switch result {
        case .success(let authorization):
            if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
                auth.handleAppleSignIn(credential)
                auth.completeOnboarding()
            }
        case .failure(let error):
            let asError = error as? ASAuthorizationError
            if asError?.code != .canceled {
                authError = error.localizedDescription
            }
        }
    }
}
