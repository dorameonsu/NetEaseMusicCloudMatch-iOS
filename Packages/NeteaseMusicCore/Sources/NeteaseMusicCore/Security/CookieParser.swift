import Foundation

public struct CookieValues: Equatable, Sendable {
    private let storage: [String: String]

    public init(_ values: [String: String] = [:]) {
        var normalized: [String: String] = [:]
        for (name, value) in values {
            normalized[name.lowercased()] = value
        }
        self.storage = normalized
    }

    public subscript(name: String) -> String? {
        storage[name.lowercased()]
    }

    public var count: Int {
        storage.count
    }

    public var isEmpty: Bool {
        storage.isEmpty
    }
}

public struct ParsedCookie: Equatable, Sendable {
    public let headerValue: String
    public let values: CookieValues

    public init(headerValue: String, values: CookieValues) {
        self.headerValue = headerValue
        self.values = values
    }
}

public struct CookieParseError: Error, LocalizedError, Equatable, Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }

    public var errorDescription: String? {
        message
    }
}

public enum CookieParser {
    public static func parse(_ input: String?) throws -> ParsedCookie {
        guard let rawInput = input, !rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CookieParseError(message: "Cookie 不能为空。")
        }

        if rawInput.unicodeScalars.contains(where: { scalar in
            scalar.value == 0 || scalar.value == 10 || scalar.value == 13
        }) {
            throw CookieParseError(message: "Cookie 包含不允许的控制字符。")
        }

        var value = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("cookie:") {
            value = String(value.dropFirst("Cookie:".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let pairs = value
            .split(separator: ";", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var values: [String: String] = [:]
        var normalizedPairs: [String] = []

        for pair in pairs {
            guard let separator = pair.firstIndex(of: "="), separator != pair.startIndex else {
                throw CookieParseError(message: "Cookie 格式无效，应为 name=value; name2=value2。")
            }

            let name = pair[..<separator].trimmingCharacters(in: .whitespacesAndNewlines)
            let cookieValue = pair[pair.index(after: separator)...]
                .trimmingCharacters(in: .whitespacesAndNewlines)

            guard isValidName(name) else {
                throw CookieParseError(message: "Cookie 包含无效的名称。")
            }

            values[name.lowercased()] = cookieValue
            normalizedPairs.append("\(name)=\(cookieValue)")
        }

        guard !normalizedPairs.isEmpty else {
            throw CookieParseError(message: "Cookie 中没有可用的 name=value 项。")
        }

        return ParsedCookie(
            headerValue: normalizedPairs.joined(separator: "; "),
            values: CookieValues(values)
        )
    }

    private static func isValidName(_ name: String) -> Bool {
        name.range(
            of: #"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$"#,
            options: .regularExpression
        ) != nil
    }
}
