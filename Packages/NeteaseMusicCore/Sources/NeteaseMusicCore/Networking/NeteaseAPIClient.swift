import Foundation

public actor NeteaseAPIClient: NeteaseAPIClientProtocol {
    private let options: NeteaseAPIOptions
    private let session: URLSession
    private let logWriter: any LogWriting
    private let redirectBlocker = RedirectBlocker()

    public init(
        options: NeteaseAPIOptions = NeteaseAPIOptions(),
        session: URLSession? = nil,
        logWriter: any LogWriting = NoopLogWriter()
    ) throws {
        try Self.validate(options)
        self.options = options
        self.logWriter = logWriter

        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = options.timeout
            configuration.timeoutIntervalForResource = options.timeout
            configuration.httpShouldSetCookies = false
            configuration.httpCookieStorage = nil
            configuration.httpCookieAcceptPolicy = .never
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.urlCache = nil
            self.session = URLSession(configuration: configuration)
        }
    }

    public func getAccount(cookie: String) async throws -> APICallResult<UserProfile?> {
        try await send(
            endpoint: NeteaseEndpoints.account,
            cookie: cookie,
            logTitle: "验证登录"
        ) { root in
            NeteaseResponseParser.parseAccount(root)
        }
    }

    public func getCloudSongs(
        cookie: String,
        limit: Int,
        offset: Int
    ) async throws -> APICallResult<CloudPage> {
        precondition(limit >= 1, "limit must be positive")
        precondition(offset >= 0, "offset must not be negative")

        return try await send(
            endpoint: NeteaseEndpoints.cloud,
            cookie: cookie,
            form: [
                ("limit", String(limit)),
                ("offset", String(offset))
            ],
            logTitle: "加载云盘"
        ) { root in
            NeteaseResponseParser.parseCloudPage(root, limit: limit, offset: offset)
        }
    }

    public func getCloudSongByID(
        cookie: String,
        cloudSongID: Int64
    ) async throws -> APICallResult<CloudSong?> {
        precondition(cloudSongID > 0, "cloudSongID must be positive")

        return try await send(
            endpoint: NeteaseEndpoints.cloudByIDs,
            cookie: cookie,
            query: [("songIds", "[\(cloudSongID)]")],
            logTitle: "校验云盘歌曲"
        ) { root in
            NeteaseResponseParser.parseCloudSongs(root).first
        }
    }

    public func getSongDetail(
        cookie: String,
        targetSongID: Int64
    ) async throws -> APICallResult<SongDetails?> {
        precondition(targetSongID > 0, "targetSongID must be positive")

        return try await send(
            endpoint: NeteaseEndpoints.songDetail,
            cookie: cookie,
            query: [("ids", "[\(targetSongID)]")],
            logTitle: "查询目标歌曲"
        ) { root in
            NeteaseResponseParser.parseSongDetails(root, requestedID: targetSongID)
        }
    }

    public func matchCloudSong(
        cookie: String,
        userID: Int64,
        cloudSongID: Int64,
        targetSongID: Int64
    ) async throws -> APICallResult<MatchResult> {
        precondition(userID > 0, "userID must be positive")
        precondition(cloudSongID > 0, "cloudSongID must be positive")
        precondition(targetSongID >= 0, "targetSongID must not be negative")

        return try await send(
            endpoint: NeteaseEndpoints.cloudMatch,
            cookie: cookie,
            query: [
                ("userId", String(userID)),
                ("songId", String(cloudSongID)),
                ("adjustSongId", String(targetSongID))
            ],
            logTitle: targetSongID == 0 ? "取消匹配" : "匹配歌曲"
        ) { root in
            MatchResult(
                succeeded: true,
                updatedSong: NeteaseResponseParser.parseMatchData(root)
            )
        }
    }

    private func send<Value: Sendable>(
        endpoint: NeteaseEndpoint,
        cookie: String,
        query: [(String, String)] = [],
        form: [(String, String)]? = nil,
        logTitle: String,
        parse: @escaping ([String: Any]) -> Value
    ) async throws -> APICallResult<Value> {
        let correlationID = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
        let startedAt = Date()
        let attempts = endpoint.isWriteOperation
            ? 1
            : min(3, max(1, options.maximumReadAttempts))
        var responseSanitized: String?

        let request: URLRequest
        do {
            request = try makeRequest(
                endpoint: endpoint,
                cookie: cookie,
                query: query,
                form: form,
                correlationID: correlationID
            )
        } catch let error as NeteaseAPIError {
            await logFailure(
                endpoint: endpoint,
                title: logTitle,
                error: error,
                startedAt: startedAt,
                responseJSON: nil
            )
            throw error
        }

        for attempt in 1...attempts {
            responseSanitized = nil
            do {
                let (data, response) = try await session.data(for: request, delegate: redirectBlocker)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw Self.makeError(
                        kind: .networkError,
                        userMessage: Self.networkFailureMessage(isWriteOperation: endpoint.isWriteOperation),
                        endpoint: endpoint,
                        correlationID: correlationID,
                        diagnosticMessage: "Response was not HTTP"
                    )
                }

                if shouldRetry(
                    statusCode: httpResponse.statusCode,
                    endpoint: endpoint,
                    attempt: attempt,
                    attempts: attempts
                ) {
                    try await sleep(retryDelay(from: httpResponse, attempt: attempt))
                    continue
                }

                let rawBody = String(decoding: data, as: UTF8.self)
                responseSanitized = DiagnosticSanitizer.sanitizeJSON(rawBody)

                let json: Any
                do {
                    json = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
                } catch {
                    throw Self.makeError(
                        kind: .unknownAPIError,
                        userMessage: "服务器返回了无法识别的数据。",
                        endpoint: endpoint,
                        correlationID: correlationID,
                        httpStatus: httpResponse.statusCode,
                        diagnosticMessage: "Invalid JSON response"
                    )
                }

                let root = json as? [String: Any]
                let apiCode = root?.flexibleInt32("code")
                try Self.ensureSuccess(
                    httpStatus: httpResponse.statusCode,
                    apiCode: apiCode,
                    root: root,
                    endpoint: endpoint,
                    correlationID: correlationID
                )

                guard let root else {
                    throw Self.makeError(
                        kind: .unknownAPIError,
                        userMessage: Self.userMessage(
                            for: .unknownAPIError,
                            isWriteOperation: endpoint.isWriteOperation
                        ),
                        endpoint: endpoint,
                        correlationID: correlationID,
                        httpStatus: httpResponse.statusCode,
                        diagnosticMessage: "Root JSON value is not an object"
                    )
                }

                let value = parse(root)
                let elapsed = Self.elapsedMilliseconds(since: startedAt)
                await logWriter.append(
                    LogEntry(
                        severity: .information,
                        title: logTitle,
                        summary: "请求成功 · \(elapsed) ms",
                        technicalDetails: Self.technicalDetails(
                            endpoint: endpoint,
                            httpStatus: httpResponse.statusCode,
                            apiCode: apiCode,
                            correlationID: correlationID
                        ),
                        responseJSON: responseSanitized
                    )
                )

                return APICallResult(
                    value: value,
                    httpStatus: httpResponse.statusCode,
                    apiCode: apiCode,
                    elapsedMilliseconds: elapsed,
                    correlationID: correlationID
                )
            } catch let error as NeteaseAPIError {
                await logFailure(
                    endpoint: endpoint,
                    title: logTitle,
                    error: error,
                    startedAt: startedAt,
                    responseJSON: responseSanitized
                )
                throw error
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError {
                if error.code == .cancelled {
                    if Task.isCancelled {
                        throw CancellationError()
                    }
                    let wrapped = Self.makeError(
                        kind: .timeout,
                        userMessage: Self.timeoutMessage(isWriteOperation: endpoint.isWriteOperation),
                        endpoint: endpoint,
                        correlationID: correlationID,
                        diagnosticMessage: "HTTP request cancelled"
                    )
                    await logFailure(
                        endpoint: endpoint,
                        title: logTitle,
                        error: wrapped,
                        startedAt: startedAt,
                        responseJSON: nil
                    )
                    throw wrapped
                }

                if error.code == .timedOut {
                    let wrapped = Self.makeError(
                        kind: .timeout,
                        userMessage: Self.timeoutMessage(isWriteOperation: endpoint.isWriteOperation),
                        endpoint: endpoint,
                        correlationID: correlationID,
                        diagnosticMessage: "HTTP request timed out"
                    )
                    await logFailure(
                        endpoint: endpoint,
                        title: logTitle,
                        error: wrapped,
                        startedAt: startedAt,
                        responseJSON: nil
                    )
                    throw wrapped
                }

                if !endpoint.isWriteOperation && attempt < attempts {
                    try await sleep(retryDelay(attempt: attempt))
                    continue
                }

                let wrapped = Self.makeError(
                    kind: .networkError,
                    userMessage: Self.networkFailureMessage(isWriteOperation: endpoint.isWriteOperation),
                    endpoint: endpoint,
                    correlationID: correlationID,
                    diagnosticMessage: "URLError \(error.code.rawValue)"
                )
                await logFailure(
                    endpoint: endpoint,
                    title: logTitle,
                    error: wrapped,
                    startedAt: startedAt,
                    responseJSON: nil
                )
                throw wrapped
            } catch {
                let wrapped = Self.makeError(
                    kind: .unknownAPIError,
                    userMessage: "服务器返回了无法识别的数据。",
                    endpoint: endpoint,
                    correlationID: correlationID,
                    diagnosticMessage: "Response parsing failed"
                )
                await logFailure(
                    endpoint: endpoint,
                    title: logTitle,
                    error: wrapped,
                    startedAt: startedAt,
                    responseJSON: responseSanitized
                )
                throw wrapped
            }
        }

        let exhausted = Self.makeError(
            kind: .networkError,
            userMessage: Self.networkFailureMessage(isWriteOperation: endpoint.isWriteOperation),
            endpoint: endpoint,
            correlationID: correlationID,
            diagnosticMessage: "Read retry attempts exhausted"
        )
        await logFailure(
            endpoint: endpoint,
            title: logTitle,
            error: exhausted,
            startedAt: startedAt,
            responseJSON: nil
        )
        throw exhausted
    }

    private func makeRequest(
        endpoint: NeteaseEndpoint,
        cookie: String,
        query: [(String, String)],
        form: [(String, String)]?,
        correlationID: String
    ) throws -> URLRequest {
        guard !cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Self.makeError(
                kind: .unauthorized,
                userMessage: "请先使用 Cookie 登录。",
                endpoint: endpoint,
                correlationID: correlationID,
                diagnosticMessage: "Empty cookie"
            )
        }

        let baseURL = endpoint.host == .interface ? options.interfaceBaseURL : options.baseURL
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw Self.makeError(
                kind: .networkError,
                userMessage: Self.networkFailureMessage(isWriteOperation: endpoint.isWriteOperation),
                endpoint: endpoint,
                correlationID: correlationID,
                diagnosticMessage: "Invalid base URL"
            )
        }

        components.path = endpoint.path
        components.queryItems = query.isEmpty
            ? nil
            : query.map { URLQueryItem(name: $0.0, value: $0.1) }

        guard let url = components.url else {
            throw Self.makeError(
                kind: .networkError,
                userMessage: Self.networkFailureMessage(isWriteOperation: endpoint.isWriteOperation),
                endpoint: endpoint,
                correlationID: correlationID,
                diagnosticMessage: "Unable to build request URL"
            )
        }

        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: options.timeout
        )
        request.httpMethod = endpoint.method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("NeteaseMusicCloudMatch-iOS/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue(cookie, forHTTPHeaderField: "Cookie")

        if endpoint.method == "POST" {
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Self.formEncodedData(form ?? [])
        }

        return request
    }

    private func shouldRetry(
        statusCode: Int,
        endpoint: NeteaseEndpoint,
        attempt: Int,
        attempts: Int
    ) -> Bool {
        guard !endpoint.isWriteOperation, attempt < attempts else {
            return false
        }
        return statusCode == 429 || statusCode == 502 || statusCode == 503 || statusCode == 504
    }

    private func retryDelay(from response: HTTPURLResponse, attempt: Int) -> TimeInterval {
        if let rawValue = response.value(forHTTPHeaderField: "Retry-After"),
           let seconds = TimeInterval(rawValue),
           seconds > 0,
           seconds <= 10 {
            return seconds
        }
        return retryDelay(attempt: attempt)
    }

    private func retryDelay(attempt: Int) -> TimeInterval {
        guard !options.retryDelays.isEmpty else {
            return 0
        }
        let index = min(max(attempt - 1, 0), options.retryDelays.count - 1)
        return max(0, options.retryDelays[index])
    }

    private func sleep(_ seconds: TimeInterval) async throws {
        guard seconds > 0 else { return }
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func logFailure(
        endpoint: NeteaseEndpoint,
        title: String,
        error: NeteaseAPIError,
        startedAt: Date,
        responseJSON: String?
    ) async {
        let summary = error.diagnosticMessage
            .flatMap { $0.isEmpty ? nil : $0 }
            ?? error.userMessage

        await logWriter.append(
            LogEntry(
                severity: .error,
                title: title,
                summary: summary,
                technicalDetails: Self.technicalDetails(
                    endpoint: endpoint,
                    httpStatus: error.httpStatus,
                    apiCode: error.apiCode,
                    correlationID: error.correlationID
                ),
                responseJSON: responseJSON
            )
        )
    }

    private static func ensureSuccess(
        httpStatus: Int,
        apiCode: Int?,
        root: [String: Any]?,
        endpoint: NeteaseEndpoint,
        correlationID: String
    ) throws {
        let rawMessage = root?.flexibleString("message") ?? root?.flexibleString("msg")
        let diagnosticMessage = truncate(DiagnosticSanitizer.redact(rawMessage), to: 512)

        guard (200...299).contains(httpStatus) else {
            let kind: NeteaseErrorKind
            switch httpStatus {
            case 401, 403:
                kind = .unauthorized
            case 429:
                kind = .rateLimited
            case 500...:
                kind = .serverError
            default:
                kind = .unknownAPIError
            }
            throw makeError(
                kind: kind,
                userMessage: userMessage(for: kind, isWriteOperation: endpoint.isWriteOperation),
                endpoint: endpoint,
                correlationID: correlationID,
                httpStatus: httpStatus,
                apiCode: apiCode,
                diagnosticMessage: diagnosticMessage
            )
        }

        if apiCode == 200 {
            return
        }

        let kind: NeteaseErrorKind
        if apiCode == 400,
           endpoint == NeteaseEndpoints.cloudMatch,
           rawMessage?.contains("当前歌曲不支持匹配") == true {
            kind = .cloudSongNotMatchable
        } else if apiCode == 301 {
            kind = .cookieExpired
        } else if apiCode == 401 || apiCode == 403 {
            kind = .unauthorized
        } else if apiCode == 429 {
            kind = .rateLimited
        } else if let apiCode, apiCode >= 500 {
            kind = .serverError
        } else {
            kind = .unknownAPIError
        }

        throw makeError(
            kind: kind,
            userMessage: userMessage(for: kind, isWriteOperation: endpoint.isWriteOperation),
            endpoint: endpoint,
            correlationID: correlationID,
            httpStatus: httpStatus,
            apiCode: apiCode,
            diagnosticMessage: diagnosticMessage
        )
    }

    private static func makeError(
        kind: NeteaseErrorKind,
        userMessage: String,
        endpoint: NeteaseEndpoint,
        correlationID: String,
        httpStatus: Int? = nil,
        apiCode: Int? = nil,
        diagnosticMessage: String? = nil
    ) -> NeteaseAPIError {
        let diagnostic: String?
        if let diagnosticMessage {
            let redacted = DiagnosticSanitizer.redact(diagnosticMessage)
            diagnostic = redacted.count <= 512 ? redacted : String(redacted.prefix(512))
        } else {
            diagnostic = nil
        }
        return NeteaseAPIError(
            kind: kind,
            userMessage: userMessage,
            operation: endpoint.name,
            correlationID: correlationID,
            httpStatus: httpStatus,
            apiCode: apiCode,
            diagnosticMessage: diagnostic
        )
    }

    private static func userMessage(for kind: NeteaseErrorKind, isWriteOperation: Bool) -> String {
        switch kind {
        case .unauthorized, .cookieExpired:
            return "Cookie 无效或已过期，请重新登录网易云网页版后复制新的 Cookie。"
        case .rateLimited:
            return "请求过于频繁，请稍后再试。"
        case .cloudSongNotMatchable:
            return "网易云不允许纠正这首云盘歌曲。它可能不是可手动纠正的上传条目，或受到当前关联状态、曲库可用性等服务端限制。请换一首云盘歌曲验证。"
        case .serverError where isWriteOperation:
            return "服务器响应异常，匹配结果可能不确定。请先刷新云盘确认当前状态。"
        case .serverError:
            return "网易云服务暂时异常，请稍后重试。"
        default:
            return "网易云接口返回了未识别的错误。"
        }
    }

    private static func networkFailureMessage(isWriteOperation: Bool) -> String {
        isWriteOperation
            ? "网络连接中断，结果可能不确定。请先刷新云盘确认当前状态。"
            : "网络连接失败，请检查网络后重试。"
    }

    private static func timeoutMessage(isWriteOperation: Bool) -> String {
        isWriteOperation
            ? "请求超时，匹配结果可能不确定。请先刷新云盘确认当前状态。"
            : "请求超时，请稍后重试。"
    }

    private static func technicalDetails(
        endpoint: NeteaseEndpoint,
        httpStatus: Int?,
        apiCode: Int?,
        correlationID: String
    ) -> String {
        var parts = ["\(endpoint.method) \(endpoint.path)"]
        if let httpStatus {
            parts.append("HTTP \(httpStatus)")
        }
        if let apiCode {
            parts.append("API \(apiCode)")
        }
        parts.append("追踪号 \(correlationID)")
        return parts.joined(separator: "  ·  ")
    }

    private static func formEncodedData(_ pairs: [(String, String)]) -> Data {
        guard !pairs.isEmpty else { return Data() }
        var components = URLComponents()
        components.queryItems = pairs.map { URLQueryItem(name: $0.0, value: $0.1) }
        return Data((components.percentEncodedQuery ?? "").utf8)
    }

    private static func elapsedMilliseconds(since startedAt: Date) -> Int64 {
        Int64(Date().timeIntervalSince(startedAt) * 1000)
    }

    private static func truncate(_ value: String?, to maximumLength: Int) -> String? {
        guard let value else { return nil }
        return value.count <= maximumLength
            ? value
            : String(value.prefix(maximumLength))
    }

    private static func validate(_ options: NeteaseAPIOptions) throws {
        guard isAllowedOfficialURL(options.baseURL, options: options),
              isAllowedOfficialURL(options.interfaceBaseURL, options: options) else {
            throw NeteaseAPIConfigurationError.disallowedHost
        }
    }

    private static func isAllowedOfficialURL(_ url: URL, options: NeteaseAPIOptions) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else {
            return false
        }
        return options.allowedCookieHosts.contains { allowedHost in
            allowedHost.caseInsensitiveCompare(host) == .orderedSame
        }
    }
}

private final class RedirectBlocker: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
