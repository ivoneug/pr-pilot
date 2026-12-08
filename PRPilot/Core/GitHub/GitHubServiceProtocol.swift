// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

protocol GitHubServiceProtocol: AnyObject {

    func authenticatedLogin(token: String) async throws -> String
    func merge(_ request: PullRequest, token: String) async throws
    func openPullRequests(token: String) async throws -> [PullRequest]

}

enum GitHubServiceError: Error, Equatable {

    case unauthorized
    case accessDenied
    case rateLimited(until: Date)
    case networkUnavailable
    case unavailable
    case mergeAccessDenied(repository: String)
    case mergeHeadChanged
    case mergeUnavailable
    case mergeRejected(String)
    case invalidResponse

}
