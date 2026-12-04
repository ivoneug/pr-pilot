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

        provider.connect(token: " saved-token\n")
        await wait(for: provider) { $0.snapshot != nil && !$0.isRefreshing }

        XCTAssertEqual(keychain.token, "saved-token")
        XCTAssertEqual(provider.state.account, "octocat")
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
        XCTAssertEqual(provider.state.account, "octocat")
        XCTAssertEqual(github.queries, 3)
        XCTAssertEqual(timers.interval, 60)
    }

    @MainActor
    func testRejectedTokenDoesNotReplaceCurrentAccountAndDisconnectClearsState() async {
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

        provider.connect(token: "invalid-token")
        await wait(for: provider) { $0.connectionError != nil && !$0.isConnecting }

        XCTAssertEqual(provider.state.connectionError, .github(.unauthorized))
        XCTAssertEqual(keychain.token, "saved-token")
        XCTAssertEqual(provider.state.account, "octocat")
        XCTAssertNotNil(provider.state.snapshot)

        provider.disconnect()
        XCTAssertNil(keychain.token)
        XCTAssertEqual(provider.state, PullRequestMonitoringState())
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

    private func pullRequest(
        _ number: Int,
        status: PullRequestStatus,
        statusSince: Date? = nil,
        changeRequests: [PullRequestChangeRequest]
    ) throws -> PullRequest {
        PullRequest(
            id: "pr-\(number)",
            number: number,
            title: "PR \(number)",
            url: try XCTUnwrap(URL(string: "https://github.com/example/project/pull/\(number)")),
            repository: "example/project",
            updatedAt: Date(timeIntervalSince1970: 0),
            isDraft: false,
            status: status,
            statusSince: statusSince,
            changeRequests: changeRequests
        )
    }

    @MainActor
    private func wait(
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

@MainActor
private final class TestGitHubService: GitHubServiceProtocol {

    var refreshResult: Result<[PullRequest], GitHubServiceError> = .success([])
    var queries = 0

    func authenticatedLogin(token: String) async throws -> String {
        guard token == "saved-token" else {
            throw GitHubServiceError.unauthorized
        }
        return "octocat"
    }

    func openPullRequests(token: String) async throws -> [PullRequest] {
        queries += 1
        return try refreshResult.get()
    }

}

private final class TestKeychain: KeychainServiceProtocol {

    var token: String?

    init(token: String?) {
        self.token = token
    }

    func readToken() throws -> String? {
        token
    }

    func saveToken(_ token: String) throws {
        self.token = token
    }

    func deleteToken() throws {
        token = nil
    }

}

private final class TestTimerScheduler: TimerSchedulerProtocol {

    private(set) var interval: TimeInterval?
    private var handler: (() -> Void)?

    func makeTimer(fireDate: Date, repeats: Bool, handler: @escaping () -> Void) -> Timer {
        Timer(fire: fireDate, interval: 0, repeats: repeats) { _ in handler() }
    }

    func makeTimer(timeInterval: TimeInterval, repeats: Bool, handler: @escaping () -> Void) -> Timer {
        interval = timeInterval
        self.handler = handler
        return Timer(timeInterval: timeInterval, repeats: repeats) { _ in handler() }
    }

    func fire() {
        handler?()
    }

}

@MainActor
private final class TestUserNotificationsService: UserNotificationsServiceProtocol {

    private(set) var batches: [[PullRequestReviewUpdate]] = []

    func permission() async -> ReviewNotificationPermission {
        .allowed
    }

    func requestPermission() async throws {}

    func postReviewUpdates(_ updates: [PullRequestReviewUpdate]) async {
        batches.append(updates)
    }

}
