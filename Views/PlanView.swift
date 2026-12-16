import SwiftUI
import SwiftData

struct PlanView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StudyPlan.createdAt, order: .reverse) private var plans: [StudyPlan]

    @State private var subject     = ""
    @State private var examDate    = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
    @State private var topics:     [String] = [""]
    @State private var newTopic    = ""
    @State private var isGenerating = false
    @State private var activePlan: StudyPlan?
    @State private var showForm    = false
    @State private var toast       = ToastState()

    var body: some View {
        NavigationStack {
            ZStack {
                Color.navyBackground.ignoresSafeArea()

                if isGenerating {
                    LoadingOverlay(message: "Building your study plan…")
                } else if let plan = activePlan {
                    PlanTimelineView(plan: plan) {
                        activePlan = nil
                    }
                } else if plans.isEmpty && !showForm {
                    EmptyStateView(
                        icon: "calendar.badge.plus",
                        title: "No Study Plans",
                        subtitle: "Create a personalized AI-powered schedule for your next exam",
                        buttonTitle: "Create Plan",
                        action: { showForm = true }
                    )
                } else {
                    planListView
                }
            }
            .toast($toast)
            .navigationTitle("Plan")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !showForm && activePlan == nil {
                        Button {
                            showForm = true
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(.studyAccent)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Plan List + Form

    private var planListView: some View {
        ScrollView {
            VStack(spacing: 20) {
                if showForm {
                    planFormSection
                }

                if !plans.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Saved Plans")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal)

                        ForEach(plans) { plan in
                            PlanRowView(plan: plan)
                                .onTapGesture {
                                    activePlan = plan
                                    showForm   = false
                                }
                                .contextMenu {
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        modelContext.delete(plan)
                                        try? modelContext.save()
                                    }
                                }
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
    }

    // MARK: - Form

    private var planFormSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("New Study Plan")
                .font(.title2.bold())
                .foregroundColor(.white)

            // Subject
            VStack(alignment: .leading, spacing: 6) {
                Text("Subject").font(.subheadline.weight(.semibold)).foregroundColor(.secondary)
                TextField("e.g. Biology, History…", text: $subject)
                    .textFieldStyle(.plain)
                    .foregroundColor(.white)
                    .padding(12)
                    .background(Color.cardBgLight)
                    .cornerRadius(10)
            }

            // Exam date
            VStack(alignment: .leading, spacing: 6) {
                Text("Exam Date").font(.subheadline.weight(.semibold)).foregroundColor(.secondary)
                DatePicker("", selection: $examDate, in: Date.now..., displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .colorScheme(.dark)
                    .labelsHidden()
            }

            // Topics
            VStack(alignment: .leading, spacing: 8) {
                Text("Topics").font(.subheadline.weight(.semibold)).foregroundColor(.secondary)
                ForEach(topics.indices, id: \.self) { i in
                    HStack {
                        TextField("Topic \(i + 1)", text: $topics[i])
                            .textFieldStyle(.plain)
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.cardBgLight)
                            .cornerRadius(8)
                        if topics.count > 1 {
                            Button {
                                topics.remove(at: i)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundColor(.red.opacity(0.8))
                            }
                        }
                    }
                }
                Button {
                    topics.append("")
                } label: {
                    Label("Add Topic", systemImage: "plus.circle")
                        .font(.subheadline)
                        .foregroundColor(.studyAccent)
                }
            }

            HStack(spacing: 12) {
                Button("Cancel") {
                    showForm = false
                }
                .font(.headline)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.cardBg)
                .cornerRadius(14)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.2)))

                Button { generatePlan() } label: {
                    Label("Generate", systemImage: "sparkles")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(canGenerate ? Color.studyAccent : Color.gray)
                        .cornerRadius(14)
                }
                .disabled(!canGenerate)
            }
        }
        .padding(18)
        .studyCard()
        .padding(.horizontal)
    }

    private var canGenerate: Bool {
        !subject.trimmingCharacters(in: .whitespaces).isEmpty &&
        topics.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
    }

    // MARK: - Generate

    private func generatePlan() {
        let validTopics = topics.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let today       = Date.now.formatted(.iso8601.year().month().day())
        let examStr     = examDate.formatted(.iso8601.year().month().day())

        isGenerating = true
        showForm     = false
        HapticManager.shared.impact(.medium)

        Task {
            do {
                let prompt = """
                Create a day-by-day study plan from today (\(today)) until \(examStr) \
                for '\(subject)'. Topics: \(validTopics.joined(separator: ", ")). \
                Distribute evenly, add review days before exam. \
                Return only valid JSON, no markdown: \
                [{"date":"YYYY-MM-DD","tasks":["task1","task2"]}]
                """
                let response = try await AIService.shared.complete(prompt: prompt)
                let days     = try parsePlanDays(from: response)

                await MainActor.run {
                    let plan = StudyPlan(subject: subject, examDate: examDate, topics: validTopics)
                    modelContext.insert(plan)
                    days.forEach { day in
                        day.plan = plan
                        plan.days.append(day)
                        modelContext.insert(day)
                    }
                    try? modelContext.save()

                    isGenerating = false
                    activePlan   = plan

                    // Reset form
                    subject   = ""
                    topics    = [""]
                    examDate  = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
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
}

// MARK: - Plan Row

struct PlanRowView: View {
    let plan: StudyPlan

    private var completedTasks: Int {
        plan.days.flatMap { $0.completedTasks }.filter { $0 }.count
    }
    private var totalTasks: Int {
        plan.days.flatMap { $0.tasks }.count
    }
    private var progress: Double {
        totalTasks > 0 ? Double(completedTasks) / Double(totalTasks) : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.subject)
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("Exam: \(plan.examDate.formatted(.dateTime.month().day().year()))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text("\(Int(progress * 100))%")
                    .font(.headline)
                    .foregroundColor(.studyAccent)
            }
            ProgressView(value: progress)
                .tint(.studyAccent)
            Text("\(completedTasks)/\(totalTasks) tasks")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(16)
        .studyCard()
        .padding(.horizontal)
    }
}

// MARK: - Plan Timeline

struct PlanTimelineView: View {
    let plan:   StudyPlan
    let onBack: () -> Void
    @Environment(\.modelContext) private var modelContext

    private var shareText: String {
        var t = "Study Plan: \(plan.subject)\nExam: \(plan.examDate.formatted(.dateTime.month().day().year()))\n\n"
        for day in plan.days.sorted(by: { $0.date < $1.date }) {
            t += "\(day.date):\n"
            for (i, task) in day.tasks.enumerated() {
                let done = i < day.completedTasks.count && day.completedTasks[i]
                t += "  \(done ? "✓" : "•") \(task)\n"
            }
            t += "\n"
        }
        return t
    }

    private var completedCount: Int { plan.days.flatMap { $0.completedTasks }.filter { $0 }.count }
    private var totalCount:     Int { plan.days.flatMap { $0.tasks }.count }
    private var progress: Double   { totalCount > 0 ? Double(completedCount) / Double(totalCount) : 0 }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 8) {
                HStack {
                    Button {
                        onBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .foregroundColor(.studyAccent)
                    }
                    Spacer()
                    ShareLink(item: shareText) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundColor(.studyAccent)
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)

                Text(plan.subject)
                    .font(.title2.bold())
                    .foregroundColor(.white)
                Text("Exam: \(plan.examDate.formatted(.dateTime.month().day().year()))")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                ProgressView(value: progress)
                    .tint(.studyAccent)
                    .padding(.horizontal)
                Text("\(completedCount)/\(totalCount) tasks • \(Int(progress * 100))% complete")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.bottom, 12)

            // Timeline
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(plan.days.sorted(by: { $0.date < $1.date })) { day in
                        DayTimelineRow(day: day) { index in
                            day.toggle(index: index)
                            try? modelContext.save()
                            HapticManager.shared.impact(.light)
                        }
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .background(Color.navyBackground)
    }
}

// MARK: - Day Row

struct DayTimelineRow: View {
    let day:      StudyDay
    let onToggle: (Int) -> Void

    private var isToday: Bool {
        day.date == Date.now.formatted(.iso8601.year().month().day())
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Timeline line + dot
            VStack(spacing: 0) {
                Circle()
                    .fill(isToday ? Color.studyAccent : Color.white.opacity(0.3))
                    .frame(width: 10, height: 10)
                    .padding(.top, 6)
                Rectangle()
                    .fill(Color.white.opacity(0.1))
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)
            }
            .frame(width: 32)

            VStack(alignment: .leading, spacing: 8) {
                Text(formattedDate)
                    .font(.caption.weight(.bold))
                    .foregroundColor(isToday ? .studyAccent : .secondary)
                    .tracking(0.5)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(day.tasks.indices, id: \.self) { i in
                        let done = i < day.completedTasks.count && day.completedTasks[i]
                        Button {
                            onToggle(i)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(done ? .green : .secondary)
                                    .font(.system(size: 18))
                                Text(day.tasks[i])
                                    .font(.subheadline)
                                    .foregroundColor(.white.opacity(done ? 0.5 : 1))
                                    .strikethrough(done, color: .secondary)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(Color.cardBg)
                .cornerRadius(12)
                .padding(.bottom, 12)
            }
            .padding(.leading, 8)
        }
        .padding(.leading, 16)
    }

    private var formattedDate: String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        if let d = df.date(from: day.date) {
            let out = DateFormatter()
            out.dateFormat = "EEE, MMM d"
            return out.string(from: d).uppercased()
        }
        return day.date
    }
}
