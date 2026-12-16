import SwiftUI
import SwiftData

struct ExamView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ExamResult.date, order: .reverse) private var history: [ExamResult]

    @State private var topicText    = ""
    @State private var questions:   [ExamQuestion] = []
    @State private var isGenerating = false
    @State private var isStarted    = false
    @State private var isComplete   = false
    @State private var toast        = ToastState()

    var body: some View {
        NavigationStack {
            ZStack {
                Color.navyBackground.ignoresSafeArea()

                if isGenerating {
                    LoadingOverlay(message: "Generating exam…")
                } else if isComplete {
                    ExamResultsView(
                        questions: questions,
                        topic: topicText,
                        onTryAgain: {
                            shuffleAndRestart()
                        },
                        onNewExam: {
                            resetAll()
                        }
                    )
                } else if isStarted, !questions.isEmpty {
                    ActiveExamView(
                        questions: $questions,
                        onFinish: {
                            saveResult()
                            isComplete = true
                        }
                    )
                } else {
                    setupView
                }
            }
            .toast($toast)
            .navigationTitle("Exam")
        }
    }

    // MARK: - Setup

    private var setupView: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Topic or Study Material")
                        .font(.headline)
                        .foregroundColor(.white)

                    TextEditor(text: $topicText)
                        .frame(minHeight: 120, maxHeight: 200)
                        .scrollContentBackground(.hidden)
                        .background(Color.cardBgLight)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.1)))

                    Text("e.g. \"Photosynthesis\", \"The French Revolution\", or paste your notes")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(18)
                .studyCard()
                .padding(.horizontal)

                Button { generateExam() } label: {
                    Label("Start Exam", systemImage: "play.fill")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(topicText.trimmingCharacters(in: .whitespaces).isEmpty
                                    ? Color.gray : Color.studyAccent)
                        .cornerRadius(14)
                }
                .disabled(topicText.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(.horizontal)

                if !history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Past Exams")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        ForEach(history.prefix(8)) { result in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(result.topic)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(result.date.formatted(.dateTime.month(.abbreviated).day()))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 4) {
                                    Text("\(result.score)/\(result.totalQuestions)")
                                        .font(.headline)
                                        .foregroundColor(scoreColor(result.score, result.totalQuestions))
                                    Text("\(Int(Double(result.score) / Double(max(result.totalQuestions, 1)) * 100))%")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(14)
                            .studyCard()
                            .padding(.horizontal)
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
    }

    // MARK: - Generate

    private func generateExam() {
        isGenerating = true
        HapticManager.shared.impact(.medium)
        Task {
            do {
                let prompt = """
                Generate 5 exam questions about: \(topicText). \
                Mix: 2 multiple choice (4 options each), 2 short answer, 1 essay. \
                Return only valid JSON, no markdown: \
                [{"type":"mc"|"short"|"essay","question":"...","options":[...] or null,"correct":"..."}]
                """
                let response = try await AIService.shared.complete(prompt: prompt)
                let parsed   = try parseExamQuestions(from: response)
                await MainActor.run {
                    questions   = parsed
                    isGenerating = false
                    isStarted    = true
                }
            } catch is PaywallError {
                await MainActor.run {
                    isGenerating = false
                    NotificationCenter.default.post(name: .showPaywall, object: nil)
                }
            } catch {
                await MainActor.run {
                    isGenerating = false
                    toast.show(error.localizedDescription)
                }
            }
        }
    }

    private func shuffleAndRestart() {
        for i in 0..<questions.count {
            questions[i].userAnswer = nil
            questions[i].isAnswered = false
            questions[i].isCorrect  = false
        }
        questions.shuffle()
        isComplete = false
        isStarted  = true
    }

    private func resetAll() {
        questions   = []
        topicText   = ""
        isStarted   = false
        isComplete  = false
    }

    private func saveResult() {
        let score  = questions.filter { $0.isCorrect }.count
        let result = ExamResult(topic: String(topicText.prefix(60)),
                                score: score,
                                totalQuestions: questions.count)
        modelContext.insert(result)
        try? modelContext.save()
        HapticManager.shared.notification(score >= questions.count * 7/10 ? .success : .warning)
    }

    private func scoreColor(_ score: Int, _ total: Int) -> Color {
        let pct = Double(score) / Double(max(total, 1))
        return pct >= 0.8 ? .green : pct >= 0.5 ? .orange : .red
    }
}

// MARK: - Active Exam

struct ActiveExamView: View {
    @Binding var questions: [ExamQuestion]
    let onFinish: () -> Void

    @State private var currentIndex   = 0
    @State private var selectedOption: String?
    @State private var textAnswer      = ""
    @State private var showAnswer      = false

    private var question: ExamQuestion { questions[currentIndex] }
    private var isLast: Bool { currentIndex == questions.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            // Progress
            VStack(spacing: 8) {
                HStack {
                    Text("Question \(currentIndex + 1) of \(questions.count)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    typeLabel
                }
                ProgressView(value: Double(currentIndex + 1), total: Double(questions.count))
                    .tint(.studyAccent)
            }
            .padding()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(question.question)
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .studyCard()
                        .padding(.horizontal)

                    switch question.type {
                    case "mc":
                        multipleChoiceSection
                    case "short":
                        shortAnswerSection
                    default:
                        essaySection
                    }

                    if showAnswer {
                        nextButton
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .background(Color.navyBackground)
    }

    // MARK: MC

    private var multipleChoiceSection: some View {
        VStack(spacing: 10) {
            ForEach(question.options ?? [], id: \.self) { option in
                Button {
                    guard !showAnswer else { return }
                    selectedOption = option
                    submitMC(option: option)
                } label: {
                    HStack {
                        Text(option)
                            .foregroundColor(.white)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        if showAnswer {
                            Image(systemName: optionIcon(option))
                                .foregroundColor(optionColor(option))
                        }
                    }
                    .padding(16)
                    .background(optionBackground(option))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(optionBorder(option), lineWidth: 1.5)
                    )
                }
                .padding(.horizontal)
            }
        }
    }

    private func optionBackground(_ option: String) -> Color {
        guard showAnswer else { return Color.cardBg }
        if option == question.correct     { return .green.opacity(0.15) }
        if option == selectedOption        { return .red.opacity(0.15) }
        return Color.cardBg
    }

    private func optionBorder(_ option: String) -> Color {
        guard showAnswer else { return .clear }
        if option == question.correct     { return .green.opacity(0.7) }
        if option == selectedOption        { return .red.opacity(0.7) }
        return .clear
    }

    private func optionColor(_ option: String) -> Color {
        if option == question.correct { return .green }
        if option == selectedOption   { return .red }
        return .clear
    }

    private func optionIcon(_ option: String) -> String {
        if option == question.correct { return "checkmark.circle.fill" }
        if option == selectedOption   { return "xmark.circle.fill" }
        return "circle"
    }

    private func submitMC(option: String) {
        let correct = option == question.correct
        questions[currentIndex].userAnswer = option
        questions[currentIndex].isAnswered = true
        questions[currentIndex].isCorrect  = correct
        HapticManager.shared.notification(correct ? .success : .error)
        withAnimation { showAnswer = true }
    }

    // MARK: Short Answer

    private var shortAnswerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Your answer…", text: $textAnswer, axis: .vertical)
                .lineLimit(3...6)
                .foregroundColor(.white)
                .padding(14)
                .background(Color.cardBgLight)
                .cornerRadius(12)
                .padding(.horizontal)

            if showAnswer {
                modelAnswerCard
            } else {
                Button("Submit Answer") {
                    submitText()
                }
                .buttonStyle(AccentButtonStyle())
                .padding(.horizontal)
                .disabled(textAnswer.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: Essay

    private var essaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextEditor(text: $textAnswer)
                .frame(minHeight: 140)
                .scrollContentBackground(.hidden)
                .background(Color.cardBgLight)
                .foregroundColor(.white)
                .cornerRadius(12)
                .padding(.horizontal)

            if showAnswer {
                modelAnswerCard
            } else {
                Button("Submit Essay") {
                    submitText()
                }
                .buttonStyle(AccentButtonStyle())
                .padding(.horizontal)
                .disabled(textAnswer.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var modelAnswerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Model Answer", systemImage: "lightbulb.fill")
                .font(.subheadline.bold())
                .foregroundColor(.studyAccent)
            Text(question.correct)
                .foregroundColor(.white.opacity(0.9))
                .font(.body)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.studyAccent.opacity(0.1))
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.studyAccent.opacity(0.3)))
        .padding(.horizontal)
    }

    private func submitText() {
        questions[currentIndex].userAnswer = textAnswer
        questions[currentIndex].isAnswered = true
        // For open-ended, mark as "attempted" — score point if non-empty
        questions[currentIndex].isCorrect  = !textAnswer.trimmingCharacters(in: .whitespaces).isEmpty
        HapticManager.shared.impact(.medium)
        withAnimation { showAnswer = true }
    }

    // MARK: Next / Finish

    private var nextButton: some View {
        Button(isLast ? "Finish Exam" : "Next Question") {
            if isLast {
                onFinish()
            } else {
                currentIndex  += 1
                selectedOption = nil
                textAnswer     = ""
                showAnswer     = false
            }
        }
        .buttonStyle(AccentButtonStyle())
        .padding(.horizontal)
        .padding(.top, 4)
    }

    private var typeLabel: some View {
        let label: String
        let icon:  String
        switch question.type {
        case "mc":    label = "Multiple Choice"; icon = "list.bullet"
        case "short": label = "Short Answer";    icon = "text.cursor"
        default:      label = "Essay";           icon = "doc.text"
        }
        return Label(label, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundColor(.studyAccent)
    }
}

// MARK: - Results

struct ExamResultsView: View {
    let questions: [ExamQuestion]
    let topic:     String
    let onTryAgain: () -> Void
    let onNewExam:  () -> Void

    private var score: Int   { questions.filter { $0.isCorrect }.count }
    private var total: Int   { questions.count }
    private var pct:   Int   { total > 0 ? Int(Double(score) / Double(total) * 100) : 0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Score card
                VStack(spacing: 12) {
                    Text(pct >= 80 ? "Excellent!" : pct >= 60 ? "Good Work!" : "Keep Studying!")
                        .font(.title.bold())
                        .foregroundColor(.white)

                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.1), lineWidth: 14)
                        Circle()
                            .trim(from: 0, to: CGFloat(pct) / 100)
                            .stroke(scoreColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 2) {
                            Text("\(pct)%")
                                .font(.system(size: 36, weight: .bold))
                                .foregroundColor(.white)
                            Text("\(score)/\(total)")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(width: 140, height: 140)
                }
                .padding(28)
                .studyCard()
                .padding(.horizontal)

                // Per-question breakdown
                VStack(alignment: .leading, spacing: 10) {
                    Text("Breakdown")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal)

                    ForEach(questions) { q in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: q.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(q.isCorrect ? .green : .red)
                                .font(.system(size: 20))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(q.question)
                                    .font(.subheadline)
                                    .foregroundColor(.white)
                                    .lineLimit(2)
                                if let answer = q.userAnswer, !answer.isEmpty {
                                    Text("Your answer: \(answer)")
                                        .font(.caption)
                                        .foregroundColor(q.isCorrect ? .green : .red.opacity(0.8))
                                        .lineLimit(1)
                                }
                                if !q.isCorrect {
                                    Text("Correct: \(q.correct)")
                                        .font(.caption)
                                        .foregroundColor(.green.opacity(0.8))
                                        .lineLimit(2)
                                }
                            }
                        }
                        .padding(14)
                        .studyCard()
                        .padding(.horizontal)
                    }
                }

                // Action buttons
                HStack(spacing: 12) {
                    Button("Try Again", action: onTryAgain)
                        .buttonStyle(AccentButtonStyle())
                    Button("New Exam", action: onNewExam)
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.cardBg)
                        .cornerRadius(14)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.studyAccent, lineWidth: 1))
                }
                .padding(.horizontal)
                .padding(.bottom, 40)
            }
            .padding(.top, 16)
        }
        .background(Color.navyBackground)
    }

    private var scoreColor: Color {
        pct >= 80 ? .green : pct >= 60 ? .orange : .red
    }
}
