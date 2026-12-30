import Foundation

enum NeteaseAPIHost: Sendable {
    case main
    case interface
}

struct NeteaseEndpoint: Equatable, Sendable {
    let name: String
    let method: String
    let path: String
    let isWriteOperation: Bool
    let host: NeteaseAPIHost

    init(
        name: String,
        method: String,
        path: String,
        isWriteOperation: Bool = false,
        host: NeteaseAPIHost = .main
    ) {
        self.name = name
        self.method = method
        self.path = path
        self.isWriteOperation = isWriteOperation
        self.host = host
    }
}

enum NeteaseEndpoints {
    static let account = NeteaseEndpoint(
        name: "GetAccount",
        method: "POST",
        path: "/api/nuser/account/get"
    )

    static let cloud = NeteaseEndpoint(
        name: "GetCloudSongs",
        method: "POST",
        path: "/api/v1/cloud/get"
    )

    static let cloudByIDs = NeteaseEndpoint(
        name: "GetCloudSongById",
        method: "GET",
        path: "/api/cloud/get/byids"
    )

    static let songDetail = NeteaseEndpoint(
        name: "GetSongDetail",
        method: "GET",
        path: "/api/song/detail/"
    )

    static let cloudMatch = NeteaseEndpoint(
        name: "MatchCloudSong",
        method: "GET",
        path: "/api/cloud/user/song/match",
        isWriteOperation: true,
        host: .interface
    )
}
