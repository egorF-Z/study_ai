import SwiftUI

struct ToastView: View {
    let message: String
    var isError: Bool = true

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundColor(isError ? .orange : .green)
            Text(message)
                .font(.subheadline)
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color.cardBg.opacity(0.97))
        .cornerRadius(14)
        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 40)
        .allowsHitTesting(false)
    }
}

// MARK: - Toast State Helper

struct ToastState {
    var message:  String  = ""
    var isError:  Bool    = true
    var isShowing: Bool   = false

    mutating func show(_ msg: String, error: Bool = true) {
        message   = msg
        isError   = error
        isShowing = true
    }
}

struct ToastModifier: ViewModifier {
    @Binding var state: ToastState

    func body(content: Content) -> some View {
        ZStack {
            content
            if state.isShowing {
                ToastView(message: state.message, isError: state.isError)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(999)
            }
        }
        .onChange(of: state.isShowing) { _, showing in
            if showing {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    withAnimation(.spring()) { state.isShowing = false }
                }
            }
        }
        .animation(.spring(duration: 0.4), value: state.isShowing)
    }
}

extension View {
    func toast(_ state: Binding<ToastState>) -> some View {
        modifier(ToastModifier(state: state))
    }
}
