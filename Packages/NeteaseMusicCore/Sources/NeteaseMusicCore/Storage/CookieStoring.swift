import Foundation

public protocol CookieStoring: Sendable {
    func save(cookie: String) async throws
    func load() async throws -> String?
    func delete() async throws
}
