import SwiftUI
import StoreKit

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    // @ObservedObject — the singleton is externally owned; we just observe it.
    @ObservedObject private var manager = PaywallManager.shared
    @State private var didPurchase = false

    private let features = [
        ("infinity", "Unlimited AI calls"),
        ("bolt.fill",   "Instant flashcard generation"),
        ("brain.head.profile", "Smart exam simulator"),
        ("calendar.badge.checkmark", "AI study planner"),
        ("arrow.triangle.2.circlepath", "Spaced repetition")
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.navyBackground, Color(hex: "1A1040")],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 28) {
                    // Header
                    VStack(spacing: 12) {
                        Image(systemName: "star.circle.fill")
                            .font(.system(size: 72))
                            .foregroundStyle(
                                LinearGradient(colors: [.studyAccent, .purple],
                                               startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                            .padding(.top, 32)

                        Text("StudyAI Pro")
                            .font(.largeTitle.bold())
                            .foregroundColor(.white)

                        Text("Unlimited AI-powered studying")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    // Feature list
                    VStack(spacing: 14) {
                        ForEach(features, id: \.0) { icon, text in
                            HStack(spacing: 14) {
                                Image(systemName: icon)
                                    .font(.system(size: 20))
                                    .foregroundColor(.studyAccent)
                                    .frame(width: 28)
                                Text(text)
                                    .foregroundColor(.white)
                                    .font(.body)
                                Spacer()
                            }
                            .padding(.horizontal, 28)
                        }
                    }
                    .padding(.vertical, 24)
                    .background(Color.cardBg)
                    .cornerRadius(20)
                    .padding(.horizontal)

                    // Price
                    VStack(spacing: 4) {
                        Text(manager.products.first?.displayPrice ?? "$14.99")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundColor(.white)
                        Text("per month • Cancel anytime")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    // CTA
                    VStack(spacing: 12) {
                        Button {
                            Task { await manager.purchase() }
                        } label: {
                            Group {
                                if manager.isLoading {
                                    ProgressView().tint(.white)
                                } else {
                                    Text("Subscribe Now")
                                }
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.studyAccent)
                            .cornerRadius(14)
                        }
                        .disabled(manager.isLoading)

                        Button {
                            Task { await manager.restore() }
                        } label: {
                            Text("Restore Purchases")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.horizontal)

                    if let error = manager.purchaseError {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Text("Payment charged to your Apple ID at confirmation. Subscription renews monthly. Cancel anytime in Settings.")
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 32)
                }
            }

            // Close button
            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.secondary)
                    }
                    .padding()
                }
                Spacer()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .proActivated)) { _ in
            dismiss()
        }
    }
}
