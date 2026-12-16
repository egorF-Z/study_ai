import SwiftUI
import SwiftData
import UIKit

struct ExplainView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Explanation.createdAt, order: .reverse) private var history: [Explanation]

    @State private var inputText     = ""
    @State private var selectedLevel = 1           // 0 Simple, 1 Student, 2 Expert
    @State private var streamedText  = ""
    @State private var isStreaming   = false
    @State private var showHistory   = false
    @State private var toast         = ToastState()

    private let levels  = ["Simple", "Student", "Expert"]
    private let maxLen  = 2000

    var body: some View {
        NavigationStack {
            ZStack {
                Color.navyBackground.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Input card
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("What do you want explained?")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                Spacer()
                                Text("\(inputText.count)/\(maxLen)")
                                    .font(.caption)
                                    .foregroundColor(inputText.count > maxLen * 9/10 ? .orange : .secondary)
                            }

                            TextEditor(text: $inputText)
                                .frame(minHeight: 120, maxHeight: 240)
                                .scrollContentBackground(.hidden)
                                .background(Color.cardBgLight)
                                .foregroundColor(.white)
                                .font(.body)
                                .cornerRadius(12)
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.white.opacity(0.1)))
                                .onChange(of: inputText) { _, val in
                                    if val.count > maxLen { inputText = String(val.prefix(maxLen)) }
                                }

                            Picker("Level", selection: $selectedLevel) {
                                ForEach(0..<levels.count, id: \.self) { i in
                                    Text(levels[i]).tag(i)
                                }
                            }
                            .pickerStyle(.segmented)
                            .colorScheme(.dark)

                            Button {
                                startExplanation()
                            } label: {
                                HStack {
                                    if isStreaming {
                                        ProgressView().tint(.white).scaleEffect(0.9)
                                        Text("Explaining…")
                                    } else {
                                        Image(systemName: "lightbulb.fill")
                                        Text("Explain")
                                    }
                                }
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(inputText.trimmingCharacters(in: .whitespaces).isEmpty
                                            ? Color.gray : Color.studyAccent)
                                .cornerRadius(14)
                            }
                            .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty || isStreaming)
                        }
                        .padding(18)
                        .studyCard()
                        .padding(.horizontal)

                        // Streamed response
                        if !streamedText.isEmpty || isStreaming {
                            responseCard
                        }

                        // History
                        if !history.isEmpty {
                            historySection
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .toast($toast)
            .navigationTitle("Explain")
            .toolbar {
                if !history.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showHistory = true
                        } label: {
                            Image(systemName: "clock.fill")
                                .foregroundColor(.studyAccent)
                        }
                    }
                }
            }
            .sheet(isPresented: $showHistory) {
                ExplanationHistoryView(history: history)
            }
        }
    }

    // MARK: - Response Card

    @ViewBuilder
    private var responseCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Explanation")
                    .font(.headline)
                    .foregroundColor(.white)
                Spacer()
                if !streamedText.isEmpty && !isStreaming {
                    Button {
                        UIPasteboard.general.string = streamedText
                        HapticManager.shared.notification(.success)
                        toast.show("Copied to clipboard", error: false)
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.studyAccent)
                    }
                }
            }

            if isStreaming && streamedText.isEmpty {
                VStack(spacing: 10) {
                    ForEach(0..<4, id: \.self) { _ in
                        ShimmerBlock(height: 14).cornerRadius(6)
                    }
                }
            } else {
                let parts = streamedText.components(separatedBy: "---")
                if parts.count >= 2 {
                    Text(parts[0].trimmingCharacters(in: .whitespacesAndNewlines))
                        .foregroundColor(.white)
                        .font(.body)
                    Divider().background(Color.white.opacity(0.2))
                    Text("Quiz Questions")
                        .font(.subheadline.bold())
                        .foregroundColor(.studyAccent)
                    Text(parts[1...].joined(separator: "---").trimmingCharacters(in: .whitespacesAndNewlines))
                        .foregroundColor(.white.opacity(0.9))
                        .font(.body)
                } else {
                    Text(streamedText)
                        .foregroundColor(.white)
                        .font(.body)
                }
            }

            if isStreaming {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(Color.studyAccent)
                            .frame(width: 6, height: 6)
                            .opacity(0.6)
                            .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(i) * 0.2),
                                       value: isStreaming)
                    }
                }
            }
        }
        .padding(18)
        .studyCard()
        .padding(.horizontal)
    }

    // MARK: - History Section

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent Explanations")
                .font(.headline)
                .foregroundColor(.white)
                .padding(.horizontal)

            ForEach(history.prefix(5)) { exp in
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(exp.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        HStack(spacing: 8) {
                            Text(exp.level)
                                .font(.caption)
                                .padding(.horizontal, 8).padding(.vertical, 2)
                                .background(Color.studyAccent.opacity(0.2))
                                .cornerRadius(6)
                                .foregroundColor(.studyAccent)
                            Text(exp.createdAt.formatted(.dateTime.month(.abbreviated).day()))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(14)
                .studyCard()
                .padding(.horizontal)
                .onTapGesture {
                    streamedText = exp.content
                }
            }
        }
    }

    // MARK: - AI call

    private func startExplanation() {
        let levelName = levels[selectedLevel]
        streamedText  = ""
        isStreaming    = true
        HapticManager.shared.impact(.light)

        Task {
            do {
                let system = "You are a brilliant tutor. Explain concepts clearly and engagingly."
                let prompt = """
                Explain the following at \(levelName) level, using an analogy if helpful. \
                Then give 3 quiz questions to check understanding. \
                Format: explanation first, then '---', then 3 numbered questions.

                \(inputText)
                """
                for try await chunk in AIService.shared.stream(system: system, prompt: prompt) {
                    await MainActor.run { streamedText += chunk }
                }
                await MainActor.run {
                    isStreaming = false
                    saveExplanation(levelName: levelName)
                }
            } catch is PaywallError {
                await MainActor.run {
                    isStreaming = false
                    NotificationCenter.default.post(name: .showPaywall, object: nil)
                }
            } catch {
                await MainActor.run {
                    isStreaming = false
                    toast.show(error.localizedDescription)
                }
            }
        }
    }

    private func saveExplanation(levelName: String) {
        let title = String(streamedText.prefix(40)).trimmingCharacters(in: .whitespacesAndNewlines)
        let explanation = Explanation(
            title:   title.isEmpty ? "Explanation" : title,
            content: streamedText,
            level:   levelName
        )
        modelContext.insert(explanation)
        // Enforce max 20 — fetch directly so we see the just-inserted object.
        let descriptor = FetchDescriptor<Explanation>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        if let all = try? modelContext.fetch(descriptor), all.count > 20 {
            all.prefix(all.count - 20).forEach { modelContext.delete($0) }
        }
        try? modelContext.save()
    }
}

// MARK: - History Sheet

struct ExplanationHistoryView: View {
    let history: [Explanation]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.navyBackground.ignoresSafeArea()
                List {
                    ForEach(history) { exp in
                        NavigationLink(destination: ExplanationDetailView(explanation: exp)) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(exp.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                HStack {
                                    Text(exp.level)
                                        .font(.caption)
                                        .foregroundColor(.studyAccent)
                                    Text("·")
                                    Text(exp.createdAt.formatted(.dateTime.month().day().year()))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(Color.cardBg)
                    }
                }
                .scrollContentBackground(.hidden)
                .listStyle(.insetGrouped)
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundColor(.studyAccent)
                }
            }
        }
    }
}

struct ExplanationDetailView: View {
    let explanation: Explanation

    var body: some View {
        ZStack {
            Color.navyBackground.ignoresSafeArea()
            ScrollView {
                Text(explanation.content)
                    .foregroundColor(.white)
                    .font(.body)
                    .padding()
            }
        }
        .navigationTitle(explanation.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    UIPasteboard.general.string = explanation.content
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .foregroundColor(.studyAccent)
            }
        }
    }
}
