import Foundation

// MARK: - Errors

struct PaywallError: Error, LocalizedError {
    var errorDescription: String? {
        "You've used your 10 free AI calls. Upgrade to StudyAI Pro for unlimited access."
    }
}

enum AIError: Error, LocalizedError {
    case invalidResponse(Int)
    case decodingError
    case networkError(Error)
    case noAPIKey
    case timeout

    var errorDescription: String? {
        switch self {
        case .invalidResponse(let code): return "Server error \(code). Please try again."
        case .decodingError:             return "Could not parse AI response. Please try again."
        case .networkError(let e):       return "Network error: \(e.localizedDescription)"
        case .noAPIKey:                  return "No Gemini API key configured. Add your key in Profile → Settings."
        case .timeout:                   return "Request timed out. Check your connection and try again."
        }
    }
}

// MARK: - Conversation history

struct ConversationTurn {
    enum Role: String { case user, model }
    let role: Role
    let text: String

    fileprivate func toDict() -> [String: Any] {
        ["role": role.rawValue, "parts": [["text": text]]]
    }
}

// MARK: - Service

final class AIService {
    static let shared = AIService()

    private let endpoint  = "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent"
    private let streamEP  = "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:streamGenerateContent"
    private let reqTimeout: TimeInterval = 30
    private let streamTimeout: TimeInterval = 60

    // Resolved API key: user-supplied (Keychain) → Config.plist
    var apiKey: String {
        if let key = KeychainService.load("studyai.geminiApiKey"), !key.isEmpty { return key }
        return Config.geminiAPIKey
    }

    private var aiCallsUsed: Int {
        get { UserDefaults.standard.integer(forKey: "aiCallsUsed") }
        set { UserDefaults.standard.set(newValue, forKey: "aiCallsUsed") }
    }
    private var isPro: Bool { UserDefaults.standard.bool(forKey: "isPro") }

    private init() {}

    // MARK: - Free-call gate

    private func checkCallLimit() throws {
        guard isPro || aiCallsUsed < 10 else { throw PaywallError() }
    }

    // MARK: - complete (single response, optional history)

    func complete(
        system:  String = "",
        prompt:  String,
        history: [ConversationTurn] = []
    ) async throws -> String {
        try checkCallLimit()
        guard !apiKey.isEmpty else { throw AIError.noAPIKey }

        let body = makeBody(system: system, prompt: prompt, history: history)
        let url  = makeURL(endpoint)

        var request = URLRequest(url: url, timeoutInterval: reqTimeout)
        request.httpMethod  = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody    = try JSONSerialization.data(withJSONObject: body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let urlError as URLError where urlError.code == .timedOut {
            throw AIError.timeout
        } catch {
            throw AIError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else { throw AIError.invalidResponse(0) }
        guard http.statusCode == 200 else { throw AIError.invalidResponse(http.statusCode) }

        let text = try extractText(from: data)
        aiCallsUsed += 1
        return text
    }

    // MARK: - stream (SSE, optional history)

    func stream(
        system:  String = "",
        prompt:  String,
        history: [ConversationTurn] = []
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    try checkCallLimit()
                    guard !apiKey.isEmpty else {
                        continuation.finish(throwing: AIError.noAPIKey)
                        return
                    }

                    let body = makeBody(system: system, prompt: prompt, history: history)
                    let url  = makeURL(streamEP, extra: [URLQueryItem(name: "alt", value: "sse")])

                    var request = URLRequest(url: url, timeoutInterval: streamTimeout)
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.httpBody   = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        continuation.finish(throwing: AIError.invalidResponse(0))
                        return
                    }
                    guard http.statusCode == 200 else {
                        continuation.finish(throwing: AIError.invalidResponse(http.statusCode))
                        return
                    }

                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let payload = String(line.dropFirst(6))
                        guard !payload.isEmpty, payload != "[DONE]" else { continue }
                        if let jsonData = payload.data(using: .utf8),
                           let text = extractText(fromJSON: jsonData),
                           !text.isEmpty {
                            continuation.yield(text)
                        }
                    }

                    aiCallsUsed += 1
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    // MARK: - Private helpers

    private func makeBody(system: String, prompt: String, history: [ConversationTurn]) -> [String: Any] {
        var contents: [[String: Any]] = history.map { $0.toDict() }
        let userText = system.isEmpty ? prompt : "\(system)\n\n\(prompt)"
        contents.append(["role": "user", "parts": [["text": userText]]])
        return [
            "contents":         contents,
            "generationConfig": ["temperature": 0.7, "maxOutputTokens": 1500]
        ]
    }

    private func makeURL(_ base: String, extra: [URLQueryItem] = []) -> URL {
        guard var components = URLComponents(string: base) else {
            preconditionFailure("AIService: invalid base URL '\(base)'")
        }
        components.queryItems = [URLQueryItem(name: "key", value: apiKey)] + extra
        guard let url = components.url else {
            preconditionFailure("AIService: could not build URL from components")
        }
        return url
    }

    private func extractText(from data: Data) throws -> String {
        guard let text = extractText(fromJSON: data), !text.isEmpty else {
            throw AIError.decodingError
        }
        return text
    }

    private func extractText(fromJSON data: Data) -> String? {
        guard
            let json       = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let candidates = json["candidates"] as? [[String: Any]],
            let first      = candidates.first,
            let content    = first["content"] as? [String: Any],
            let parts      = content["parts"] as? [[String: Any]],
            let text       = parts.first?["text"] as? String
        else { return nil }
        return text
    }
}
