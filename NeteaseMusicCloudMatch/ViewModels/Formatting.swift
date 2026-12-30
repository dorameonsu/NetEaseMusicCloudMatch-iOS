import Foundation

enum Formatting {
    static func fileSize(_ bytes: Int64?) -> String {
        guard let bytes, bytes >= 0 else {
            return "—"
        }

        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var unitIndex = 0
        while value >= 1024, unitIndex < units.count - 1 {
            value /= 1024
            unitIndex += 1
        }
        return "\(decimal(value, maximumFractionDigits: unitIndex == 0 ? 0 : 2)) \(units[unitIndex])"
    }

    static func bitrate(_ bitrate: Int?) -> String {
        guard let bitrate else {
            return "—"
        }
        return "\(decimal(Double(bitrate) / 1000, maximumFractionDigits: 1)) kbps"
    }

    static func duration(_ milliseconds: Int64?) -> String {
        guard let milliseconds else {
            return "—"
        }
        let totalSeconds = max(0, milliseconds / 1000)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    static func uploadTime(_ date: Date?) -> String {
        guard let date else {
            return "—"
        }
        return formatted(date, template: "yyyy-MM-dd HH:mm")
    }

    static func logTime(_ date: Date) -> String {
        formatted(date, template: "MM-dd HH:mm:ss")
    }

    static func count(_ count: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: count), number: .decimal)
    }

    static func display(_ value: String?) -> String {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "—"
        }
        return value
    }

    private static func decimal(_ value: Double, maximumFractionDigits: Int) -> String {
        let factor = pow(10.0, Double(maximumFractionDigits))
        let rounded = (value * factor).rounded() / factor
        var text = String(format: "%.\(maximumFractionDigits)f", rounded)
        if text.contains(".") {
            while text.last == "0" {
                text.removeLast()
            }
            if text.last == "." {
                text.removeLast()
            }
        }
        return text
    }

    private static func formatted(_ date: Date, template: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = template
        return formatter.string(from: date)
    }
}

extension UserProfile {
    var displayName: String {
        guard let nickname, !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "网易云用户"
        }
        return nickname
    }

    var displayUserID: String {
        "UID \(userID)"
    }
}

extension CloudSong {
    var displayName: String { Formatting.display(name) }
    var displayArtists: String { Formatting.display(artists) }
    var displayAlbum: String { Formatting.display(album) }
    var displaySongID: String { songID.map(String.init) ?? "—" }

    var hasCurrentMatch: Bool {
        guard let currentMatchedSongID else { return false }
        return currentMatchedSongID > 0
    }

    var displayCurrentMatch: String {
        guard hasCurrentMatch, let currentMatchedSongID else {
            return "未关联"
        }
        return "已关联 \(currentMatchedSongID)"
    }
}

extension SongDetails {
    var displayName: String { Formatting.display(name) }
    var displayArtists: String { Formatting.display(artists) }
    var displayAlbum: String { Formatting.display(album) }
}
