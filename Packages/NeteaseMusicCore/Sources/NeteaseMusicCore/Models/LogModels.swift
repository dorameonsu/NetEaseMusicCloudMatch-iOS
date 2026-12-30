import Foundation

public enum LogSeverity: String, Codable, Sendable {
    case information
    case warning
    case error
}

public struct LogEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let severity: LogSeverity
    public let title: String
    public let summary: String
    public let technicalDetails: String
    public let responseJSON: String?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        severity: LogSeverity,
        title: String,
        summary: String,
        technicalDetails: String,
        responseJSON: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.severity = severity
        self.title = title
        self.summary = summary
        self.technicalDetails = technicalDetails
        self.responseJSON = responseJSON
    }

    public var hasResponseJSON: Bool {
        guard let responseJSON else { return false }
        return !responseJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public protocol LogWriting: Sendable {
    func append(_ entry: LogEntry) async
}

public struct NoopLogWriter: LogWriting {
    public init() {}

    public func append(_ entry: LogEntry) async {}
}
