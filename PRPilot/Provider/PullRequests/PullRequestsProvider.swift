// Copyright (c) 2026 Evgeniy Ivon. All rights reserved.

import Combine
import Foundation

@MainActor
final class PullRequestsProvider {

    // MARK: - Properties
    private(set) var state = PullRequestMonitoringState() {
        didSet {
            if state != oldValue {
                changes.send()
            }
        }
    }
    private let changes = PassthroughSubject<Void, Never>()
    private let gitHubService: GitHubServiceProtocol
    private let keychainService: KeychainServiceProtocol
    private let timerScheduler: TimerSchedulerProtocol
    private let userNotificationsService: UserNotificationsServiceProtocol
    private var token: String?
    private var timer: Timer?
    private var refreshTask: Task<Void, Never>?
    private var connectionTask: Task<Void, Never>?
    private var observedChangeRequests: Set<PullRequestChangeRequest.ID> = []

    // MARK: - Init/Deinit
    init(
        gitHubService: GitHubServiceProtocol,
        keychainService: KeychainServiceProtocol,
        timerScheduler: TimerSchedulerProtocol,
        userNotificationsService: UserNotificationsServiceProtocol
    ) {
        self.gitHubService = gitHubService
        self.keychainService = keychainService
        self.timerScheduler = timerScheduler
        self.userNotificationsService = userNotificationsService
    }

    // MARK: - Private methods
    private func cancelRefresh() {
        refreshTask?.cancel()
        refreshTask = nil
    }

    private func loadPullRequests(token: String) async {
        defer {
            if !Task.isCancelled {
                refreshTask = nil
                state.isRefreshing = false
            }
        }
        do {
            if state.account == nil {
                let login = try await gitHubService.authenticatedLogin(token: token)
                try Task.checkCancellation()
                state.account = login
            }
            let refreshStartedAt = Date()
            let requests = try await gitHubService.openPullRequests(token: token)
            try Task.checkCancellation()
            let snapshot = PullRequestSnapshot(
                pullRequests: requests,
                updatedAt: Date(),
                refreshStartedAt: refreshStartedAt,
                previous: state.snapshot
            )
            let reviewUpdates = snapshot.reviewUpdates(since: state.snapshot, observedChangeRequests: &observedChangeRequests)
            var updated = state
            updated.snapshot = snapshot
            updated.refreshError = nil
            state = updated
            if !reviewUpdates.isEmpty {
                await userNotificationsService.postReviewUpdates(reviewUpdates)
            }
        } catch {
            guard !Task.isCancelled else {
                return
            }
            state.refreshError = MonitoringError(error)
        }
    }

    private func validateAndSave(token: String) async {
        defer {
            if !Task.isCancelled {
                connectionTask = nil
                state.isConnecting = false
            }
        }
        do {
            let login = try await gitHubService.authenticatedLogin(token: token)
            try Task.checkCancellation()
            try keychainService.saveToken(token)

            cancelRefresh()
            observedChangeRequests.removeAll()
            self.token = token
            state = PullRequestMonitoringState(account: login, hasCredential: true)
            refresh()
        } catch {
            guard !Task.isCancelled else {
                return
            }
            state.connectionError = MonitoringError(error)
        }
    }

}

// MARK: - PullRequestsProviderProtocol
extension PullRequestsProvider: PullRequestsProviderProtocol {

    var publisher: AnyPublisher<Void, Never> {
        changes.eraseToAnyPublisher()
    }

    func start() {
        guard timer == nil else {
            return
        }
        do {
            token = try keychainService.readToken()
            state.hasCredential = token != nil
        } catch {
            state.connectionError = MonitoringError(error)
        }
        timer = timerScheduler.makeTimer(timeInterval: Constants.pollInterval, repeats: true) { [weak self] in
            self?.refreshAutomatically()
        }
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        cancelRefresh()
        connectionTask?.cancel()
        connectionTask = nil
        token = nil
        observedChangeRequests.removeAll()
        state = PullRequestMonitoringState()
    }

    func refresh() {
        guard let token, refreshTask == nil else {
            return
        }
        if case .github(.rateLimited(let until)) = state.refreshError, until > Date() {
            return
        }
        state.isRefreshing = true
        refreshTask = Task { [weak self] in
            await self?.loadPullRequests(token: token)
        }
    }

    func refreshAutomatically() {
        guard state.refreshError != .github(.unauthorized) else {
            return
        }
        refresh()
    }

    func connect(token: String) {
        let candidate = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty, connectionTask == nil else {
            return
        }
        var connecting = state
        connecting.isConnecting = true
        connecting.connectionError = nil
        state = connecting
        connectionTask = Task { [weak self] in
            await self?.validateAndSave(token: candidate)
        }
    }

    func disconnect() {
        do {
            try keychainService.deleteToken()
            connectionTask?.cancel()
            connectionTask = nil
            cancelRefresh()
            token = nil
            observedChangeRequests.removeAll()
            state = PullRequestMonitoringState()
        } catch {
            state.connectionError = MonitoringError(error)
        }
    }

    func clearConnectionError() {
        state.connectionError = nil
    }

}

private enum Constants {
    static let pollInterval: TimeInterval = 60
}
