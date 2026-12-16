import SwiftUI

struct EmptyStateView: View {
    let icon:        String
    let title:       String
    let subtitle:    String
    var buttonTitle: String?
    var action:      (() -> Void)?

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 64))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.studyAccent, .studyAccent.opacity(0.5)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )

            Text(title)
                .font(.title2.bold())
                .foregroundColor(.white)

            Text(subtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if let buttonTitle, let action {
                Button(action: action) {
                    Label(buttonTitle, systemImage: icon)
                }
                .buttonStyle(AccentButtonStyle())
                .padding(.horizontal, 48)
                .padding(.top, 8)
            }
            Spacer()
        }
    }
}
