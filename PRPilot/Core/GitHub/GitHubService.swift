// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Foundation

final class GitHubService {

    // MARK: - Nested types
    private struct RequestBody: Encodable {
        let query: String
        let variables: [String: String]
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
        guard let endpoint = URL(string: Constants.endpoint) else {
            throw GitHubServiceError.invalidResponse
        }
        var request = URLRequest(url: endpoint, timeoutInterval: Constants.requestTimeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(CommonConstants.appName, forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONEncoder().encode(RequestBody(query: query, variables: variables))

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
        case 200:
            break
        case 401:
            throw GitHubServiceError.unauthorized
        case 403, 429:
            if response.statusCode == 429 || isRateLimited(response, data: data) {
                throw rateLimitError(response)
            }
            throw GitHubServiceError.accessDenied
        case 500...599:
            throw GitHubServiceError.unavailable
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
            if query == GitHubQuery.mergePullRequest, let message = errors.first?.message {
                throw GitHubServiceError.mergeRejected(message)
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
        let response = try await execute(
            GitHubQuery.mergePullRequest,
            variables: ["id": request.id, "head": request.headRefOid, "method": request.mergeMethod],
            token: token,
            as: GitHubMergeResponseDTO.self
        )
        let merged = response.mergePullRequest.pullRequest
        guard merged.id == request.id, merged.merged else {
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
    static let endpoint = "https://api.github.com/graphql"
    static let requestTimeout: TimeInterval = 30
    static let defaultRateLimitDelay: TimeInterval = 60
}
