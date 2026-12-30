import Foundation

enum NeteaseResponseParser {
    static func parseAccount(_ root: [String: Any]) -> UserProfile? {
        guard let profile = root.flexibleObject("profile"),
              let userID = profile.flexibleInt64("userId"),
              userID > 0 else {
            return nil
        }

        return UserProfile(
            userID: userID,
            nickname: profile.flexibleString("nickname"),
            avatarURL: profile.flexibleURL("avatarUrl")
        )
    }

    static func parseCloudPage(_ root: [String: Any], limit: Int, offset: Int) -> CloudPage {
        CloudPage(
            totalCount: root.flexibleInt32("count"),
            usedSize: root.flexibleInt64("size"),
            maxSize: root.flexibleInt64("maxSize"),
            songs: parseCloudSongs(root),
            limit: limit,
            offset: offset
        )
    }

    static func parseCloudSongs(_ root: [String: Any]) -> [CloudSong] {
        guard let data = root.flexibleArray("data") else {
            return []
        }

        return data.enumerated().map { index, item in
            parseCloudSong(item as? [String: Any], sourceIndex: index)
        }
    }

    static func parseCloudSong(_ item: [String: Any]?, sourceIndex: Int) -> CloudSong {
        guard let item else {
            return CloudSong(
                sourceIndex: sourceIndex,
                songID: nil,
                currentMatchedSongID: nil,
                name: nil,
                artists: nil,
                album: nil,
                fileName: nil,
                fileSize: nil,
                bitrate: nil,
                uploadedAt: nil,
                artworkURL: nil,
                durationMilliseconds: nil
            )
        }

        let simpleSong = item.flexibleObject("simpleSong")
        let metadata = simpleSong ?? item
        let album = metadata.flexibleObject("al") ?? metadata.flexibleObject("album")

        return CloudSong(
            sourceIndex: sourceIndex,
            songID: item.flexibleInt64("songId"),
            currentMatchedSongID: simpleSong?.flexibleInt64("id"),
            name: metadata.flexibleString("name") ?? item.flexibleString("songName"),
            artists: artists(from: metadata) ?? item.flexibleString("artist"),
            album: album?.flexibleString("name") ?? item.flexibleString("album"),
            fileName: item.flexibleString("fileName"),
            fileSize: item.flexibleInt64("fileSize"),
            bitrate: item.flexibleInt32("bitrate"),
            uploadedAt: parseUnixTime(item.flexibleInt64("addTime")),
            artworkURL: album?.flexibleURL("picUrl"),
            durationMilliseconds: metadata.flexibleInt64("dt")
        )
    }

    static func parseSongDetails(_ root: [String: Any], requestedID: Int64) -> SongDetails? {
        guard let songs = root.flexibleArray("songs") else {
            return nil
        }

        for case let song as [String: Any] in songs {
            guard song.flexibleInt64("id") == requestedID else {
                continue
            }

            let album = song.flexibleObject("album") ?? song.flexibleObject("al")
            return SongDetails(
                songID: requestedID,
                name: song.flexibleString("name"),
                artists: artists(from: song),
                album: album?.flexibleString("name"),
                artworkURL: album?.flexibleURL("picUrl"),
                durationMilliseconds: song.flexibleInt64("duration") ?? song.flexibleInt64("dt")
            )
        }

        return nil
    }

    static func parseMatchData(_ root: [String: Any]) -> CloudSong? {
        guard let matchData = root.flexibleObject("matchData") else {
            return nil
        }
        return parseCloudSong(matchData, sourceIndex: 0)
    }

    static func parseUnixTime(_ value: Int64?) -> Date? {
        guard let value, value > 0 else {
            return nil
        }

        let seconds = value > 10_000_000_000
            ? Double(value) / 1000
            : Double(value)
        guard seconds <= 253_402_300_799 else {
            return nil
        }
        return Date(timeIntervalSince1970: seconds)
    }

    private static func artists(from element: [String: Any]) -> String? {
        let rawArtists: Any?
        if let explicitArtists = element["artists"] {
            rawArtists = explicitArtists
        } else if let shorthandArtists = element["ar"] {
            rawArtists = shorthandArtists
        } else {
            return nil
        }

        guard let artists = rawArtists as? [Any] else {
            return nil
        }

        let names = artists.compactMap { artist -> String? in
            guard let artistObject = artist as? [String: Any],
                  let name = artistObject.flexibleString("name"),
                  !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return name
        }
        let result = names.joined(separator: " / ")
        return result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : result
    }
}
