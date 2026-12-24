import Foundation

struct FastingRecord: Codable, Identifiable {
    var id = UUID()
    var start = Date()
    var end: Date?
    var notes = ""
    func elapsed(at now: Date = Date()) -> TimeInterval {
        max(0, (end ?? now).timeIntervalSince(start))
    }
}

enum FastingFoodBehavior: String, Codable, CaseIterable, Identifiable {
    case ask = "Ask after logging food"
    case end = "Close record at food log time"
    case independent = "Keep logs independent"
    var id: String { rawValue }
}

enum FastingHistory {
    static func validation(_ candidate: FastingRecord, in records: [FastingRecord], now: Date = Date()) -> String? {
        guard candidate.start <= now else { return "The start must not be in the future." }
        if let end = candidate.end, end < candidate.start || end > now {
            return "The end must be between the start and now."
        }
        for other in records where other.id != candidate.id {
            if candidate.end == nil && other.end == nil { return "There is already an open record." }
            let aEnd = candidate.end ?? Date.distantFuture
            let bEnd = other.end ?? Date.distantFuture
            if candidate.start < bEnd && other.start < aEnd { return "These records overlap." }
        }
        return nil
    }
    static func onDay(_ record: FastingRecord, day: Date, calendar: Calendar = .current, now: Date = Date()) -> Bool {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return false }
        return record.start < end && (record.end ?? now) >= start
    }
    static func duration(_ seconds: TimeInterval) -> String {
        let value = max(0, Int(seconds))
        return String(format: "%d:%02d:%02d", value / 3600, (value % 3600) / 60, value % 60)
    }
    static func csv(_ records: [FastingRecord]) -> String {
        let iso = ISO8601DateFormatter()
        func quote(_ text: String) -> String {
            // Prevent spreadsheet formulas in user-authored notes.
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let safe = ["=", "+", "-", "@"].contains(String(trimmed.prefix(1))) ? "'" + text : text
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return "id,start,end,notes\n" + records.map {
            [quote($0.id.uuidString), quote(iso.string(from: $0.start)), quote($0.end.map { iso.string(from: $0) } ?? ""), quote($0.notes)].joined(separator: ",")
        }.joined(separator: "\n")
    }
}
