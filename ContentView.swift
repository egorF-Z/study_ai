import SwiftUI
import UIKit

struct ContentView: View {
    @State private var selectedTab = 0
    @State private var showPaywall = false

    var body: some View {
        TabView(selection: $selectedTab) {
            ScanView()
                .tabItem { Label("Scan",    systemImage: "camera.viewfinder") }
                .tag(0)

            ExplainView()
                .tabItem { Label("Explain", systemImage: "lightbulb.fill") }
                .tag(1)

            ExamView()
                .tabItem { Label("Exam",    systemImage: "pencil.and.list.clipboard") }
                .tag(2)

            PlanView()
                .tabItem { Label("Plan",    systemImage: "calendar") }
                .tag(3)

            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.circle.fill") }
                .tag(4)
        }
        .tint(.studyAccent)
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
        .onReceive(NotificationCenter.default.publisher(for: .showPaywall)) { _ in
            showPaywall = true
        }
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(
                red: 10/255, green: 15/255, blue: 30/255, alpha: 1
            )
            UITabBar.appearance().standardAppearance   = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}
