import Foundation

public actor AuthService {
    private let apiClient: any NeteaseAPIClientProtocol
    private let cookieStore: any CookieStoring
    private let logWriter: any LogWriting

    private var cookie: String?
    private var storedProfile: UserProfile?
    private var sessionGeneration: UInt64 = 0

    public init(
        apiClient: any NeteaseAPIClientProtocol,
        cookieStore: any CookieStoring,
        logWriter: any LogWriting = NoopLogWriter()
    ) {
        self.apiClient = apiClient
        self.cookieStore = cookieStore
        self.logWriter = logWriter
    }

    public var currentUser: UserProfile? {
        storedProfile
    }

    public var isLoggedIn: Bool {
        storedProfile != nil
    }

    public func login(cookie rawCookie: String, rememberLogin: Bool) async throws -> UserProfile {
        let parsedCookie = try CookieParser.parse(rawCookie)
        let response = try await apiClient.getAccount(cookie: parsedCookie.headerValue)
        guard let profile = response.value else {
            throw NeteaseAPIError(
                kind: .cookieExpired,
                userMessage: "Cookie 无效或已过期，请重新登录网易云网页版后复制新的 Cookie。",
                operation: "GetAccount",
                correlationID: response.correlationID,
                httpStatus: response.httpStatus,
                apiCode: response.apiCode,
                diagnosticMessage: "Account response did not contain a valid profile"
            )
        }

        // Start a new session generation before the next suspension point. Pending
        // failures from an older session can no longer mutate this new session.
        cookie = nil
        storedProfile = nil
        sessionGeneration &+= 1

        if rememberLogin {
            try await cookieStore.save(cookie: parsedCookie.headerValue)
            await logWriter.append(
                LogEntry(
                    severity: .information,
                    title: "登录状态已保存",
                    summary: "Cookie 已保存到 iOS Keychain",
                    technicalDetails: "仅保存在本机钥匙串；不会写入日志，也不会同步到 iCloud。"
                )
            )
        } else {
            try await cookieStore.delete()
        }

        cookie = parsedCookie.headerValue
        storedProfile = profile

        return profile
    }

    public func tryRestore() async throws -> UserProfile? {
        guard let storedCookie = try await cookieStore.load(),
              !storedCookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let restoreGeneration = sessionGeneration

        do {
            return try await login(cookie: storedCookie, rememberLogin: true)
        } catch is CookieParseError {
            await invalidate(ifGenerationMatches: restoreGeneration)
            return nil
        } catch let error as NeteaseAPIError where error.kind.isAuthenticationFailure {
            await invalidate(ifGenerationMatches: restoreGeneration)
            return nil
        }
    }

    public func logout() async throws {
        cookie = nil
        storedProfile = nil
        sessionGeneration &+= 1
        try await cookieStore.delete()
    }

    public func invalidate(ifGenerationMatches generation: UInt64? = nil) async {
        if let generation, generation != sessionGeneration {
            return
        }

        let hadSession = cookie != nil || storedProfile != nil
        cookie = nil
        storedProfile = nil
        sessionGeneration &+= 1

        do {
            try await cookieStore.delete()
        } catch {
            await logWriter.append(
                LogEntry(
                    severity: .warning,
                    title: "清除登录状态",
                    summary: "无法删除钥匙串中的旧登录凭证",
                    technicalDetails: "错误类型：\(String(describing: type(of: error)))"
                )
            )
        }

        if hadSession {
            await MainActor.run {
                NotificationCenter.default.post(name: .neteaseSessionExpired, object: nil)
            }
        }
    }

    public func requiredSession() throws -> (
        cookie: String,
        user: UserProfile,
        generation: UInt64
    ) {
        guard let cookie, let storedProfile else {
            throw NeteaseAPIError(
                kind: .unauthorized,
                userMessage: "请先使用 Cookie 登录。",
                operation: "Session",
                correlationID: UUID().uuidString
                    .replacingOccurrences(of: "-", with: "")
                    .lowercased()
            )
        }
        return (cookie, storedProfile, sessionGeneration)
    }
}
