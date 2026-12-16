import Foundation
import SwiftData

// MARK: - Scan / Flashcards

@Model
final class Deck {
    var title:     String
    var createdAt: Date
    // SwiftData infers the inverse from Flashcard.deck — no inverse: param needed.
    @Relationship(deleteRule: .cascade)
    var cards: [Flashcard] = []

    init(title: String, createdAt: Date = .now) {
        self.title     = title
        self.createdAt = createdAt
    }
}

@Model
final class Flashcard {
    var front:          String
    var back:           String
    var nextReviewDate: Date
    var interval:       Int       // days until next review
    var deck:           Deck?

    init(front: String, back: String, nextReviewDate: Date = .now, interval: Int = 1) {
        self.front          = front
        self.back           = back
        self.nextReviewDate = nextReviewDate
        self.interval       = interval
    }
}

// MARK: - Explain

@Model
final class Explanation {
    var title:     String
    var content:   String
    var level:     String
    var createdAt: Date

    init(title: String, content: String, level: String, createdAt: Date = .now) {
        self.title     = title
        self.content   = content
        self.level     = level
        self.createdAt = createdAt
    }
}

// MARK: - Exam

@Model
final class ExamResult {
    var topic:          String
    var score:          Int
    var totalQuestions: Int
    var date:           Date

    init(topic: String, score: Int, totalQuestions: Int, date: Date = .now) {
        self.topic          = topic
        self.score          = score
        self.totalQuestions = totalQuestions
        self.date           = date
    }
}

// MARK: - Study Plan

@Model
final class StudyPlan {
    var subject:   String
    var examDate:  Date
    var topics:    [String]
    var createdAt: Date
    // SwiftData infers the inverse from StudyDay.plan.
    @Relationship(deleteRule: .cascade)
    var days: [StudyDay] = []

    init(subject: String, examDate: Date, topics: [String], createdAt: Date = .now) {
        self.subject   = subject
        self.examDate  = examDate
        self.topics    = topics
        self.createdAt = createdAt
    }
}

@Model
final class StudyDay {
    var date:           String      // "YYYY-MM-DD"
    var tasks:          [String]
    var completedTasks: [Bool]
    var plan:           StudyPlan?

    init(date: String, tasks: [String]) {
        self.date           = date
        self.tasks          = tasks
        self.completedTasks = Array(repeating: false, count: tasks.count)
    }

    var completedCount: Int { completedTasks.filter { $0 }.count }
    var totalCount:     Int { tasks.count }

    func toggle(index: Int) {
        guard index < completedTasks.count else { return }
        // Reassign the whole array so SwiftData detects the mutation.
        var arr = completedTasks
        arr[index].toggle()
        completedTasks = arr
    }
}

// MARK: - Transient Exam Question (not persisted)

struct ExamQuestion: Identifiable {
    var id          = UUID()
    let type:         String      // "mc" | "short" | "essay"
    let question:     String
    let options:      [String]?
    let correct:      String
    var userAnswer:   String?
    var isAnswered:   Bool = false
    var isCorrect:    Bool = false
}

// MARK: - JSON parsing helpers

// These use try? so a bad AI response degrades gracefully.

private struct _DecodedQ: Codable {
    let type:     String
    let question: String
    let options:  [String]?
    let correct:  String
}

func parseExamQuestions(from json: String) throws -> [ExamQuestion] {
    let cleaned = json.cleanedJSON()
    guard
        let data    = cleaned.data(using: .utf8),
        let decoded = try? JSONDecoder().decode([_DecodedQ].self, from: data)
    else {
        throw AIError.decodingError
    }
    return decoded.map {
        ExamQuestion(type: $0.type, question: $0.question, options: $0.options, correct: $0.correct)
    }
}

private struct _DecodedCard: Codable {
    let front: String
    let back:  String
}

func parseFlashcards(from json: String) throws -> [Flashcard] {
    let cleaned = json.cleanedJSON()
    guard
        let data    = cleaned.data(using: .utf8),
        let decoded = try? JSONDecoder().decode([_DecodedCard].self, from: data)
    else {
        throw AIError.decodingError
    }
    return decoded.map { Flashcard(front: $0.front, back: $0.back) }
}

private struct _DecodedDay: Codable {
    let date:  String
    let tasks: [String]
}

func parsePlanDays(from json: String) throws -> [StudyDay] {
    let cleaned = json.cleanedJSON()
    guard
        let data    = cleaned.data(using: .utf8),
        let decoded = try? JSONDecoder().decode([_DecodedDay].self, from: data)
    else {
        throw AIError.decodingError
    }
    return decoded.map { StudyDay(date: $0.date, tasks: $0.tasks) }
}
