// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@testable import PRPilot

import Combine
import Foundation
import XCTest

final class PullRequestsProviderTests: XCTestCase {

    @MainActor
    func testConnectValidatesAndStoresTokenBeforeLoadingPullRequests() async {
        let keychain = TestKeychain(token: nil)
        let github = TestGitHubService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: keychain,
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }
        provider.start()

        provider.connect(token: " saved-token\n", name: "", replacing: nil)
        await wait(for: provider) { $0.snapshot != nil && !$0.isRefreshing }

        XCTAssertEqual(keychain.credentials.first?.token, "saved-token")
        XCTAssertEqual(provider.state.connections.first?.login, "octocat")
        XCTAssertTrue(provider.state.hasCredential)
        XCTAssertEqual(github.queries, 1)
    }

    @MainActor
    func testRefreshKeepsLastSnapshotOnFailureAndRecoversOnNextPoll() async throws {
        let keychain = TestKeychain(token: "saved-token")
        let github = TestGitHubService()
        let timers = TestTimerScheduler()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: keychain,
            timerScheduler: timers,
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }

        provider.start()
        await wait(for: provider) { $0.snapshot != nil && !$0.isRefreshing }
        let successful = try XCTUnwrap(provider.state.snapshot)

        github.refreshResult = .failure(.networkUnavailable)
        timers.fire()
        await wait(for: provider) { $0.refreshError != nil && !$0.isRefreshing }
        XCTAssertEqual(provider.state.refreshError, .github(.networkUnavailable))
        XCTAssertEqual(provider.state.snapshot, successful)

        github.refreshResult = .success([])
        timers.fire()
        await wait(for: provider) { $0.refreshError == nil && !$0.isRefreshing }
        XCTAssertEqual(provider.state.connections.first?.login, "octocat")
        XCTAssertEqual(github.queries, 3)
        XCTAssertEqual(timers.interval, 60)
    }

    @MainActor
    func testRejectedTokenDoesNotReplaceCurrentAccountAndDisconnectClearsState() async throws {
        let keychain = TestKeychain(token: "saved-token")
        let github = TestGitHubService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: keychain,
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }
        provider.start()
        await wait(for: provider) { $0.snapshot != nil && !$0.isRefreshing }

        let id = try XCTUnwrap(provider.state.connections.first?.id)
        provider.connect(token: "invalid-token", name: "", replacing: id)
        await wait(for: provider) { $0.connectionError != nil && !$0.isConnecting }

        XCTAssertEqual(provider.state.connectionError, .github(.unauthorized))
        XCTAssertEqual(keychain.credentials.first?.token, "saved-token")
        XCTAssertEqual(provider.state.connections.first?.login, "octocat")
        XCTAssertNotNil(provider.state.snapshot)

        provider.disconnect(id: id)
        XCTAssertNil(keychain.credentials.first?.token)
        XCTAssertEqual(provider.state, PullRequestMonitoringState())
    }

    @MainActor
    func testMergeChecksCurrentSnapshotAndRemovesMergedRequestWhenRefreshFails() async throws {
        let github = TestGitHubService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: TestKeychain(token: "saved-token"),
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }
        let approved = try pullRequest(1, status: .approved, changeRequests: [])
        let open = try pullRequest(2, status: .open, changeRequests: [])
        let draft = try pullRequest(3, status: .approved, isDraft: true, changeRequests: [])
        let red = try pullRequest(4, status: .changesRequested, changeRequests: [])
        github.refreshResult = .success([approved, open, draft, red])
        provider.start()
        await wait(for: provider) { $0.snapshot != nil && !$0.isRefreshing }
        for request in [open, draft, red, try pullRequest(5, status: .approved, changeRequests: [])] {
            do {
                try await provider.merge(request)
                XCTFail("Expected ineligible request to be rejected")
            } catch GitHubServiceError.mergeRejected {
                XCTAssertTrue(github.mergedRequests.isEmpty)
            }
        }
        github.refreshResult = .failure(.networkUnavailable)
        try await provider.merge(approved)
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(github.mergedRequests, [approved])
        XCTAssertEqual(provider.state.snapshot?.summary.total, 3)
        XCTAssertEqual(provider.state.snapshot?.summary.count(for: .approved), 1)
    }

    @MainActor
    func testRateLimitPreventsManualAndAutomaticRetries() async {
        let github = TestGitHubService()
        let keychain = TestKeychain(token: "saved-token")
        let timers = TestTimerScheduler()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: keychain,
            timerScheduler: timers,
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }
        let until = Date().addingTimeInterval(120)
        github.refreshResult = .failure(.rateLimited(until: until))

        provider.start()
        await wait(for: provider) { $0.refreshError != nil && !$0.isRefreshing }
        provider.refresh()
        timers.fire()

        XCTAssertEqual(github.queries, 1)
        XCTAssertEqual(provider.state.refreshError, .github(.rateLimited(until: until)))
        XCTAssertFalse(provider.state.isRefreshing)
    }

    @MainActor
    func testNotifiesForEachNewRequestEvenIfTheOverallStatusHasNotChanged() async throws {
        let github = TestGitHubService()
        let notifications = TestUserNotificationsService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: TestKeychain(token: "saved-token"),
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: notifications
        )
        defer { provider.stop() }

        let initialReview = PullRequestChangeRequest(id: "review-a", submittedAt: Date(timeIntervalSince1970: 0))
        let first = try pullRequest(2, status: .changesRequested, changeRequests: [initialReview])
        github.refreshResult = .success([first])
        provider.start()
        await wait(for: provider) { $0.snapshot != nil && !$0.isRefreshing }
        XCTAssertTrue(notifications.batches.isEmpty)

        github.refreshResult = .failure(.networkUnavailable)
        provider.refresh()
        await wait(for: provider) { $0.refreshError != nil && !$0.isRefreshing }
        XCTAssertTrue(notifications.batches.isEmpty)

        let secondReview = PullRequestChangeRequest(id: "review-b", submittedAt: Date())
        let thirdReview = PullRequestChangeRequest(id: "review-c", submittedAt: Date())
        let allReviews = [initialReview, secondReview, thirdReview]
        let changesRequested = try pullRequest(2, status: .changesRequested, changeRequests: allReviews)
        github.refreshResult = .success([changesRequested])
        provider.refresh()
        await wait(for: provider) { $0.refreshError == nil && !$0.isRefreshing }
        XCTAssertEqual(notifications.batches, [[
            .changesRequested(changesRequested, reviewID: secondReview.id),
            .changesRequested(changesRequested, reviewID: thirdReview.id)
        ]])

        provider.refresh()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(notifications.batches.count, 1)

        let approvedAt = Date()
        let approved = try pullRequest(2, status: .approved, statusSince: approvedAt, changeRequests: allReviews)
        github.refreshResult = .success([approved])
        provider.refresh()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(notifications.batches.count, 2)
        XCTAssertEqual(notifications.batches.last, [.approved(approved)])

        let additionalApproval = try pullRequest(
            2,
            status: .approved,
            statusSince: approvedAt.addingTimeInterval(60),
            changeRequests: allReviews
        )
        github.refreshResult = .success([additionalApproval])
        provider.refresh()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(provider.state.snapshot?.groups.first?.pullRequests.first?.statusSince, approvedAt)
        XCTAssertEqual(notifications.batches.count, 2)
    }

    @MainActor
    func testNotifiesAboutRecentReviewsForPRsFirstSeenAfterTheBaseline() async throws {
        let github = TestGitHubService()
        let notifications = TestUserNotificationsService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: TestKeychain(token: "saved-token"),
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: notifications
        )
        defer { provider.stop() }
        provider.start()
        await wait(for: provider) { $0.snapshot != nil && !$0.isRefreshing }

        let staleReview = PullRequestChangeRequest(id: "old-review", submittedAt: Date(timeIntervalSince1970: 0))
        let newReview = PullRequestChangeRequest(id: "new-review", submittedAt: Date())
        let request = try pullRequest(1, status: .changesRequested, changeRequests: [staleReview, newReview])
        github.refreshResult = .success([request])
        provider.refresh()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(notifications.batches, [[.changesRequested(request, reviewID: newReview.id)]])

        github.refreshResult = .success([])
        provider.refresh()
        await wait(for: provider) { !$0.isRefreshing }
        github.refreshResult = .success([request])
        provider.refresh()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(notifications.batches.count, 1)
    }

    func pullRequest(
        _ number: Int,
        status: PullRequestStatus,
        statusSince: Date? = nil,
        isDraft: Bool = false,
        changeRequests: [PullRequestChangeRequest]
    ) throws -> PullRequest {
        PullRequest(
            id: "pr-\(number)",
            number: number,
            title: "PR \(number)",
            url: try XCTUnwrap(URL(string: "https://github.com/example/project/pull/\(number)")),
            repository: "example/project",
            updatedAt: Date(timeIntervalSince1970: 0),
            isDraft: isDraft,
            headRefOid: "fixture-head",
            mergeMethod: "SQUASH",
            status: status,
            statusSince: statusSince,
            changeRequests: changeRequests
        )
    }

    @MainActor
    func wait(
        for provider: PullRequestsProvider,
        until condition: @escaping (PullRequestMonitoringState) -> Bool
    ) async {
        if condition(provider.state) {
            return
        }
        let ready = expectation(description: "Monitoring state is ready")
        let cancellable = provider.publisher
            .filter { condition(provider.state) }
            .prefix(1)
            .sink { ready.fulfill() }
        await fulfillment(of: [ready], timeout: 2)
        cancellable.cancel()
    }

}
