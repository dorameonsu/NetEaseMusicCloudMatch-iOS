import Foundation

enum LocalOperationError: LocalizedError {
    case notLoggedIn
    case missingCloudSongID

    var errorDescription: String? {
        switch self {
        case .notLoggedIn:
            return "登录状态已失效，请重新登录。"
        case .missingCloudSongID:
            return "这首云盘歌曲缺少有效的云盘 ID，暂时无法匹配。"
        }
    }
}

enum ErrorMessageFormatter {
    static func format(_ error: Error) -> String {
        if error is CancellationError {
            return "操作已取消。"
        }
        if let apiError = error as? NeteaseAPIError {
            return "\(apiError.userMessage)（诊断编号：\(apiError.correlationID)）"
        }
        if let cookieError = error as? CookieParseError {
            return cookieError.message
        }
        if let localized = error as? LocalizedError,
           let description = localized.errorDescription,
           !description.isEmpty {
            return description
        }
        return "操作失败，请查看脱敏日志获取诊断信息。"
    }
}
