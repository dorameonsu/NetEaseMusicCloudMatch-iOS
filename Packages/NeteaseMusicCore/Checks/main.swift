import Darwin
import Foundation
import NeteaseMusicCore

struct CheckFailure: Error, CustomStringConvertible {
    let message: String

    var description: String {
        message
    }
}

func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() {
        throw CheckFailure(message: message)
    }
}

func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) throws {
    if actual != expected {
        throw CheckFailure(message: "\(message)（实际：\(actual)，期望：\(expected)）")
    }
}

func expectFailure(_ message: String) -> CheckFailure {
    CheckFailure(message: message)
}

// MARK: - Deterministic test doubles

struct RequestSnapshot {
    let url: URL?
    let method: String?
    let headers: [String: String]
    let body: Data

    init(request: URLRequest) {
        self.url = request.url
        self.method = request.httpMethod
        self.headers = request.allHTTPHeaderFields ?? [:]
        self.body = RequestSnapshot.extractBody(from: request)
    }

    func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    var queryItems: [URLQueryItem] {
        guard let url else { return [] }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    }

    var bodyText: String {
        String(decoding: body, as: UTF8.self)
    }

    var path: String? {
        guard let url else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath
    }

    private static func extractBody(from request: URLRequest) -> Data {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return Data()
        }

        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

final class MockState: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    private var requests: [RequestSnapshot] = []

    func reset(handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)) {
        lock.lock()
        self.handler = handler
        requests = []
        lock.unlock()
    }

    func handle(_ request: URLRequest) throws -> (HTTPURLResponse, Data) {
        let snapshot = RequestSnapshot(request: request)
        lock.lock()
        requests.append(snapshot)
        let handler = self.handler
        lock.unlock()

        guard let handler else {
            throw URLError(.badServerResponse)
        }
        return try handler(request)
    }

    func recordedRequests() -> [RequestSnapshot] {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }
}

final class MockURLProtocol: URLProtocol {
    static let state = MockState()

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        do {
            let (response, data) = try Self.state.handle(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func increment() -> Int {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return count
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

final class CapturingLogWriter: LogWriting, @unchecked Sendable {
    private let lock = NSLock()
    private var captured: [LogEntry] = []

    func append(_ entry: LogEntry) async {
        lock.withLock {
            captured.append(entry)
        }
    }

    func entries() -> [LogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return captured
    }
}

actor MemoryCookieStore: CookieStoring {
    private var cookie: String?

    init(cookie: String? = nil) {
        self.cookie = cookie
    }

    func save(cookie: String) async throws {
        self.cookie = cookie
    }

    func load() async throws -> String? {
        cookie
    }

    func delete() async throws {
        cookie = nil
    }

    func value() -> String? {
        cookie
    }
}

func makeClient(
    options: NeteaseAPIOptions = NeteaseAPIOptions(retryDelays: [0, 0]),
    logWriter: any LogWriting = NoopLogWriter()
) throws -> NeteaseAPIClient {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    configuration.httpShouldSetCookies = false
    configuration.httpCookieStorage = nil
    configuration.httpCookieAcceptPolicy = .never
    let session = URLSession(configuration: configuration)
    return try NeteaseAPIClient(options: options, session: session, logWriter: logWriter)
}

func respond(
    _ request: URLRequest,
    status: Int = 200,
    body: String,
    headers: [String: String]? = nil
) -> (HTTPURLResponse, Data) {
    let url = request.url ?? URL(string: "https://music.163.com")!
    let response = HTTPURLResponse(
        url: url,
        statusCode: status,
        httpVersion: "HTTP/1.1",
        headerFields: headers
    )!
    return (response, Data(body.utf8))
}

let accountJSON = #"{"code":200,"profile":{"userId":1001,"nickname":"测试用户","avatarUrl":"https://p1.music.126.net/avatar.jpg"}}"#
let accountWithSecretsJSON = #"{"code":200,"profile":{"userId":1001,"nickname":"测试用户"},"MUSIC_U":"secret-response-value"}"#

// MARK: - Checks

func checkCookieParser() throws {
    let parsed = try CookieParser.parse("  Cookie: MUSIC_U=abc=def; __csrf=token  ")
    try expectEqual(parsed.headerValue, "MUSIC_U=abc=def; __csrf=token", "Cookie 应规范化并保留值中的等号")
    try expectEqual(parsed.values["MUSIC_U"], "abc=def", "MUSIC_U 值应被保留")
    try expectEqual(parsed.values["__csrf"], "token", "__csrf 值应被保留")
    try expectEqual(parsed.values["music_u"], "abc=def", "Cookie 值查询应忽略名称大小写")
    try expectEqual(parsed.values.count, 2, "Cookie 名称数量错误")

    let duplicateNames = try CookieParser.parse("MUSIC_U=first; music_u=second")
    try expectEqual(
        duplicateNames.headerValue,
        "MUSIC_U=first; music_u=second",
        "同名 Cookie 应保留在规范化请求头中"
    )
    try expectEqual(duplicateNames.values["MUSIC_U"], "second", "同名 Cookie 的值应以后出现的为准")
    try expectEqual(duplicateNames.values.count, 1, "大小写不同的同名 Cookie 应覆盖同一个值")

    let lowerPrefix = try CookieParser.parse("cookie: a=1; b=2")
    try expectEqual(lowerPrefix.headerValue, "a=1; b=2", "Cookie: 前缀应忽略大小写")

    func expectCookieError(_ input: String?, _ expected: String) throws {
        do {
            _ = try CookieParser.parse(input)
            throw expectFailure("Cookie 本应解析失败：\(String(describing: input))")
        } catch let error as CookieParseError {
            try expectEqual(error.message, expected, "Cookie 错误消息不匹配")
        }
    }

    try expectCookieError(nil, "Cookie 不能为空。")
    try expectCookieError("   ", "Cookie 不能为空。")
    try expectCookieError("MUSIC_U=abc\r\nX: y", "Cookie 包含不允许的控制字符。")
    try expectCookieError("Cookie:", "Cookie 中没有可用的 name=value 项。")
    try expectCookieError("MUSIC_U=abc; broken", "Cookie 格式无效，应为 name=value; name2=value2。")
    try expectCookieError("=value", "Cookie 格式无效，应为 name=value; name2=value2。")
    try expectCookieError("bad name=value", "Cookie 包含无效的名称。")
}

func checkSongIDParser() throws {
    let valid: [(String, Int64)] = [
        ("186137", 186137),
        ("  https://music.163.com/song?id=186137  ", 186137),
        ("https://music.163.com/#/song?id=186137", 186137),
        ("http://music.163.com/song/186137", 186137),
        ("https://music.163.com/song?id=00042", 42),
        ("https://m.music.163.com/song?id=7", 7),
        ("https://music.163.com/#/song/186137", 186137),
        ("https://music.163.com/song?id=186137&userid=1", 186137)
    ]

    for (input, expected) in valid {
        let parsed = SongIDParser.parse(input)
        try expect(parsed.isValid, "歌曲链接本应有效：\(input)")
        try expectEqual(parsed.songID, expected, "歌曲 ID 解析错误：\(input)")
        try expect(parsed.error == nil, "有效歌曲链接不应带错误信息：\(input)")
    }

    let invalid: [(String, String)] = [
        ("", "请输入歌曲 ID 或网易云单曲链接。"),
        ("0", "歌曲 ID 必须是大于 0 的整数。"),
        ("https://music.163.com/playlist?id=1", "请输入单曲链接，不能使用歌单、专辑或排行榜链接。"),
        ("https://music.163.com/album?id=1", "请输入单曲链接，不能使用歌单、专辑或排行榜链接。"),
        ("https://music.163.com/toplist?id=1", "请输入单曲链接，不能使用歌单、专辑或排行榜链接。"),
        ("https://example.com/song?id=1", "这不是有效的网易云音乐单曲链接。"),
        ("https://music.163.com:444/song?id=1", "这不是有效的网易云音乐单曲链接。"),
        ("https://music.163.com/home", "链接不是网易云音乐单曲页面。"),
        ("https://music.163.com/song?id=0", "单曲链接中没有有效的歌曲 ID。"),
        ("https://music.163.com/song?id=abc", "单曲链接中没有有效的歌曲 ID。"),
        ("music.163.com/song?id=1", "这不是有效的网易云音乐单曲链接。")
    ]

    for (input, expectedError) in invalid {
        let parsed = SongIDParser.parse(input)
        try expect(!parsed.isValid, "歌曲链接本应无效：\(input)")
        try expectEqual(parsed.error, expectedError, "无效歌曲链接错误消息不匹配：\(input)")
    }
}

func checkDiagnosticSanitizer() throws {
    let raw = #"{"MUSIC_U":"secret-value","nested":{"__csrf":"csrf-value"},"arr":[1,2,3,4,5,6,7,8,9,10,11,12,13],"text":"\#(String(repeating: "x", count: 600))"}"#
    let cleaned = DiagnosticSanitizer.sanitizeJSON(raw)
    try expect(!cleaned.contains("secret-value"), "响应中的 MUSIC_U 应被脱敏")
    try expect(!cleaned.contains("csrf-value"), "响应中的 __csrf 应被脱敏")
    try expect(cleaned.contains(DiagnosticSanitizer.redacted), "脱敏结果应包含占位符")

    let data = try JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: Data(cleaned.utf8)))
    let object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any]
    try expectEqual(object?["MUSIC_U"] as? String, DiagnosticSanitizer.redacted, "MUSIC_U 应为脱敏占位符")
    let nested = object?["nested"] as? [String: Any]
    try expectEqual(nested?["__csrf"] as? String, DiagnosticSanitizer.redacted, "__csrf 应为脱敏占位符")
    let array = object?["arr"] as? [Any]
    try expectEqual(array?.count, 13, "数组应截断到 12 项并追加说明")
    try expect((array?.last as? String)?.contains("其余 1 项已省略") == true, "数组截断说明缺失")
    let text = object?["text"] as? String
    try expectEqual(text?.count, 513, "长字符串应截断到 512 字符再加省略号")
    try expect(text?.hasSuffix("…") == true, "截断字符串应有省略号")

    let redacted = DiagnosticSanitizer.redact(
        "Authorization: Bearer raw-token\nCookie: MUSIC_U=raw-cookie; x=1\nMUSIC_U=raw-cookie"
    )
    try expect(!redacted.contains("raw-token"), "Authorization 头应脱敏")
    try expect(!redacted.contains("raw-cookie"), "Cookie 值应脱敏")
    try expect(redacted.contains("Authorization: [REDACTED]"), "Authorization 头格式应保留")
    try expect(redacted.contains("Cookie: [REDACTED]"), "Cookie 头格式应保留")

    let invalid = "not-json MUSIC_U=raw-cookie " + String(repeating: "z", count: 3000)
    let bounded = DiagnosticSanitizer.sanitizeJSON(invalid)
    try expect(!bounded.contains("raw-cookie"), "非 JSON 响应也应脱敏")
    try expect(bounded.count <= 2049, "非 JSON 响应应限制长度")
}

func checkAccountAndLogging() async throws {
    MockURLProtocol.state.reset { request in
        respond(request, body: accountWithSecretsJSON)
    }

    let logger = CapturingLogWriter()
    let client = try makeClient(logWriter: logger)
    let cookie = "MUSIC_U=test-cookie-value; __csrf=csrf-token"
    let result = try await client.getAccount(cookie: cookie)

    try expectEqual(result.value?.userID, 1001, "账号 UID 解析错误")
    try expectEqual(result.value?.nickname, "测试用户", "账号昵称解析错误")
    try expectEqual(result.httpStatus, 200, "HTTP 状态错误")
    try expectEqual(result.apiCode, 200, "业务 code 解析错误")
    try expect(result.correlationID.count == 32, "关联编号应为 32 位十六进制字符串")

    let requests = MockURLProtocol.state.recordedRequests()
    try expectEqual(requests.count, 1, "账号请求次数错误")
    let request = try requests.first.unwrap("缺少账号请求")
    try expectEqual(request.method, "POST", "账号接口应使用 POST")
    try expectEqual(request.url?.host, "music.163.com", "账号接口 Host 错误")
    try expectEqual(request.path, "/api/nuser/account/get", "账号接口路径错误")
    try expectEqual(request.header("Cookie"), cookie, "Cookie 请求头未完整传递")
    try expectEqual(request.header("Accept"), "application/json", "Accept 请求头错误")
    try expect(request.header("User-Agent")?.contains("NeteaseMusicCloudMatch-iOS/1.0") == true, "User-Agent 错误")

    let entries = logger.entries()
    try expectEqual(entries.count, 1, "一次成功请求应写入一条日志")
    let entry = try entries.first.unwrap("缺少成功日志")
    try expectEqual(entry.severity, .information, "成功日志级别错误")
    try expectEqual(entry.title, "验证登录", "成功日志标题错误")
    try expect(entry.summary.contains("请求成功"), "成功日志摘要错误")
    try expect(entry.technicalDetails.contains("POST /api/nuser/account/get"), "技术详情缺少接口路径")
    try expect(entry.technicalDetails.contains("HTTP 200"), "技术详情缺少 HTTP 状态")
    try expect(entry.responseJSON?.contains("secret-response-value") == false, "日志不得包含敏感响应值")
    try expect(entry.responseJSON?.contains("test-cookie-value") == false, "日志不得包含请求 Cookie")
}

func checkCloudAndSongParsing() async throws {
    let cloudJSON = #"""
    {"code":200,"count":2,"size":1048576,"maxSize":1073741824,"data":[
      {"songId":111,"addTime":1700000000000,"fileName":"a.flac","fileSize":20971520,"bitrate":999000,
       "simpleSong":{"id":222,"name":"晴天","dt":269000,"ar":[{"name":"周杰伦"}],
       "al":{"name":"叶惠美","picUrl":"http://p1.music.126.net/a.jpg"}}},
      {"songId":333,"songName":"Fallback","artist":"Artist","album":"AlbumName","addTime":1700000000,
       "fileName":"b.mp3","fileSize":123,"bitrate":128000}
    ]}
    """#

    MockURLProtocol.state.reset { request in
        respond(request, body: cloudJSON)
    }

    let client = try makeClient()
    let pageResult = try await client.getCloudSongs(
        cookie: "MUSIC_U=abc",
        limit: 3,
        offset: 6
    )
    let page = pageResult.value
    try expectEqual(page.totalCount, 2, "云盘总数解析错误")
    try expectEqual(page.usedSize, 1_048_576, "云盘已用容量解析错误")
    try expectEqual(page.maxSize, 1_073_741_824, "云盘总容量解析错误")
    try expectEqual(page.songs.count, 2, "云盘歌曲数量错误")

    let first = page.songs[0]
    try expectEqual(first.sourceIndex, 0, "源索引错误")
    try expectEqual(first.songID, 111, "云盘歌曲 ID 错误")
    try expectEqual(first.currentMatchedSongID, 222, "当前匹配 ID 错误")
    try expectEqual(first.name, "晴天", "simpleSong 名称应优先")
    try expectEqual(first.artists, "周杰伦", "歌手解析错误")
    try expectEqual(first.album, "叶惠美", "专辑解析错误")
    try expectEqual(first.fileName, "a.flac", "文件名解析错误")
    try expectEqual(first.fileSize, 20_971_520, "文件大小解析错误")
    try expectEqual(first.bitrate, 999_000, "码率解析错误")
    try expectEqual(first.artworkURL?.absoluteString, "http://p1.music.126.net/a.jpg", "封面解析错误")
    try expectEqual(first.durationMilliseconds, 269_000, "时长解析错误")
    try expectEqual(first.uploadedAt, Date(timeIntervalSince1970: 1_700_000_000), "毫秒时间戳解析错误")

    let second = page.songs[1]
    try expectEqual(second.songID, 333, "第二个云盘歌曲 ID 错误")
    try expect(second.currentMatchedSongID == nil, "缺少 simpleSong 时当前匹配应为空")
    try expectEqual(second.name, "Fallback", "songName 回退解析错误")
    try expectEqual(second.artists, "Artist", "artist 回退解析错误")
    try expectEqual(second.album, "AlbumName", "album 回退解析错误")
    try expect(second.artworkURL == nil, "缺少封面时应为空")
    try expectEqual(second.uploadedAt, Date(timeIntervalSince1970: 1_700_000_000), "秒时间戳解析错误")

    let cloudRequest = try MockURLProtocol.state.recordedRequests().first.unwrap("缺少云盘请求")
    try expectEqual(cloudRequest.method, "POST", "云盘接口应使用 POST")
    try expectEqual(cloudRequest.path, "/api/v1/cloud/get", "云盘接口路径错误")
    try expectEqual(cloudRequest.bodyText, "limit=3&offset=6", "云盘分页表单错误")

    MockURLProtocol.state.reset { request in
        respond(request, body: #"{"code":200,"data":[{"songId":111,"simpleSong":{"id":222,"name":"晴天"}}]}"#)
    }
    let byIDResult = try await client.getCloudSongByID(cookie: "MUSIC_U=abc", cloudSongID: 111)
    try expectEqual(byIDResult.value?.songID, 111, "按 ID 读取云盘歌曲失败")
    let byIDRequest = try MockURLProtocol.state.recordedRequests().first.unwrap("缺少云盘按 ID 请求")
    try expectEqual(byIDRequest.queryItems.first(where: { $0.name == "songIds" })?.value, "[111]", "songIds 参数错误")

    let detailJSON = #"""
    {"code":200,"songs":[
      {"id":999,"name":"Other"},
      {"id":186137,"name":"目标歌曲","artists":[{"name":"A"},{"name":"B"}],
       "album":{"name":"专辑","picUrl":"https://p1.music.126.net/target.jpg"},"duration":180000}
    ]}
    """#
    MockURLProtocol.state.reset { request in
        respond(request, body: detailJSON)
    }
    let detail = try await client.getSongDetail(cookie: "MUSIC_U=abc", targetSongID: 186137)
    try expectEqual(detail.value?.songID, 186137, "目标歌曲应匹配请求的 ID")
    try expectEqual(detail.value?.name, "目标歌曲", "目标歌曲名称解析错误")
    try expectEqual(detail.value?.artists, "A / B", "多歌手拼接错误")
    try expectEqual(detail.value?.album, "专辑", "目标歌曲专辑解析错误")
    try expectEqual(detail.value?.durationMilliseconds, 180_000, "目标歌曲时长解析错误")
    let detailRequest = try MockURLProtocol.state.recordedRequests().first.unwrap("缺少歌曲详情请求")
    try expectEqual(detailRequest.method, "GET", "歌曲详情接口应使用 GET")
    try expectEqual(detailRequest.path, "/api/song/detail/", "歌曲详情接口路径错误")
    try expectEqual(detailRequest.queryItems.first(where: { $0.name == "ids" })?.value, "[186137]", "ids 参数错误")
}

func checkMatchEndpoint() async throws {
    let matchJSON = #"{"code":200,"matchData":{"songId":111,"simpleSong":{"id":222,"name":"晴天"}}}"#
    MockURLProtocol.state.reset { request in
        respond(request, body: matchJSON)
    }

    let client = try makeClient()
    let result = try await client.matchCloudSong(
        cookie: "MUSIC_U=abc",
        userID: 1001,
        cloudSongID: 111,
        targetSongID: 222
    )
    try expect(result.value.succeeded, "匹配结果应标记成功")
    try expectEqual(result.value.updatedSong?.songID, 111, "matchData.songId 解析错误")
    try expectEqual(result.value.updatedSong?.currentMatchedSongID, 222, "matchData 当前关联解析错误")

    let request = try MockURLProtocol.state.recordedRequests().first.unwrap("缺少匹配请求")
    try expectEqual(request.method, "GET", "匹配接口应使用 GET")
    try expectEqual(request.url?.host, "interface.music.163.com", "匹配接口 Host 错误")
    try expectEqual(request.path, "/api/cloud/user/song/match", "匹配接口路径错误")
    let query = Dictionary(uniqueKeysWithValues: request.queryItems.map { ($0.name, $0.value ?? "") })
    try expectEqual(query["userId"], "1001", "userId 参数错误")
    try expectEqual(query["songId"], "111", "songId 参数错误")
    try expectEqual(query["adjustSongId"], "222", "adjustSongId 参数错误")

    _ = try await client.matchCloudSong(
        cookie: "MUSIC_U=abc",
        userID: 1001,
        cloudSongID: 111,
        targetSongID: 0
    )
    let cancelRequest = try MockURLProtocol.state.recordedRequests().last.unwrap("缺少取消匹配请求")
    let cancelQuery = Dictionary(
        uniqueKeysWithValues: cancelRequest.queryItems.map { ($0.name, $0.value ?? "") }
    )
    try expectEqual(cancelQuery["adjustSongId"], "0", "取消匹配应发送 adjustSongId=0")
}

func checkAPIErrorMapping() async throws {
    let client = try makeClient()

    MockURLProtocol.state.reset { request in
        respond(request, status: 401, body: #"{"code":401,"message":"denied"}"#)
    }
    do {
        _ = try await client.getAccount(cookie: "MUSIC_U=abc")
        throw expectFailure("HTTP 401 本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .unauthorized, "HTTP 401 错误类型错误")
        try expectEqual(error.userMessage, "Cookie 无效或已过期，请重新登录网易云网页版后复制新的 Cookie。", "401 用户提示错误")
        try expectEqual(error.httpStatus, 401, "401 HTTP 状态缺失")
    }

    MockURLProtocol.state.reset { request in
        respond(request, body: #"{"code":301,"message":"请先登录"}"#)
    }
    do {
        _ = try await client.getAccount(cookie: "MUSIC_U=abc")
        throw expectFailure("业务 code 301 本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .cookieExpired, "业务 code 301 应映射为 Cookie 过期")
        try expectEqual(error.apiCode, 301, "业务 code 应保留")
    }

    MockURLProtocol.state.reset { request in
        respond(request, body: #"{"code":400,"message":"当前歌曲不支持匹配"}"#)
    }
    do {
        _ = try await client.matchCloudSong(
            cookie: "MUSIC_U=abc",
            userID: 1001,
            cloudSongID: 111,
            targetSongID: 222
        )
        throw expectFailure("不支持匹配的业务 code 本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .cloudSongNotMatchable, "不可匹配错误类型错误")
        try expect(error.userMessage.contains("网易云不允许纠正"), "不可匹配提示错误")
    }

    MockURLProtocol.state.reset { request in
        respond(request, body: #"{"code":400,"message":"当前歌曲不支持匹配"}"#)
    }
    do {
        _ = try await client.getAccount(cookie: "MUSIC_U=abc")
        throw expectFailure("账号接口的业务 code 400 本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .unknownAPIError, "相同业务 code 仅对匹配接口做特殊映射")
    }

    MockURLProtocol.state.reset { request in
        respond(request, body: "not-json")
    }
    do {
        _ = try await client.getAccount(cookie: "MUSIC_U=abc")
        throw expectFailure("无效 JSON 本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .unknownAPIError, "无效 JSON 错误类型错误")
        try expectEqual(error.userMessage, "服务器返回了无法识别的数据。", "无效 JSON 用户提示错误")
        try expectEqual(error.httpStatus, 200, "无效 JSON 仍应保留 HTTP 状态")
    }

    for body in ["[]", "\"error\"", "null", "123"] {
        MockURLProtocol.state.reset { request in
            respond(request, status: 401, body: body)
        }
        do {
            _ = try await client.getAccount(cookie: "MUSIC_U=abc")
            throw expectFailure("非对象 JSON 的 HTTP 401 本应失败：\(body)")
        } catch let error as NeteaseAPIError {
            try expectEqual(error.kind, .unauthorized, "非对象 JSON 不应跳过 HTTP 401 分类：\(body)")
            try expect(error.userMessage.contains("Cookie 无效或已过期"), "非对象 JSON 的 401 用户提示错误")
            try expectEqual(error.httpStatus, 401, "非对象 JSON 的 401 应保留 HTTP 状态")
        }
    }

    MockURLProtocol.state.reset { request in
        respond(request, status: 503, body: "[]")
    }
    do {
        _ = try await client.matchCloudSong(
            cookie: "MUSIC_U=abc",
            userID: 1001,
            cloudSongID: 111,
            targetSongID: 222
        )
        throw expectFailure("非对象 JSON 的写请求 HTTP 503 本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .serverError, "非对象 JSON 的写请求 503 应归类为服务端错误")
        try expect(error.userMessage.contains("匹配结果可能不确定"), "非对象 JSON 的写请求 503 应保留结果不确定提示")
    }

    MockURLProtocol.state.reset { request in
        respond(request, body: "[]")
    }
    do {
        _ = try await client.getAccount(cookie: "MUSIC_U=abc")
        throw expectFailure("HTTP 200 的非对象 JSON 本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .unknownAPIError, "HTTP 200 的非对象 JSON 应归类为未知接口错误")
        try expectEqual(error.userMessage, "网易云接口返回了未识别的错误。", "非对象 JSON 的 200 用户提示错误")
        try expectEqual(error.httpStatus, 200, "非对象 JSON 的 200 应保留 HTTP 状态")
    }
}

func checkRetryPolicy() async throws {
    let attempts = Counter()
    MockURLProtocol.state.reset { request in
        if attempts.increment() == 1 {
            return respond(request, status: 503, body: "busy")
        }
        return respond(request, body: accountJSON)
    }

    let readClient = try makeClient(
        options: NeteaseAPIOptions(maximumReadAttempts: 2, retryDelays: [0, 0])
    )
    let result = try await readClient.getAccount(cookie: "MUSIC_U=abc")
    try expectEqual(result.value?.userID, 1001, "读取请求重试后应成功")
    try expectEqual(attempts.value, 2, "读取请求应在 503 后重试一次")
    try expectEqual(MockURLProtocol.state.recordedRequests().count, 2, "读取请求次数错误")

    MockURLProtocol.state.reset { request in
        respond(request, status: 503, body: #"{"code":503,"message":"busy"}"#)
    }
    let writeClient = try makeClient(
        options: NeteaseAPIOptions(maximumReadAttempts: 3, retryDelays: [0, 0])
    )
    do {
        _ = try await writeClient.matchCloudSong(
            cookie: "MUSIC_U=abc",
            userID: 1001,
            cloudSongID: 111,
            targetSongID: 222
        )
        throw expectFailure("写请求遇到 503 本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .serverError, "写请求 503 错误类型错误")
        try expect(error.userMessage.contains("匹配结果可能不确定"), "写请求服务端错误应提示结果不确定")
    }
    try expectEqual(MockURLProtocol.state.recordedRequests().count, 1, "写请求不得自动重试")
}

func checkFileLogStore() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("netease-checks-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let store = FileLogStore(directoryURL: directory)
    let base = Date(timeIntervalSince1970: 1_700_000_000)
    await store.append(
        LogEntry(
            timestamp: base,
            severity: .information,
            title: "first",
            summary: "第一项",
            technicalDetails: "details-1",
            responseJSON: #"{"ok":true}"#
        )
    )
    await store.append(
        LogEntry(
            timestamp: base.addingTimeInterval(1),
            severity: .warning,
            title: "second",
            summary: "Cookie: raw-secret-value",
            technicalDetails: "details-2"
        )
    )
    await store.append(
        LogEntry(
            timestamp: base.addingTimeInterval(2),
            severity: .error,
            title: "third",
            summary: "第三项",
            technicalDetails: "details-3"
        )
    )

    let recent = await store.recentEntries(limit: 2)
    try expectEqual(recent.count, 2, "读取日志数量错误")
    try expectEqual(recent.first?.title, "third", "最新日志应排在最前")
    try expectEqual(recent.last?.title, "second", "第二条日志顺序错误")
    try expect(recent.last?.summary.contains("raw-secret-value") == false, "日志落盘前应再次脱敏")

    let all = await store.recentEntries(limit: 10)
    try expectEqual(all.count, 3, "应能读取全部测试日志")
    await store.clear()
    let cleared = await store.recentEntries(limit: 10)
    try expect(cleared.isEmpty, "清除日志后应无记录")
}

func checkAuthenticationAndServices() async throws {
    let cloudJSON = #"{"code":200,"count":1,"size":10,"maxSize":100,"data":[{"songId":111,"simpleSong":{"id":222,"name":"晴天"}}]}"#
    let detailJSON = #"{"code":200,"songs":[{"id":186137,"name":"目标歌曲","artists":[{"name":"A"}],"album":{"name":"专辑"},"duration":180000}]}"#
    let matchJSON = #"{"code":200,"matchData":{"songId":111,"simpleSong":{"id":186137,"name":"目标歌曲"}}}"#

    MockURLProtocol.state.reset { request in
        switch URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.percentEncodedPath {
        case "/api/nuser/account/get":
            return respond(request, body: accountJSON)
        case "/api/v1/cloud/get":
            return respond(request, body: cloudJSON)
        case "/api/cloud/get/byids":
            return respond(request, body: cloudJSON)
        case "/api/song/detail/":
            return respond(request, body: detailJSON)
        case "/api/cloud/user/song/match":
            return respond(request, body: matchJSON)
        default:
            return respond(request, status: 404, body: #"{"code":404}"#)
        }
    }

    let client = try makeClient()
    let store = MemoryCookieStore()
    let auth = AuthService(apiClient: client, cookieStore: store)
    let profile = try await auth.login(
        cookie: "Cookie: MUSIC_U=login-cookie; __csrf=csrf-token",
        rememberLogin: true
    )
    try expectEqual(profile.userID, 1001, "登录用户 UID 错误")
    let storedCookie = await store.value()
    try expectEqual(storedCookie, "MUSIC_U=login-cookie; __csrf=csrf-token", "记住登录时应保存规范化后的 Cookie")
    let loggedIn = await auth.isLoggedIn
    try expect(loggedIn, "登录后会话状态应为已登录")

    let drive = CloudDriveService(apiClient: client, authService: auth)
    let page = try await drive.getPage(page: 1, limit: 200)
    try expectEqual(page.songs.first?.songID, 111, "云盘分页服务返回错误")
    let byID = try await drive.getByID(cloudSongID: 111)
    try expectEqual(byID.songID, 111, "云盘按 ID 服务返回错误")

    let songs = SongService(apiClient: client, authService: auth)
    let details = try await songs.getDetails(targetSongID: 186137)
    try expectEqual(details.songID, 186137, "目标歌曲服务返回错误")

    let matches = CloudMatchService(apiClient: client, authService: auth)
    let matched = try await matches.match(userID: 1001, cloudSongID: 111, targetSongID: 186137)
    try expectEqual(matched.updatedSong?.currentMatchedSongID, 186137, "匹配服务返回错误")
    let cancelled = try await matches.cancel(userID: 1001, cloudSongID: 111)
    try expect(cancelled.succeeded, "取消匹配服务应返回成功")

    let lastMatchRequest = try MockURLProtocol.state.recordedRequests().last.unwrap("缺少取消匹配请求")
    try expectEqual(lastMatchRequest.queryItems.first(where: { $0.name == "adjustSongId" })?.value, "0", "取消匹配参数错误")

    try await auth.logout()
    let cookieAfterLogout = await store.value()
    try expect(cookieAfterLogout == nil, "退出登录应删除保存的 Cookie")
    let loggedOut = await auth.isLoggedIn
    try expect(!loggedOut, "退出登录后会话状态应为未登录")

    let restoreStore = MemoryCookieStore(cookie: "MUSIC_U=restore-cookie; __csrf=r")
    let restoreAuth = AuthService(apiClient: client, cookieStore: restoreStore)
    let restored = try await restoreAuth.tryRestore()
    try expectEqual(restored?.userID, 1001, "应能从存储恢复登录状态")
    let restoredState = await restoreAuth.isLoggedIn
    try expect(restoredState, "恢复后会话状态应为已登录")

    let noRememberStore = MemoryCookieStore(cookie: "MUSIC_U=old-cookie")
    let noRememberAuth = AuthService(apiClient: client, cookieStore: noRememberStore)
    _ = try await noRememberAuth.login(cookie: "MUSIC_U=new-cookie", rememberLogin: false)
    let noRememberValue = await noRememberStore.value()
    try expect(noRememberValue == nil, "不记住登录时应删除已保存的 Cookie")
}

func checkInvalidationOnExpiredCookie() async throws {
    MockURLProtocol.state.reset { request in
        switch URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.percentEncodedPath {
        case "/api/nuser/account/get":
            return respond(request, body: accountJSON)
        case "/api/v1/cloud/get":
            return respond(request, body: #"{"code":301,"message":"请先登录"}"#)
        default:
            return respond(request, status: 404, body: #"{"code":404}"#)
        }
    }

    let client = try makeClient()
    let store = MemoryCookieStore()
    let auth = AuthService(apiClient: client, cookieStore: store)
    _ = try await auth.login(cookie: "MUSIC_U=expired-cookie", rememberLogin: true)
    let drive = CloudDriveService(apiClient: client, authService: auth)

    do {
        _ = try await drive.getPage(page: 1)
        throw expectFailure("过期 Cookie 读取云盘本应失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .cookieExpired, "云盘读取应传播 Cookie 过期错误")
    }

    let loggedIn = await auth.isLoggedIn
    try expect(!loggedIn, "Cookie 过期后应清除内存会话")
    let stored = await store.value()
    try expect(stored == nil, "Cookie 过期后应删除持久化会话")
}

func checkStaleSessionInvalidation() async throws {
    MockURLProtocol.state.reset { request in
        respond(request, body: accountJSON)
    }

    let client = try makeClient()
    let store = MemoryCookieStore()
    let auth = AuthService(apiClient: client, cookieStore: store)

    _ = try await auth.login(cookie: "MUSIC_U=first-session", rememberLogin: true)
    let firstSession = try await auth.requiredSession()

    _ = try await auth.login(cookie: "MUSIC_U=second-session", rememberLogin: true)
    let secondSession = try await auth.requiredSession()
    try expect(secondSession.generation > firstSession.generation, "新登录应推进会话代次")
    try expectEqual(secondSession.cookie, "MUSIC_U=second-session", "新登录 Cookie 错误")

    await auth.invalidate(ifGenerationMatches: firstSession.generation)

    let loggedIn = await auth.isLoggedIn
    try expect(loggedIn, "过期请求不应清除已经建立的新会话")
    let currentSession = try await auth.requiredSession()
    try expectEqual(currentSession.generation, secondSession.generation, "会话代次不应被旧失效请求改变")
    try expectEqual(currentSession.cookie, "MUSIC_U=second-session", "当前会话 Cookie 不应被旧失效请求清除")
    let storedCookie = await store.value()
    try expectEqual(storedCookie, "MUSIC_U=second-session", "钥匙串中的新 Cookie 不应被旧失效请求删除")
}

func checkAuthRejectsInvalidAccountPayload() async throws {
    MockURLProtocol.state.reset { request in
        respond(request, body: #"{"code":200,"profile":null}"#)
    }

    let client = try makeClient()
    let store = MemoryCookieStore()
    let auth = AuthService(apiClient: client, cookieStore: store)
    do {
        _ = try await auth.login(cookie: "MUSIC_U=invalid", rememberLogin: true)
        throw expectFailure("没有 profile 的账号响应本应导致登录失败")
    } catch let error as NeteaseAPIError {
        try expectEqual(error.kind, .cookieExpired, "缺少 profile 应判定为 Cookie 失效")
        try expectEqual(error.operation, "GetAccount", "无效账号响应操作名错误")
    }
    let saved = await store.value()
    try expect(saved == nil, "登录失败不应保存 Cookie")
    let loggedIn = await auth.isLoggedIn
    try expect(!loggedIn, "登录失败不应建立会话")
}

extension Optional {
    func unwrap(_ message: String) throws -> Wrapped {
        guard let self else {
            throw CheckFailure(message: message)
        }
        return self
    }
}

// MARK: - Runner

@main
struct CheckRunner {
    static func main() async {
        let tests: [(String, () async throws -> Void)] = [
            ("CookieParser", { try checkCookieParser() }),
            ("SongIDParser", { try checkSongIDParser() }),
            ("DiagnosticSanitizer", { try checkDiagnosticSanitizer() }),
            ("Account + headers + logging", { try await checkAccountAndLogging() }),
            ("Cloud and song parsing", { try await checkCloudAndSongParsing() }),
            ("Match/cancel endpoint", { try await checkMatchEndpoint() }),
            ("API error mapping", { try await checkAPIErrorMapping() }),
            ("Read retry and write safety", { try await checkRetryPolicy() }),
            ("File log store", { try await checkFileLogStore() }),
            ("Auth + services", { try await checkAuthenticationAndServices() }),
            ("Cookie expiry invalidation", { try await checkInvalidationOnExpiredCookie() }),
            ("Stale session invalidation", { try await checkStaleSessionInvalidation() }),
            ("Invalid account payload", { try await checkAuthRejectsInvalidAccountPayload() })
        ]

        var failures: [String] = []
        for (name, test) in tests {
            do {
                try await test()
                print("PASS  \(name)")
            } catch {
                failures.append(name)
                print("FAIL  \(name): \(error)")
            }
        }

        print("")
        if failures.isEmpty {
            print("All \(tests.count) checks passed.")
        } else {
            print("\(failures.count) of \(tests.count) checks failed: \(failures.joined(separator: ", "))")
            exit(1)
        }
    }
}
