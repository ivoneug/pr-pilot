// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@testable import PRPilot

import Foundation
import XCTest

final class GitHubServiceTests: XCTestCase {

    // MARK: - Internal methods
    func testLoadsAuthoredOpenPullRequestsFromViewerAcrossRepositories() async throws {
        let service = makeService { request in
            let body = try Self.body(of: request)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-token")
            if body.query.contains("AuthenticatedViewer") {
                return .success(#"{"data":{"viewer":{"login":"octocat"}}}"#)
            }
            if body.query.contains("AdditionalReviews"), body.variables["id"] == "first" {
                XCTAssertEqual(body.variables, ["id": "first", "cursor": "more-approvals"])
                return .success(#"""
                {"data":{"node":{"latestOpinionatedReviews":{
                  "nodes":[{"state":"APPROVED","submittedAt":"2026-12-01T10:00:00Z"}],"pageInfo":{"hasNextPage":false}
                }}}}
                """#)
            }
            if body.query.contains("AdditionalReviews") {
                XCTAssertEqual(body.variables, ["id": "second", "cursor": "more-reviews"])
                return .success(#"""
                {"data":{"node":{"latestOpinionatedReviews":{
                  "nodes":[{"state":"CHANGES_REQUESTED"}],"pageInfo":{"hasNextPage":false}
                }}}}
                """#)
            }
            if body.query.contains("AdditionalChangeRequests") {
                XCTAssertEqual(body.variables, ["id": "second", "cursor": "more-change-requests"])
                return .success(#"""
                {"data":{"node":{"changeRequests":{
                  "nodes":[{"id":"second-review","submittedAt":"2026-12-02T10:00:00Z"}],"pageInfo":{"hasNextPage":false}
                }}}}
                """#)
            }
            XCTAssertTrue(body.query.contains("reviews(first: 20, states: [CHANGES_REQUESTED])"))
            XCTAssertTrue(body.query.contains("viewer {"))
            XCTAssertTrue(body.query.contains("pullRequests(states: [OPEN]"))
            if body.variables.isEmpty {
                let nodes = [Self.firstPullRequest, Self.closedPullRequest, Self.otherAuthorsPullRequest]
                return .success(Self.pullRequestsPage(nodes, cursor: "more-results"))
            }
            XCTAssertEqual(body.variables, ["cursor": "more-results"])
            return .success(Self.pullRequestsPage([Self.firstPullRequest, Self.secondPullRequest, Self.thirdPullRequest], cursor: nil))
        }

        let login = try await service.authenticatedLogin(token: "fixture-token")
        let requests = try await service.openPullRequests(token: "fixture-token")
        let snapshot = PullRequestSnapshot(pullRequests: requests, updatedAt: Date())

        XCTAssertEqual(login, "octocat")
        XCTAssertEqual(requests.map(\.id), ["first", "second", "third"])
        let second = try XCTUnwrap(requests.first { $0.id == "second" })
        XCTAssertEqual(second.changeRequests.map(\.id), ["first-review", "second-review"])
        XCTAssertEqual(second.statusSince?.ISO8601Format(), "2026-12-02T10:00:00Z")
        XCTAssertEqual(requests.first?.statusSince?.ISO8601Format(), "2026-12-01T10:00:00Z")
        XCTAssertEqual(requests.last?.statusSince?.ISO8601Format(), "2026-12-03T08:00:00Z")
        XCTAssertEqual(snapshot.summary.total, 3)
        XCTAssertEqual(snapshot.summary.count(for: .open), 1)
        XCTAssertEqual(snapshot.summary.count(for: .changesRequested), 1)
        XCTAssertEqual(snapshot.summary.count(for: .approved), 1)
        XCTAssertEqual(snapshot.groups.map(\.repository), ["owner/app", "team/internal-tools"])
        XCTAssertEqual(snapshot.groups.first?.pullRequests.map(\.id), ["third", "first"])
        XCTAssertEqual(snapshot.groups.first?.pullRequests.first?.isDraft, true)
    }

    func testMergeUsesReviewedHeadAndRepositoryMethod() async throws {
        let service = makeService { request in
            if request.url?.path == "/graphql" {
                return .success(Self.pullRequestsPage([Self.newPullRequest], cursor: nil))
            }
            XCTAssertEqual(request.url?.absoluteString, "https://api.github.com/repos/owner/app/pulls/6/merge")
            XCTAssertEqual(request.httpMethod, "PUT")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-token")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/vnd.github+json")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-GitHub-Api-Version"), "2026-03-10")
            let body = try JSONDecoder().decode([String: String].self, from: Self.bodyData(of: request))
            XCTAssertEqual(body, ["sha": "fixture-head", "merge_method": "squash"])
            return .success(#"{"sha":"merged-commit","merged":true,"message":"Pull Request successfully merged"}"#)
        }
        let requests = try await service.openPullRequests(token: "fixture-token")
        try await service.merge(XCTUnwrap(requests.first), token: "fixture-token")
    }

    func testMergeReportsTokenAccessDenied() async throws {
        try await assertMergeFailure(
            FixtureResponse(
                code: 403,
                headers: ["X-Accepted-GitHub-Permissions": "contents=write"],
                body: #"{"message":"Resource not accessible by personal access token"}"#
            ),
            expected: .mergeAccessDenied(repository: "owner/app")
        )
    }

    func testMergeReportsChangedHeadAndPreservesGitHubRejection() async throws {
        try await assertMergeFailure(
            FixtureResponse(code: 409, headers: [:], body: #"{"message":"Head branch was modified"}"#),
            expected: .mergeHeadChanged
        )
        try await assertMergeFailure(
            FixtureResponse(code: 405, headers: [:], body: #"{"message":"Required status check is pending"}"#),
            expected: .mergeRejected("Required status check is pending")
        )
        try await assertMergeFailure(
            .success(#"{"merged":false,"message":"Pull request is not mergeable"}"#),
            expected: .mergeRejected("Pull request is not mergeable")
        )
    }

    func testNewPullRequestUsesCreationDateForOpenStatus() async throws {
        let service = makeService { _ in
            .success(Self.pullRequestsPage([Self.newPullRequest], cursor: nil))
        }

        let requests = try await service.openPullRequests(token: "fixture-token")

        XCTAssertEqual(requests.first?.status, .open)
        XCTAssertEqual(requests.first?.statusSince?.ISO8601Format(), "2026-12-04T08:00:00Z")
    }

    func testRateLimitIsReportedEvenWhenGraphQLReturnsHTTP200() async {
        let service = makeService { _ in
            FixtureResponse(
                code: 200,
                headers: ["Retry-After": "120"],
                body: #"{"data":{"viewer":null},"errors":[{"type":"RATE_LIMITED","message":"Rate limit exceeded"}]}"#
            )
        }

        do {
            _ = try await service.openPullRequests(token: "fixture-token")
            XCTFail("Expected a rate limit error")
        } catch GitHubServiceError.rateLimited(let until) {
            XCTAssertGreaterThan(until.timeIntervalSinceNow, 110)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Private methods
    private func assertMergeFailure(_ fixture: FixtureResponse, expected: GitHubServiceError) async throws {
        let service = makeService { request in
            if request.url?.path == "/graphql" {
                return .success(Self.pullRequestsPage([Self.newPullRequest], cursor: nil))
            }
            return fixture
        }
        let requests = try await service.openPullRequests(token: "fixture-token")
        let request = try XCTUnwrap(requests.first)
        do {
            try await service.merge(request, token: "fixture-token")
            XCTFail("Expected a merge error")
        } catch let error as GitHubServiceError {
            XCTAssertEqual(error, expected)
        }
    }

    private func makeService(handler: @escaping (URLRequest) throws -> FixtureResponse) -> GitHubService {
        GitHubURLProtocol.handler = handler
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GitHubURLProtocol.self]
        return GitHubService(session: URLSession(configuration: config))
    }

    private static func body(of request: URLRequest) throws -> GraphQLBody {
        try JSONDecoder().decode(GraphQLBody.self, from: bodyData(of: request))
    }

    private static func bodyData(of request: URLRequest) throws -> Data {
        if let data = request.httpBody {
            return data
        }
        let stream = try XCTUnwrap(request.httpBodyStream)
        stream.open()
        defer { stream.close() }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else {
                break
            }
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }

    private static func pullRequestsPage(_ nodes: [String], cursor: String?) -> String {
        let cursorJSON = cursor.map { "\"\($0)\"" } ?? "null"
        return """
        {"data":{"viewer":{"pullRequests":{
          "nodes":[\(nodes.joined(separator: ","))],
          "pageInfo":{"endCursor":\(cursorJSON),"hasNextPage":\(cursor != nil)}
        }}}}
        """
    }

    private static let firstPullRequest = #"""
    {
      "id":"first","number":1,"title":"Fix title","url":"https://github.com/owner/app/pull/1","state":"OPEN",
      "headRefOid":"fixture-head","repository":{"viewerDefaultMergeMethod":"SQUASH","nameWithOwner":"owner/app"},
      "createdAt":"2026-11-30T08:00:00Z","updatedAt":"2026-12-01T12:00:00Z",
      "viewerDidAuthor":true,"isDraft":false,"reviewDecision":"APPROVED","latestOpinionatedReviews":{
        "nodes":[{"state":"APPROVED","submittedAt":"2026-12-01T09:00:00Z"}],
        "pageInfo":{"endCursor":"more-approvals","hasNextPage":true}
      }
    }
    """#

    private static let secondPullRequest = #"""
    {
      "id":"second","number":2,"title":"Update tooling","url":"https://github.com/team/internal-tools/pull/2","state":"OPEN",
      "headRefOid":"fixture-head","repository":{"viewerDefaultMergeMethod":"SQUASH","nameWithOwner":"team/internal-tools"},
      "createdAt":"2026-11-30T08:00:00Z","updatedAt":"2026-12-02T11:00:00Z",
      "viewerDidAuthor":true,"isDraft":false,"reviewDecision":null,"latestOpinionatedReviews":{
        "nodes":[{"state":"APPROVED"},{"state":"DISMISSED"}],"pageInfo":{"endCursor":"more-reviews","hasNextPage":true}
      },
      "changeRequests":{
        "nodes":[{"id":"first-review","submittedAt":"2026-12-01T10:00:00Z"}],
        "pageInfo":{"endCursor":"more-change-requests","hasNextPage":true}
      }
    }
    """#

    private static let thirdPullRequest = #"""
    {
      "id":"third","number":3,"title":"Work in progress","url":"https://github.com/owner/app/pull/3","state":"OPEN",
      "headRefOid":"fixture-head","repository":{"viewerDefaultMergeMethod":"SQUASH","nameWithOwner":"owner/app"},
      "createdAt":"2026-11-30T08:00:00Z","updatedAt":"2026-12-03T10:00:00Z",
      "viewerDidAuthor":true,"isDraft":true,"reviewDecision":"REVIEW_REQUIRED","latestOpinionatedReviews":null,
      "openStatusEvents":{"nodes":[{"createdAt":"2026-12-03T08:00:00Z"}]}
    }
    """#

    private static let newPullRequest = #"""
    {
      "id":"new","number":6,"title":"New PR","url":"https://github.com/owner/app/pull/6","state":"OPEN",
      "headRefOid":"fixture-head","repository":{"viewerDefaultMergeMethod":"SQUASH","nameWithOwner":"owner/app"},
      "createdAt":"2026-12-04T08:00:00Z","updatedAt":"2026-12-04T09:00:00Z",
      "viewerDidAuthor":true,"isDraft":false,"reviewDecision":"REVIEW_REQUIRED","openStatusEvents":{"nodes":[]}
    }
    """#

    private static let closedPullRequest = #"""
    {
      "id":"closed","number":4,"title":"Already merged","url":"https://github.com/team/internal-tools/pull/4","state":"MERGED",
      "headRefOid":"fixture-head","repository":{"viewerDefaultMergeMethod":"SQUASH","nameWithOwner":"team/internal-tools"},
      "createdAt":"2026-11-30T08:00:00Z","updatedAt":"2026-12-02T11:00:00Z",
      "viewerDidAuthor":true,"isDraft":false,"reviewDecision":"APPROVED","latestOpinionatedReviews":null
    }
    """#

    private static let otherAuthorsPullRequest = #"""
    {
      "id":"other","number":5,"title":"Opened by another user","url":"https://github.com/team/internal-tools/pull/5","state":"OPEN",
      "headRefOid":"fixture-head","repository":{"viewerDefaultMergeMethod":"SQUASH","nameWithOwner":"team/internal-tools"},
      "createdAt":"2026-11-30T08:00:00Z","updatedAt":"2026-12-02T11:00:00Z",
      "viewerDidAuthor":false,"isDraft":false,"reviewDecision":null,"latestOpinionatedReviews":null
    }
    """#

}

private struct GraphQLBody: Decodable {
    let query: String
    let variables: [String: String]
}

private struct FixtureResponse {
    let code: Int
    let headers: [String: String]
    let body: String

    static func success(_ body: String) -> Self {
        FixtureResponse(code: 200, headers: [:], body: body)
    }
}

private final class GitHubURLProtocol: URLProtocol {

    static var handler: ((URLRequest) throws -> FixtureResponse)?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        do {
            let handler = try XCTUnwrap(Self.handler)
            let fixture = try handler(request)
            let url = try XCTUnwrap(request.url)
            let response = try XCTUnwrap(
                HTTPURLResponse(url: url, statusCode: fixture.code, httpVersion: nil, headerFields: fixture.headers)
            )
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(fixture.body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

}
