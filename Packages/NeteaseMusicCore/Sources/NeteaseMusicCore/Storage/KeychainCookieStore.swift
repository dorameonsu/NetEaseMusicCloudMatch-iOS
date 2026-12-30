import Foundation
import Security

public struct KeychainError: Error, LocalizedError, Equatable, Sendable {
    public let status: OSStatus
    public let operation: String

    public init(status: OSStatus, operation: String) {
        self.status = status
        self.operation = operation
    }

    public var errorDescription: String? {
        "无法访问 iOS 钥匙串（\(operation)，状态码 \(status)）。"
    }
}

public struct KeychainCookieStore: CookieStoring, Sendable {
    public static let defaultService = "NeteaseMusicCloudMatch.Session.v1"
    public static let defaultAccount = "netease-cookie"

    private let service: String
    private let account: String

    public init(
        service: String = KeychainCookieStore.defaultService,
        account: String = KeychainCookieStore.defaultAccount
    ) {
        self.service = service
        self.account = account
    }

    public func save(cookie: String) async throws {
        guard let data = cookie.data(using: .utf8) else {
            throw KeychainError(status: errSecParam, operation: "编码登录凭证")
        }

        let query = baseQuery()
        let deleteStatus = SecItemDelete(query as CFDictionary)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            throw KeychainError(status: deleteStatus, operation: "替换已保存凭证")
        }

        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError(status: status, operation: "保存凭证")
        }
    }

    public func load() async throws -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError(status: status, operation: "读取凭证")
        }
        guard let data = result as? Data, let cookie = String(data: data, encoding: .utf8) else {
            throw KeychainError(status: errSecDecode, operation: "解码凭证")
        }
        return cookie
    }

    public func delete() async throws {
        let status = SecItemDelete(baseQuery() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status, operation: "删除凭证")
        }
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
