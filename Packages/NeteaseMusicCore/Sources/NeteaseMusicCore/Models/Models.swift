import Foundation

public struct UserProfile: Codable, Equatable, Hashable, Sendable {
    public let userID: Int64
    public let nickname: String?
    public let avatarURL: URL?

    public init(userID: Int64, nickname: String?, avatarURL: URL?) {
        self.userID = userID
        self.nickname = nickname
        self.avatarURL = avatarURL
    }
}

public struct CloudSong: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let sourceIndex: Int
    public let songID: Int64?
    public let currentMatchedSongID: Int64?
    public let name: String?
    public let artists: String?
    public let album: String?
    public let fileName: String?
    public let fileSize: Int64?
    public let bitrate: Int?
    public let uploadedAt: Date?
    public let artworkURL: URL?
    public let durationMilliseconds: Int64?

    public var id: String {
        "\(sourceIndex)-\(songID.map(String.init) ?? "none")"
    }

    public init(
        sourceIndex: Int,
        songID: Int64?,
        currentMatchedSongID: Int64?,
        name: String?,
        artists: String?,
        album: String?,
        fileName: String?,
        fileSize: Int64?,
        bitrate: Int?,
        uploadedAt: Date?,
        artworkURL: URL?,
        durationMilliseconds: Int64?
    ) {
        self.sourceIndex = sourceIndex
        self.songID = songID
        self.currentMatchedSongID = currentMatchedSongID
        self.name = name
        self.artists = artists
        self.album = album
        self.fileName = fileName
        self.fileSize = fileSize
        self.bitrate = bitrate
        self.uploadedAt = uploadedAt
        self.artworkURL = artworkURL
        self.durationMilliseconds = durationMilliseconds
    }
}

public struct CloudPage: Codable, Equatable, Sendable {
    public let totalCount: Int?
    public let usedSize: Int64?
    public let maxSize: Int64?
    public let songs: [CloudSong]
    public let limit: Int
    public let offset: Int

    public init(
        totalCount: Int?,
        usedSize: Int64?,
        maxSize: Int64?,
        songs: [CloudSong],
        limit: Int,
        offset: Int
    ) {
        self.totalCount = totalCount
        self.usedSize = usedSize
        self.maxSize = maxSize
        self.songs = songs
        self.limit = limit
        self.offset = offset
    }
}

public struct SongDetails: Codable, Equatable, Hashable, Sendable {
    public let songID: Int64
    public let name: String?
    public let artists: String?
    public let album: String?
    public let artworkURL: URL?
    public let durationMilliseconds: Int64?

    public init(
        songID: Int64,
        name: String?,
        artists: String?,
        album: String?,
        artworkURL: URL?,
        durationMilliseconds: Int64?
    ) {
        self.songID = songID
        self.name = name
        self.artists = artists
        self.album = album
        self.artworkURL = artworkURL
        self.durationMilliseconds = durationMilliseconds
    }
}

public struct MatchResult: Codable, Equatable, Sendable {
    public let succeeded: Bool
    public let updatedSong: CloudSong?

    public init(succeeded: Bool, updatedSong: CloudSong?) {
        self.succeeded = succeeded
        self.updatedSong = updatedSong
    }
}

public struct APICallResult<Value: Sendable>: Sendable {
    public let value: Value
    public let httpStatus: Int
    public let apiCode: Int?
    public let elapsedMilliseconds: Int64
    public let correlationID: String

    public init(
        value: Value,
        httpStatus: Int,
        apiCode: Int?,
        elapsedMilliseconds: Int64,
        correlationID: String
    ) {
        self.value = value
        self.httpStatus = httpStatus
        self.apiCode = apiCode
        self.elapsedMilliseconds = elapsedMilliseconds
        self.correlationID = correlationID
    }
}
