import Combine
import SwiftUI

@MainActor
struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @AppStorage(ThemeMode.storageKey) private var themeRaw = ThemeMode.system.rawValue
    @Environment(\.colorScheme) private var colorScheme

    private var palette: AppPalette {
        AppPalette(scheme: colorScheme)
    }

    var body: some View {
        ZStack {
            if app.isRestoring {
                loadingView
            } else if app.isLoggedIn {
                LoggedInRootView(app: app)
            } else {
                LoginView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.background.ignoresSafeArea())
        .preferredColorScheme(ThemeMode(rawValue: themeRaw)?.colorScheme)
        .task {
            await app.startIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .neteaseSessionExpired)) { _ in
            Task {
                await app.processSessionExpiredNotification()
            }
        }
    }

    private var loadingView: some View {
        VStack(spacing: 18) {
            BrandIconView(size: 86)
            ProgressView()
            Text("正在恢复登录状态…")
                .font(.callout)
                .foregroundStyle(palette.secondaryText)
        }
        .padding(32)
    }
}
