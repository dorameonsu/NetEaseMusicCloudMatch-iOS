import CoreFoundation
import Foundation

public enum DiagnosticSanitizer {
    public static let redacted = "[REDACTED]"

    private static let maximumArrayItems = 12
    private static let maximumObjectProperties = 64
    private static let maximumDepth = 8
    private static let maximumStringLength = 512
    private static let maximumNodes = 800

    private static let sensitiveJSONProperties: Set<String> = [
        "cookie",
        "set-cookie",
        "authorization",
        "music_u",
        "__csrf",
        "music_a",
        "music_r_t"
    ]

    private static let jsonSecretRegex = try! NSRegularExpression(
        pattern: #"(?i)"(Cookie|Set-Cookie|Authorization|MUSIC_U|__csrf|MUSIC_A|MUSIC_R_T)"\s*:\s*"[^"]*""#
    )
    private static let headerSecretRegex = try! NSRegularExpression(
        pattern: #"(?im)(Cookie|Set-Cookie|Authorization)\s*:\s*[^\r\n]*"#
    )
    private static let namedCookieRegex = try! NSRegularExpression(
        pattern: #"(?i)(Cookie|Set-Cookie|Authorization|MUSIC_U|__csrf|MUSIC_A|MUSIC_R_T)\s*=\s*[^;\s,}"]*"#
    )

    public static func redact(_ value: String?) -> String {
        guard let value, !value.isEmpty else {
            return value ?? ""
        }

        var result = value
        result = replace(
            jsonSecretRegex,
            in: result,
            with: #""$1":"[REDACTED]""#
        )
        result = replace(
            headerSecretRegex,
            in: result,
            with: "$1: [REDACTED]"
        )
        result = replace(
            namedCookieRegex,
            in: result,
            with: "$1=[REDACTED]"
        )
        return result
    }

    public static func sanitizeJSON(_ json: String?) -> String {
        guard let json, !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ""
        }

        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return boundedJSONFallback(json)
        }

        var budget = maximumNodes
        let sanitized = sanitizeValue(object, depth: 0, budget: &budget)
        guard JSONSerialization.isValidJSONObject(sanitized),
              let output = try? JSONSerialization.data(
                withJSONObject: sanitized,
                options: [.sortedKeys, .withoutEscapingSlashes]
              ),
              let text = String(data: output, encoding: .utf8) else {
            return boundedJSONFallback(json)
        }
        return redact(text)
    }

    public static func prettyPrintedJSON(_ json: String?) -> String? {
        guard let json, let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              JSONSerialization.isValidJSONObject(object),
              let output = try? JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              ),
              let text = String(data: output, encoding: .utf8) else {
            return json
        }
        return text
    }

    private static func replace(_ regex: NSRegularExpression, in value: String, with template: String) -> String {
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        return regex.stringByReplacingMatches(
            in: value,
            options: [],
            range: range,
            withTemplate: template
        )
    }

    private static func boundedJSONFallback(_ json: String) -> String {
        let bounded = json.count <= 2048 ? json : String(json.prefix(2048)) + "…"
        return redact(bounded)
    }

    private static func sanitizeValue(_ value: Any, depth: Int, budget: inout Int) -> Any {
        guard depth < maximumDepth, budget > 0 else {
            return "[TRUNCATED]"
        }
        budget -= 1

        if let dictionary = value as? [String: Any] {
            var result: [String: Any] = [:]
            var propertyCount = 0
            for key in dictionary.keys.sorted() {
                if propertyCount >= maximumObjectProperties {
                    result["_diagnosticNotice"] = "其余字段已省略"
                    break
                }
                propertyCount += 1

                if sensitiveJSONProperties.contains(key.lowercased()) {
                    result[key] = redacted
                } else if let nested = dictionary[key] {
                    result[key] = sanitizeValue(nested, depth: depth + 1, budget: &budget)
                }
            }
            return result
        }

        if let array = value as? [Any] {
            var result: [Any] = []
            let prefixCount = min(array.count, maximumArrayItems)
            for index in 0..<prefixCount {
                result.append(sanitizeValue(array[index], depth: depth + 1, budget: &budget))
            }
            if array.count > maximumArrayItems {
                result.append("… 其余 \(array.count - maximumArrayItems) 项已省略")
            }
            return result
        }

        if let text = value as? String {
            return text.count <= maximumStringLength
                ? text
                : String(text.prefix(maximumStringLength)) + "…"
        }

        if let number = value as? NSNumber {
            return CFGetTypeID(number) == CFBooleanGetTypeID() ? number.boolValue : number
        }

        if value is NSNull {
            return NSNull()
        }

        return String(describing: value)
    }
}
