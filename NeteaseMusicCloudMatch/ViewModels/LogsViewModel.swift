import Combine
import Foundation

@MainActor
final class LogsViewModel: ObservableObject {
    @Published private(set) var entries: [LogEntry] = []
    @Published private(set) var isBusy = false
    @Published private(set) var statusMessage = "显示本次运行的最近操作。"

    private let logStore: FileLogStore

    init(logStore: FileLogStore) {
        self.logStore = logStore
    }

    func refresh() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        let recent = await logStore.recentEntries(limit: 160)
        guard !Task.isCancelled else { return }
        entries = recent
        statusMessage = entries.isEmpty
            ? "还没有可显示的操作记录。"
            : "共 \(entries.count) 条，最新操作显示在最前。"
    }

    func clear() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        await logStore.clear()
        entries = []
        statusMessage = "日志已清除。后续操作会继续产生新的脱敏日志。"
    }
}
