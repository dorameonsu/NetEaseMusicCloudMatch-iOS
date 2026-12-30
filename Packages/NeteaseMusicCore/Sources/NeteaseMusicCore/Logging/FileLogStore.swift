import Foundation

public actor FileLogStore: LogWriting {
    public nonisolated let directoryURL: URL

    private let fileManager = FileManager.default
    private let maximumFileSize: UInt64 = 5 * 1024 * 1024
    private let retainedFileCount = 14

    public init(directoryURL: URL = FileLogStore.defaultDirectory) {
        self.directoryURL = directoryURL
    }

    public nonisolated static var defaultDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return documents.appendingPathComponent("Logs", isDirectory: true)
    }

    public func append(_ entry: LogEntry) async {
        do {
            try ensureDirectory()
            let url = try currentLogFile()
            let safeEntry = LogEntry(
                id: entry.id,
                timestamp: entry.timestamp,
                severity: entry.severity,
                title: entry.title,
                summary: DiagnosticSanitizer.redact(entry.summary),
                technicalDetails: DiagnosticSanitizer.redact(entry.technicalDetails),
                responseJSON: entry.responseJSON.map { DiagnosticSanitizer.redact($0) }
            )

            var line = try JSONEncoder().encode(safeEntry)
            line.append(0x0A)

            if !fileManager.fileExists(atPath: url.path) {
                fileManager.createFile(atPath: url.path, contents: nil)
            }

            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            _ = try handle.seekToEnd()
            try handle.write(contentsOf: line)
            pruneOldLogs()
        } catch {
            // Diagnostic logging must never interrupt a network request or UI action.
        }
    }

    public func recentEntries(limit: Int = 160) async -> [LogEntry] {
        guard limit > 0 else { return [] }

        let decoder = JSONDecoder()
        var entries: [LogEntry] = []

        for url in logFiles() {
            guard let data = try? Data(contentsOf: url) else {
                continue
            }

            for line in data.split(separator: 0x0A, omittingEmptySubsequences: true).reversed() {
                guard let entry = try? decoder.decode(LogEntry.self, from: Data(line)) else {
                    continue
                }
                entries.append(entry)
                if entries.count >= limit {
                    return entries
                }
            }
        }
        return entries
    }

    public func clear() async {
        for url in logFiles() {
            try? fileManager.removeItem(at: url)
        }
    }

    private func ensureDirectory() throws {
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try fileManager.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true
            )
        }

        var directory = directoryURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
    }

    private func currentLogFile() throws -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        let dateText = formatter.string(from: Date())

        let baseURL = directoryURL.appendingPathComponent("app-\(dateText).log")
        if !fileManager.fileExists(atPath: baseURL.path) || fileSize(at: baseURL) < maximumFileSize {
            return baseURL
        }

        for suffix in 1..<1000 {
            let url = directoryURL.appendingPathComponent("app-\(dateText)-\(suffix).log")
            if !fileManager.fileExists(atPath: url.path) || fileSize(at: url) < maximumFileSize {
                return url
            }
        }

        return directoryURL.appendingPathComponent("app-\(dateText)-overflow.log")
    }

    private func fileSize(at url: URL) -> UInt64 {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else {
            return 0
        }
        return size.uint64Value
    }

    private func logFiles() -> [URL] {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls
            .filter { $0.pathExtension == "log" }
            .sorted { lhs, rhs in
                let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey])
                    .contentModificationDate) ?? .distantPast
                let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey])
                    .contentModificationDate) ?? .distantPast
                if lhsDate == rhsDate {
                    return lhs.lastPathComponent > rhs.lastPathComponent
                }
                return lhsDate > rhsDate
            }
    }

    private func pruneOldLogs() {
        let files = logFiles()
        guard files.count > retainedFileCount else { return }
        for url in files.dropFirst(retainedFileCount) {
            try? fileManager.removeItem(at: url)
        }
    }
}
