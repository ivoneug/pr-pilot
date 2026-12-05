// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

struct GitHubCredential: Codable, Equatable {

    let id: UUID
    let token: String
    let name: String

}

protocol KeychainServiceProtocol: AnyObject {

    func readCredentials() throws -> [GitHubCredential]
    func saveCredentials(_ credentials: [GitHubCredential]) throws

}
