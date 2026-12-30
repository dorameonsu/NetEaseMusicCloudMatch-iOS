import SwiftUI

@MainActor
struct LoggedInRootView: View {
    @StateObject private var drive: CloudDriveViewModel
    @StateObject private var logs: LogsViewModel

    init(app: AppModel) {
        _drive = StateObject(
            wrappedValue: CloudDriveViewModel(cloudDriveService: app.cloudDriveService)
        )
        _logs = StateObject(wrappedValue: LogsViewModel(logStore: app.logStore))
    }

    var body: some View {
        TabView {
            CloudDriveView(drive: drive)
                .tabItem {
                    Label("云盘", systemImage: "cloud")
                }

            LogsView(model: logs)
                .tabItem {
                    Label("日志", systemImage: "list.bullet.rectangle")
                }

            SettingsView()
                .tabItem {
                    Label("设置", systemImage: "gearshape")
                }
        }
    }
}
