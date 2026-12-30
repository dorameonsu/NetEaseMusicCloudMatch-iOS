import Foundation

public struct SongIDParseResult: Equatable, Sendable {
    public let songID: Int64?
    public let error: String?

    public var isValid: Bool {
        songID != nil
    }

    public static func valid(_ songID: Int64) -> SongIDParseResult {
        SongIDParseResult(songID: songID, error: nil)
    }

    public static func invalid(_ error: String) -> SongIDParseResult {
        SongIDParseResult(songID: nil, error: error)
    }
}

public enum SongIDParser {
    private static let rejectedKinds: Set<String> = ["playlist", "album", "toplist"]

    public static func parse(_ input: String?) -> SongIDParseResult {
        guard let raw = input?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return .invalid("请输入歌曲 ID 或网易云单曲链接。")
        }

        if isASCIIDigits(raw) {
            guard let songID = Int64(raw), songID > 0 else {
                return .invalid("歌曲 ID 必须是大于 0 的整数。")
            }
            return .valid(songID)
        }

        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host?.lowercased(),
              isNeteaseMusicHost(host),
              isDefaultPort(url),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return .invalid("这不是有效的网易云音乐单曲链接。")
        }

        var path = components.percentEncodedPath
        var query = components.percentEncodedQuery ?? ""

        if let fragment = components.percentEncodedFragment, fragment.hasPrefix("/") {
            if let separator = fragment.firstIndex(of: "?") {
                path = String(fragment[..<separator])
                query = String(fragment[fragment.index(after: separator)...])
            } else {
                path = fragment
                query = ""
            }
        }

        let normalizedPath = normalize(path)
        let segments = normalizedPath
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)

        if segments.contains(where: { rejectedKinds.contains($0) }) {
            return .invalid("请输入单曲链接，不能使用歌单、专辑或排行榜链接。")
        }

        guard segments.contains("song") else {
            return .invalid("链接不是网易云音乐单曲页面。")
        }

        var idValue = queryValue(query, named: "id")
        if idValue == nil,
           let songIndex = segments.lastIndex(of: "song"),
           songIndex + 1 < segments.count {
            idValue = segments[songIndex + 1]
        }

        guard let idValue, let songID = positiveSongID(idValue) else {
            return .invalid("单曲链接中没有有效的歌曲 ID。")
        }

        return .valid(songID)
    }

    private static func isNeteaseMusicHost(_ host: String) -> Bool {
        host == "music.163.com" || host.hasSuffix(".music.163.com")
    }

    private static func isDefaultPort(_ url: URL) -> Bool {
        guard let port = url.port else { return true }
        switch url.scheme?.lowercased() {
        case "https":
            return port == 443
        case "http":
            return port == 80
        default:
            return false
        }
    }

    private static func normalize(_ path: String) -> String {
        var value = path.lowercased()
        while value.hasSuffix("/") {
            value.removeLast()
        }
        return value
    }

    private static func queryValue(_ query: String, named expectedName: String) -> String? {
        for pair in query.split(separator: "&", omittingEmptySubsequences: true) {
            let pairString = String(pair)
            let separator = pairString.firstIndex(of: "=")
            let rawName = separator.map { String(pairString[..<$0]) } ?? pairString
            let decodedName = rawName.removingPercentEncoding ?? rawName

            guard decodedName.caseInsensitiveCompare(expectedName) == .orderedSame else {
                continue
            }

            guard let separator else {
                return ""
            }

            let rawValue = String(pairString[pairString.index(after: separator)...])
            return rawValue.removingPercentEncoding ?? rawValue
        }
        return nil
    }

    private static func positiveSongID(_ value: String) -> Int64? {
        guard isASCIIDigits(value), let songID = Int64(value), songID > 0 else {
            return nil
        }
        return songID
    }

    private static func isASCIIDigits(_ value: String) -> Bool {
        !value.isEmpty && value.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 48 && scalar.value <= 57
        }
    }
}
