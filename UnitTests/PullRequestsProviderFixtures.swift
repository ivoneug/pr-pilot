// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

@testable import PRPilot

import Foundation

@MainActor
final class TestGitHubService: GitHubServiceProtocol {

    var refreshResult: Result<[PullRequest], GitHubServiceError> = .success([])
    var resultsByToken: [String: Result<[PullRequest], GitHubServiceError>] = [:]
    var loginsByToken: [String: String] = [:]
    var mergeErrorsByToken: [String: GitHubServiceError] = [:]
    var queries = 0
    private(set) var mergedRequests: [PullRequest] = []
    private(set) var mergeTokens: [String] = []

    func merge(_ request: PullRequest, token: String) async throws {
        mergeTokens.append(token)
        if let error = mergeErrorsByToken[token] {
            throw error
        }
        mergedRequests.append(request)
    }

    func authenticatedLogin(token: String) async throws -> String {
        guard ["saved-token", "second-token", "replacement-token"].contains(token) else {
            throw GitHubServiceError.unauthorized
        }
        return loginsByToken[token] ?? "octocat"
    }

    func openPullRequests(token: String) async throws -> [PullRequest] {
        queries += 1
        return try (resultsByToken[token] ?? refreshResult).get()
    }

}

final class TestKeychain: KeychainServiceProtocol {

    var credentials: [GitHubCredential]
    var rejectsWrites = false

    init(token: String?) {
        credentials = token.map { [GitHubCredential(id: UUID(), token: $0, name: "")] } ?? []
    }

    func readCredentials() throws -> [GitHubCredential] {
        credentials
    }

    func saveCredentials(_ credentials: [GitHubCredential]) throws {
        if rejectsWrites {
            throw KeychainError.unavailable
        }
        self.credentials = credentials
    }

}

final class TestTimerScheduler: TimerSchedulerProtocol {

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
final class TestUserNotificationsService: UserNotificationsServiceProtocol {

    private(set) var batches: [[PullRequestReviewUpdate]] = []

    func permission() async -> ReviewNotificationPermission {
        .allowed
    }

    func requestPermission() async throws {}

    func postReviewUpdates(_ updates: [PullRequestReviewUpdate]) async {
        batches.append(updates)
    }

}
