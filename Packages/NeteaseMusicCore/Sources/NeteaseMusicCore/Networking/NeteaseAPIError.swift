import Foundation

public enum NeteaseErrorKind: String, Sendable, Equatable {
    case unauthorized
    case cookieExpired
    case songNotFound
    case cloudSongNotFound
    case cloudSongNotMatchable
    case rateLimited
    case networkError
    case timeout
    case serverError
    case unknownAPIError

    public var isAuthenticationFailure: Bool {
        self == .cookieExpired || self == .unauthorized
    }
}

public struct NeteaseAPIError: Error, LocalizedError, Equatable, Sendable {
    public let kind: NeteaseErrorKind
    public let userMessage: String
    public let operation: String
    public let correlationID: String
    public let httpStatus: Int?
    public let apiCode: Int?
    public let diagnosticMessage: String?

    public init(
        kind: NeteaseErrorKind,
        userMessage: String,
        operation: String,
        correlationID: String,
        httpStatus: Int? = nil,
        apiCode: Int? = nil,
        diagnosticMessage: String? = nil
    ) {
        self.kind = kind
        self.userMessage = userMessage
        self.operation = operation
        self.correlationID = correlationID
        self.httpStatus = httpStatus
        self.apiCode = apiCode
        self.diagnosticMessage = diagnosticMessage
    }

    public var errorDescription: String? {
        userMessage
    }
}

public enum NeteaseAPIConfigurationError: Error, LocalizedError, Equatable, Sendable {
    case disallowedHost

    public var errorDescription: String? {
        "Netease API Host 必须是允许列表中的 HTTPS 网易云官方域名。"
    }
}

public extension Notification.Name {
    static let neteaseSessionExpired = Notification.Name(
        "com.example.neteasemusiccloudmatch.session-expired"
    )
}
