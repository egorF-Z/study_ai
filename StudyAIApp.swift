import SwiftUI
import SwiftData

@main
struct StudyAIApp: App {

    // MARK: - Persistence

    let container: ModelContainer = {
        let schema = Schema([
            Deck.self, Flashcard.self, Explanation.self,
            ExamResult.self, StudyPlan.self, StudyDay.self
        ])
        do {
            return try ModelContainer(for: schema)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    // MARK: - Auth state (drives onboarding vs main UI)

    @ObservedObject private var auth = AuthService.shared

    // MARK: - Scene

    var body: some Scene {
        WindowGroup {
            Group {
                if auth.hasCompletedOnboarding {
                    ContentView()
                } else {
                    OnboardingView()
                }
            }
            .preferredColorScheme(.dark)
            .environmentObject(PaywallManager.shared)
            .environmentObject(auth)
            .animation(.easeInOut(duration: 0.35), value: auth.hasCompletedOnboarding)
        }
        .modelContainer(container)
    }
}
