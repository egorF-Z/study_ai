import SwiftUI

struct ProfileView: View {
    @ObservedObject private var auth    = AuthService.shared
    @ObservedObject private var paywall = PaywallManager.shared

    @State private var showPaywall          = false
    @State private var showSignOutConfirm   = false
    @State private var showAPIKeySection    = false
    @State private var apiKeyInput          = ""
    @State private var apiKeySaved          = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.navyBackground.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        avatarCard
                        subscriptionCard
                        apiKeyCard
                        appInfoCard
                        signOutButton
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("Profile")
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .confirmationDialog("Sign Out?", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) { auth.signOut() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your local data will remain on this device.")
            }
        }
    }

    // MARK: - Avatar / User Card

    private var avatarCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [.studyAccent, .purple],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 58, height: 58)
                Text(auth.currentUser?.initials ?? "?")
                    .font(.title3.bold())
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(auth.currentUser?.displayName ?? auth.currentUser?.email ?? "Guest User")
                    .font(.headline)
                    .foregroundColor(.white)

                if let email = auth.currentUser?.email {
                    Text(email)
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else if auth.currentUser?.isGuest == true {
                    Text("Sign in to sync data across devices")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()

            if paywall.isPro {
                Text("PRO")
                    .font(.caption2.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.studyAccent)
                    .cornerRadius(6)
            }
        }
        .padding(18)
        .studyCard()
        .padding(.horizontal)
    }

    // MARK: - Subscription Card

    private var subscriptionCard: some View {
        VStack(spacing: 0) {
            sectionHeader(icon: "star.circle.fill", title: "Subscription")

            Divider().background(Color.white.opacity(0.1))

            if paywall.isPro {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("StudyAI Pro")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                        Text("Unlimited AI calls · All features")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Label("Active", systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundColor(.green)
                }
                .padding(18)
            } else {
                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Free Plan")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                            Text("\(paywall.freeCallsRemaining) of 10 AI calls remaining")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    ProgressView(value: Double(10 - paywall.freeCallsRemaining), total: 10)
                        .tint(paywall.freeCallsRemaining <= 3 ? .red : .studyAccent)

                    Button {
                        showPaywall = true
                    } label: {
                        Label("Upgrade to Pro", systemImage: "star.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.studyAccent)
                            .cornerRadius(12)
                    }
                }
                .padding(18)
            }
        }
        .studyCard()
        .padding(.horizontal)
    }

    // MARK: - API Key Card

    private var apiKeyCard: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(duration: 0.3)) { showAPIKeySection.toggle() }
                if showAPIKeySection {
                    apiKeyInput = KeychainService.load("studyai.geminiApiKey") ?? ""
                }
            } label: {
                HStack {
                    sectionHeader(icon: "key.fill", title: "Gemini API Key")
                    Image(systemName: showAPIKeySection ? "chevron.up" : "chevron.down")
                        .foregroundColor(.secondary)
                        .font(.caption)
                        .padding(.trailing, 18)
                }
            }

            if showAPIKeySection {
                Divider().background(Color.white.opacity(0.1))

                VStack(alignment: .leading, spacing: 12) {
                    Text("Provide your own Gemini API key to use your personal quota instead of the shared one.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    SecureField("AIzaSy…", text: $apiKeyInput)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                        .font(.system(.body, design: .monospaced))
                        .padding(12)
                        .background(Color.cardBgLight)
                        .cornerRadius(10)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    HStack(spacing: 12) {
                        Button("Save") {
                            guard !apiKeyInput.isEmpty else { return }
                            KeychainService.save(apiKeyInput, for: "studyai.geminiApiKey")
                            HapticManager.shared.notification(.success)
                            apiKeySaved = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { apiKeySaved = false }
                        }
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(apiKeyInput.isEmpty ? Color.gray : Color.studyAccent)
                        .cornerRadius(10)
                        .disabled(apiKeyInput.isEmpty)

                        if KeychainService.load("studyai.geminiApiKey") != nil {
                            Button("Remove") {
                                KeychainService.delete("studyai.geminiApiKey")
                                apiKeyInput = ""
                                HapticManager.shared.notification(.warning)
                            }
                            .font(.subheadline)
                            .foregroundColor(.red)
                        }

                        if apiKeySaved {
                            Label("Saved!", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.green)
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut, value: apiKeySaved)
                }
                .padding(18)
            }
        }
        .studyCard()
        .padding(.horizontal)
    }

    // MARK: - App Info Card

    private var appInfoCard: some View {
        VStack(spacing: 0) {
            infoRow(label: "Version", value: appVersion)
            Divider().background(Color.white.opacity(0.1)).padding(.horizontal)
            infoRow(label: "Build",   value: buildNumber)
        }
        .studyCard()
        .padding(.horizontal)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline)
                .foregroundColor(.white)
        }
        .padding(16)
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    // MARK: - Sign Out

    private var signOutButton: some View {
        Button { showSignOutConfirm = true } label: {
            Text("Sign Out")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        }
        .studyCard()
        .padding(.horizontal)
    }

    // MARK: - Helpers

    private func sectionHeader(icon: String, title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(.studyAccent)
                .font(.subheadline)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}
