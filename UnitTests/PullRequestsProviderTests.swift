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
            timerScheduler: TestTimerScheduler()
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
            timerScheduler: timers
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
            timerScheduler: TestTimerScheduler()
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
            timerScheduler: timers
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
