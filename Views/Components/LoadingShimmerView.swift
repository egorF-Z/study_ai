import SwiftUI

// MARK: - Shimmer
// Uses a translating overlay instead of animated stop positions,
// avoiding Gradient.Stop locations outside [0, 1].

struct ShimmerModifier: ViewModifier {
    @State private var isAnimating = false

    func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { geo in
                    LinearGradient(
                        gradient: Gradient(colors: [.clear, .white.opacity(0.22), .clear]),
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geo.size.width)
                    .offset(x: isAnimating ? geo.size.width * 1.5 : -geo.size.width * 1.5)
                }
                .clipped()
            )
            .onAppear {
                withAnimation(
                    .linear(duration: 1.5)
                    .repeatForever(autoreverses: false)
                ) {
                    isAnimating = true
                }
            }
    }
}

extension View {
    func shimmer() -> some View { modifier(ShimmerModifier()) }
}

// MARK: - Skeleton Block

struct ShimmerBlock: View {
    var width: CGFloat  = .infinity
    var height: CGFloat = 16
    var cornerRadius: CGFloat = 8

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(Color.white.opacity(0.08))
            .frame(maxWidth: width, minHeight: height, maxHeight: height)
            .shimmer()
    }
}

// MARK: - Loading Overlay

struct LoadingOverlay: View {
    let message: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 18) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .scaleEffect(1.4)
                Text(message)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.white)
            }
            .padding(32)
            .background(Color.cardBgLight.opacity(0.96))
            .cornerRadius(20)
        }
    }
}
