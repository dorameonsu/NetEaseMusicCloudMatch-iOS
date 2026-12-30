import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var currentUser: UserProfile?
    @Published private(set) var isLoggedIn = false
    @Published private(set) var isRestoring = true
    @Published var loginNotice: String?

    let logStore: FileLogStore
    let apiClient: NeteaseAPIClient
    let authService: AuthService
    let cloudDriveService: CloudDriveService
    let songService: SongService
    let cloudMatchService: CloudMatchService

    private var didStart = false

    init() {
        let logStore = FileLogStore()
        let options = NeteaseAPIOptions()
        let apiClient: NeteaseAPIClient
        do {
            apiClient = try NeteaseAPIClient(options: options, logWriter: logStore)
        } catch {
            fatalError("内置网易云 API 配置无效：\(error)")
        }

        let authService = AuthService(
            apiClient: apiClient,
            cookieStore: KeychainCookieStore(),
            logWriter: logStore
        )

        self.logStore = logStore
        self.apiClient = apiClient
        self.authService = authService
        self.cloudDriveService = CloudDriveService(apiClient: apiClient, authService: authService)
        self.songService = SongService(apiClient: apiClient, authService: authService)
        self.cloudMatchService = CloudMatchService(apiClient: apiClient, authService: authService)
    }

    func startIfNeeded() async {
        guard !didStart else { return }
        didStart = true

        await logStore.append(
            LogEntry(
                severity: .information,
                title: "应用已启动",
                summary: "云盘匹配已准备就绪",
                technicalDetails: "开始恢复登录状态"
            )
        )

        do {
            if let restored = try await authService.tryRestore() {
                applyLoggedIn(restored)
            }
        } catch is CancellationError {
            // A cancelled restoration is not an application error.
        } catch {
            loginNotice = "无法恢复上次登录，请重新输入 Cookie。"
            await logStore.append(
                LogEntry(
                    severity: .warning,
                    title: "恢复登录",
                    summary: "无法恢复上次登录",
                    technicalDetails: "错误类型：\(String(describing: type(of: error)))"
                )
            )
        }

        isRestoring = false
    }

    func login(rawCookie: String, rememberLogin: Bool) async throws -> UserProfile {
        do {
            let profile = try await authService.login(
                cookie: rawCookie,
                rememberLogin: rememberLogin
            )
            applyLoggedIn(profile)
            return profile
        } catch let error as CookieParseError {
            await logStore.append(
                LogEntry(
                    severity: .warning,
                    title: "Cookie 登录",
                    summary: "粘贴的 Cookie 格式不正确",
                    technicalDetails: "错误类型：CookieParseError"
                )
            )
            throw error
        }
    }

    func logout() async {
        do {
            try await authService.logout()
        } catch {
            await logStore.append(
                LogEntry(
                    severity: .warning,
                    title: "退出登录",
                    summary: "未能删除钥匙串中的登录凭证",
                    technicalDetails: "错误类型：\(String(describing: type(of: error)))"
                )
            )
        }

        currentUser = nil
        isLoggedIn = false
        loginNotice = nil
    }

    func handleSessionExpired() {
        currentUser = nil
        isLoggedIn = false
        loginNotice = "Cookie 无效或已过期，请重新登录网易云网页版后复制新的 Cookie。"
    }

    func processSessionExpiredNotification() async {
        guard isLoggedIn else { return }
        let sessionStillActive = await authService.isLoggedIn
        guard !sessionStillActive else { return }
        handleSessionExpired()
    }

    private func applyLoggedIn(_ profile: UserProfile) {
        currentUser = profile
        isLoggedIn = true
        loginNotice = nil
    }
}
