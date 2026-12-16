import SwiftUI
import SwiftData
import Vision
import VisionKit
import PhotosUI

// MARK: - Scan Tab

struct ScanView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Deck.createdAt, order: .reverse) private var decks: [Deck]

    @State private var showScanner     = false
    @State private var showPhotoPicker = false
    @State private var isProcessing    = false
    @State private var selectedDeck:   Deck?
    @State private var showDeck        = false
    @State private var pickerItem:     PhotosPickerItem?
    @State private var toast           = ToastState()

    var body: some View {
        NavigationStack {
            ZStack {
                Color.navyBackground.ignoresSafeArea()

                if decks.isEmpty && !isProcessing {
                    EmptyStateView(
                        icon: "camera.viewfinder",
                        title: "No Decks Yet",
                        subtitle: "Scan a document or pick a photo to generate AI flashcards",
                        buttonTitle: "Scan Document",
                        action: { showScanner = true }
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(decks) { deck in
                                DeckRowView(deck: deck)
                                    .onTapGesture {
                                        selectedDeck = deck
                                        showDeck = true
                                    }
                                    .contextMenu {
                                        Button("Delete", systemImage: "trash", role: .destructive) {
                                            modelContext.delete(deck)
                                            try? modelContext.save()
                                        }
                                    }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)
                    }
                }

                if isProcessing {
                    LoadingOverlay(message: "Generating flashcards…")
                }
            }
            .toast($toast)
            .navigationTitle("Scan")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Scan Document", systemImage: "camera.viewfinder") { showScanner = true }
                        Button("Choose from Photos", systemImage: "photo") { showPhotoPicker = true }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.studyAccent)
                    }
                }
            }
            .sheet(isPresented: $showScanner) {
                DocumentScannerView(isPresented: $showScanner) { image in
                    Task { await processImage(image) }
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $pickerItem, matching: .images)
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        await processImage(image)
                    }
                }
            }
            .sheet(isPresented: $showDeck) {
                if let deck = selectedDeck {
                    FlashcardDeckView(deck: deck)
                }
            }
        }
    }

    // MARK: - Processing

    @MainActor
    private func processImage(_ image: UIImage) async {
        isProcessing = true
        do {
            let text = try await extractText(from: image)
            guard !text.isEmpty else {
                toast.show("No text found in image.")
                isProcessing = false
                return
            }

            let prompt = """
            Extract key concepts from the following study material and return a JSON array of flashcards. \
            Each card has: {"front": "question or term", "back": "answer or definition"}. \
            Return only valid JSON, no markdown, no code blocks. Material: \(text)
            """
            let response = try await AIService.shared.complete(prompt: prompt)
            let cards    = try parseFlashcards(from: response)

            let deck = Deck(title: "Deck · \(Date.now.formatted(.dateTime.month(.abbreviated).day()))")
            modelContext.insert(deck)
            cards.forEach { card in
                card.deck = deck
                deck.cards.append(card)
                modelContext.insert(card)
            }
            try? modelContext.save()

            isProcessing  = false
            selectedDeck  = deck
            showDeck      = true
        } catch is PaywallError {
            isProcessing = false
            NotificationCenter.default.post(name: .showPaywall, object: nil)
        } catch {
            isProcessing = false
            toast.show(error.localizedDescription)
        }
    }

    private func extractText(from image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else { return "" }
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { req, err in
                if let err { continuation.resume(throwing: err); return }
                let observations = req.results as? [VNRecognizedTextObservation] ?? []
                let text = observations
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")
                continuation.resume(returning: text)
            }
            request.recognitionLevel  = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do    { try handler.perform([request]) }
            catch { continuation.resume(throwing: error) }
        }
    }
}

// MARK: - Document Scanner Wrapper
// Uses @Binding for dismissal to avoid storing SwiftUI's DismissAction inside an NSObject.

struct DocumentScannerView: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onScanned: (UIImage) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        var parent: DocumentScannerView

        init(parent: DocumentScannerView) {
            self.parent = parent
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            guard scan.pageCount > 0 else {
                parent.isPresented = false
                return
            }
            parent.onScanned(scan.imageOfPage(at: 0))
            parent.isPresented = false
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.isPresented = false
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            parent.isPresented = false
        }
    }
}

// MARK: - Deck Row

struct DeckRowView: View {
    let deck: Deck

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [.studyAccent, .purple],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 52, height: 52)
                Image(systemName: "rectangle.stack.fill")
                    .foregroundColor(.white)
                    .font(.system(size: 22))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(deck.title)
                    .font(.headline)
                    .foregroundColor(.white)
                Text("\(deck.cards.count) card\(deck.cards.count == 1 ? "" : "s") · \(deck.createdAt.formatted(.dateTime.month(.abbreviated).day()))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundColor(.secondary)
                .font(.caption)
        }
        .padding(16)
        .studyCard()
    }
}

// MARK: - Flashcard Deck View

struct FlashcardDeckView: View {
    let deck: Deck
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var currentIndex  = 0
    @State private var isFlipped     = false
    @State private var dragOffset    = CGSize.zero
    @State private var knownCount    = 0
    @State private var unknownCount  = 0
    @State private var isComplete    = false

    private var card: Flashcard? {
        guard currentIndex < deck.cards.count else { return nil }
        return deck.cards[currentIndex]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.navyBackground.ignoresSafeArea()

                if deck.cards.isEmpty {
                    EmptyStateView(icon: "rectangle.stack",
                                   title: "Empty Deck",
                                   subtitle: "No flashcards in this deck.",
                                   buttonTitle: nil, action: nil)
                } else if isComplete {
                    SessionCompleteView(known: knownCount, unknown: unknownCount) {
                        currentIndex = 0
                        isFlipped    = false
                        knownCount   = 0
                        unknownCount = 0
                        isComplete   = false
                    }
                } else {
                    VStack(spacing: 20) {
                        // Stats bar
                        HStack {
                            Label("\(knownCount)", systemImage: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Spacer()
                            Text("\(currentIndex + 1) / \(deck.cards.count)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                            Spacer()
                            Label("\(unknownCount)", systemImage: "xmark.circle.fill")
                                .foregroundColor(.red)
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 24)

                        ProgressView(value: Double(currentIndex), total: Double(deck.cards.count))
                            .tint(.studyAccent)
                            .padding(.horizontal, 24)

                        Spacer()

                        if let card {
                            FlashcardView(card: card, isFlipped: $isFlipped)
                                .padding(.horizontal, 20)
                                .offset(x: dragOffset.width, y: dragOffset.height * 0.15)
                                .rotationEffect(.degrees(Double(dragOffset.width / 25)))
                                .gesture(
                                    DragGesture(minimumDistance: 10)
                                        .onChanged { drag in
                                            dragOffset = drag.translation
                                        }
                                        .onEnded { drag in
                                            processSwipe(drag.translation)
                                        }
                                )
                                .animation(.spring(duration: 0.3), value: dragOffset)
                        }

                        Spacer()

                        HStack {
                            swipeHint(icon: "xmark", label: "Don't Know", color: .red)
                            Spacer()
                            Text("Tap to flip")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            swipeHint(icon: "checkmark", label: "Know", color: .green)
                        }
                        .padding(.horizontal, 32)
                        .padding(.bottom, 24)
                    }
                }
            }
            .navigationTitle(deck.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                        .foregroundColor(.studyAccent)
                }
            }
        }
    }

    private func swipeHint(icon: String, label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).foregroundColor(color)
            Text(label).foregroundColor(color)
        }
        .font(.caption.weight(.semibold))
    }

    private func processSwipe(_ translation: CGSize) {
        let threshold: CGFloat = 90
        if translation.width > threshold {
            commitSwipe(known: true)
        } else if translation.width < -threshold {
            commitSwipe(known: false)
        } else {
            withAnimation(.spring()) { dragOffset = .zero }
        }
    }

    private func commitSwipe(known: Bool) {
        guard let card else { return }
        HapticManager.shared.impact(known ? .medium : .light)

        withAnimation(.spring(duration: 0.35)) {
            dragOffset = CGSize(width: known ? 600 : -600, height: 0)
        }

        if known {
            knownCount += 1
            card.interval       = min(card.interval * 2, 30)
            card.nextReviewDate = Calendar.current.date(byAdding: .day, value: card.interval, to: .now) ?? .now
        } else {
            unknownCount += 1
            card.interval       = 1
            card.nextReviewDate = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
        }
        try? modelContext.save()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            dragOffset = .zero
            isFlipped  = false
            if currentIndex < deck.cards.count - 1 {
                currentIndex += 1
            } else {
                withAnimation(.spring()) { isComplete = true }
            }
        }
    }
}

// MARK: - Single Flashcard

struct FlashcardView: View {
    let card:      Flashcard
    @Binding var isFlipped: Bool

    var body: some View {
        ZStack {
            CardFace(text: card.front, label: "TERM", isAnswer: false)
                .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                .opacity(isFlipped ? 0 : 1)

            CardFace(text: card.back, label: "DEFINITION", isAnswer: true)
                .rotation3DEffect(.degrees(isFlipped ? 0 : -180), axis: (x: 0, y: 1, z: 0))
                .opacity(isFlipped ? 1 : 0)
        }
        .frame(height: 260)
        .onTapGesture {
            withAnimation(.spring(duration: 0.45)) { isFlipped.toggle() }
            HapticManager.shared.impact(.light)
        }
    }
}

private struct CardFace: View {
    let text:     String
    let label:    String
    let isAnswer: Bool

    var body: some View {
        VStack(spacing: 12) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
                .tracking(1.5)
            Spacer()
            Text(text)
                .font(.title3.weight(.semibold))
                .foregroundColor(isAnswer ? .studyAccent : .white)
                .multilineTextAlignment(.center)
                .lineLimit(8)
                .minimumScaleFactor(0.6)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color.cardBg)
        .cornerRadius(20)
        .shadow(color: isAnswer ? Color.studyAccent.opacity(0.2) : .black.opacity(0.3),
                radius: 12, x: 0, y: 6)
    }
}

// MARK: - Session Complete

struct SessionCompleteView: View {
    let known:    Int
    let unknown:  Int
    let onRepeat: () -> Void

    private var total: Int { known + unknown }
    private var percentage: Int { total > 0 ? Int(Double(known) / Double(total) * 100) : 0 }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            Image(systemName: percentage >= 80 ? "star.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 72))
                .foregroundColor(percentage >= 80 ? .yellow : .studyAccent)

            Text("Session Complete!")
                .font(.title.bold())
                .foregroundColor(.white)

            Text("\(percentage)% known")
                .font(.title2)
                .foregroundColor(.studyAccent)

            HStack(spacing: 32) {
                statBox(value: known,   label: "Known",   color: .green)
                statBox(value: unknown, label: "Unknown", color: .red)
            }

            Button("Study Again", action: onRepeat)
                .buttonStyle(AccentButtonStyle())
                .padding(.horizontal, 48)

            Spacer()
        }
    }

    private func statBox(value: Int, label: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Text("\(value)")
                .font(.system(size: 36, weight: .bold))
                .foregroundColor(color)
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(width: 90, height: 80)
        .background(Color.cardBg)
        .cornerRadius(14)
    }
}
