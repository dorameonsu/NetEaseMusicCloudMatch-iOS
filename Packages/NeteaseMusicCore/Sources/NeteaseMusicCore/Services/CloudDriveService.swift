import Foundation

public actor CloudDriveService {
    private let apiClient: any NeteaseAPIClientProtocol
    private let authService: AuthService

    public init(apiClient: any NeteaseAPIClientProtocol, authService: AuthService) {
        self.apiClient = apiClient
        self.authService = authService
    }

    public func getPage(
        page: Int,
        limit: Int = 200
    ) async throws -> CloudPage {
        precondition(page >= 1, "page must be positive")
        precondition(limit >= 1, "limit must be positive")

        let session = try await authService.requiredSession()
        do {
            let result = try await apiClient.getCloudSongs(
                cookie: session.cookie,
                limit: limit,
                offset: (page - 1) * limit
            )
            return result.value
        } catch let error as NeteaseAPIError where error.kind.isAuthenticationFailure {
            await authService.invalidate(ifGenerationMatches: session.generation)
            throw error
        }
    }

    public func getByID(cloudSongID: Int64) async throws -> CloudSong {
        precondition(cloudSongID > 0, "cloudSongID must be positive")

        let session = try await authService.requiredSession()
        do {
            let result = try await apiClient.getCloudSongByID(
                cookie: session.cookie,
                cloudSongID: cloudSongID
            )
            guard let song = result.value else {
                throw NeteaseAPIError(
                    kind: .cloudSongNotFound,
                    userMessage: "这首云盘歌曲不存在或已经发生变化，请刷新列表。",
                    operation: "GetCloudSongById",
                    correlationID: result.correlationID,
                    httpStatus: result.httpStatus,
                    apiCode: result.apiCode
                )
            }
            return song
        } catch let error as NeteaseAPIError where error.kind.isAuthenticationFailure {
            await authService.invalidate(ifGenerationMatches: session.generation)
            throw error
        }
    }
}
