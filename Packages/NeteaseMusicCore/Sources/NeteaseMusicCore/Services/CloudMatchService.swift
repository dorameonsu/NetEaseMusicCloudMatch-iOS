import Foundation

public actor CloudMatchService {
    private let apiClient: any NeteaseAPIClientProtocol
    private let authService: AuthService
    private let singleWriteGate = SerialGate()

    public init(apiClient: any NeteaseAPIClientProtocol, authService: AuthService) {
        self.apiClient = apiClient
        self.authService = authService
    }

    public func match(
        userID: Int64,
        cloudSongID: Int64,
        targetSongID: Int64
    ) async throws -> MatchResult {
        precondition(targetSongID > 0, "targetSongID must be positive")
        return try await sendMatch(
            userID: userID,
            cloudSongID: cloudSongID,
            targetSongID: targetSongID
        )
    }

    public func cancel(
        userID: Int64,
        cloudSongID: Int64
    ) async throws -> MatchResult {
        try await sendMatch(
            userID: userID,
            cloudSongID: cloudSongID,
            targetSongID: 0
        )
    }

    private func sendMatch(
        userID: Int64,
        cloudSongID: Int64,
        targetSongID: Int64
    ) async throws -> MatchResult {
        let session = try await authService.requiredSession()
        guard userID == session.user.userID else {
            throw NeteaseAPIError(
                kind: .unauthorized,
                userMessage: "当前账号信息已变化，请重新登录。",
                operation: "MatchCloudSong",
                correlationID: UUID().uuidString
                    .replacingOccurrences(of: "-", with: "")
                    .lowercased()
            )
        }

        await singleWriteGate.acquire()
        do {
            try Task.checkCancellation()
            let result = try await apiClient.matchCloudSong(
                cookie: session.cookie,
                userID: userID,
                cloudSongID: cloudSongID,
                targetSongID: targetSongID
            )
            await singleWriteGate.release()
            return result.value
        } catch let error as NeteaseAPIError where error.kind.isAuthenticationFailure {
            await singleWriteGate.release()
            await authService.invalidate(ifGenerationMatches: session.generation)
            throw error
        } catch {
            await singleWriteGate.release()
            throw error
        }
    }
}
