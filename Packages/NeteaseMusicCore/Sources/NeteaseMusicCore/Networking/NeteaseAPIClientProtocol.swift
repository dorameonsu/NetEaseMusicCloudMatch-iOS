import Foundation

public protocol NeteaseAPIClientProtocol: Sendable {
    func getAccount(cookie: String) async throws -> APICallResult<UserProfile?>

    func getCloudSongs(
        cookie: String,
        limit: Int,
        offset: Int
    ) async throws -> APICallResult<CloudPage>

    func getCloudSongByID(
        cookie: String,
        cloudSongID: Int64
    ) async throws -> APICallResult<CloudSong?>

    func getSongDetail(
        cookie: String,
        targetSongID: Int64
    ) async throws -> APICallResult<SongDetails?>

    func matchCloudSong(
        cookie: String,
        userID: Int64,
        cloudSongID: Int64,
        targetSongID: Int64
    ) async throws -> APICallResult<MatchResult>
}
