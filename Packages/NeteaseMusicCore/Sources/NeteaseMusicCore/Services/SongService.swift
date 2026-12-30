import Foundation

public actor SongService {
    private let apiClient: any NeteaseAPIClientProtocol
    private let authService: AuthService

    public init(apiClient: any NeteaseAPIClientProtocol, authService: AuthService) {
        self.apiClient = apiClient
        self.authService = authService
    }

    public func getDetails(targetSongID: Int64) async throws -> SongDetails {
        precondition(targetSongID > 0, "targetSongID must be positive")

        let session = try await authService.requiredSession()
        do {
            let result = try await apiClient.getSongDetail(
                cookie: session.cookie,
                targetSongID: targetSongID
            )
            guard let details = result.value else {
                throw NeteaseAPIError(
                    kind: .songNotFound,
                    userMessage: "找不到这个网易云歌曲 ID，请检查后重试。",
                    operation: "GetSongDetail",
                    correlationID: result.correlationID,
                    httpStatus: result.httpStatus,
                    apiCode: result.apiCode
                )
            }
            return details
        } catch let error as NeteaseAPIError where error.kind.isAuthenticationFailure {
            await authService.invalidate(ifGenerationMatches: session.generation)
            throw error
        }
    }
}
