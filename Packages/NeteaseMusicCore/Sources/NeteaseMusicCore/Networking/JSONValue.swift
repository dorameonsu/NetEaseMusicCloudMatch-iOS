import CoreFoundation
import Foundation

enum JSONValue {
    static func string(_ value: Any?) -> String? {
        guard let value, !(value is NSNull) else {
            return nil
        }

        if let string = value as? String {
            return string
        }

        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return number.boolValue ? "true" : "false"
            }
            return number.stringValue
        }

        return nil
    }

    static func int64(_ value: Any?) -> Int64? {
        guard let value, !(value is NSNull) else {
            return nil
        }

        if let string = value as? String {
            return Int64(string.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return nil
            }
            return Int64(number.stringValue)
        }

        return nil
    }

    static func int32(_ value: Any?) -> Int? {
        guard let number = int64(value),
              number >= Int64(Int32.min),
              number <= Int64(Int32.max) else {
            return nil
        }
        return Int(number)
    }

    static func url(_ value: Any?) -> URL? {
        guard let text = string(value), let url = URL(string: text) else {
            return nil
        }

        let scheme = url.scheme?.lowercased()
        guard scheme == "http" || scheme == "https", url.host != nil else {
            return nil
        }
        return url
    }
}

extension Dictionary where Key == String, Value == Any {
    func flexibleString(_ key: String) -> String? {
        JSONValue.string(self[key])
    }

    func flexibleInt64(_ key: String) -> Int64? {
        JSONValue.int64(self[key])
    }

    func flexibleInt32(_ key: String) -> Int? {
        JSONValue.int32(self[key])
    }

    func flexibleURL(_ key: String) -> URL? {
        JSONValue.url(self[key])
    }

    func flexibleObject(_ key: String) -> [String: Any]? {
        self[key] as? [String: Any]
    }

    func flexibleArray(_ key: String) -> [Any]? {
        self[key] as? [Any]
    }
}
