// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

final class GitHubService {

    // MARK: - Nested types
    private struct GraphQLBody: Encodable {
        let query: String
        let variables: [String: String]
    }

    private struct MergeBody: Encodable {
        let sha: String
        let mergeMethod: String
    }

    // MARK: - Properties
    private let session: URLSession

    // MARK: - Init/Deinit
    init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
    }

    // MARK: - Private methods
    private func reviewStatus(
        for request: GitHubPullRequestDTO,
        token: String
    ) async throws -> (status: PullRequestStatus, approvedAt: Date?) {
        let decision = request.resolvedStatus
        if let decision, decision != .approved {
            return (decision, nil)
        }

        var reviews = request.latestOpinionatedReviews
        var status = decision ?? .open
        var approvedAt: Date?
        var visitedCursors: Set<String> = []
        while let page = reviews {
            try Task.checkCancellation()
            if decision == nil {
                switch page.status {
                case .changesRequested:
                    return (.changesRequested, nil)
                case .approved:
                    status = .approved
                case .open:
                    break
                }
            }
            if let date = page.latestApprovalAt {
                approvedAt = max(approvedAt ?? date, date)
            }

            guard page.pageInfo.hasNextPage else {
                break
            }
            guard let cursor = page.pageInfo.endCursor, visitedCursors.insert(cursor).inserted else {
                throw GitHubServiceError.invalidResponse
            }
            let response = try await execute(
                GitHubQuery.additionalReviews,
                variables: ["id": request.id, "cursor": cursor],
                token: token,
                as: GitHubReviewResponseDTO.self
            )
            reviews = response.node?.latestOpinionatedReviews
        }
        return (status, approvedAt)
    }

    private func changeRequests(for request: GitHubPullRequestDTO, token: String) async throws -> [PullRequestChangeRequest] {
        var connection = request.changeRequests
        var results: [PullRequestChangeRequest] = []
        var visitedCursors: Set<String> = []

        while let page = connection {
            try Task.checkCancellation()
            let reviews = (page.nodes ?? [])
                .compactMap { $0?.convertToPlain() }
            results.append(contentsOf: reviews)

            guard page.pageInfo.hasNextPage else {
                break
            }
            guard let cursor = page.pageInfo.endCursor, visitedCursors.insert(cursor).inserted else {
                throw GitHubServiceError.invalidResponse
            }
            let response = try await execute(
                GitHubQuery.additionalChangeRequests,
                variables: ["id": request.id, "cursor": cursor],
                token: token,
                as: GitHubChangeRequestsResponseDTO.self
            )
            connection = response.node?.changeRequests
        }
        return results
    }

    private func execute<Response: Decodable>(
        _ query: String,
        variables: [String: String] = [:],
        token: String,
        as type: Response.Type
    ) async throws -> Response {
        guard let endpoint = URL(string: Constants.apiURL)?.appending(path: "graphql") else {
            throw GitHubServiceError.invalidResponse
        }
        var request = makeRequest(url: endpoint, method: "POST", token: token)
        request.httpBody = try JSONEncoder().encode(GraphQLBody(query: query, variables: variables))
        let (data, response) = try await send(request)
        switch response.statusCode {
        case 200:
            break
        case 403:
            throw GitHubServiceError.accessDenied
        default:
            throw GitHubServiceError.invalidResponse
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let envelope = try? decoder.decode(GitHubResponseDTO<Response>.self, from: data) else {
            if isRateLimited(response, data: data) {
                throw rateLimitError(response)
            }
            throw GitHubServiceError.invalidResponse
        }
        let errors = envelope.errors
        if !errors.isEmpty {
            if errors.contains(where: { $0.type == "RATE_LIMITED" }) || isRateLimited(response, data: data) {
                throw rateLimitError(response)
            }
            if errors.contains(where: { $0.type == "FORBIDDEN" }) {
                throw GitHubServiceError.accessDenied
            }
            throw GitHubServiceError.invalidResponse
        }
        guard let result = envelope.data else {
            throw GitHubServiceError.invalidResponse
        }
        return result
    }

    private func makeRequest(url: URL, method: String, token: String) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: Constants.requestTimeout)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(CommonConstants.appName, forHTTPHeaderField: "User-Agent")
        return request
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            try Task.checkCancellation()
            throw GitHubServiceError.networkUnavailable
        }
        guard let response = response as? HTTPURLResponse else {
            throw GitHubServiceError.invalidResponse
        }
        switch response.statusCode {
        case 401:
            throw GitHubServiceError.unauthorized
        case 403, 422:
            if isRateLimited(response, data: data) {
                throw rateLimitError(response)
            }
        case 429:
            throw rateLimitError(response)
        case 500...599:
            throw GitHubServiceError.unavailable
        default:
            break
        }
        return (data, response)
    }

    private func isRateLimited(_ response: HTTPURLResponse, data: Data) -> Bool {
        response.value(forHTTPHeaderField: "Retry-After") != nil ||
            response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" ||
            String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("rate limit")
    }

    private func rateLimitError(_ response: HTTPURLResponse) -> GitHubServiceError {
        let now = Date()
        if let retryHeader = response.value(forHTTPHeaderField: "Retry-After"),
           let retryDelay = TimeInterval(retryHeader), retryDelay.isFinite, retryDelay > .zero {
            return .rateLimited(until: now.addingTimeInterval(retryDelay))
        }
        if response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0",
           let resetHeader = response.value(forHTTPHeaderField: "X-RateLimit-Reset"),
           let resetTime = TimeInterval(resetHeader), resetTime.isFinite {
            let resetDate = Date(timeIntervalSince1970: resetTime)
            if resetDate > now {
                return .rateLimited(until: resetDate)
            }
        }
        return .rateLimited(until: now.addingTimeInterval(Constants.defaultRateLimitDelay))
    }

}

// MARK: - GitHubServiceProtocol
extension GitHubService: GitHubServiceProtocol {

    func authenticatedLogin(token: String) async throws -> String {
        let response = try await execute(GitHubQuery.viewer, token: token, as: GitHubViewerResponseDTO.self)
        return response.viewer.login
    }

    func merge(_ request: PullRequest, token: String) async throws {
        let path = "repos/\(request.repository)/pulls/\(request.number)/merge"
        guard !request.headRefOid.isEmpty,
              let endpoint = URL(string: Constants.apiURL)?.appending(path: path) else {
            throw GitHubServiceError.invalidResponse
        }
        var urlRequest = makeRequest(url: endpoint, method: "PUT", token: token)
        urlRequest.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        urlRequest.setValue(Constants.restAPIVersion, forHTTPHeaderField: "X-GitHub-Api-Version")
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        urlRequest.httpBody = try encoder.encode(MergeBody(sha: request.headRefOid, mergeMethod: request.mergeMethod.lowercased()))

        let (data, response) = try await send(urlRequest)
        let result = try? JSONDecoder().decode(GitHubMergeResponseDTO.self, from: data)
        let message = result?.message
        switch response.statusCode {
        case 200 where result?.merged == true:
            return
        case 409:
            throw GitHubServiceError.mergeHeadChanged
        case 404:
            throw GitHubServiceError.mergeAccessDenied(repository: request.repository)
        case 403 where message == nil || message == "Forbidden" || message?.hasPrefix("Resource not accessible by ") == true:
            throw GitHubServiceError.mergeAccessDenied(repository: request.repository)
        case 200 where result?.merged == false,
             403, 405, 422:
            if let message, !message.isEmpty {
                throw GitHubServiceError.mergeRejected(message)
            }
            throw GitHubServiceError.mergeUnavailable
        default:
            throw GitHubServiceError.invalidResponse
        }
    }

    func openPullRequests(token: String) async throws -> [PullRequest] {
        var cursor: String?
        var requests: [PullRequest] = []
        var seenIDs: Set<String> = []

        repeat {
            try Task.checkCancellation()
            var variables: [String: String] = [:]
            variables["cursor"] = cursor
            let response = try await execute(
                GitHubQuery.openPullRequests,
                variables: variables,
                token: token,
                as: GitHubPullRequestsResponseDTO.self
            )
            let connection = response.viewer.pullRequests
            for request in connection.nodes.compactMap({ $0 }) {
                guard request.state == "OPEN", request.viewerDidAuthor, seenIDs.insert(request.id).inserted else {
                    continue
                }
                try Task.checkCancellation()
                let review = try await reviewStatus(for: request, token: token)
                let changeRequests = try await changeRequests(for: request, token: token)
                let pullRequest = request.convertToPlain(
                    status: review.status,
                    approvedAt: review.approvedAt,
                    changeRequests: changeRequests
                )
                requests.append(pullRequest)
            }
            let pageInfo = connection.pageInfo
            guard pageInfo.hasNextPage else {
                break
            }
            guard let nextCursor = pageInfo.endCursor, nextCursor != cursor else {
                throw GitHubServiceError.invalidResponse
            }
            cursor = nextCursor
        } while cursor != nil

        return requests
    }

}

private enum Constants {
    static let apiURL = "https://api.github.com"
    static let restAPIVersion = "2026-03-10"
    static let requestTimeout: TimeInterval = 30
    static let defaultRateLimitDelay: TimeInterval = 60
}
