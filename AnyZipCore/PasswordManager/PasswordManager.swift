import Foundation
import Security

public final class PasswordManager: Sendable {
    public static let shared = PasswordManager()

    private let service = "com.anyzip.archive-passwords"

    private init() {}

    public func savePassword(_ password: String, for archiveName: String) {
        let key = normalizeKey(archiveName)

        // Delete existing entry if any
        deletePassword(for: archiveName)

        guard let data = password.data(using: .utf8) else { return }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked,
        ]

        SecItemAdd(query as CFDictionary, nil)
    }

    public func loadPassword(for archiveName: String) -> String? {
        let key = normalizeKey(archiveName)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func deletePassword(for archiveName: String) {
        let key = normalizeKey(archiveName)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]

        SecItemDelete(query as CFDictionary)
    }

    public func hasPassword(for archiveName: String) -> Bool {
        loadPassword(for: archiveName) != nil
    }

    private func normalizeKey(_ name: String) -> String {
        (name as NSString).lastPathComponent
    }
}
