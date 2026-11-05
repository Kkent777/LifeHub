import Foundation
import Security

// Use Keychain so personal credentials are not stored alongside preferences and item records.
struct AIPlannerCredentials {
    var service = "com.chenglin.LifeHub.AIPlanner"
    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: "gemini-api-key"
        ]
    }
    func read() throws -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
            let value = String(data: data, encoding: .utf8)
        else { throw credentialError }
        return value
    }
    func save(_ key: String) throws {
        let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= AIPlannerConfiguration.maximumAPIKeyLength,
            !value.contains(where: { $0.isNewline })
        else {
            throw ItemError(message: "Enter a valid personal API key.")
        }
        let values = [kSecValueData as String: Data(value.utf8)]
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            var request = query.merging(values) { _, new in new }
            request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(request as CFDictionary, nil) == errSecSuccess else { throw credentialError }
        } else if status != errSecSuccess {
            throw credentialError
        }
    }
    func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw credentialError }
    }
    private var credentialError: ItemError {
        ItemError(message: "Couldn’t access the saved API key. Unlock your device and try again.")
    }
}
