// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

protocol KeychainServiceProtocol: AnyObject {

    func readToken() throws -> String?
    func saveToken(_ token: String) throws
    func deleteToken() throws

}
