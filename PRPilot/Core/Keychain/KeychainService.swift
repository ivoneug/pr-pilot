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

    func readToken() throws -> String? {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data, let token = String(data: data, encoding: .utf8) else {
            throw KeychainError.unavailable
        }
        return token
    }

    func saveToken(_ token: String) throws {
        let data = Data(token.utf8)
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

    func deleteToken() throws {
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
