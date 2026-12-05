// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation
import Security

final class KeychainService {

    // MARK: - Computed properties
    private var item: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Constants.service,
            kSecAttrAccount as String: Constants.account
        ]
    }

}

// MARK: - KeychainServiceProtocol
extension KeychainService: KeychainServiceProtocol {

    func readCredentials() throws -> [GitHubCredential] {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return []
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError.unavailable
        }
        return try Self.decodeCredentials(data)
    }

    static func decodeCredentials(_ data: Data) throws -> [GitHubCredential] {
        // Earlier versions stored a single UTF-8 token in this item.
        if !data.starts(with: Data("bplist00".utf8)), let token = String(data: data, encoding: .utf8), !token.isEmpty {
            return [GitHubCredential(id: UUID(), token: token, name: "")]
        }
        guard let credentials = try? PropertyListDecoder().decode([GitHubCredential].self, from: data) else {
            throw KeychainError.unavailable
        }
        return credentials
    }

    func saveCredentials(_ credentials: [GitHubCredential]) throws {
        if credentials.isEmpty {
            try deleteItem()
            return
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(credentials)
        let attributes = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw KeychainError.unavailable
        }

        var query = item
        query[kSecValueData as String] = data
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else {
            throw KeychainError.unavailable
        }
    }

    private func deleteItem() throws {
        let status = SecItemDelete(item as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unavailable
        }
    }

}

enum KeychainError: Error {
    case unavailable
}

private enum Constants {
    static let service = "dev.ivon.PRPilot.github.com"
    static let account = "access-token"
}
