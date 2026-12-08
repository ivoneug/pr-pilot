// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@testable import PRPilot

import Foundation
import XCTest

extension PullRequestsProviderTests {

    @MainActor
    func testCombinesTokensForSameLoginAndKeepsPollingHealthySource() async throws {
        let github = TestGitHubService()
        let keychain = TestKeychain(token: "saved-token")
        let timers = TestTimerScheduler()
        let notifications = TestUserNotificationsService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: keychain,
            timerScheduler: timers,
            userNotificationsService: notifications
        )
        defer { provider.stop() }
        let first = try pullRequest(1, status: .approved, changeRequests: [])
        let shared = try pullRequest(2, status: .approved, changeRequests: [])
        let second = try pullRequest(3, status: .approved, changeRequests: [])
        github.resultsByToken["saved-token"] = .success([first, shared])
        github.resultsByToken["second-token"] = .success([second, shared])

        provider.start()
        await wait(for: provider) { !$0.isRefreshing && $0.snapshot != nil }
        provider.connect(token: "second-token", name: "Work", replacing: nil)
        await wait(for: provider) { !$0.isConnecting && !$0.isRefreshing }
        XCTAssertEqual(provider.state.snapshot?.summary.total, 3)
        XCTAssertEqual(keychain.credentials.map(\.name), ["", "Work"])
        XCTAssertTrue(notifications.batches.isEmpty)

        provider.stop()
        provider.start()
        await wait(for: provider) { !$0.isRefreshing && $0.snapshot != nil }
        XCTAssertEqual(provider.state.snapshot?.groups.first?.pullRequests, [second, shared, first])
        let firstID = try XCTUnwrap(provider.state.connections.first?.id)
        github.resultsByToken["saved-token"] = .failure(.unauthorized)
        github.resultsByToken["second-token"] = .success([shared])
        timers.fire()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(provider.state.snapshot?.summary.total, 2)
        XCTAssertEqual(provider.state.connections.first?.refreshError, .github(.unauthorized))

        github.resultsByToken["second-token"] = .success([second, shared])
        timers.fire()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(provider.state.snapshot?.summary.total, 3)

        provider.disconnect(id: firstID)
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(keychain.credentials.map(\.token), ["second-token"])
        XCTAssertEqual(provider.state.snapshot?.groups.first?.pullRequests, [second, shared])
    }

    @MainActor
    func testMergeUsesHealthyTokenAndRemovesRequestFromBothCachedLists() async throws {
        let github = TestGitHubService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: TestKeychain(token: "saved-token"),
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }
        let shared = try pullRequest(1, status: .approved, changeRequests: [])
        let other = try pullRequest(2, status: .approved, changeRequests: [])
        github.resultsByToken["saved-token"] = .success([shared, other])
        github.resultsByToken["second-token"] = .success([shared])

        provider.start()
        await wait(for: provider) { !$0.isRefreshing && $0.snapshot != nil }
        provider.connect(token: "second-token", name: "Work", replacing: nil)
        await wait(for: provider) { !$0.isConnecting && !$0.isRefreshing }
        github.resultsByToken["saved-token"] = .failure(.unauthorized)
        provider.refresh()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertTrue(provider.canMerge(shared))
        XCTAssertFalse(provider.canMerge(other))

        github.resultsByToken["second-token"] = .failure(.networkUnavailable)
        try await provider.merge(shared)
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(github.mergedRequests, [shared])
        XCTAssertEqual(github.mergeTokens, ["second-token"])
        XCTAssertEqual(provider.state.snapshot?.groups.first?.pullRequests, [other])
    }

    @MainActor
    func testMergeRetriesPermissionDenialWithAnotherTokenForTheSameAccount() async throws {
        let github = TestGitHubService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: TestKeychain(token: "saved-token"),
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }
        let request = try pullRequest(1, status: .approved, changeRequests: [])
        github.refreshResult = .success([request])
        github.mergeErrorsByToken["second-token"] = .mergeAccessDenied(repository: request.repository)

        provider.start()
        await wait(for: provider) { !$0.isRefreshing && $0.snapshot != nil }
        provider.connect(token: "second-token", name: "Read only", replacing: nil)
        await wait(for: provider) { !$0.isConnecting && !$0.isRefreshing }
        github.refreshResult = .success([])

        try await provider.merge(request)
        await wait(for: provider) { !$0.isRefreshing }

        XCTAssertEqual(github.mergeTokens, ["second-token", "saved-token"])
        XCTAssertEqual(github.mergedRequests, [request])
        XCTAssertEqual(provider.state.snapshot?.summary.total, 0)
    }

    @MainActor
    func testMergeDoesNotRetryPermissionDenialWithADifferentAccount() async throws {
        let github = TestGitHubService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: TestKeychain(token: "saved-token"),
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }
        let request = try pullRequest(1, status: .approved, changeRequests: [])
        github.refreshResult = .success([request])
        github.loginsByToken["second-token"] = "other-account"
        github.mergeErrorsByToken["second-token"] = .mergeAccessDenied(repository: request.repository)

        provider.start()
        await wait(for: provider) { !$0.isRefreshing && $0.snapshot != nil }
        provider.connect(token: "second-token", name: "Other account", replacing: nil)
        await wait(for: provider) { !$0.isConnecting && !$0.isRefreshing }

        do {
            try await provider.merge(request)
            XCTFail("Expected a permissions error")
        } catch let error as GitHubServiceError {
            XCTAssertEqual(error, .mergeAccessDenied(repository: request.repository))
        }
        XCTAssertEqual(github.mergeTokens, ["second-token"])
        XCTAssertTrue(github.mergedRequests.isEmpty)
        XCTAssertEqual(provider.state.snapshot?.summary.total, 1)
    }

    @MainActor
    func testDuplicatesAndFailedWritesPreserveConnectionsAndReplacementTargetsOneToken() async throws {
        let github = TestGitHubService()
        let keychain = TestKeychain(token: "saved-token")
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: keychain,
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: TestUserNotificationsService()
        )
        defer { provider.stop() }
        provider.start()
        await wait(for: provider) { !$0.isRefreshing }
        provider.connect(token: "second-token", name: "Work", replacing: nil)
        await wait(for: provider) { !$0.isConnecting && !$0.isRefreshing }
        let id = try XCTUnwrap(provider.state.connections.last?.id)

        provider.connect(token: " saved-token ", name: "", replacing: id)
        XCTAssertEqual(provider.state.connectionError, .duplicateToken)
        XCTAssertEqual(keychain.credentials.map(\.token), ["saved-token", "second-token"])

        keychain.rejectsWrites = true
        provider.connect(token: "replacement-token", name: "New", replacing: id)
        await wait(for: provider) { !$0.isConnecting }
        XCTAssertEqual(provider.state.connectionError, .keychain)
        provider.disconnect(id: id)
        XCTAssertEqual(provider.state.connections.map(\.name), ["", "Work"])
        XCTAssertEqual(keychain.credentials.map(\.token), ["saved-token", "second-token"])

        keychain.rejectsWrites = false
        provider.connect(token: "replacement-token", name: "New", replacing: id)
        await wait(for: provider) { !$0.isConnecting && !$0.isRefreshing }
        XCTAssertEqual(provider.state.connections.last?.id, id)
        XCTAssertEqual(keychain.credentials.map(\.token), ["saved-token", "replacement-token"])
    }

    @MainActor
    func testSharedReviewNotifiesOnceWhenSecondTokenSeesItFirst() async throws {
        let github = TestGitHubService()
        let notifications = TestUserNotificationsService()
        let provider = PullRequestsProvider(
            gitHubService: github,
            keychainService: TestKeychain(token: "saved-token"),
            timerScheduler: TestTimerScheduler(),
            userNotificationsService: notifications
        )
        defer { provider.stop() }
        let open = try pullRequest(1, status: .open, changeRequests: [])
        let shared = try pullRequest(1, status: .approved, changeRequests: [])
        let unseen = try pullRequest(2, status: .approved, changeRequests: [])
        github.refreshResult = .success([open])
        provider.start()
        await wait(for: provider) { !$0.isRefreshing }
        github.resultsByToken["second-token"] = .success([shared, unseen])
        provider.connect(token: "second-token", name: "", replacing: nil)
        await wait(for: provider) { !$0.isConnecting && !$0.isRefreshing }
        github.refreshResult = .success([shared])
        provider.refresh()
        await wait(for: provider) { !$0.isRefreshing }
        XCTAssertEqual(notifications.batches, [[.approved(shared)]])
    }

    func testReadsLegacyKeychainValueAndRoundTripsMultipleCredentials() throws {
        let legacy = try KeychainService.decodeCredentials(Data("saved-token".utf8))
        XCTAssertEqual(legacy.map(\.token), ["saved-token"])
        let credentials = legacy + [GitHubCredential(id: UUID(), token: "second-token", name: "Work")]
        let data = try PropertyListEncoder().encode(credentials)
        XCTAssertEqual(try KeychainService.decodeCredentials(data), credentials)
        XCTAssertThrowsError(try KeychainService.decodeCredentials(Data("bplist00corrupt".utf8)))
    }

}
