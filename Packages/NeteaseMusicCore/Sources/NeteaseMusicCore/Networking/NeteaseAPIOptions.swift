import Foundation

public struct NeteaseAPIOptions: Sendable {
    public var baseURL: URL
    public var interfaceBaseURL: URL
    public var timeout: TimeInterval
    public var maximumReadAttempts: Int
    public var allowedCookieHosts: Set<String>
    public var retryDelays: [TimeInterval]

    public init(
        baseURL: URL = URL(string: "https://music.163.com")!,
        interfaceBaseURL: URL = URL(string: "https://interface.music.163.com")!,
        timeout: TimeInterval = 20,
        maximumReadAttempts: Int = 3,
        allowedCookieHosts: Set<String> = ["music.163.com", "interface.music.163.com"],
        retryDelays: [TimeInterval] = [0.3, 0.9]
    ) {
        self.baseURL = baseURL
        self.interfaceBaseURL = interfaceBaseURL
        self.timeout = timeout
        self.maximumReadAttempts = maximumReadAttempts
        self.allowedCookieHosts = allowedCookieHosts
        self.retryDelays = retryDelays
    }
}
